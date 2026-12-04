import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:web_socket_channel/web_socket_channel.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';

import 'logo.dart';
import 'prefs.dart';
import 'splash.dart';
import 'table.dart';
import 'theme.dart';

// Set at build time:  --dart-define=SERVER_URL=wss://your-server.onrender.com
const String kServerUrl =
    String.fromEnvironment('SERVER_URL', defaultValue: 'wss://elmansy-dominos.onrender.com');
const String kTurnUrl = String.fromEnvironment('TURN_URL');
const String kTurnUsername = String.fromEnvironment('TURN_USERNAME');
const String kTurnCredential = String.fromEnvironment('TURN_CREDENTIAL');

const List<String> kEmotes = ['👍', '😂', '😡', '😎', '🤔', '👏'];
const List<int> kTargets = [51, 101, 151, 201];

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Prefs.init();
  runApp(const DominoApp());
}

class DominoApp extends StatelessWidget {
  const DominoApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'ELMANSY DOMINOS',
        debugShowCheckedModeBanner: false,
        theme: ThemeData(
          brightness: Brightness.dark,
          scaffoldBackgroundColor: const Color(0xFF0E0E0E),
          colorScheme: const ColorScheme.dark(primary: gold),
          useMaterial3: true,
        ),
        home: const SplashScreen(next: HomeScreen()),
      );
}

// ---------------------------------------------------------------- home

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});
  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final _name = TextEditingController(text: Prefs.name);
  String _level = Prefs.level;
  String _rule = Prefs.rule;
  int _target = kTargets.contains(Prefs.target) ? Prefs.target : 101;

  String get _n => _name.text.trim().isEmpty ? 'Player' : _name.text.trim();

  Future<void> _start(String mode, {String? code}) async {
    Prefs.name = _n;
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => GameScreen(name: _n, mode: mode, level: _level, rule: _rule, target: _target, code: code),
      ),
    );
    if (mounted) setState(() {}); // refresh stats
  }

  void _friendSheet() {
    final codeCtl = TextEditingController();
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) => Padding(
        padding: EdgeInsets.fromLTRB(24, 8, 24, 24 + MediaQuery.of(ctx).viewInsets.bottom),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text('Play with a friend',
                textAlign: TextAlign.center, style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700, color: gold)),
            const SizedBox(height: 6),
            Text('Room uses your settings: ${_rule == 'block' ? 'Block' : 'Draw'} · $_target points',
                textAlign: TextAlign.center, style: const TextStyle(color: Colors.white54, fontSize: 12)),
            const SizedBox(height: 16),
            SizedBox(
              height: 52,
              child: FilledButton.icon(
                icon: const Icon(Icons.add_circle_outline),
                label: const Text('Create a room'),
                onPressed: () {
                  Navigator.pop(ctx);
                  _start('create');
                },
              ),
            ),
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 14),
              child: Text('or join with a code', textAlign: TextAlign.center, style: TextStyle(color: Colors.white54)),
            ),
            TextField(
              controller: codeCtl,
              maxLength: 4,
              textCapitalization: TextCapitalization.characters,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 28, letterSpacing: 8, fontWeight: FontWeight.w700),
              decoration: const InputDecoration(hintText: 'CODE', counterText: '', border: OutlineInputBorder()),
            ),
            const SizedBox(height: 12),
            SizedBox(
              height: 52,
              child: OutlinedButton.icon(
                icon: const Icon(Icons.login),
                label: const Text('Join room'),
                onPressed: () {
                  final c = codeCtl.text.trim().toUpperCase();
                  if (c.length != 4) return;
                  Navigator.pop(ctx);
                  _start('room', code: c);
                },
              ),
            ),
          ],
        ),
      ),
    ).whenComplete(codeCtl.dispose);
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Widget _label(String t) => Padding(
        padding: const EdgeInsets.only(top: 14, bottom: 6),
        child: Text(t, style: const TextStyle(color: Colors.white54, fontSize: 12)),
      );

  Widget _stats() {
    final ow = Prefs.stat('online_won'), ol = Prefs.stat('online_lost');
    final bw = Prefs.stat('bot_won'), bl = Prefs.stat('bot_lost');
    final best = Prefs.stat('online_best_streak');
    if (ow + ol + bw + bl == 0) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 18),
      child: Text(
        'Online $ow W · $ol L   |   Bot $bw W · $bl L${best > 1 ? '\nBest online streak: $best' : ''}',
        textAlign: TextAlign.center,
        style: const TextStyle(color: goldLight, fontSize: 12),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 380),
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const ElmansyLogo(scale: 0.9),
                    const SizedBox(height: 24),
                    TextField(
                      controller: _name,
                      maxLength: 16,
                      decoration: const InputDecoration(labelText: 'Your name', border: OutlineInputBorder()),
                      onChanged: (_) => Prefs.name = _n,
                    ),
                    _label('Rules'),
                    SegmentedButton<String>(
                      showSelectedIcon: false,
                      segments: const [
                        ButtonSegment(value: 'draw', label: Text('Draw (boneyard)')),
                        ButtonSegment(value: 'block', label: Text('Block')),
                      ],
                      selected: {_rule},
                      onSelectionChanged: (s) => setState(() => Prefs.rule = _rule = s.first),
                    ),
                    _label('Match to'),
                    SegmentedButton<int>(
                      showSelectedIcon: false,
                      segments: [for (final t in kTargets) ButtonSegment(value: t, label: Text('$t'))],
                      selected: {_target},
                      onSelectionChanged: (s) => setState(() => Prefs.target = _target = s.first),
                    ),
                    const SizedBox(height: 20),
                    SizedBox(
                      width: double.infinity,
                      height: 52,
                      child: FilledButton.icon(
                        icon: const Icon(Icons.public),
                        onPressed: () => _start('online'),
                        label: const Text('Play online'),
                      ),
                    ),
                    const SizedBox(height: 12),
                    SizedBox(
                      width: double.infinity,
                      height: 52,
                      child: FilledButton.tonalIcon(
                        icon: const Icon(Icons.groups),
                        onPressed: _friendSheet,
                        label: const Text('Play with a friend'),
                      ),
                    ),
                    _label('Bot level'),
                    SegmentedButton<String>(
                      showSelectedIcon: false,
                      segments: const [
                        ButtonSegment(value: 'easy', label: Text('Easy')),
                        ButtonSegment(value: 'normal', label: Text('Normal')),
                        ButtonSegment(value: 'hard', label: Text('Hard')),
                      ],
                      selected: {_level},
                      onSelectionChanged: (s) => setState(() => Prefs.level = _level = s.first),
                    ),
                    const SizedBox(height: 10),
                    SizedBox(
                      width: double.infinity,
                      height: 52,
                      child: OutlinedButton.icon(
                        icon: const Icon(Icons.smart_toy_outlined),
                        onPressed: () => _start('bot'),
                        label: const Text('Play vs bot'),
                      ),
                    ),
                    _stats(),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------- game

