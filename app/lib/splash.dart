import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'theme.dart';

/// Opening screen: the word ELMANSY spins in, settles, and soft golden rays turn slowly behind it.
class SplashScreen extends StatefulWidget {
  final Widget next;
  const SplashScreen({super.key, required this.next});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> with TickerProviderStateMixin {
  // spin-in of the word
  late final AnimationController _intro =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 2600));
  // slow, endless rotation of the rays
  late final AnimationController _rays =
      AnimationController(vsync: this, duration: const Duration(seconds: 28));
  // calm breathing of the glow + the light sweep across the letters
  late final AnimationController _breath =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 3200));
  bool _went = false;

  @override
  void initState() {
    super.initState();
    _intro.forward();
    _rays.repeat();
    _breath.repeat();
    Future.delayed(const Duration(milliseconds: 5200), _go);
  }

  @override
  void dispose() {
    _intro.dispose();
    _rays.dispose();
    _breath.dispose();
    super.dispose();
  }

  void _go() {
    if (_went || !mounted) return;
    _went = true;
    Navigator.of(context).pushReplacement(
      PageRouteBuilder<void>(
        transitionDuration: const Duration(milliseconds: 900),
        pageBuilder: (_, __, ___) => widget.next,
        transitionsBuilder: (_, anim, __, child) => FadeTransition(opacity: anim, child: child),
      ),
    );
  }

  double _seg(double v, double a, double b, Curve c) => c.transform(((v - a) / (b - a)).clamp(0.0, 1.0).toDouble());

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: ink,
      body: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: _go,
        child: AnimatedBuilder(
          animation: Listenable.merge([_intro, _rays, _breath]),
          builder: (context, _) {
            final v = _intro.value;
            final spin = _seg(v, 0.0, 0.72, Curves.easeOutCubic); // 0 -> 1
            final appear = _seg(v, 0.0, 0.25, Curves.easeOut);
            final raysIn = _seg(v, 0.45, 1.0, Curves.easeInOut);
            final breath = 0.5 - 0.5 * math.cos(2 * math.pi * _breath.value); // 0..1..0
            final angle = (1 - spin) * 2 * math.pi; // one full turn, slowing down to rest
            final scale = 0.72 + 0.28 * spin;

            // light sweep across the letters, once per breath after the word has landed
            final sweepT = v < 0.75 ? -1.0 : (_breath.value / 0.45).clamp(0.0, 1.0).toDouble();
            final sweep = -1.2 + 2.4 * Curves.easeInOut.transform(sweepT < 0 ? 0 : sweepT);

            final word = ShaderMask(
              blendMode: BlendMode.srcIn,
              shaderCallback: (r) => goldGradient.createShader(r),
              child: const Text(
                'ELMANSY',
                style: TextStyle(
                  fontFamily: 'Cardo',
                  fontWeight: FontWeight.w700,
                  fontSize: 60,
                  letterSpacing: 8,
                  height: 1.1,
                  color: Colors.white,
                ),
              ),
            );

            final shined = sweepT < 0
                ? word
                : ShaderMask(
                    blendMode: BlendMode.srcATop,
                    shaderCallback: (r) => LinearGradient(
                      begin: const Alignment(-1, -0.3),
                      end: const Alignment(1, 0.3),
                      colors: const [Color(0x00FFF6D5), Color(0xB3FFF6D5), Color(0x00FFF6D5)],
                      stops: [
                        (0.5 + sweep / 2 - 0.12).clamp(0.0, 1.0).toDouble(),
                        (0.5 + sweep / 2).clamp(0.0, 1.0).toDouble(),
                        (0.5 + sweep / 2 + 0.12).clamp(0.0, 1.0).toDouble(),
                      ],
                    ).createShader(r),
                    child: word,
                  );

            return Container(
              width: double.infinity,
              height: double.infinity,
              decoration: const BoxDecoration(
                gradient: RadialGradient(
                  radius: 1.1,
                  colors: [Color(0xFF221E17), ink],
                ),
              ),
              child: Stack(
                alignment: Alignment.center,
                children: [
                  // golden rays
                  Positioned.fill(
                    child: CustomPaint(
                      painter: _RaysPainter(
                        rotation: _rays.value * 2 * math.pi,
                        strength: raysIn * (0.75 + 0.25 * breath),
                      ),
                    ),
                  ),
                  // soft glow behind the word
                  Opacity(
                    opacity: (raysIn * (0.55 + 0.25 * breath)).clamp(0.0, 1.0).toDouble(),
                    child: Container(
                      width: 320,
                      height: 140,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(140),
                        boxShadow: const [
                          BoxShadow(color: Color(0x40C9A24B), blurRadius: 90, spreadRadius: 10),
                        ],
                      ),
                    ),
                  ),
                  // the word, spinning in around its vertical axis
                  Opacity(
                    opacity: appear,
                    child: Transform(
                      alignment: Alignment.center,
                      transform: Matrix4.identity()
                        ..setEntry(3, 2, 0.0009)
                        ..rotateY(angle),
                      child: Transform.scale(
                        scale: scale,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 24),
                          child: FittedBox(fit: BoxFit.scaleDown, child: shined),
                        ),
                      ),
                    ),
                  ),
                  // thin golden line under the word
                  Transform.translate(
                    offset: const Offset(0, 52),
                    child: Opacity(
                      opacity: raysIn,
                      child: Container(
                        width: 220 * raysIn,
                        height: 1.4,
                        decoration: const BoxDecoration(
                          gradient: LinearGradient(colors: [Color(0x00C9A24B), gold, Color(0x00C9A24B)]),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}

/// Wide, very soft golden beams around the centre, slowly turning.
class _RaysPainter extends CustomPainter {
  final double rotation;
  final double strength; // 0..1
  _RaysPainter({required this.rotation, required this.strength});

  static const int _beams = 12;

  @override
  void paint(Canvas canvas, Size size) {
    if (strength <= 0) return;
    final c = size.center(Offset.zero);
    final radius = size.longestSide * 0.8;
    final rect = Rect.fromCircle(center: Offset.zero, radius: radius); // shader space after translate
    final paint = Paint()
      ..shader = RadialGradient(
        colors: [
          gold.withAlpha((70 * strength).round()),
          gold.withAlpha((28 * strength).round()),
          gold.withAlpha(0),
        ],
        stops: const [0.0, 0.35, 1.0],
      ).createShader(rect)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 18);

    canvas.save();
    canvas.translate(c.dx, c.dy);
    canvas.rotate(rotation);
    const step = 2 * math.pi / _beams;
    for (var i = 0; i < _beams; i++) {
      final a = i * step;
      final w = step * (i.isEven ? 0.34 : 0.2); // alternate wide / narrow beams
      final path = Path()
        ..moveTo(0, 0)
        ..lineTo(math.cos(a - w / 2) * radius, math.sin(a - w / 2) * radius)
        ..lineTo(math.cos(a + w / 2) * radius, math.sin(a + w / 2) * radius)
        ..close();
      canvas.drawPath(path, paint);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _RaysPainter old) => old.rotation != rotation || old.strength != strength;
}
