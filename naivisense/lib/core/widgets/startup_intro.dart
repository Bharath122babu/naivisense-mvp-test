import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Covers startup/session restoration once, without replacing the router.
class StartupIntroGate extends StatefulWidget {
  const StartupIntroGate({
    super.key,
    required this.ready,
    required this.child,
    this.minimumDuration = const Duration(milliseconds: 1430),
  });

  final bool ready;
  final Widget child;
  final Duration minimumDuration;

  @override
  State<StartupIntroGate> createState() => _StartupIntroGateState();
}

class _StartupIntroGateState extends State<StartupIntroGate>
    with TickerProviderStateMixin {
  late final AnimationController _entrance = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1050),
  );
  late final AnimationController _breathing = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 3000),
  );
  late final AnimationController _exit = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 380),
  );
  Timer? _minimumTimer;
  Timer? _slowTimer;
  bool _minimumPassed = false;
  bool _visible = true;
  bool _leaving = false;
  bool _reducedMotion = false;
  bool _slow = false;

  @override
  void initState() {
    super.initState();
    _minimumTimer = Timer(widget.minimumDuration, () {
      _minimumPassed = true;
      _finishIfReady();
    });
    _slowTimer = Timer(const Duration(seconds: 8), () {
      if (mounted && _visible && !widget.ready) {
        setState(() => _slow = true);
      }
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reducedMotion = MediaQuery.disableAnimationsOf(context);
    if (_reducedMotion) {
      _entrance.stop();
      _entrance.value = 1;
      _breathing.stop();
      _minimumPassed = true;
      WidgetsBinding.instance.addPostFrameCallback((_) => _finishIfReady());
    } else if (_visible && !_leaving) {
      if (_entrance.value == 0) _entrance.forward();
      if (!_breathing.isAnimating) _breathing.repeat();
    }
  }

  @override
  void didUpdateWidget(StartupIntroGate oldWidget) {
    super.didUpdateWidget(oldWidget);
    _finishIfReady();
  }

  void _finishIfReady() {
    if (!mounted || !_visible || _leaving || !_minimumPassed || !widget.ready) {
      return;
    }
    _leaving = true;
    _minimumTimer?.cancel();
    _slowTimer?.cancel();
    if (_reducedMotion) {
      _removeIntro();
    } else {
      _exit.forward().whenComplete(_removeIntro);
    }
  }

  void _removeIntro() {
    if (!mounted) return;
    _entrance.stop();
    _breathing.stop();
    setState(() => _visible = false);
  }

  @override
  void dispose() {
    _minimumTimer?.cancel();
    _slowTimer?.cancel();
    _entrance.dispose();
    _breathing.dispose();
    _exit.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!_visible) return widget.child;
    return Stack(
      fit: StackFit.expand,
      children: [
        ExcludeSemantics(child: IgnorePointer(child: widget.child)),
        AnimatedBuilder(
          animation: Listenable.merge([_entrance, _breathing, _exit]),
          builder: (context, _) => Opacity(
            opacity: 1 - Curves.easeInOut.transform(_exit.value),
            child: Transform.scale(
              scale: 1 + .025 * _exit.value,
              child: BrandStartupScreen(
                entrance: _entrance.value,
                phase: _reducedMotion ? 0 : _breathing.value,
                reducedMotion: _reducedMotion,
                message: _slow
                    ? 'Still connecting. Please check your internet.'
                    : 'Preparing your care space',
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// Brand artwork stays bundled, unchanged, and available without a network.
class BrandStartupScreen extends StatelessWidget {
  const BrandStartupScreen({
    super.key,
    this.entrance = 1,
    this.phase = 0,
    this.reducedMotion = false,
    this.message = 'Preparing your care space',
  });

  final double entrance;
  final double phase;
  final bool reducedMotion;
  final String message;

  static const background = Color(0xff152b43);
  static const logoAsset = 'assets/brand/naivisense-logo.png';

  double _progress(double start, double end) =>
      ((entrance - start) / (end - start)).clamp(0.0, 1.0);

  @override
  Widget build(BuildContext context) {
    final reveal = Curves.easeOutCubic.transform(_progress(0, .72));
    final zoom = Curves.easeOutBack.transform(_progress(0, .85));
    final words = Curves.easeOutCubic.transform(_progress(.32, .9));
    final breath = reducedMotion ? 0.0 : math.sin(phase * math.pi * 2);
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light.copyWith(
        statusBarColor: Colors.transparent,
        systemNavigationBarColor: background,
        systemNavigationBarIconBrightness: Brightness.light,
      ),
      child: Material(
        color: background,
        child: DecoratedBox(
          decoration: const BoxDecoration(
            gradient: RadialGradient(
              center: Alignment(0, -.22),
              radius: .85,
              colors: [Color(0xff2a435d), background],
            ),
          ),
          child: SafeArea(
            child: LayoutBuilder(
              builder: (context, constraints) {
                final compact = constraints.maxHeight < 540;
                final logoSize = math.min(
                  math.min(constraints.maxWidth * .88, 360.0),
                  constraints.maxHeight * (compact ? .36 : .43),
                );
                return SingleChildScrollView(
                  child: ConstrainedBox(
                    constraints: BoxConstraints(
                      minHeight: constraints.maxHeight,
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 24,
                        vertical: 24,
                      ),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Opacity(
                            opacity: reveal,
                            child: Transform.translate(
                              offset: Offset(0, 24 * (1 - reveal) - 3 * breath),
                              child: Transform.scale(
                                scale: .72 + .28 * zoom + .015 * breath,
                                child: SizedBox(
                                  width: logoSize,
                                  height: logoSize,
                                  child: Stack(
                                    clipBehavior: Clip.none,
                                    fit: StackFit.expand,
                                    children: [
                                      Positioned.fill(
                                        left: -logoSize * .18,
                                        right: -logoSize * .18,
                                        top: -logoSize * .18,
                                        bottom: -logoSize * .18,
                                        child: Opacity(
                                          opacity:
                                              (.80 + .12 * breath) * reveal,
                                          child: Transform.scale(
                                            scale:
                                                .9 + .1 * reveal + .04 * breath,
                                            child: const DecoratedBox(
                                              decoration: BoxDecoration(
                                                gradient: RadialGradient(
                                                  radius: .5,
                                                  colors: [
                                                    Color(0x607ca7d4),
                                                    Color(0x287ca7d4),
                                                    Color(0x007ca7d4),
                                                  ],
                                                  stops: [0, .58, 1],
                                                ),
                                              ),
                                            ),
                                          ),
                                        ),
                                      ),
                                      ShaderMask(
                                        blendMode: BlendMode.dstIn,
                                        shaderCallback: (bounds) =>
                                            const RadialGradient(
                                              radius: 1.03,
                                              colors: [
                                                Colors.white,
                                                Colors.white,
                                                Colors.transparent,
                                              ],
                                              stops: [0, .64, 1],
                                            ).createShader(bounds),
                                        child: Image.asset(
                                          logoAsset,
                                          fit: BoxFit.contain,
                                          semanticLabel: 'NaiviSense care logo',
                                          errorBuilder: (_, _, _) => const Icon(
                                            Icons.spa_rounded,
                                            color: Color(0xff5bb6f8),
                                            size: 100,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ),
                          SizedBox(height: compact ? 12 : 24),
                          Opacity(
                            opacity: words,
                            child: Transform.translate(
                              offset: Offset(0, 14 * (1 - words)),
                              child: Column(
                                children: [
                                  Text(
                                    'NaiviSense',
                                    textAlign: TextAlign.center,
                                    style: TextStyle(
                                      fontFamily: 'NaiviIntro',
                                      fontSize: compact ? 32 : 40,
                                      fontWeight: FontWeight.w600,
                                      letterSpacing: -.8,
                                      color: Colors.white,
                                    ),
                                  ),
                                  const SizedBox(height: 10),
                                  const Text(
                                    'Care that keeps everyone in step.',
                                    textAlign: TextAlign.center,
                                    style: TextStyle(
                                      fontFamily: 'NaiviIntro',
                                      fontSize: 14,
                                      height: 1.5,
                                      color: Color(0xffc0d0df),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          SizedBox(height: compact ? 24 : 52),
                          Opacity(
                            opacity: words,
                            child: Column(
                              children: [
                                ExcludeSemantics(
                                  child: SizedBox(
                                    width: 88,
                                    height: 3,
                                    child: CustomPaint(
                                      painter: _LoadingLine(
                                        phase,
                                        reducedMotion,
                                      ),
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 16),
                                Semantics(
                                  liveRegion: true,
                                  child: Text(
                                    message,
                                    textAlign: TextAlign.center,
                                    style: const TextStyle(
                                      fontFamily: 'NaiviIntro',
                                      fontSize: 12,
                                      height: 1.5,
                                      letterSpacing: .35,
                                      color: Color(0xffb4c5d7),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

class _LoadingLine extends CustomPainter {
  const _LoadingLine(this.phase, this.reducedMotion);
  final double phase;
  final bool reducedMotion;

  @override
  void paint(Canvas canvas, Size size) {
    final bounds = Offset.zero & size;
    canvas.drawRRect(
      RRect.fromRectAndRadius(bounds, const Radius.circular(3)),
      Paint()..color = const Color(0xff31465c),
    );
    final t = reducedMotion ? .5 : (1 - math.cos(phase * math.pi * 2)) / 2;
    final highlight = Rect.fromLTWH((size.width - 30) * t, 0, 30, size.height);
    canvas.drawRRect(
      RRect.fromRectAndRadius(highlight, const Radius.circular(3)),
      Paint()
        ..shader = const LinearGradient(
          colors: [Color(0xff50a7ef), Color(0xffffc54b), Color(0xfffc5653)],
        ).createShader(highlight),
    );
  }

  @override
  bool shouldRepaint(_LoadingLine old) =>
      old.phase != phase || old.reducedMotion != reducedMotion;
}
