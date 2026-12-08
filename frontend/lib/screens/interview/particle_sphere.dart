import 'dart:math';
import 'package:flutter/material.dart';

/// A 3D sphere of ~450 particles projected onto a 2D canvas, ported from an
/// earlier version of Qlue. The sphere follows the AI's conversational state:
///   - speaking  -> [moduleColor] (the selected module's accent color)
///   - listening -> off-white
///   - idle      -> off-white particles, no aura glow
/// Set [animate] to false (reduce-motion) to render a static sphere.
class Particle {
  double x, y, z;
  double targetX, targetY, targetZ;
  double velocityX = 0, velocityY = 0, velocityZ = 0;
  double baseSize;
  double pulseOffset;
  double pulseSpeed;

  Particle({
    required this.x,
    required this.y,
    required this.z,
    required this.targetX,
    required this.targetY,
    required this.targetZ,
    required this.baseSize,
    required this.pulseOffset,
    required this.pulseSpeed,
  });
}

class RotatedParticle {
  final double rx, ry, rz;
  final Particle particle;

  RotatedParticle({
    required this.rx,
    required this.ry,
    required this.rz,
    required this.particle,
  });
}

class _SphereMotion extends ChangeNotifier {
  Offset rotation = Offset.zero;
  double time = 0;

  void repaint() => notifyListeners();
}

class _ParticleSpherePainter extends CustomPainter {
  final List<Particle> particles;
  final _SphereMotion motion;
  final bool isSpeaking;
  final Color color;

  _ParticleSpherePainter({
    required this.particles,
    required this.motion,
    required this.isSpeaking,
    required this.color,
  }) : super(repaint: motion);

  static double fitScaleFor(Size size) {
    final shortest = min(size.width, size.height);
    if (!shortest.isFinite || shortest <= 0) return 1.0;
    return (shortest / 260.0).clamp(0.35, 1.0);
  }

  static double depthScale(double rz, double fitScale) {
    final denom = max(120.0, 300.0 + rz * fitScale);
    return (300.0 / denom) * fitScale;
  }

  @override
  void paint(Canvas canvas, Size size) {
    final centerX = size.width / 2;
    final centerY = size.height / 2;
    const radius = 120.0;
    final fitScale = fitScaleFor(size);
    final rotation = motion.rotation;
    final time = motion.time;
    final cosX = cos(rotation.dx);
    final sinX = sin(rotation.dx);
    final cosY = cos(rotation.dy);
    final sinY = sin(rotation.dy);
    final paint = Paint();

    final rotatedParticles = particles.map((p) {
      final y1 = p.y * cosX - p.z * sinX;
      final z1 = p.y * sinX + p.z * cosX;
      final x1 = p.x * cosY + z1 * sinY;
      final z2 = -p.x * sinY + z1 * cosY;
      return RotatedParticle(rx: x1, ry: y1, rz: z2, particle: p);
    }).toList()..sort((a, b) => a.rz.compareTo(b.rz));

    for (var rp in rotatedParticles) {
      final p = rp.particle;
      final scale = depthScale(rp.rz, fitScale);
      final x2d = centerX + rp.rx * scale;
      final y2d = centerY + rp.ry * scale;

      final distortionAmount = (isSpeaking ? 5.0 : 0.0) * fitScale;
      final distortionX = sin(p.x * 0.1 + time * 6) * distortionAmount;
      final distortionY = cos(p.y * 0.1 + time * 6) * distortionAmount;
      final finalX = x2d + distortionX;
      final finalY = y2d + distortionY;

      final speakingPulse = isSpeaking
          ? sin(time * 8 + p.pulseOffset) * 0.4 + 1.0
          : sin(time * p.pulseSpeed + p.pulseOffset) * 0.15 + 0.85;

      final particleSize = p.baseSize * scale * speakingPulse;
      final brightness = ((rp.rz + radius) / (radius * 2)).clamp(0.0, 1.0);
      final baseAlpha = 0.4 + brightness * 0.6;
      final alpha = (isSpeaking ? min(1.0, baseAlpha * 1.3) : baseAlpha).clamp(
        0.0,
        1.0,
      );

      paint.color = color.withValues(alpha: alpha);
      canvas.drawCircle(Offset(finalX, finalY), particleSize, paint);
    }
  }

  @override
  bool shouldRepaint(_ParticleSpherePainter oldDelegate) =>
      particles != oldDelegate.particles ||
      motion != oldDelegate.motion ||
      isSpeaking != oldDelegate.isSpeaking ||
      color != oldDelegate.color;
}

class ParticleSphere extends StatefulWidget {
  /// Accent color of the selected module; used while the AI speaks.
  final Color moduleColor;
  final bool isSpeaking;
  final bool isListening;

  /// When false the sphere renders statically (respects reduce-motion).
  final bool animate;

