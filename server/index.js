// Domino (block, 2 players) - authoritative WebSocket server
const http = require('http');
const { WebSocketServer } = require('ws');

const PORT = process.env.PORT || 8080;
const server = http.createServer((req, res) => { res.writeHead(200); res.end('domino server ok'); });
const wss = new WebSocketServer({ server });

const shuffle = (a) => { for (let i = a.length - 1; i > 0; i--) { const j = Math.floor(Math.random() * (i + 1)); [a[i], a[j]] = [a[j], a[i]]; } return a; };
const pips = (hand) => hand.reduce((s, t) => s + t[0] + t[1], 0);
const same = (a, b) => (a[0] === b[0] && a[1] === b[1]) || (a[0] === b[1] && a[1] === b[0]);
const has = (hand, t) => hand.some((x) => same(x, t));
const take = (hand, t) => { const i = hand.findIndex((x) => same(x, t)); if (i >= 0) hand.splice(i, 1); };
const send = (p, obj) => { if (p.ws && p.ws.readyState === 1) p.ws.send(JSON.stringify(obj)); };

let waiting = null;

class Game {
  constructor(p1, p2) {
    this.players = [p1, p2];
    const set = [];
    for (let i = 0; i <= 6; i++) for (let j = i; j <= 6; j++) set.push([i, j]);
    shuffle(set);
    p1.hand = set.splice(0, 7);
    p2.hand = set.splice(0, 7);
    this.yard = set;
    this.passes = 0;
    this.over = false;
    this.players.forEach((p, i) => { if (p.ws) { p.ws.game = this; p.ws.idx = i; } });

    // highest double (else highest tile) opens
    let best = -1, starter = 0, tile = null;
    this.players.forEach((p, i) => p.hand.forEach((t) => {
      const v = t[0] === t[1] ? 100 + t[0] : t[0] + t[1];
      if (v > best) { best = v; starter = i; tile = t; }
    }));
    take(this.players[starter].hand, tile);
    this.board = [[tile[0], tile[1]]];
    this.turn = 1 - starter;
    this.msg = `${this.players[starter].name} opened with [${tile[0]}|${tile[1]}]`;
    this.broadcast();
    this.botMove();
  }

  ends() { return [this.board[0][0], this.board[this.board.length - 1][1]]; }
  playable(hand) { const [l, r] = this.ends(); return hand.filter((t) => t[0] === l || t[1] === l || t[0] === r || t[1] === r); }
  err(i, message) { send(this.players[i], { type: 'error', message }); }

  broadcast() {
    this.players.forEach((p, i) => {
      if (p.bot) return;
      const o = this.players[1 - i];
      send(p, { type: 'state', hand: p.hand, board: this.board, oppCount: o.hand.length, yard: this.yard.length, turn: this.turn === i, oppName: o.name, msg: this.msg });
    });
  }

  play(i, t, side) {
    if (this.over || i !== this.turn) return;
    const p = this.players[i];
    if (!Array.isArray(t) || t.length !== 2 || !t.every(Number.isInteger) || !has(p.hand, t)) return this.err(i, 'Invalid tile');
    const [l, r] = this.ends();
    if (side === 'left') {
      let placed;
      if (t[1] === l) placed = [t[0], t[1]]; else if (t[0] === l) placed = [t[1], t[0]]; else return this.err(i, "Doesn't fit");
      this.board.unshift(placed);
    } else if (side === 'right') {
      let placed;
      if (t[0] === r) placed = [t[0], t[1]]; else if (t[1] === r) placed = [t[1], t[0]]; else return this.err(i, "Doesn't fit");
      this.board.push(placed);
    } else return this.err(i, 'Bad side');
    take(p.hand, t);
    this.passes = 0;
    this.msg = `${p.name} played [${t[0]}|${t[1]}]`;
    if (p.hand.length === 0) return this.finish(i, 'emptied');
    this.turn = 1 - i;
    this.broadcast();
    this.botMove();
  }

  draw(i) {
    if (this.over || i !== this.turn) return;
    const p = this.players[i];
    if (this.playable(p.hand).length || !this.yard.length) return this.err(i, "Can't draw");
    p.hand.push(this.yard.pop());
    this.msg = `${p.name} drew a tile`;
    this.broadcast();
    this.botMove();
  }

  pass(i) {
    if (this.over || i !== this.turn) return;
    const p = this.players[i];
    if (this.playable(p.hand).length || this.yard.length) return this.err(i, "Can't pass");
    this.passes++;
    this.msg = `${p.name} passed`;
    if (this.passes >= 2) return this.finish(-1, 'blocked');
    this.turn = 1 - i;
    this.broadcast();
    this.botMove();
  }

  finish(w, reason) {
    let winner = w, points = 0;
    const h0 = pips(this.players[0].hand), h1 = pips(this.players[1].hand);
    if (reason === 'blocked') {
      if (h0 < h1) { winner = 0; points = h1 - h0; } else if (h1 < h0) { winner = 1; points = h0 - h1; } else winner = -1;
    } else points = pips(this.players[1 - w].hand);
    this.over = true;
    this.players.forEach((p, i) => {
      send(p, { type: 'over', result: winner === -1 ? 'draw' : (winner === i ? 'win' : 'lose'), reason, points, oppHand: this.players[1 - i].hand });
      if (p.ws) p.ws.game = null;
    });
  }

  botMove() {
    if (this.over) return;
    const i = this.turn, p = this.players[i];
    if (!p.bot) return;
    setTimeout(() => {
      if (this.over || this.turn !== i) return;
      const pl = this.playable(p.hand).sort((a, b) => (b[0] + b[1]) - (a[0] + a[1]));
      if (pl.length) {
        const t = pl[0], r = this.ends()[1];
        this.play(i, t, (t[0] === r || t[1] === r) ? 'right' : 'left');
      } else if (this.yard.length) this.draw(i);
      else this.pass(i);
    }, 900);
  }
}

wss.on('connection', (ws) => {
  ws.on('message', (raw) => {
    let m; try { m = JSON.parse(raw); } catch { return; }
    if (m.type === 'join') {
      if (ws.game) return;
      const me = { ws, name: String(m.name || 'Player').slice(0, 16), hand: [] };
      if (m.mode === 'bot') { new Game(me, { name: 'Bot', bot: true, hand: [] }); return; }
      if (waiting && waiting.ws !== ws && waiting.ws.readyState === 1) { const other = waiting; waiting = null; new Game(other, me); }
      else { waiting = me; send(me, { type: 'waiting' }); }
      return;
    }
    if (m.type === 'cancel') { if (waiting && waiting.ws === ws) waiting = null; return; }
    const g = ws.game;
    if (!g) return;
    if (m.type === 'play') g.play(ws.idx, m.tile, m.side);
    else if (m.type === 'draw') g.draw(ws.idx);
    else if (m.type === 'pass') g.pass(ws.idx);
  });
  ws.on('close', () => {
    if (waiting && waiting.ws === ws) waiting = null;
    const g = ws.game;
    if (g && !g.over) { g.over = true; g.players.forEach((p) => { if (p.ws !== ws) send(p, { type: 'opponent_left' }); }); }
  });
});

setInterval(() => wss.clients.forEach((c) => { if (c.readyState === 1) c.ping(); }), 25000);
server.listen(PORT, () => console.log('domino server listening on', PORT));
