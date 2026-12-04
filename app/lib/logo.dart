import 'package:flutter/material.dart';
import 'theme.dart';

class _Slide extends GradientTransform {
  final double p;
  const _Slide(this.p);
  @override
  Matrix4? transform(Rect bounds, {TextDirection? textDirection}) =>
      Matrix4.translationValues(bounds.width * p, 0, 0);
}

/// ELMANSY DOMINOS logo: letters rise in one by one, a divider draws out,
/// then a gold shimmer sweeps across the word again and again.
class ElmansyLogo extends StatefulWidget {
  final double scale;
  final Duration delay;
  const ElmansyLogo({super.key, this.scale = 1.0, this.delay = Duration.zero});

  @override
  State<ElmansyLogo> createState() => _ElmansyLogoState();
}

class _ElmansyLogoState extends State<ElmansyLogo> with TickerProviderStateMixin {
  late final AnimationController _reveal =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 2000));
  late final AnimationController _shine =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 3600));
  bool _disposed = false;

  @override
  void initState() {
    super.initState();
    Future.delayed(widget.delay, () {
      if (_disposed) return;
      _reveal.forward().whenComplete(() {
        if (!_disposed) _shine.repeat();
      });
    });
  }

  @override
  void dispose() {
    _disposed = true;
    _reveal.dispose();
    _shine.dispose();
    super.dispose();
  }

  double _seg(double v, double a, double b, Curve c) =>
      c.transform(((v - a) / (b - a)).clamp(0.0, 1.0).toDouble());

  @override
  Widget build(BuildContext context) {
    final s = widget.scale;
    return FittedBox(
      fit: BoxFit.scaleDown,
      child: AnimatedBuilder(
        animation: Listenable.merge([_reveal, _shine]),
        builder: (context, _) {
          final shineT = (_shine.value / 0.55).clamp(0.0, 1.0).toDouble();
          final p = -0.9 + 1.8 * Curves.easeInOut.transform(shineT);
          final fontSize = 54.0 * s;
          final style = TextStyle(
            fontFamily: 'Cardo',
            fontWeight: FontWeight.w700,
            fontSize: fontSize,
            letterSpacing: 5 * s,
            height: 1.1,
            foreground: Paint()
              ..shader = goldGradient.createShader(Rect.fromLTWH(0, 0, fontSize, fontSize * 1.1)),
            shadows: const [Shadow(color: Color(0xCC000000), blurRadius: 8, offset: Offset(0, 4))],
          );

          final letters = 'ELMANSY'.split('');
          final row = Row(
            mainAxisSize: MainAxisSize.min,
            children: List.generate(letters.length, (i) {
              final a = i * 0.09;
              final t = _seg(_reveal.value, a, a + 0.45, Curves.easeOutCubic);
              return Opacity(
                opacity: t,
                child: Transform.translate(
                  offset: Offset(0, (1 - t) * 20 * s),
                  child: Transform.scale(scale: 0.8 + 0.2 * t, child: Text(letters[i], style: style)),
                ),
              );
            }),
          );

          final word = ShaderMask(
            blendMode: BlendMode.srcATop,
            shaderCallback: (rect) => LinearGradient(
              colors: const [Color(0x00FFF3C4), Color(0xDDFFF3C4), Color(0x00FFF3C4)],
              stops: const [0.35, 0.5, 0.65],
              transform: _Slide(p),
            ).createShader(rect),
            child: row,
          );

          final dt = _seg(_reveal.value, 0.55, 0.95, Curves.easeOutCubic);
          final divider = ClipRect(
            child: Align(
              alignment: Alignment.center,
              widthFactor: dt,
              child: SizedBox(
                width: 300 * s,
                height: 14 * s,
                child: Row(
                  children: [
                    Expanded(
                      child: Container(
                        height: 1.5,
                        decoration: const BoxDecoration(
                            gradient: LinearGradient(colors: [Color(0x00C9A24B), gold])),
                      ),
                    ),
                    Padding(
                      padding: EdgeInsets.symmetric(horizontal: 8 * s),
                      child: Transform.rotate(
                        angle: 0.785398,
                        child: Container(width: 7 * s, height: 7 * s, color: goldLight),
                      ),
                    ),
                    Expanded(
                      child: Container(
                        height: 1.5,
                        decoration: const BoxDecoration(
                            gradient: LinearGradient(colors: [gold, Color(0x00C9A24B)])),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );

          final st = _seg(_reveal.value, 0.65, 1.0, Curves.easeOut);
          final sub = Opacity(
            opacity: st,
            child: Text(
              'DOMINOS',
              style: TextStyle(
                fontWeight: FontWeight.w600,
                fontSize: 20 * s,
                letterSpacing: (16 - 6 * st) * s,
                color: const Color(0xFFE6C877),
              ),
            ),
          );

          return Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              word,
              SizedBox(height: 8 * s),
              divider,
              SizedBox(height: 10 * s),
              sub,
            ],
          );
        },
      ),
    );
  }
}