class GameScreen extends StatefulWidget {
  final String name;
  final String mode; // online | bot | create | room
  final String level;
  final String rule;
  final int target;
  final String? code;
  const GameScreen({
    super.key,
    required this.name,
    required this.mode,
    this.level = 'normal',
    this.rule = 'draw',
    this.target = 101,
    this.code,
  });
  @override
  State<GameScreen> createState() => _GameScreenState();
}

class _GameScreenState extends State<GameScreen> {
  WebSocketChannel? _ch;
  String _status = 'Connecting...';
  bool _waiting = true; // lobby / not in a game yet
  bool _disposed = false;
  bool _over = false;
  bool _left = false; // we left on purpose
  String? _token; // session token for reconnecting
  bool _reconnecting = false;

  List<List<int>> _hand = [];
  List<List<int>> _board = [];
  int _oppCount = 0;
  int _yard = 0;
  bool _myTurn = false;
  String _oppName = '';
  String _msg = '';
  String _rule = 'draw';
  int _myWins = 0;
  int _oppWins = 0;
  int _myScore = 0;
  int _oppScore = 0;
  int _target = 101;
  bool _matchOver = false;
  bool _oppOnline = true;

  DateTime? _turnDeadline;
  int _turnMs = 25000;
  bool _warned = false;
  Timer? _tick;

  String? _roomCode;
  String? _endTitle;
  String _endBody = '';
  bool _canRematch = false;
  DateTime? _nextAt; // next round starts automatically at this time
  bool _rematchWaiting = false;
  bool _oppRematch = false;

  String? _emote;
  Timer? _emoteTimer;
  Timer? _retryTimer;
  int _gen = 0;
  int _attempt = 0;
  String _detail = '';
  int _round = 0;
  bool _lastByMe = false;
  Timer? _endTimer;

  // voice (opt-in)
  RTCPeerConnection? _voicePeer;
  MediaStream? _localAudio;
  MediaStreamTrack? _micTrack;
  bool _voiceOn = false;
  bool _voiceBusy = false;
  bool _offerSent = false;
  bool _micMuted = false;
  bool _speaker = true;
  bool _oppVoice = false;
  final int _voiceId = math.Random().nextInt(1 << 30);
  final List<Map<String, dynamic>> _pendingIce = [];

  bool get _isBot => widget.mode == 'bot';

  @override
  void initState() {
    super.initState();
    _connect();
    _tick = Timer.periodic(const Duration(milliseconds: 250), (_) => _onTick());
  }

  @override
  void dispose() {
    _disposed = true;
    if (!_left) _send({'type': 'leave'});
    _emoteTimer?.cancel();
    _retryTimer?.cancel();
    _endTimer?.cancel();
    _tick?.cancel();
    _closeVoice();
    _gen++;
    _ch?.sink.close();
    super.dispose();
  }

  // ---------- connection ----------

  void _connect() {
    final gen = ++_gen;
    try {
      final ch = WebSocketChannel.connect(Uri.parse(kServerUrl));
      _ch = ch;
      ch.ready.then((_) {
        if (gen != _gen || _disposed) return;
        if (_token != null) {
          _send({'type': 'resume', 'token': _token});
        } else {
          _send({
            'type': 'join',
            'name': widget.name,
            'mode': widget.mode,
            'level': widget.level,
            'rule': widget.rule,
            'target': widget.target,
            'code': widget.code,
          });
        }
      }, onError: (Object e) => _lost(gen, e));
      ch.stream.listen(
        (d) {
          if (gen == _gen) _onMsg(d);
        },
        onError: (Object e) => _lost(gen, e),
        onDone: () => _lost(gen, null),
        cancelOnError: true,
      );
    } catch (e) {
      _lost(gen, e);
    }
  }

