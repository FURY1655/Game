// ELMANSY DOMINOS - authoritative WebSocket server (2 players)
// Modes: bot (easy/normal/hard), online matchmaking, private rooms (4-letter code)
// Rules: "draw" (take from the boneyard when stuck) or "block" (no boneyard, pass when stuck)
// Match target: 51 / 101 / 151 / 201 points.
// Features: reconnect with session token, turn timer with auto-move, forfeit on leave,
// rematch / next round (round winner opens), emotes, WebRTC voice signaling relay.
const http = require('http');
const crypto = require('crypto');
const { WebSocketServer } = require('ws');

const PORT = process.env.PORT || 8080;
const TURN_MS = Number(process.env.TURN_MS || 25000); // time per turn before auto-move
const GRACE_MS = Number(process.env.GRACE_MS || 60000); // how long a dropped player may reconnect
const NEXT_ROUND_MS = Number(process.env.NEXT_ROUND_MS || 6200); // next round starts by itself (~1s for the last tile + 5s countdown)
const TARGETS = [51, 101, 151, 201];
const RULES = ['draw', 'block'];
const LEVELS = ['easy', 'normal', 'hard'];

const server = http.createServer((req, res) => {
  if (req.url === '/health') { res.writeHead(200, { 'Content-Type': 'application/json' }); res.end(JSON.stringify({ ok: true, players: players.size, games: Game.live })); return; }
  res.writeHead(200, { 'Content-Type': 'text/plain' }); res.end('domino server ok');
});
const wss = new WebSocketServer({ server, maxPayload: 64 * 1024 });

const shuffle = (a) => { for (let i = a.length - 1; i > 0; i--) { const j = Math.floor(Math.random() * (i + 1)); [a[i], a[j]] = [a[j], a[i]]; } return a; };
const pips = (hand) => hand.reduce((s, t) => s + t[0] + t[1], 0);
const same = (a, b) => (a[0] === b[0] && a[1] === b[1]) || (a[0] === b[1] && a[1] === b[0]);
const has = (hand, t) => hand.some((x) => same(x, t));
const take = (hand, t) => { const i = hand.findIndex((x) => same(x, t)); if (i >= 0) hand.splice(i, 1); };
const send = (p, obj) => { if (p && !p.bot && p.ws && p.ws.readyState === 1) p.ws.send(JSON.stringify(obj)); };
const fullSet = () => { const s = []; for (let i = 0; i <= 6; i++) for (let j = i; j <= 6; j++) s.push([i, j]); return s; };
// C(n, k) as a float (small numbers only)
const comb = (n, k) => { if (k < 0 || k > n) return 0; let r = 1; for (let i = 1; i <= k; i++) r = (r * (n - k + i)) / i; return r; };

const players = new Map(); // token -> player
const waiting = new Map(); // `${rule}|${target}` -> player
const rooms = new Map(); // code -> host player
const CODE_CHARS = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
const newCode = () => {
  let c;
  do { c = Array.from({ length: 4 }, () => CODE_CHARS[Math.floor(Math.random() * CODE_CHARS.length)]).join(''); } while (rooms.has(c));
  return c;
};

const newPlayer = (name, opts) => ({
  token: crypto.randomUUID(), ws: null, name, bot: false, hand: [], score: 0, wins: 0,
  game: null, last: null, lastOver: null, opp: null, wantRematch: false, room: null, queue: null,
  graceTimer: null, opts, seen: Date.now(),
});
const newBot = (level) => ({ name: `Bot (${level})`, bot: true, hand: [], score: 0, wins: 0, game: null, last: null, opp: null, wantRematch: true });

