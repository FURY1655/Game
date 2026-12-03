import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

import 'logo.dart';
import 'splash.dart';
import 'theme.dart';

// Set at build time:  --dart-define=SERVER_URL=wss://your-server.onrender.com
const String kServerUrl =
    String.fromEnvironment('SERVER_URL', defaultValue: 'wss://elmansy-dominos.onrender.com');


void main() => runApp(const DominoApp());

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

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});
  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final _name = TextEditingController(text: 'Player');

  void _start(String mode) {
    final n = _name.text.trim().isEmpty ? 'Player' : _name.text.trim();
    Navigator.push(context, MaterialPageRoute(builder: (_) => GameScreen(name: n, mode: mode)));
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 360),
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const ElmansyLogo(scale: 0.9),
                  const SizedBox(height: 28),
                  TextField(
                    controller: _name,
                    maxLength: 16,
                    decoration: const InputDecoration(labelText: 'Your name', border: OutlineInputBorder()),
                  ),
                  const SizedBox(height: 12),
                  SizedBox(
                    width: double.infinity,
                    height: 52,
                    child: FilledButton(onPressed: () => _start('online'), child: const Text('Play online')),
                  ),
                  const SizedBox(height: 12),
                  SizedBox(
                    width: double.infinity,
                    height: 52,
                    child: OutlinedButton(onPressed: () => _start('bot'), child: const Text('Play vs bot')),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class GameScreen extends StatefulWidget {
  final String name;
  final String mode;
  const GameScreen({super.key, required this.name, required this.mode});
  @override
  State<GameScreen> createState() => _GameScreenState();
}

class _GameScreenState extends State<GameScreen> {
  WebSocketChannel? _ch;
  String _status = 'Connecting...';
  bool _waiting = true;
  bool _ended = false;
  List<List<int>> _hand = [];
  List<List<int>> _board = [];
  int _oppCount = 0;
  int _yard = 0;
  bool _myTurn = false;
  String _oppName = '';
  String _msg = '';

  @override
  void initState() {
    super.initState();
    _connect();
  }

  @override
  void dispose() {
    _ended = true;
    _ch?.sink.close();
    super.dispose();
  }

  void _connect() {
    try {
      _ch = WebSocketChannel.connect(Uri.parse(kServerUrl));
      _ch!.stream.listen(
        _onMsg,
        onError: (_) => _fail('Connection error'),
        onDone: () {
          if (!_ended) _fail('Disconnected');
        },
      );
      _send({'type': 'join', 'name': widget.name, 'mode': widget.mode});
    } catch (_) {
      _fail('Connection error');
    }
  }

  void _fail(String m) {
    if (!mounted) return;
    setState(() {
      _status = m;
      _waiting = true;
    });
  }

  void _send(Map<String, dynamic> m) => _ch?.sink.add(jsonEncode(m));

  List<List<int>> _tiles(dynamic raw) =>
      (raw as List).map<List<int>>((t) => List<int>.from(t as List)).toList();

  void _onMsg(dynamic raw) {
    if (!mounted) return;
    final m = jsonDecode(raw as String) as Map<String, dynamic>;
    switch (m['type']) {
      case 'waiting':
        setState(() => _status = 'Looking for an opponent...');
        break;
      case 'state':
        setState(() {
          _waiting = false;
          _hand = _tiles(m['hand']);
          _board = _tiles(m['board']);
          _oppCount = m['oppCount'] as int;
          _yard = m['yard'] as int;
          _myTurn = m['turn'] as bool;
          _oppName = m['oppName'] as String;
          _msg = m['msg'] as String;
        });
        break;
      case 'error':
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(m['message'] as String)));
        break;
      case 'over':
        _ended = true;
        final r = m['result'] as String;
        final title = r == 'win' ? 'You win!' : (r == 'lose' ? 'You lose' : 'Draw');
        final opp = _tiles(m['oppHand']).map((t) => '[${t[0]}|${t[1]}]').join(' ');
        final why = m['reason'] == 'blocked' ? 'Game blocked' : 'A hand was emptied';
        _showEnd(title, '$why\nPoints: ${m['points']}\nOpponent tiles: ${opp.isEmpty ? '-' : opp}');
        break;
      case 'opponent_left':
        _ended = true;
        _showEnd('Opponent left', 'You win by default.');
        break;
    }
  }

  void _showEnd(String title, String body) {
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: Text(body),
        actions: [
          TextButton(
            onPressed: () {
              Navigator.pop(ctx);
              Navigator.pop(context);
            },
            child: const Text('Back to menu'),
          ),
        ],
      ),
    );
  }

  bool _fits(List<int> t) {
    if (_board.isEmpty) return false;
    final l = _board.first[0], r = _board.last[1];
    return t[0] == l || t[1] == l || t[0] == r || t[1] == r;
  }

  bool _canPlay() => _hand.any(_fits);

  Future<void> _tapTile(List<int> t) async {
    if (!_myTurn || _board.isEmpty) return;
    final l = _board.first[0], r = _board.last[1];
    final fitL = t[0] == l || t[1] == l;
    final fitR = t[0] == r || t[1] == r;
    if (!fitL && !fitR) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text("This tile doesn't fit")));
      return;
    }
    String side = fitR ? 'right' : 'left';
    if (fitL && fitR && l != r) {
      final pick = await showDialog<String>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Place on'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, 'left'), child: Text('Left ($l)')),
            TextButton(onPressed: () => Navigator.pop(ctx, 'right'), child: Text('Right ($r)')),
          ],
        ),
      );
      if (pick == null) return;
      side = pick;
    }
    _send({'type': 'play', 'tile': t, 'side': side});
  }

  @override
  Widget build(BuildContext context) {
    if (_waiting) {
      return Scaffold(
        appBar: AppBar(),
        body: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const CircularProgressIndicator(),
              const SizedBox(height: 20),
              Text(_status),
              const SizedBox(height: 20),
              OutlinedButton(
                onPressed: () {
                  _send({'type': 'cancel'});
                  Navigator.pop(context);
                },
                child: const Text('Cancel'),
              ),
            ],
          ),
        ),
      );
    }
    final canPlay = _canPlay();
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(_oppName, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
                  Text('Boneyard: $_yard'),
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
                    decoration: BoxDecoration(
                        color: const Color(0xFF8E6A22), borderRadius: BorderRadius.circular(4)),
                  ),
                ),
              ),
              const SizedBox(height: 10),
              Expanded(
                child: Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: const Color(0xFF123B2D),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: gold, width: 1.5),
                  ),
                  child: SingleChildScrollView(
                    child: Center(
                      child: Wrap(
                        alignment: WrapAlignment.center,
                        spacing: 2,
                        runSpacing: 8,
                        children: _board.map((t) => DominoTile(a: t[0], b: t[1], size: 30)).toList(),
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Text(_msg, style: const TextStyle(color: Colors.white70)),
              const SizedBox(height: 4),
              Text(_myTurn ? 'Your turn' : "$_oppName's turn",
                  style: const TextStyle(color: gold, fontSize: 18, fontWeight: FontWeight.w700)),
              const SizedBox(height: 8),
              SizedBox(
                height: 150,
                child: SingleChildScrollView(
                  child: Wrap(
                    alignment: WrapAlignment.center,
                    spacing: 6,
                    runSpacing: 6,
                    children: _hand
                        .map((t) => DominoTile(
                              a: t[0],
                              b: t[1],
                              size: 38,
                              glow: _myTurn && _fits(t),
                              onTap: () => _tapTile(t),
                            ))
                        .toList(),
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: FilledButton(
                      onPressed: (_myTurn && !canPlay && _yard > 0) ? () => _send({'type': 'draw'}) : null,
                      child: const Text('Draw'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: OutlinedButton(
                      onPressed: (_myTurn && !canPlay && _yard == 0) ? () => _send({'type': 'pass'}) : null,
                      child: const Text('Pass'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class DominoTile extends StatelessWidget {
  final int a;
  final int b;
  final double size;
  final bool glow;
  final VoidCallback? onTap;
  const DominoTile({super.key, required this.a, required this.b, required this.size, this.glow = false, this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: CustomPaint(size: Size(size * 2, size), painter: _TilePainter(a, b, glow)),
    );
  }
}

const List<double> _tl = [.28, .28], _tr = [.72, .28], _ml = [.28, .5], _mr = [.72, .5];
const List<double> _bl = [.28, .72], _br = [.72, .72], _ce = [.5, .5];
const List<List<List<double>>> _layouts = [
  [],
  [_ce],
  [_tl, _br],
  [_tl, _ce, _br],
  [_tl, _tr, _bl, _br],
  [_tl, _tr, _ce, _bl, _br],
  [_tl, _tr, _ml, _mr, _bl, _br],
];

class _TilePainter extends CustomPainter {
  final int a;
  final int b;
  final bool glow;
  _TilePainter(this.a, this.b, this.glow);

  @override
  void paint(Canvas c, Size sz) {
    final rr = RRect.fromRectAndRadius(Offset.zero & sz, Radius.circular(sz.height * 0.16));
    c.drawRRect(rr, Paint()..color = ivory);
    c.drawRRect(
      rr,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = glow ? 3 : 1.2
        ..color = glow ? gold : Colors.black54,
    );
    final mid = sz.width / 2;
    c.drawLine(Offset(mid, sz.height * 0.14), Offset(mid, sz.height * 0.86),
        Paint()..color = Colors.black45..strokeWidth = 1.5);
    _pips(c, a, 0, sz.height);
    _pips(c, b, mid, sz.height);
  }

  void _pips(Canvas c, int n, double x0, double s) {
    final p = Paint()..color = const Color(0xFF111111);
    for (final pt in _layouts[n]) {
      c.drawCircle(Offset(x0 + pt[0] * s, pt[1] * s), s * 0.09, p);
    }
  }

  @override
  bool shouldRepaint(covariant _TilePainter old) => old.a != a || old.b != b || old.glow != glow;
}
