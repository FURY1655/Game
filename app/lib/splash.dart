import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'logo.dart';
import 'theme.dart';

class SplashScreen extends StatefulWidget {
  final Widget next;
  const SplashScreen({super.key, required this.next});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> with TickerProviderStateMixin {
  late final AnimationController _photo =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 2400));
  late final AnimationController _glow =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 2600));
  bool _went = false;

  @override
  void initState() {
    super.initState();
    _photo.forward();
    _glow.repeat(reverse: true);
    Future.delayed(const Duration(milliseconds: 5600), _go);
  }

  @override
  void dispose() {
    _photo.dispose();
    _glow.dispose();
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

  double _seg(double a, double b, Curve c) =>
      c.transform(((_photo.value - a) / (b - a)).clamp(0.0, 1.0).toDouble());

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: ink,
      body: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: _go,
        child: Container(
          width: double.infinity,
          height: double.infinity,
          decoration: const BoxDecoration(
            gradient: RadialGradient(
              center: Alignment(0, -0.35),
              radius: 1.0,
              colors: [Color(0xFF2B2721), ink],
            ),
          ),
          child: SafeArea(
            child: Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  AnimatedBuilder(
                    animation: Listenable.merge([_photo, _glow]),
                    builder: (context, _) {
                      final appear = _seg(0.0, 0.5, Curves.easeOut);
                      final scale = 0.8 + 0.2 * _seg(0.0, 0.7, Curves.easeOutBack);
                      final ring = _seg(0.1, 1.0, Curves.easeInOutCubic);
                      final glow = 0.25 + 0.15 * _glow.value;
                      return Opacity(
                        opacity: appear.clamp(0.0, 1.0).toDouble(),
                        child: Transform.scale(
                          scale: scale,
                          child: SizedBox(
                            width: 230,
                            height: 230,
                            child: Stack(
                              alignment: Alignment.center,
                              children: [
                                Container(
                                  width: 190,
                                  height: 190,
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    boxShadow: [
                                      BoxShadow(color: gold.withAlpha((glow.clamp(0.0, 1.0) * 255).round()), blurRadius: 60, spreadRadius: 8),
                                    ],
                                  ),
                                ),
                                ClipOval(
                                  child: SizedBox(
                                    width: 190,
                                    height: 190,
                                    child: Image.asset(
                                      'assets/owner.jpg',
                                      fit: BoxFit.cover,
                                      errorBuilder: (_, __, ___) => const _Monogram(),
                                    ),
                                  ),
                                ),
                                CustomPaint(size: const Size(230, 230), painter: _RingPainter(ring)),
                              ],
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                  const SizedBox(height: 40),
                  const ElmansyLogo(scale: 0.95, delay: Duration(milliseconds: 1500)),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Monogram extends StatelessWidget {
  const _Monogram();
  @override
  Widget build(BuildContext context) => Container(
        decoration: const BoxDecoration(gradient: goldGradient),
        alignment: Alignment.center,
        child: const Text(
          'EM',
          style: TextStyle(fontFamily: 'Cardo', fontSize: 64, fontWeight: FontWeight.w700, color: ink),
        ),
      );
}

class _RingPainter extends CustomPainter {
  final double t;
  _RingPainter(this.t);

  @override
  void paint(Canvas c, Size s) {
    final rect = Offset.zero & s;
    final outer = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 4
      ..strokeCap = StrokeCap.round
      ..shader = const SweepGradient(
        colors: [goldDark, goldLight, gold, goldLight, goldDark],
        transform: GradientRotation(-math.pi / 2),
      ).createShader(rect);
    c.drawArc(rect.deflate(3), -math.pi / 2, 2 * math.pi * t, false, outer);
    final thin = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2
      ..color = gold.withAlpha(((0.55 * t).clamp(0.0, 1.0) * 255).round());
    c.drawCircle(rect.center, s.width / 2 - 14, thin);
  }

  @override
  bool shouldRepaint(covariant _RingPainter old) => old.t != t;
}