class Game {
  // starter: index of the player who opens on an empty board (previous round winner), or null = highest double opens
  constructor(p1, p2, opts, newMatch = true, starter = null) {
    Game.live++;
    this.players = [p1, p2];
    this.opts = opts; // { level, rule, target }
    this.timer = null;
    this.botTimer = null;
    this.lacks = [new Set(), new Set()]; // numbers each player is known not to hold
    const set = shuffle(fullSet());
    this.players.forEach((p, i) => {
      if (newMatch) p.score = 0;
      p.wantRematch = !!p.bot;
      p.game = this; p.last = null; p.lastOver = null; p.idx = i; p.opp = this.players[1 - i];
      p.hand = set.splice(0, 7);
    });
    this.matchOver = false;
    this.roundWinner = -1;
    if (opts.rule === 'block') { this.sleeping = set; this.yard = []; } else { this.sleeping = []; this.yard = set; }
    this.passes = 0;
    this.over = false;
    this.board = [];

    if (starter === 0 || starter === 1) {
      this.turn = starter;
      this.msg = `${this.players[starter].name} starts (won last round)`;
    } else {
      // highest double (else highest tile) opens automatically
      let best = -1, st = 0, tile = null;
      this.players.forEach((p, i) => p.hand.forEach((t) => {
        const v = t[0] === t[1] ? 100 + t[0] : t[0] + t[1];
        if (v > best) { best = v; st = i; tile = t; }
      }));
      take(this.players[st].hand, tile);
      this.board = [[tile[0], tile[1]]];
      this.turn = 1 - st;
      this.msg = `${this.players[st].name} opened with [${tile[0]}|${tile[1]}]`;
    }
    this.nextTurn();
  }

  ends() { return this.board.length ? [this.board[0][0], this.board[this.board.length - 1][1]] : null; }
  fits(t) { const e = this.ends(); return !e || t.includes(e[0]) || t.includes(e[1]); }
  playable(hand) { return hand.filter((t) => this.fits(t)); }
  err(i, message) { send(this.players[i], { type: 'error', message }); }
  canDraw() { return this.opts.rule === 'draw' && this.yard.length > 0; }

  stateFor(i) {
    const p = this.players[i], o = this.players[1 - i];
    return {
      type: 'state', hand: p.hand, board: this.board, oppCount: o.hand.length, yard: this.yard.length,
      turn: this.turn === i, playerIndex: i, oppName: o.name, msg: this.msg, myWins: p.wins, oppWins: o.wins,
      myScore: p.score, oppScore: o.score, target: this.opts.target, rule: this.opts.rule,
      turnLeft: Math.max(0, (this.turnEnds || 0) - Date.now()), turnMs: TURN_MS,
      oppOnline: o.bot || !!(o.ws && o.ws.readyState === 1), bot: !!o.bot,
    };
  }

  broadcast() { this.players.forEach((p, i) => send(p, this.stateFor(i))); }

  // start the clock for whoever's turn it is, then tell everyone
  nextTurn() {
    clearTimeout(this.timer); clearTimeout(this.botTimer);
    if (this.over) return;
    const i = this.turn, p = this.players[i];
    this.turnEnds = Date.now() + TURN_MS;
    if (p.bot) this.botTimer = setTimeout(() => this.autoMove(i, this.opts.level), 900);
    else this.timer = setTimeout(() => this.autoMove(i, 'normal', true), TURN_MS + 300);
    this.broadcast();
  }

  play(i, t, side, quiet = false) {
    if (this.over || i !== this.turn) return;
    const p = this.players[i];
    if (!Array.isArray(t) || t.length !== 2 || !t.every(Number.isInteger) || !has(p.hand, t)) return this.err(i, 'Invalid tile');
    const e = this.ends();
    if (!e) this.board.push([t[0], t[1]]);
    else if (side === 'left') {
      if (t[1] === e[0]) this.board.unshift([t[0], t[1]]); else if (t[0] === e[0]) this.board.unshift([t[1], t[0]]); else return this.err(i, "Doesn't fit");
    } else if (side === 'right') {
      if (t[0] === e[1]) this.board.push([t[0], t[1]]); else if (t[1] === e[1]) this.board.push([t[1], t[0]]); else return this.err(i, "Doesn't fit");
    } else return this.err(i, 'Bad side');
    take(p.hand, t);
    this.passes = 0;
    this.msg = `${p.name} played [${t[0]}|${t[1]}]${quiet ? ' (auto)' : ''}`;
    this.turn = 1 - i;
    if (p.hand.length === 0) { clearTimeout(this.timer); this.broadcast(); return this.finish(i, 'emptied'); }
    this.nextTurn();
  }

  drawOne(i) {
    const e = this.ends();
    if (e) { this.lacks[i].add(e[0]); this.lacks[i].add(e[1]); }
    this.players[i].hand.push(this.yard.pop());
    this.lacks[i].clear(); // they now hold an unknown tile
  }

