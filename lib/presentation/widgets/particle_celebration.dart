import 'dart:math';
import 'package:flutter/material.dart';

class ParticleCelebration extends StatefulWidget {
  final Widget child;
  final bool isPlaying;

  const ParticleCelebration({
    super.key,
    required this.child,
    this.isPlaying = false,
  });

  @override
  State<ParticleCelebration> createState() => _ParticleCelebrationState();
}

class _ParticleCelebrationState extends State<ParticleCelebration>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  final List<_ConfettiParticle> _particles = [];
  final Random _random = Random();

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2500),
    )..addListener(() {
        setState(() {
          for (final p in _particles) {
            p.update();
          }
        });
      });

    if (widget.isPlaying) {
      _triggerConfetti();
    }
  }

  @override
  void didUpdateWidget(ParticleCelebration oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.isPlaying && !oldWidget.isPlaying) {
      _triggerConfetti();
    }
  }

  void _triggerConfetti() {
    _particles.clear();
    final colors = [
      Colors.amber,
      Colors.redAccent,
      Colors.green,
      Colors.blueAccent,
      Colors.purpleAccent,
      Colors.deepOrange,
    ];

    for (int i = 0; i < 40; i++) {
      _particles.add(
        _ConfettiParticle(
          x: 180 + (_random.nextDouble() - 0.5) * 80,
          y: 200,
          vx: (_random.nextDouble() - 0.5) * 12,
          vy: -_random.nextDouble() * 12 - 4,
          color: colors[_random.nextInt(colors.length)],
          size: _random.nextDouble() * 6 + 4,
        ),
      );
    }

    _controller.forward(from: 0.0);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      alignment: Alignment.center,
      children: [
        widget.child,
        if (_controller.isAnimating)
          Positioned.fill(
            child: IgnorePointer(
              child: CustomPaint(
                painter: _ConfettiPainter(_particles),
              ),
            ),
          ),
      ],
    );
  }
}

class _ConfettiParticle {
  double x;
  double y;
  double vx;
  double vy;
  Color color;
  double size;

  _ConfettiParticle({
    required this.x,
    required this.y,
    required this.vx,
    required this.vy,
    required this.color,
    required this.size,
  });

  void update() {
    x += vx;
    y += vy;
    vy += 0.4; // Gravity
    vx *= 0.98; // Air resistance
  }
}

class _ConfettiPainter extends CustomPainter {
  final List<_ConfettiParticle> particles;

  _ConfettiPainter(this.particles);

  @override
  void paint(Canvas canvas, Size size) {
    for (final p in particles) {
      final paint = Paint()..color = p.color;
      canvas.drawCircle(Offset(p.x, p.y), p.size / 2, paint);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => true;
}
