import 'dart:math' as math;
import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';
import 'theme.dart';

class Sfx {
  static final List<AudioPlayer> _pool = List<AudioPlayer>.generate(3, (_) => AudioPlayer());
  static int _next = 0;

  static Future<void> clack() => _play('sounds/clack.wav', 1.0);
  static Future<void> draw() => _play('sounds/draw.wav', 0.7);

  static Future<void> _play(String file, double volume) async {
    try {
      final p = _pool[_next++ % _pool.length];
      await p.stop();
      await p.play(AssetSource(file), volume: volume);
    } catch (_) {}
  }
}

double tileDepth(double s) => s * 0.16;

/// 3D domino. [size] is the short side of the tile.
class DominoTile extends StatelessWidget {
  final int a;
  final int b;
  final double size;
  final bool glow;
  final bool vertical;
  final VoidCallback? onTap;
  const DominoTile(
      {super.key,
      required this.a,
      required this.b,
      required this.size,
      this.glow = false,
      this.vertical = false,
      this.onTap});

  @override
  Widget build(BuildContext context) {
    final w = vertical ? size : size * 2;
    final h = (vertical ? size * 2 : size) + tileDepth(size);
    return GestureDetector(
      onTap: onTap,
      child: CustomPaint(size: Size(w, h), painter: _TilePainter(a, b, size, vertical, glow)),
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
  final double s;
  final bool vertical;
  final bool glow;
  _TilePainter(this.a, this.b, this.s, this.vertical, this.glow);

  @override
  void paint(Canvas c, Size sz) {
    final d = tileDepth(s);
    final face = Rect.fromLTWH(0, 0, sz.width, sz.height - d);
    final radius = Radius.circular(s * 0.18);
    final top = RRect.fromRectAndRadius(face, radius);
    final base = top.shift(Offset(0, d));

    // shadow on the table
    c.drawRRect(
      base.shift(Offset(s * 0.06, s * 0.08)),
      Paint()
        ..color = Colors.black.withAlpha(115)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, s * 0.1),
    );
    if (glow) {
      c.drawRRect(
        base.inflate(2),
        Paint()
          ..color = gold
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, s * 0.18),
      );
    }
    // thickness
    c.drawRRect(base, Paint()..color = const Color(0xFF9C8F6E));
    c.drawRRect(top.shift(Offset(0, d * 0.5)), Paint()..color = const Color(0xFFC9BC98));
    // glossy face
    c.drawRRect(
      top,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Colors.white, ivory, Color(0xFFD9D0B6)],
          stops: [0.0, 0.5, 1.0],
        ).createShader(face),
    );
    c.drawRRect(
      top.deflate(1),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = glow ? 2.5 : 1
        ..color = glow ? gold : Colors.white70,
    );

    // groove + brass pin
    final mid = face.center;
    final from = vertical ? Offset(s * 0.14, mid.dy) : Offset(mid.dx, s * 0.14);
    final to = vertical ? Offset(s * 0.86, mid.dy) : Offset(mid.dx, s * 0.86);
    final shine = vertical ? const Offset(0, 1.2) : const Offset(1.2, 0);
    c.drawLine(from, to, Paint()..color = Colors.black45..strokeWidth = 1.4);
    c.drawLine(from + shine, to + shine, Paint()..color = Colors.white..strokeWidth = 1);
    c.drawCircle(mid, s * 0.065, Paint()..color = goldDark);
    c.drawCircle(mid - Offset(s * 0.018, s * 0.018), s * 0.032, Paint()..color = goldLight);

    _pips(c, a, Offset.zero);
    _pips(c, b, vertical ? Offset(0, s) : Offset(s, 0));
  }

  // pips look carved into the tile
  void _pips(Canvas c, int n, Offset origin) {
    for (final pt in _layouts[n]) {
      final o = origin + Offset(pt[0] * s, pt[1] * s);
      c.drawCircle(o + Offset(0, s * 0.018), s * 0.092, Paint()..color = Colors.white);
      c.drawCircle(o, s * 0.09, Paint()..color = const Color(0xFF050505));
      c.drawCircle(o + Offset(s * 0.012, s * 0.02), s * 0.058, Paint()..color = const Color(0xFF2E2A24));
    }
  }

  @override
  bool shouldRepaint(covariant _TilePainter old) =>
      old.a != a || old.b != b || old.s != s || old.vertical != vertical || old.glow != glow;
}

class _Slot {
  final int index;
  final double x;
  final double y;
  final bool flip;
  const _Slot(this.index, this.x, this.y, this.flip);
}

/// The chain, centred on the table. Long chains snake into rows and shrink to fit.
class TableBoard extends StatelessWidget {
  final List<List<int>> board;
  final int round;
  final bool lastByMe;
  const TableBoard({super.key, required this.board, required this.round, required this.lastByMe});

  static const double _gapX = 2;
  static const double _gapY = 8;