  draw(i) {
    if (this.over || i !== this.turn) return;
    const p = this.players[i];
    if (this.playable(p.hand).length || !this.canDraw()) return this.err(i, "Can't draw");
    this.drawOne(i);
    this.msg = `${p.name} drew a tile`;
    this.nextTurn();
  }

  pass(i) {
    if (this.over || i !== this.turn) return;
    const p = this.players[i];
    if (this.playable(p.hand).length || this.canDraw()) return this.err(i, "Can't pass");
    const e = this.ends();
    if (e) { this.lacks[i].add(e[0]); this.lacks[i].add(e[1]); }
    this.passes++;
    this.msg = `${p.name} passed`;
    if (this.passes >= 2) { clearTimeout(this.timer); return this.finish(-1, 'blocked'); }
    this.turn = 1 - i;
    this.nextTurn();
  }

  // bot move, or auto-move when a human's clock runs out
  autoMove(i, level, timedOut = false) {
    if (this.over || this.turn !== i) return;
    const p = this.players[i];
    if (timedOut) {
      // a human ran out of time: draw everything needed at once, then play
      while (!this.playable(p.hand).length && this.canDraw()) this.drawOne(i);
    }
    const pl = this.playable(p.hand);
    if (pl.length) { const o = this.choose(i, pl, level); this.play(i, o.t, o.side, timedOut); }
    else if (this.canDraw()) this.draw(i);
    else this.pass(i);
  }

  finish(w, reason) {
    let winner = w, points = 0;
    const h0 = pips(this.players[0].hand), h1 = pips(this.players[1].hand);
    if (reason === 'blocked') {
      if (h0 < h1) { winner = 0; points = h1 - h0; } else if (h1 < h0) { winner = 1; points = h0 - h1; } else winner = -1;
    } else points = pips(this.players[1 - w].hand);
    this.end(winner, reason, points);
  }

  // someone left / never came back: the other player wins the whole match
  forfeit(leaverIdx) {
    if (this.over && this.matchOver) return;
    const w = 1 - leaverIdx;
    if (this.over) { this.over = false; clearTimeout(this.nextTimer); } // between rounds: re-open so end() can award the match
    this.end(w, 'forfeit', 0, true);
  }

  end(winner, reason, points, forceMatch = false) {
    if (this.over) return;
    this.over = true;
    if (!this.ended) { this.ended = true; Game.live--; }
    clearTimeout(this.timer); clearTimeout(this.botTimer); clearTimeout(this.nextTimer);
    this.roundWinner = winner;
    if (winner >= 0) {
      this.players[winner].score += points;
      if (forceMatch || this.players[winner].score >= this.opts.target) { this.matchOver = true; this.players[winner].wins++; }
    }
    this.players.forEach((p, i) => {
      const o = this.players[1 - i];
      const msg = {
        type: 'over', result: winner === -1 ? 'draw' : (winner === i ? 'win' : 'lose'), reason, points, oppHand: o.hand,
        myWins: p.wins, oppWins: o.wins, myScore: p.score, oppScore: o.score, target: this.opts.target, matchOver: this.matchOver,
        nextIn: this.matchOver ? 0 : NEXT_ROUND_MS,
      };
      p.lastOver = msg;
      p.game = null; p.last = this;
      send(p, msg);
    });
    // match still going: the next round starts automatically for both players
    if (!this.matchOver) {
      this.nextAt = Date.now() + NEXT_ROUND_MS;
      this.nextTimer = setTimeout(() => {
        const [a, b] = this.players;
        if (a.last !== this || b.last !== this || a.opp !== b) return; // someone left
        new Game(a, b, this.opts, false, this.roundWinner >= 0 ? this.roundWinner : null);
      }, NEXT_ROUND_MS);
    }
  }