  void _lost(int gen, Object? e) {
    if (_disposed || gen != _gen || _left) return;
    _gen++; // ignore any further events from this connection
    if (e != null) _detail = e.toString();
    _retryTimer?.cancel();

    // in a match (or between rounds): reconnect and resume with our token
    if (_token != null && !_waiting) {
      if (_attempt < 30) {
        _attempt++;
        if (mounted) setState(() => _reconnecting = true);
        _retryTimer = Timer(Duration(seconds: _attempt == 1 ? 1 : 2), () {
          if (!_disposed) _connect();
        });
      } else {
        _showEnd('Connection lost', 'Could not reconnect to the server.', rematch: false);
      }
      return;
    }

    // still in the lobby: the free server may be waking up
    if (_attempt < 20) {
      _attempt++;
      _token = null;
      _fail('Waking up the server... ($_attempt/20)');
      _retryTimer = Timer(const Duration(seconds: 4), () {
        if (!_disposed) _connect();
      });
    } else {
      _fail('Disconnected');
    }
  }

  void _fail(String m) {
    if (!mounted) return;
    setState(() {
      _status = m;
      _waiting = true;
    });
  }

  void _send(Map<String, dynamic> m) {
    try {
      _ch?.sink.add(jsonEncode(m));
    } catch (_) {}
  }

  void _leave() {
    _left = true;
    _send({'type': 'leave'});
  }

  void _showEnd(String title, String body, {required bool rematch}) {
    _endTimer?.cancel();
    if (!mounted) return;
    setState(() {
      _over = true;
      _reconnecting = false;
      _waiting = false;
      _myTurn = false;
      _endTitle = title;
      _endBody = body;
      _canRematch = rematch;
      _nextAt = null;
    });
  }

  void _onTick() {
    if (_disposed || !mounted || _waiting) return;
    if (_over) {
      if (_nextAt != null && _endTitle != null) setState(() {}); // round countdown
      return;
    }
    if (_turnDeadline == null) return;
    final left = _turnDeadline!.difference(DateTime.now()).inMilliseconds;
    if (_myTurn && left < 5000 && left > 0 && !_warned) {
      _warned = true;
      HapticFeedback.heavyImpact();
    }
    setState(() {});
  }

  List<List<int>> _tiles(dynamic raw) =>
      (raw as List).map<List<int>>((t) => List<int>.from(t as List)).toList();

  void _onMsg(dynamic raw) {
    if (!mounted) return;
    final m = jsonDecode(raw as String) as Map<String, dynamic>;
    switch (m['type']) {
      case 'session':
        _token = m['token'] as String;
        _attempt = 0;
        break;
      case 'resume_failed':
        _token = null;
        if (_waiting) {
          _fail('Session expired');
        } else {
          _showEnd('Match ended', 'You were away too long.', rematch: false);
        }
        break;
      case 'voice_signal':
        _handleVoiceSignal(Map<String, dynamic>.from(m['signal'] as Map));
        break;
      case 'room':
        _attempt = 0;
        setState(() => _roomCode = m['code'] as String);
        break;
      case 'room_error':
        _token = null;
        _attempt = 99;
        _fail(m['message'] as String);
        break;
      case 'waiting':
        _attempt = 0;
        setState(() => _status = _roomCode != null ? 'Waiting for your friend...' : 'Looking for an opponent...');
        break;
      case 'opp_status':
        final online = m['online'] as bool;
        setState(() => _oppOnline = online);
        if (!online) _snack('$_oppName lost connection - waiting for them...');
        break;
      case 'state':
        _onState(m);
        break;
      case 'error':
        _snack(m['message'] as String);
        break;
      case 'over':
        _onOver(m);
        break;
      case 'opponent_left':
        if (_over && _endTitle != null) {
          // keep the result on screen, just stop offering a rematch
          if (_canRematch || _nextAt != null) {
            setState(() {
              _canRematch = false;
              _nextAt = null;
              _endBody += '\n\n$_oppName left the table.';
            });
          }
          break;
        }
        _showEnd('Opponent left', '$_oppName left the table.', rematch: false);
        break;
      case 'rematch_wait':
        setState(() => _rematchWaiting = true);
        break;
      case 'rematch_offer':
        setState(() => _oppRematch = true);
        HapticFeedback.lightImpact();
        break;
      case 'emote':
        final e = m['e'] as int;
        if (e >= 0 && e < kEmotes.length) _showEmote(kEmotes[e]);
        break;
    }
  }