  bool _dbl(int i) => board[i][0] == board[i][1];

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, box) {
        final maxW = box.maxWidth;
        final maxH = box.maxHeight;
        double s = 34;
        List<List<int>> rows = [];
        List<double> heights = [];
        double total = 0;
        while (true) {
          rows = [];
          var row = <int>[];
          double used = 0;
          for (var i = 0; i < board.length; i++) {
            final w = _dbl(i) ? s : s * 2;
            if (row.isNotEmpty && used + _gapX + w > maxW) {
              rows.add(row);
              row = <int>[];
              used = 0;
            }
            used += (row.isEmpty ? 0 : _gapX) + w;
            row.add(i);
          }
          if (row.isNotEmpty) rows.add(row);
          heights = rows.map<double>((r) => (r.any(_dbl) ? s * 2 : s) + tileDepth(s)).toList();
          total = heights.fold<double>(0, (sum, h) => sum + h) + _gapY * math.max(0, rows.length - 1);
          if (total <= maxH || s <= 12) break;
          s -= 1;
        }

        final slots = <_Slot>[];
        var y = (maxH - total) / 2;
        for (var r = 0; r < rows.length; r++) {
          final reversed = r.isOdd;
          final order = reversed ? rows[r].reversed.toList() : rows[r];
          var rowW = _gapX * (order.length - 1);
          for (final i in order) {
            rowW += _dbl(i) ? s : s * 2;
          }
          var x = (maxW - rowW) / 2;
          for (final i in order) {
            final own = (_dbl(i) ? s * 2 : s) + tileDepth(s);
            slots.add(_Slot(i, x, y + (heights[r] - own) / 2, reversed));
            x += (_dbl(i) ? s : s * 2) + _gapX;
          }
          y += heights[r] + _gapY;
        }

        return Stack(
          clipBehavior: Clip.none,
          children: slots.map((slot) {
            final t = board[slot.index];
            return AnimatedPositioned(
              key: ValueKey('$round-${math.min(t[0], t[1])}-${math.max(t[0], t[1])}'),
              duration: const Duration(milliseconds: 550),
              curve: Curves.easeInOutCubic,
              left: slot.x,
              top: slot.y,
              child: _FlyIn(
                from: Offset(maxW / 2 - slot.x - s, lastByMe ? maxH - slot.y + 90 : -slot.y - 90),
                child: DominoTile(
                  a: slot.flip ? t[1] : t[0],
                  b: slot.flip ? t[0] : t[1],
                  size: s,
                  vertical: t[0] == t[1],
                ),
              ),
            );
          }).toList(),
        );
      });
}

/// Runs once when a tile first lands: glides in on a soft arc from the player who played it,
/// settles gently onto the felt and leaves a short golden glow.
class _FlyIn extends StatefulWidget {
  final Offset from;
  final Widget child;
  const _FlyIn({required this.from, required this.child});
  @override
  State<_FlyIn> createState() => _FlyInState();
}

/// Time (ms) from a tile starting to move until it touches the table. Sounds are synced to this.
const int kTileLandMs = 660;

class _FlyInState extends State<_FlyIn> with SingleTickerProviderStateMixin {
  static const int _totalMs = 1100;
  static const double _land = kTileLandMs / _totalMs; // ~0.6
  late final AnimationController _c =
      AnimationController(vsync: this, duration: const Duration(milliseconds: _totalMs));
  late final Offset _from = widget.from;
  late final double _spin = _from.dx >= 0 ? 1.0 : -1.0;

  @override
  void initState() {
    super.initState();
    _c.forward();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: _c,
        child: widget.child,
        builder: (context, child) {
          final v = _c.value;
          // 1) glide
          final u = (v / _land).clamp(0.0, 1.0).toDouble();
          final e = Curves.easeOutCubic.transform(u);
          final rest = 1 - e;
          final arc = math.sin(math.pi * u) * 16;
          // 2) settle: a tiny press into the felt right after touching down
          final s = ((v - _land) / 0.14).clamp(0.0, 1.0).toDouble();
          final press = math.sin(math.pi * s) * 0.035;
          final scale = 1 + 0.10 * rest - press;
          // 3) golden glow that fades out after landing
          final g = v < _land - 0.04 ? 0.0 : (1 - ((v - _land) / (1 - _land)).clamp(0.0, 1.0)).toDouble();
          final glow = Curves.easeOut.transform(g) * (v < _land ? (v - _land + 0.04) / 0.04 : 1);
          final fade = (v / 0.12).clamp(0.0, 1.0).toDouble();

          return Opacity(
            opacity: fade,
            child: Transform.translate(
              offset: _from * rest - Offset(0, arc),
              child: Transform(
                alignment: Alignment.center,
                transform: Matrix4.identity()
                  ..setEntry(3, 2, 0.0012)
                  ..rotateX(rest * 0.35)
                  ..rotateZ(rest * 0.14 * _spin),
                child: Transform.scale(
                  scale: scale,
                  child: DecoratedBox(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(8),
                    boxShadow: [
                      BoxShadow(
                        color: gold.withAlpha((glow.clamp(0.0, 1.0) * 150).round()),
                        blurRadius: 16,
                        spreadRadius: 1,
                      ),
                      // shadow grows as the tile comes down
                      BoxShadow(
                        color: Colors.black.withAlpha((40 + 60 * e).round()),
                        blurRadius: 4 + 10 * rest,
                        offset: Offset(0, 2 + 10 * rest),
                      ),
                    ],
                  ),
                  child: child,
                  ),
                ),
              ),
            ),
          );
        },
      );
}