  // ---- bot / auto-move brain ----
  choose(i, pl, level) {
    const p = this.players[i];
    const e = this.ends();
    const opts = [];
    pl.forEach((t) => {
      if (!e) { opts.push({ t, side: 'right', nl: t[0], nr: t[1] }); return; }
      const [l, r] = e;
      if (t[0] === r || t[1] === r) opts.push({ t, side: 'right', nl: l, nr: t[0] === r ? t[1] : t[0] });
      if (t[0] === l || t[1] === l) opts.push({ t, side: 'left', nl: t[0] === l ? t[1] : t[0], nr: r });
    });
    if (level === 'easy') return opts[Math.floor(Math.random() * opts.length)];
    if (level === 'normal') return opts.sort((a, b) => (b.t[0] + b.t[1]) - (a.t[0] + a.t[1]))[0];

    // hard: count unseen tiles, remember what the opponent lacks, try to force passes / draws
    const oi = 1 - i, opp = this.players[oi];
    const lacks = this.lacks[oi];
    const unseen = fullSet().filter((t) => !has(p.hand, t) && !this.board.some((b) => same(b, t)));
    const possible = unseen.filter((t) => !lacks.has(t[0]) && !lacks.has(t[1])); // tiles the opponent might hold
    const k = Math.min(opp.hand.length, possible.length);
    const avgPip = possible.length ? pips(possible) / possible.length : 6;
    let best = null, bs = -Infinity;
    opts.forEach((o) => {
      const rest = p.hand.filter((x) => !same(x, o.t));
      if (!rest.length) { if (1000 > bs) { bs = 1000; best = o; } return; }
      const hit = (x) => x.includes(o.nl) || x.includes(o.nr);
      const mine = rest.filter(hit).length;
      const m = possible.filter(hit).length;
      const pNone = comb(possible.length - m, k) / Math.max(1e-9, comb(possible.length, k)); // chance opponent is stuck
      let s = (o.t[0] + o.t[1]) + 4 * mine + 12 * pNone + (o.t[0] === o.t[1] ? 3 : 0) + (o.nl === o.nr ? 1 : 0);
      // would this move lock the game? only do it if we are lighter
      const anyLeft = rest.some(hit) || unseen.some(hit);
      if (!anyLeft) s += pips(rest) < avgPip * opp.hand.length ? 60 : -60;
      s += Math.random() * 0.3;
      if (s > bs) { bs = s; best = o; }
    });
    return best;
  }
}
Game.live = 0;

// ---------- lobby helpers ----------
const unqueue = (p) => {
  if (p.queue && waiting.get(p.queue) === p) waiting.delete(p.queue);
  p.queue = null;
  if (p.room && rooms.get(p.room) === p) rooms.delete(p.room);
  p.room = null;
};

const forget = (p) => {
  clearTimeout(p.graceTimer);
  unqueue(p);
  players.delete(p.token);
};

// player is gone for good (left on purpose, or grace expired)
const leave = (p) => {
  if (!p || p.bot) return;
  const g = p.game || p.last;
  const o = p.opp;
  if (g && !g.matchOver) g.forfeit(p.idx);
  else if (o && !o.bot) send(o, { type: 'opponent_left' });
  if (o) o.opp = null;
  p.opp = null; p.game = null; p.last = null;
  forget(p);
};

const sendResume = (p) => {
  const o = p.opp;
  if (p.game) send(p, p.game.stateFor(p.idx));
  else if (p.lastOver) {
    const left = p.last && !p.last.matchOver ? Math.max(0, (p.last.nextAt || 0) - Date.now()) : 0;
    send(p, { ...p.lastOver, resumed: true, oppName: o ? o.name : '', nextIn: left });
    if (o && o.wantRematch && !o.bot) send(p, { type: 'rematch_offer' });
    if (p.wantRematch) send(p, { type: 'rematch_wait' });
    if (!o) send(p, { type: 'opponent_left' });
  } else if (p.room) { send(p, { type: 'room', code: p.room }); send(p, { type: 'waiting' }); }
  else if (p.queue) send(p, { type: 'waiting' });
  else return false;
  return true;
};