  const ParticleSphere({
    super.key,
    required this.moduleColor,
    this.isSpeaking = false,
    this.isListening = false,
    this.animate = true,
  });

  @override
  State<ParticleSphere> createState() => _ParticleSphereState();
}

class _ParticleSphereState extends State<ParticleSphere>
    with SingleTickerProviderStateMixin {
  /// Soft off-white used while listening / idle.
  static const Color _offWhite = Color(0xFFF5F5F0);
  static const double _maxScatterDisplacement = 70.0;

  late AnimationController _animationController;
  final List<Particle> _particles = [];
  final _motion = _SphereMotion();
  final Random _random = Random();
  Offset? _lastDragPosition;
  Duration? _lastTickElapsed;

  @override
  void initState() {
    super.initState();
    _initParticles();
    _animationController =
        AnimationController(vsync: this, duration: const Duration(days: 1))
          ..addListener(() {
            final elapsed = _animationController.lastElapsedDuration;
            final dt = _lastTickElapsed != null && elapsed != null
                ? ((elapsed - _lastTickElapsed!).inMicroseconds / 1000000.0)
                    .clamp(0.008, 0.05)
                : 0.016;
            _lastTickElapsed = elapsed;
            final stepScale = dt / 0.016;
            _motion.time += dt;
            _updateParticles(stepScale);
            if (_lastDragPosition == null) {
              _motion.rotation = Offset(
                _motion.rotation.dx,
                _motion.rotation.dy + 0.002 * stepScale,
              );
            }
            // Animation updates paint only; the aura, gestures and layout do
            // not need to rebuild at the display's refresh rate.
            _motion.repaint();
          });
    // Freeze the loop when reduce-motion is on; the sphere still paints once.
    if (widget.animate) {
      _animationController.repeat();
    }
  }

  @override
  void didUpdateWidget(ParticleSphere oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.animate == oldWidget.animate) return;
    _lastTickElapsed = null;
    if (widget.animate) {
      _animationController.repeat();
    } else {
      _animationController.stop();
      _lastDragPosition = null;
      _resetParticles();
      _motion.repaint();
    }
  }

  void _initParticles() {
    const int numParticles = 450;
    const double radius = 90;
    final random = Random();
    for (int i = 0; i < numParticles; i++) {
      final phi = acos(1 - 2 * (i + 0.5) / numParticles);
      final theta = pi * (1 + sqrt(5)) * i;
      final x = radius * sin(phi) * cos(theta);
      final y = radius * sin(phi) * sin(theta);
      final z = radius * cos(phi);
      _particles.add(
        Particle(
          x: x,
          y: y,
          z: z,
          targetX: x,
          targetY: y,
          targetZ: z,
          baseSize: random.nextDouble() * 1.2 + 0.8,
          pulseOffset: random.nextDouble() * pi * 2,
          pulseSpeed: 0.8 + random.nextDouble() * 0.4,
        ),
      );
    }
  }

  void _resetParticles() {
    for (final p in _particles) {
      p.x = p.targetX;
      p.y = p.targetY;
      p.z = p.targetZ;
      p.velocityX = 0;
      p.velocityY = 0;
      p.velocityZ = 0;
    }
  }

  void _updateParticles(double stepScale) {
    const springForce = 0.025;
    final damping = pow(0.85, stepScale).toDouble();
    final accelScale = springForce * stepScale;
    for (var p in _particles) {
      final dx = p.targetX - p.x;
      final dy = p.targetY - p.y;
      final dz = p.targetZ - p.z;
      p.velocityX = (p.velocityX + dx * accelScale) * damping;
      p.velocityY = (p.velocityY + dy * accelScale) * damping;
      p.velocityZ = (p.velocityZ + dz * accelScale) * damping;
      p.x += p.velocityX * stepScale;
      p.y += p.velocityY * stepScale;
      p.z += p.velocityZ * stepScale;
      if (dx.abs() < 0.05 &&
          dy.abs() < 0.05 &&
          dz.abs() < 0.05 &&
          p.velocityX.abs() < 0.05 &&
          p.velocityY.abs() < 0.05 &&
          p.velocityZ.abs() < 0.05) {
        p.x = p.targetX;
        p.y = p.targetY;
        p.z = p.targetZ;
        p.velocityX = 0;
        p.velocityY = 0;
        p.velocityZ = 0;
      }
    }
  }

  RotatedParticle _rotateParticle(Particle p) {
    final cosX = cos(_motion.rotation.dx);
    final sinX = sin(_motion.rotation.dx);
    final cosY = cos(_motion.rotation.dy);
    final sinY = sin(_motion.rotation.dy);
    final y1 = p.y * cosX - p.z * sinX;
    final z1 = p.y * sinX + p.z * cosX;
    final x1 = p.x * cosY + z1 * sinY;
    final z2 = -p.x * sinY + z1 * cosY;
    return RotatedParticle(rx: x1, ry: y1, rz: z2, particle: p);
  }

  void _scatterParticles(Offset position, Size size) {
    if (!widget.animate || size.width <= 0 || size.height <= 0) return;
    final centerX = size.width / 2;
    final centerY = size.height / 2;
    final fitScale = _ParticleSpherePainter.fitScaleFor(size);
    final scatterRadius = 100.0 * fitScale;
    final cosX = cos(_motion.rotation.dx);
    final sinX = sin(_motion.rotation.dx);
    final cosY = cos(_motion.rotation.dy);
    final sinY = sin(_motion.rotation.dy);

    for (var p in _particles) {
      final rotated = _rotateParticle(p);
      final scale = _ParticleSpherePainter.depthScale(rotated.rz, fitScale);
      final x2d = centerX + rotated.rx * scale;
      final y2d = centerY + rotated.ry * scale;
      final dx = x2d - position.dx;
      final dy = y2d - position.dy;
      final dist = sqrt(dx * dx + dy * dy);
      if (dist < scatterRadius) {
        final force = (scatterRadius - dist) / scatterRadius;
        final angle = dist > 0.001 ? atan2(dy, dx) : _random.nextDouble() * pi * 2;
        final push = 14.0 * force;
        final sx = cos(angle) * push;
        final sy = sin(angle) * push;
        final sz = (_random.nextDouble() - 0.5) * push;

        // Map screen-space impulse back to particle coordinates cleanly.
        final x1 = sx * cosY - sz * sinY;
        final z1 = sx * sinY + sz * cosY;
        final py = sy * cosX + z1 * sinX;
        final pz = -sy * sinX + z1 * cosX;

        p.x += x1;
        p.y += py;
        p.z += pz;

        final ox = p.x - p.targetX;
        final oy = p.y - p.targetY;
        final oz = p.z - p.targetZ;
        final offsetDist = sqrt(ox * ox + oy * oy + oz * oz);
        if (offsetDist > _maxScatterDisplacement) {
          final clampScale = _maxScatterDisplacement / offsetDist;
          p.x = p.targetX + ox * clampScale;
          p.y = p.targetY + oy * clampScale;
          p.z = p.targetZ + oz * clampScale;
        }
      }
    }
  }

  @override
  void dispose() {
    _animationController.dispose();
    _motion.dispose();
    super.dispose();
  }

  /// Particle/aura color for the current state.
  Color get _activeColor {
    if (widget.isSpeaking) return widget.moduleColor;
    return _offWhite; // listening + idle
  }

  @override
  Widget build(BuildContext context) {
    Color auraColor = Colors.transparent;
    if (widget.isSpeaking) {
      auraColor = widget.moduleColor.withValues(alpha: 0.6);
    } else if (widget.isListening) {
      auraColor = _offWhite.withValues(alpha: 0.5);
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final boxSize = constraints.biggest;
        final fitScale = _ParticleSpherePainter.fitScaleFor(boxSize);
        final auraDiameter = 200.0 * fitScale;
        return Stack(
          alignment: Alignment.center,
          children: [
            AnimatedContainer(
              duration: widget.animate
                  ? const Duration(milliseconds: 600)
                  : Duration.zero,
              curve: Curves.easeInOut,
              width: auraDiameter,
              height: auraDiameter,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                boxShadow: [
                  BoxShadow(
                    color: auraColor,
                    blurRadius: 120 * fitScale,
                    spreadRadius: 30 * fitScale,
                  ),
                ],
              ),
            ),
            GestureDetector(
              onPanStart: widget.animate
                  ? (details) {
                      _lastDragPosition = details.localPosition;
                      _scatterParticles(details.localPosition, boxSize);
                      _motion.repaint();
                    }
                  : null,
              onPanUpdate: widget.animate
                  ? (details) {
                      _scatterParticles(details.localPosition, boxSize);
                      if (_lastDragPosition != null) {
                        final delta = details.localPosition - _lastDragPosition!;
                        _motion.rotation = Offset(
                          _motion.rotation.dx + delta.dy * 0.005,
                          _motion.rotation.dy + delta.dx * 0.005,
                        );
                      }
                      _lastDragPosition = details.localPosition;
                      _motion.repaint();
                    }
                  : null,
              onPanEnd: (_) => _lastDragPosition = null,
              onPanCancel: () => _lastDragPosition = null,
              behavior: HitTestBehavior.translucent,
              child: ClipRect(
                child: CustomPaint(
                  size: Size.infinite,
                  painter: _ParticleSpherePainter(
                    particles: _particles,
                    motion: _motion,
                    isSpeaking: widget.isSpeaking || widget.isListening,
                    color: _activeColor,
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}