  void _onState(Map<String, dynamic> m) {
    final resumed = _reconnecting;
    _attempt = 0;
    _detail = '';
    final wasMine = _myTurn && !_waiting;
    final newBoard = _tiles(m['board']);
    final newRound = _over || _waiting;
    if (_over) _round++;
    final placed = !resumed && (newRound || newBoard.length > _board.length);
    final drew = !placed && !resumed && (m['yard'] as int) < _yard;
    // after a move the turn goes to the other side
    if (placed && newBoard.isNotEmpty) _lastByMe = !(m['turn'] as bool);
    _endTimer?.cancel();
    if (placed && newBoard.isNotEmpty) {
      Future.delayed(const Duration(milliseconds: kTileLandMs), () {
        if (!_disposed) {
          Sfx.clack();
          HapticFeedback.lightImpact();
        }
      });
    } else if (drew) {
      Sfx.draw();
    }
    final turn = m['turn'] as bool;
    setState(() {
      _waiting = false;
      _reconnecting = false;
      _over = false;
      _endTitle = null;
      _nextAt = null;
      _rematchWaiting = false;
      _oppRematch = false;
      _hand = _tiles(m['hand']);
      _board = newBoard;
      _oppCount = m['oppCount'] as int;
      _yard = m['yard'] as int;
      if (turn != _myTurn || placed || drew) _warned = false;
      _myTurn = turn;
      _oppName = m['oppName'] as String;
      _msg = m['msg'] as String;
      _rule = (m['rule'] ?? 'draw') as String;
      _myWins = (m['myWins'] ?? 0) as int;
      _oppWins = (m['oppWins'] ?? 0) as int;
      _myScore = (m['myScore'] ?? 0) as int;
      _oppScore = (m['oppScore'] ?? 0) as int;
      _target = (m['target'] ?? 101) as int;
      _oppOnline = (m['oppOnline'] ?? true) as bool;
      _turnMs = (m['turnMs'] ?? 25000) as int;
      _turnDeadline = DateTime.now().add(Duration(milliseconds: (m['turnLeft'] ?? _turnMs) as int));
      _matchOver = false;
    });
    if (_myTurn && !wasMine) HapticFeedback.mediumImpact();
    if (resumed && _voiceOn) _restartVoice();
  }

  void _onOver(Map<String, dynamic> m) {
    final r = m['result'] as String;
    final resumed = (m['resumed'] ?? false) as bool;
    final reason = m['reason'] as String;
    final matchOver = (m['matchOver'] ?? false) as bool;
    if (m['oppName'] is String && (m['oppName'] as String).isNotEmpty) _oppName = m['oppName'] as String;
    final opp = _tiles(m['oppHand']).map((t) => '[${t[0]}|${t[1]}]').join(' ');
    final pts = (m['points'] ?? 0) as int;
    final nextIn = (m['nextIn'] ?? 0) as int;

    String title, body;
    if (reason == 'forfeit') {
      title = r == 'win' ? 'You win the match!' : 'Match lost';
      body = r == 'win' ? '$_oppName left the match.' : 'You left the match.';
    } else {
      final why = reason == 'blocked' ? 'Game blocked' : 'A hand was emptied';
      final who = r == 'win' ? ' (to you)' : (r == 'lose' ? ' (to $_oppName)' : '');
      title = matchOver
          ? (r == 'win' ? 'You win the match!' : 'You lose the match')
          : (r == 'win' ? 'You win the round' : (r == 'lose' ? 'You lose the round' : 'Round draw'));
      body = '$why\nRound points: $pts$who\nOpponent tiles: ${opp.isEmpty ? '-' : opp}';
      if (!matchOver && r == 'win') body += '\nYou open the next round.';
      if (!matchOver && r == 'lose') body += '\n$_oppName opens the next round.';
      if (!matchOver && r == 'draw') body += '\nThe highest double opens the next round.';
    }
    if (matchOver && !resumed) Prefs.recordMatch(won: r == 'win', online: !_isBot);

    _over = true;
    _endTimer?.cancel();
    // let the last tile land before showing the result
    _endTimer = Timer(Duration(milliseconds: resumed ? 0 : 1100), () {
      if (!mounted) return;
      if (!resumed) HapticFeedback.heavyImpact();
      setState(() => _endTitle = title);
    });
    setState(() {
      _waiting = false;
      _reconnecting = false;
      _myTurn = false;
      _myWins = (m['myWins'] ?? _myWins) as int;
      _oppWins = (m['oppWins'] ?? _oppWins) as int;
      _myScore = (m['myScore'] ?? _myScore) as int;
      _oppScore = (m['oppScore'] ?? _oppScore) as int;
      _target = (m['target'] ?? _target) as int;
      _matchOver = matchOver;
      _endBody = body;
      _nextAt = (!matchOver && nextIn > 0) ? DateTime.now().add(Duration(milliseconds: nextIn)) : null;
      _canRematch = matchOver && reason != 'forfeit'; // rounds continue by themselves; only a new match needs a tap
      _rematchWaiting = false;
    });
  }