wss.on('connection', (ws) => {
  ws.isAlive = true;
  ws.on('pong', () => { ws.isAlive = true; });
  ws.rate = { t: Date.now(), n: 0 };

  ws.on('message', (raw) => {
    const now = Date.now();
    if (now - ws.rate.t > 1000) ws.rate = { t: now, n: 0 };
    if (++ws.rate.n > 60) { if (ws.rate.n > 150) ws.terminate(); return; }
    let m; try { m = JSON.parse(raw); } catch { return; }
    if (!m || typeof m !== 'object') return;

    if (m.type === 'resume') {
      const p = players.get(String(m.token || ''));
      if (!p) { ws.send(JSON.stringify({ type: 'resume_failed' })); return; }
      if (p.ws && p.ws !== ws) { p.ws.me = null; try { p.ws.close(); } catch {} }
      clearTimeout(p.graceTimer); p.graceTimer = null;
      p.ws = ws; ws.me = p; p.seen = now;
      if (!sendResume(p)) { ws.send(JSON.stringify({ type: 'resume_failed' })); forget(p); ws.me = null; return; }
      send(p.opp, { type: 'opp_status', online: true });
      return;
    }

    if (m.type === 'join') {
      if (ws.me) leave(ws.me);
      const opts = {
        level: LEVELS.includes(m.level) ? m.level : 'normal',
        rule: RULES.includes(m.rule) ? m.rule : 'draw',
        target: TARGETS.includes(Number(m.target)) ? Number(m.target) : 101,
      };
      const me = newPlayer(String(m.name || 'Player').replace(/[\u0000-\u001f]/g, '').trim().slice(0, 16) || 'Player', opts);
      me.ws = ws; ws.me = me; players.set(me.token, me);
      send(me, { type: 'session', token: me.token });

      if (m.mode === 'bot') { new Game(me, newBot(opts.level), opts); return; }
      if (m.mode === 'create') {
        const code = newCode();
        rooms.set(code, me); me.room = code;
        send(me, { type: 'room', code, rule: opts.rule, target: opts.target });
        send(me, { type: 'waiting' });
        return;
      }
      if (m.mode === 'room') {
        const code = String(m.code || '').toUpperCase().trim();
        const host = rooms.get(code);
        if (!host || !host.ws || host.ws.readyState !== 1) { send(me, { type: 'room_error', message: 'Room not found' }); forget(me); ws.me = null; return; }
        unqueue(host);
        new Game(host, me, host.opts);
        return;
      }
      const key = `${opts.rule}|${opts.target}`;
      const other = waiting.get(key);
      if (other && other.ws && other.ws.readyState === 1) { unqueue(other); new Game(other, me, { ...opts, level: 'normal' }); }
      else { waiting.set(key, me); me.queue = key; send(me, { type: 'waiting' }); }
      return;
    }

    const p = ws.me;
    if (!p) return;
    p.seen = now;

    if (m.type === 'cancel' || m.type === 'leave') { leave(p); ws.me = null; return; }

    if (m.type === 'voice_signal') {
      const o = p.opp;
      if (!o || o.bot || !m.signal || typeof m.signal !== 'object') return;
      send(o, { type: 'voice_signal', signal: m.signal });
      return;
    }

    if (m.type === 'emote') {
      if (now - (p.lastEmote || 0) < 700) return;
      p.lastEmote = now;
      if (!p.opp || !Number.isInteger(m.e) || m.e < 0 || m.e > 7) return;
      send(p.opp, { type: 'emote', e: m.e });
      return;
    }

    if (m.type === 'rematch') {
      const g = p.last, o = p.opp;
      if (!g || p.game) return;
      if (!g.matchOver) return; // next round starts by itself
      if (!o) { send(p, { type: 'opponent_left' }); return; }
      if (o.wantRematch) { new Game(g.players[0], g.players[1], g.opts, true, null); return; }
      p.wantRematch = true;
      send(p, { type: 'rematch_wait' });
      send(o, { type: 'rematch_offer' });
      return;
    }

    const g = p.game;
    if (!g) return;
    if (m.type === 'play') g.play(p.idx, m.tile, m.side);
    else if (m.type === 'draw') g.draw(p.idx);
    else if (m.type === 'pass') g.pass(p.idx);
  });

  ws.on('close', () => {
    const p = ws.me;
    if (!p || p.ws !== ws) return;
    p.ws = null;
    if (!p.game && !p.last) { forget(p); return; } // was only waiting in a lobby
    send(p.opp, { type: 'opp_status', online: false, grace: GRACE_MS });
    clearTimeout(p.graceTimer);
    p.graceTimer = setTimeout(() => { if (!p.ws) leave(p); }, GRACE_MS);
  });
});

// ping every 25s (keeps Render's proxy from idling the socket) and drop sockets that stopped answering
setInterval(() => wss.clients.forEach((c) => {
  if (c.isAlive === false) { c.terminate(); return; }
  c.isAlive = false;
  if (c.readyState === 1) c.ping();
}), 25000);

if (require.main === module) server.listen(PORT, () => console.log('domino server listening on', PORT));
module.exports = { server, Game, players, TURN_MS };