  void _snack(String s) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(s), duration: const Duration(seconds: 2)));
  }

  // ---------- voice chat (opt-in, both players must turn it on) ----------

  void _sendVoice(Map<String, dynamic> signal) => _send({'type': 'voice_signal', 'signal': signal});

  Future<void> _enableVoice({bool restart = false}) async {
    if (_voiceOn || _voiceBusy || _isBot || _disposed) return;
    setState(() => _voiceBusy = true);
    try {
      final iceServers = <Map<String, dynamic>>[
        {'urls': 'stun:stun.l.google.com:19302'},
        {'urls': 'stun:stun1.l.google.com:19302'},
      ];
      if (kTurnUrl.isNotEmpty) {
        iceServers.add({
          'urls': kTurnUrl,
          if (kTurnUsername.isNotEmpty) 'username': kTurnUsername,
          if (kTurnCredential.isNotEmpty) 'credential': kTurnCredential,
        });
      }
      final peer = await createPeerConnection({'iceServers': iceServers, 'sdpSemantics': 'unified-plan'});
      _voicePeer = peer;
      _offerSent = false;
      peer.onIceCandidate = (candidate) {
        if (candidate.candidate != null) _sendVoice({'kind': 'candidate', 'candidate': candidate.toMap()});
      };
      _localAudio = await navigator.mediaDevices.getUserMedia({'audio': true, 'video': false});
      for (final track in _localAudio!.getAudioTracks()) {
        _micTrack = track;
        track.enabled = !_micMuted;
        await peer.addTrack(track, _localAudio!);
      }
      await Helper.setSpeakerphoneOn(_speaker);
      _voiceOn = true;
      _sendVoice({'kind': 'hello', 'id': _voiceId, if (restart) 'restart': true});
      if (!_oppVoice) _snack('Voice on. $_oppName needs to turn voice on too.');
    } catch (e) {
      await _closeVoice();
      _snack('Voice chat unavailable (microphone permission?)');
    } finally {
      _voiceBusy = false;
      if (mounted) setState(() {});
    }
  }

  Future<void> _closeVoice() async {
    _voiceOn = false;
    _offerSent = false;
    _pendingIce.clear();
    final peer = _voicePeer;
    _voicePeer = null;
    try {
      await peer?.close();
    } catch (_) {}
    try {
      for (final t in _localAudio?.getTracks() ?? <MediaStreamTrack>[]) {
        await t.stop();
      }
      await _localAudio?.dispose();
    } catch (_) {}
    _localAudio = null;
    _micTrack = null;
  }

  Future<void> _disableVoice() async {
    await _closeVoice();
    _sendVoice({'kind': 'bye'});
    if (mounted) setState(() {});
  }

  Future<void> _restartVoice() async {
    await _closeVoice();
    await _enableVoice(restart: true);
  }

  Future<void> _handleVoiceSignal(Map<String, dynamic> signal) async {
    if (_isBot || _disposed) return;
    final kind = signal['kind'];
    try {
      if (kind == 'hello') {
        final first = !_oppVoice;
        _oppVoice = true;
        if (mounted) setState(() {});
        if (!_voiceOn) {
          if (first && !_voiceBusy) _snack('$_oppName turned voice on - tap 🎧 to talk');
          return;
        }
        final peer = _voicePeer;
        if (peer == null) return;
        if (signal['restart'] == true) {
          // the other side rebuilt its connection: rebuild ours too
          await _closeVoice();
          await _enableVoice();
          return;
        }
        final other = (signal['id'] ?? 0) as int;
        if (_offerSent || await peer.getRemoteDescription() != null || other == _voiceId) return;
        if (_voiceId > other) {
          _offerSent = true;
          final offer = await peer.createOffer({'offerToReceiveAudio': 1, 'offerToReceiveVideo': 0});
          await peer.setLocalDescription(offer);
          _sendVoice({'kind': 'description', 'sdp': offer.sdp, 'descriptionType': offer.type});
        } else {
          _sendVoice({'kind': 'hello', 'id': _voiceId});
        }
      } else if (kind == 'bye') {
        _oppVoice = false;
        if (_voiceOn) {
          await _closeVoice();
          await _enableVoice(); // stay ready for when they come back
        }
        if (mounted) setState(() {});
      } else if (kind == 'description') {
        final peer = _voicePeer;
        if (!_voiceOn || peer == null) return;
        final description = RTCSessionDescription(signal['sdp'] as String?, signal['descriptionType'] as String?);
        await peer.setRemoteDescription(description);
        await _flushPendingIce();
        if (description.type == 'offer') {
          final answer = await peer.createAnswer({'offerToReceiveAudio': 1, 'offerToReceiveVideo': 0});
          await peer.setLocalDescription(answer);
          _sendVoice({'kind': 'description', 'sdp': answer.sdp, 'descriptionType': answer.type});
        }
      } else if (kind == 'candidate') {
        final peer = _voicePeer;
        if (!_voiceOn || peer == null) return;
        if (await peer.getRemoteDescription() == null) {
          _pendingIce.add(signal);
        } else {
          await _addIce(signal);
        }
      }
    } catch (_) {}
  }

  Future<void> _addIce(Map<String, dynamic> signal) async {
    final c = Map<String, dynamic>.from(signal['candidate'] as Map);
    await _voicePeer?.addCandidate(RTCIceCandidate(
      c['candidate'] as String?,
      c['sdpMid'] as String?,
      c['sdpMLineIndex'] as int?,
    ));
  }

  Future<void> _flushPendingIce() async {
    final pending = List<Map<String, dynamic>>.from(_pendingIce);
    _pendingIce.clear();
    for (final s in pending) {
      await _addIce(s);
    }
  }

  void _toggleMic() {
    _micMuted = !_micMuted;
    _micTrack?.enabled = !_micMuted;
    if (mounted) setState(() {});
  }

  Future<void> _toggleSpeaker() async {
    _speaker = !_speaker;
    try {
      await Helper.setSpeakerphoneOn(_speaker);
    } catch (_) {}
    if (mounted) setState(() {});
  }

  // ---------- actions ----------

  void _showEmote(String e) {
    _emoteTimer?.cancel();
    setState(() => _emote = e);
    _emoteTimer = Timer(const Duration(milliseconds: 1800), () {
      if (mounted) setState(() => _emote = null);
    });
  }

  void _rematch() {
    _send({'type': 'rematch'});
    if (!_isBot) setState(() => _rematchWaiting = true);
  }

  bool _fits(List<int> t) {
    if (_board.isEmpty) return true; // round winner opens with any tile
    final l = _board.first[0], r = _board.last[1];
    return t[0] == l || t[1] == l || t[0] == r || t[1] == r;
  }

  bool _canPlay() => _hand.any(_fits);

  Future<void> _tapTile(List<int> t) async {
    if (!_myTurn || _reconnecting) return;
    if (_board.isEmpty) {
      HapticFeedback.lightImpact();
      _send({'type': 'play', 'tile': t, 'side': 'right'});
      return;
    }
    final l = _board.first[0], r = _board.last[1];
    final fitL = t[0] == l || t[1] == l;
    final fitR = t[0] == r || t[1] == r;
    if (!fitL && !fitR) {
      HapticFeedback.selectionClick();
      _snack("This tile doesn't fit");
      return;
    }
    String side = fitR ? 'right' : 'left';
    if (fitL && fitR && l != r) {
      final pick = await showModalBottomSheet<String>(
        context: context,
        showDragHandle: true,
        builder: (ctx) => Padding(
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('Place it on which end?', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: FilledButton.tonal(
                      onPressed: () => Navigator.pop(ctx, 'left'),
                      child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          child: Text('◀  Start ($l)', style: const TextStyle(fontSize: 16))),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: FilledButton.tonal(
                      onPressed: () => Navigator.pop(ctx, 'right'),
                      child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          child: Text('End ($r)  ▶', style: const TextStyle(fontSize: 16))),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      );
      if (pick == null || !_myTurn) return;
      side = pick;
    }
    HapticFeedback.lightImpact();
    _send({'type': 'play', 'tile': t, 'side': side});
  }

  Future<bool> _confirmLeave() async {
    if (_waiting || _over || _matchOver) return true;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Leave the match?'),
        content: Text(_isBot ? 'The match will end.' : 'You will lose the match.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Stay')),
          TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Leave')),
        ],
      ),
    );
    return ok ?? false;
  }

  Future<void> _exit() async {
    if (!await _confirmLeave()) return;
    _leave();
    if (mounted) Navigator.pop(context);
  }

  // ---------- UI ----------

  Widget _waitingScreen() {
    return Scaffold(
      appBar: AppBar(),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (_roomCode != null) ...[
                const Text('Room code', style: TextStyle(color: Colors.white60)),
                const SizedBox(height: 6),
                Text(_roomCode!,
                    style: const TextStyle(fontSize: 54, letterSpacing: 10, fontWeight: FontWeight.w800, color: gold)),
                const SizedBox(height: 10),
                FilledButton.tonalIcon(
                  icon: const Icon(Icons.copy),
                  label: const Text('Copy code'),
                  onPressed: () {
                    Clipboard.setData(ClipboardData(text: _roomCode!));
                    _snack('Code copied - send it to your friend');
                  },
                ),
                const SizedBox(height: 28),
              ],
              const CircularProgressIndicator(),
              const SizedBox(height: 20),
              Text(_status, textAlign: TextAlign.center),
              const SizedBox(height: 6),
              Text('${widget.rule == 'block' ? 'Block' : 'Draw'} rules · match to ${widget.target}',
                  style: const TextStyle(fontSize: 12, color: Colors.white54)),
              const SizedBox(height: 14),
              Text('Server: $kServerUrl',
                  textAlign: TextAlign.center, style: const TextStyle(fontSize: 11, color: Colors.white38)),
              if (_detail.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(_detail,
                      textAlign: TextAlign.center,
                      maxLines: 4,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 11, color: Colors.redAccent)),
                ),
              const SizedBox(height: 20),
              OutlinedButton(
                onPressed: () {
                  _leave();
                  Navigator.pop(context);
                },
                child: const Text('Cancel'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _endOverlay() {
    return Positioned.fill(
      child: Container(
        color: Colors.black.withAlpha(217),
        alignment: Alignment.center,
        padding: const EdgeInsets.all(24),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(_endTitle!,
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 32, fontWeight: FontWeight.w800, color: gold)),
              const SizedBox(height: 8),
              Text('You $_myScore  -  $_oppScore $_oppName',
                  style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
              const SizedBox(height: 4),
              Text(_matchOver ? 'Match to $_target points' : 'First to $_target points wins',
                  style: const TextStyle(fontSize: 13, color: Colors.white54)),
              if (_myWins + _oppWins > 0)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text('Matches won: $_myWins - $_oppWins',
                      style: const TextStyle(fontSize: 13, color: goldLight)),
                ),
              const SizedBox(height: 14),
              Text(_endBody, textAlign: TextAlign.center, style: const TextStyle(color: Colors.white70)),
              const SizedBox(height: 24),
              if (_nextAt != null) _nextRoundCountdown(),
              if (_canRematch)
                SizedBox(
                  width: 240,
                  height: 50,
                  child: FilledButton.icon(
                    icon: const Icon(Icons.replay),
                    onPressed: _rematchWaiting || _reconnecting ? null : _rematch,
                    label: Text(_rematchWaiting
                        ? 'Waiting for opponent...'
                        : (_oppRematch ? 'Accept new match' : 'New match')),
                  ),
                ),
              if (_canRematch && _oppRematch && !_rematchWaiting)
                const Padding(
                  padding: EdgeInsets.only(top: 6),
                  child: Text('Opponent is ready!', style: TextStyle(color: goldLight)),
                ),
              const SizedBox(height: 10),
              SizedBox(
                width: 240,
                height: 50,
                child: OutlinedButton(
                  onPressed: () async {
                    if (!_matchOver && _nextAt != null && !_isBot) {
                      if (!await _confirmLeaveBetweenRounds()) return;
                    }
                    _leave();
                    if (mounted) Navigator.pop(context);
                  },
                  child: const Text('Back to menu'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _nextRoundCountdown() {
    final left = _nextAt!.difference(DateTime.now()).inMilliseconds;
    final secs = (left / 1000).ceil().clamp(0, 5);
    final v = (left / 5000).clamp(0.0, 1.0).toDouble();
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Column(children: [
        SizedBox(
          width: 64,
          height: 64,
          child: Stack(alignment: Alignment.center, children: [
            CircularProgressIndicator(value: v, strokeWidth: 3, color: gold, backgroundColor: Colors.white12),
            Text(secs > 0 ? '$secs' : '…',
                style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w800, color: gold)),
          ]),
        ),
        const SizedBox(height: 8),
        const Text('Next round is starting', style: TextStyle(color: Colors.white60)),
      ]),
    );
  }

  Future<bool> _confirmLeaveBetweenRounds() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Leave the match?'),
        content: const Text('The match is not finished yet. Leaving now counts as a loss.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Stay')),
          TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Leave')),
        ],
      ),
    );
    return ok ?? false;
  }

  Widget _banner(String text, Color color, {bool spinner = false}) => Container(
        width: double.infinity,
        margin: const EdgeInsets.only(bottom: 6),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(10)),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (spinner) ...[
              const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2)),
              const SizedBox(width: 10),
            ],
            Flexible(child: Text(text, style: const TextStyle(fontSize: 13))),
          ],
        ),
      );

  Widget _voiceButtons() {
    if (_isBot) return const SizedBox.shrink();
    const c = BoxConstraints.tightFor(width: 34, height: 36);
    if (!_voiceOn) {
      return IconButton(
        tooltip: 'Turn voice chat on',
        constraints: c,
        padding: EdgeInsets.zero,
        onPressed: _voiceBusy ? null : () => _enableVoice(),
        icon: Badge(
          isLabelVisible: _oppVoice,
          smallSize: 8,
          child: Icon(Icons.headset_mic_outlined, color: _voiceBusy ? Colors.white24 : Colors.white60),
        ),
      );
    }
    return Row(mainAxisSize: MainAxisSize.min, children: [
      IconButton(
        tooltip: _micMuted ? 'Unmute' : 'Mute',
        constraints: c,
        padding: EdgeInsets.zero,
        onPressed: _toggleMic,
        icon: Icon(_micMuted ? Icons.mic_off : Icons.mic, color: _micMuted ? Colors.redAccent : gold),
      ),
      IconButton(
        tooltip: _speaker ? 'Use earpiece' : 'Use loudspeaker',
        constraints: c,
        padding: EdgeInsets.zero,
        onPressed: _toggleSpeaker,
        icon: Icon(_speaker ? Icons.volume_up : Icons.phone_in_talk, color: gold),
      ),
      IconButton(
        tooltip: 'Turn voice off',
        constraints: c,
        padding: EdgeInsets.zero,
        onPressed: _disableVoice,
        icon: const Icon(Icons.call_end, color: Colors.redAccent),
      ),
    ]);
  }

  Widget _timerBar() {
    if (_turnDeadline == null || _over) return const SizedBox(height: 4);
    final left = _turnDeadline!.difference(DateTime.now()).inMilliseconds.clamp(0, _turnMs);
    final v = _turnMs == 0 ? 0.0 : left / _turnMs;
    final urgent = left < 5000;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 40, vertical: 4),
      child: Row(children: [
        Expanded(
          child: ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: v,
              minHeight: 5,
              backgroundColor: Colors.white12,
              color: urgent ? Colors.redAccent : (_myTurn ? gold : Colors.white38),
            ),
          ),
        ),
        const SizedBox(width: 8),
        SizedBox(
          width: 28,
          child: Text('${(left / 1000).ceil()}s',
              style: TextStyle(fontSize: 11, color: urgent ? Colors.redAccent : Colors.white54)),
        ),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        if (_waiting) {
          _leave();
          if (mounted) Navigator.pop(context);
          return;
        }
        await _exit();
      },
      child: _waiting ? _waitingScreen() : _gameScreen(),
    );
  }

  Widget _gameScreen() {
    final canPlay = _canPlay();
    final canDraw = _rule == 'draw' && _yard > 0;
    return Scaffold(
      body: Stack(
        children: [
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                children: [
                  if (_reconnecting) _banner('Connection lost - reconnecting...', const Color(0xFF6B4B10), spinner: true),
                  if (!_oppOnline && !_reconnecting)
                    _banner('$_oppName disconnected - waiting for them to come back...', const Color(0xFF3A3A3A),
                        spinner: true),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      IconButton(
                        tooltip: 'Leave',
                        constraints: const BoxConstraints.tightFor(width: 34, height: 36),
                        padding: EdgeInsets.zero,
                        onPressed: _exit,
                        icon: const Icon(Icons.close, color: Colors.white54),
                      ),
                      Expanded(
                        child: Text(_oppName,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                        decoration: BoxDecoration(
                          border: Border.all(color: gold),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Text('$_myScore : $_oppScore  / $_target',
                            style: const TextStyle(color: gold, fontWeight: FontWeight.w800)),
                      ),
                      Expanded(
                        child: Text(_rule == 'block' ? 'Block' : 'Boneyard: $_yard',
                            textAlign: TextAlign.right, style: const TextStyle(fontSize: 13)),
                      ),
                      _voiceButtons(),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 4,
                    runSpacing: 4,
                    children: List.generate(
                      _oppCount,
                      (_) => Container(
                        width: 16,
                        height: 28,
                        decoration:
                            BoxDecoration(color: const Color(0xFF8E6A22), borderRadius: BorderRadius.circular(4)),
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Expanded(
                    child: Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(7),
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: [Color(0xFF7A4B24), Color(0xFF3A2010), Color(0xFF65401F)],
                        ),
                        borderRadius: BorderRadius.circular(22),
                        boxShadow: const [BoxShadow(color: Colors.black87, blurRadius: 14, offset: Offset(0, 8))],
                      ),
                      child: Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          gradient: const RadialGradient(radius: 0.9, colors: [Color(0xFF1F6B4C), Color(0xFF0C2E22)]),
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: gold, width: 1.5),
                        ),
                        child: _board.isEmpty
                            ? Center(
                                child: Text(_myTurn ? 'You open this round - play any tile' : '$_oppName opens this round',
                                    style: const TextStyle(color: Colors.white60)),
                              )
                            : TableBoard(board: _board, round: _round, lastByMe: _lastByMe),
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(_msg, style: const TextStyle(color: Colors.white70)),
                  const SizedBox(height: 4),
                  Text(_myTurn ? 'Your turn' : "$_oppName's turn",
                      style: const TextStyle(color: gold, fontSize: 18, fontWeight: FontWeight.w700)),
                  _timerBar(),
                  if (!_isBot)
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: List.generate(
                        kEmotes.length,
                        (i) => InkWell(
                          borderRadius: BorderRadius.circular(20),
                          onTap: () {
                            HapticFeedback.selectionClick();
                            _send({'type': 'emote', 'e': i});
                          },
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 2),
                            child: Text(kEmotes[i], style: const TextStyle(fontSize: 22)),
                          ),
                        ),
                      ),
                    ),
                  const SizedBox(height: 4),
                  SizedBox(
                    height: 150,
                    child: SingleChildScrollView(
                      child: Wrap(
                        alignment: WrapAlignment.center,
                        spacing: 6,
                        runSpacing: 6,
                        children: _hand
                            .map((t) => TweenAnimationBuilder<double>(
                                  key: ValueKey('$_round-${t[0]}-${t[1]}'),
                                  tween: Tween(begin: 0.0, end: 1.0),
                                  duration: const Duration(milliseconds: 400),
                                  curve: Curves.easeOutBack,
                                  builder: (_, v, child) => Transform.scale(scale: v, child: child),
                                  child: AnimatedSlide(
                                    duration: const Duration(milliseconds: 220),
                                    offset: Offset(0, _myTurn && _fits(t) ? -0.08 : 0.04),
                                    child: DominoTile(
                                      a: t[0],
                                      b: t[1],
                                      size: 38,
                                      glow: _myTurn && _fits(t),
                                      onTap: () => _tapTile(t),
                                    ),
                                  ),
                                ))
                            .toList(),
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      if (_rule == 'draw') ...[
                        Expanded(
                          child: FilledButton(
                            onPressed: (_myTurn && !canPlay && canDraw && !_reconnecting)
                                ? () => _send({'type': 'draw'})
                                : null,
                            child: const Text('Draw'),
                          ),
                        ),
                        const SizedBox(width: 12),
                      ],
                      Expanded(
                        child: OutlinedButton(
                          onPressed: (_myTurn && !canPlay && !canDraw && !_reconnecting)
                              ? () => _send({'type': 'pass'})
                              : null,
                          child: const Text('Pass'),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          if (_emote != null)
            Positioned(
              top: 90,
              left: 0,
              right: 0,
              child: IgnorePointer(
                child: Center(
                  child: TweenAnimationBuilder<double>(
                    key: ValueKey(_emote),
                    tween: Tween(begin: 0.3, end: 1.0),
                    duration: const Duration(milliseconds: 350),
                    curve: Curves.easeOutBack,
                    builder: (_, v, child) => Transform.scale(scale: v, child: child),
                    child: Text(_emote!, style: const TextStyle(fontSize: 72)),
                  ),
                ),
              ),
            ),
          if (_endTitle != null) _endOverlay(),
        ],
      ),
    );
  }
}
