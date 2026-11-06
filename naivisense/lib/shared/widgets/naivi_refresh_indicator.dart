import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_tokens.dart';
import 'brand_logo.dart';

/// Interaction states for the branded NaiviSense pull-to-refresh loader.
enum NaiviRefreshState {
  /// 1. Idle — hidden above the viewport
  idle,

  /// 2. User pulling — indicator emerges with pull resistance
  pulling,

  /// 3. Pull threshold reached — ready to trigger on release
  thresholdReached,

  /// 4. Refresh activated — user released finger while past threshold
  activating,

  /// 5. Data loading — onRefresh future is running, ring spins smoothly
  loading,

  /// 6. Refresh completed — onRefresh future resolved successfully
  completed,

  /// 7. Refresh failed — onRefresh future threw an error
  failed,
}

/// A branded, clinical-grade pull-to-refresh component for NaiviSense.
///
/// Features:
/// - Small central NaiviSense brand mark.
/// - Dual-color circular progress ring (Primary Blue `#2869B2` and Mint Green `#16805D`).
/// - Precise physics resistance dampening.
/// - Clear transitions across all 7 interaction states.
/// - Programmatic trigger via [show].
/// - Full compatibility with [ListView], [CustomScrollView], [NestedScrollView], and [TabBarView].
class NaiviRefreshIndicator extends StatefulWidget {
  final Future<void> Function() onRefresh;
  final Widget child;
  final bool enabled;
  final double edgeOffset;
  final double displacement;
  final double triggerThreshold;
  final Color color;
  final Color accentColor;
  final Color backgroundColor;
  final bool Function(ScrollNotification)? notificationPredicate;
  final String semanticsLabel;

  const NaiviRefreshIndicator({
    super.key,
    required this.onRefresh,
    required this.child,
    this.enabled = true,
    this.edgeOffset = 0.0,
    this.displacement = 48.0,
    this.triggerThreshold = 76.0,
    this.color = AppColors.primaryBlue,
    this.accentColor = AppColors.mintGreen,
    this.backgroundColor = AppColors.surface,
    this.notificationPredicate,
    this.semanticsLabel = 'Refreshing content',
  });

  @override
  State<NaiviRefreshIndicator> createState() => NaiviRefreshIndicatorState();
}

class NaiviRefreshIndicatorState extends State<NaiviRefreshIndicator>
    with TickerProviderStateMixin {
  NaiviRefreshState _state = NaiviRefreshState.idle;
  double _dragOffset = 0.0;

  late final AnimationController _positionController;
  late final AnimationController _spinController;
  late final AnimationController _scaleController;

  bool _isRefreshing = false;

  NaiviRefreshState get state => _state;
  bool get isRefreshing => _isRefreshing;

  @override
  void initState() {
    super.initState();

    _positionController = AnimationController(
      vsync: this,
      duration: AppDuration.standard,
    );

    _spinController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1100),
    );

    _scaleController = AnimationController(
      vsync: this,
      duration: AppDuration.fast,
      value: 1.0,
    );
  }

  @override
  void dispose() {
    _positionController.dispose();
    _spinController.dispose();
    _scaleController.dispose();
    super.dispose();
  }

  /// Programmatically trigger the refresh animation and execute [onRefresh].
  Future<void> show() async {
    if (!widget.enabled || _isRefreshing) return;
    _startRefresh();
  }

  void _startRefresh() {
    if (_isRefreshing) return;
    _isRefreshing = true;

    setState(() {
      _state = NaiviRefreshState.activating;
    });

    _positionController.animateTo(1.0, curve: Curves.easeOutCubic);
    _scaleController.forward(from: 0.85);

    final reduceMotion = WidgetsBinding
        .instance
        .platformDispatcher
        .accessibilityFeatures
        .disableAnimations;

    if (!reduceMotion) {
      _spinController.repeat();
    }

    setState(() {
      _state = NaiviRefreshState.loading;
    });

    // Execute the actual refresh callback
    widget.onRefresh().then((_) {
      if (!mounted) return;
      _onRefreshComplete(success: true);
    }).catchError((Object error, StackTrace stack) {
      if (!mounted) return;
      _onRefreshComplete(success: false);
    });
  }

  void _onRefreshComplete({required bool success}) {
    if (!mounted) return;

    setState(() {
      _state = success ? NaiviRefreshState.completed : NaiviRefreshState.failed;
    });

    _spinController.stop();

    // Brief dwell to communicate completion state
    Future.delayed(const Duration(milliseconds: 200), () {
      if (!mounted) return;
      _scaleController.reverse().then((_) {
        if (!mounted) return;
        _positionController.animateTo(0.0, curve: Curves.easeInCubic).then((_) {
          if (!mounted) return;
          setState(() {
            _dragOffset = 0.0;
            _state = NaiviRefreshState.idle;
            _isRefreshing = false;
          });
          _scaleController.value = 1.0;
        });
      });
    });
  }

  bool _defaultNotificationPredicate(ScrollNotification notification) {
    return notification.depth == 0 &&
        notification.metrics.axis == Axis.vertical;
  }

  bool _handleScrollNotification(ScrollNotification notification) {
    if (!widget.enabled || _isRefreshing) return false;

    final predicate =
        widget.notificationPredicate ?? _defaultNotificationPredicate;
    if (!predicate(notification)) return false;

    if (notification is ScrollUpdateNotification) {
      if (notification.metrics.extentBefore == 0.0 &&
          notification.scrollDelta != null &&
          notification.scrollDelta! < 0.0) {
        // User is pulling downwards past the top
        _updateDrag(notification.scrollDelta! * -0.5);
      } else if (notification.metrics.extentBefore > 0.0 && _dragOffset > 0.0) {
        // Scrolling back up while pulled
        _updateDrag(notification.scrollDelta! * -0.5);
      }
    } else if (notification is OverscrollNotification) {
      if (notification.overscroll < 0.0) {
        // Android / stretching overscroll downwards
        _updateDrag(notification.overscroll * -0.5);
      }
    } else if (notification is ScrollEndNotification) {
      _onScrollEnd();
    } else if (notification is UserScrollNotification) {
      if (notification.direction == ScrollDirection.idle && _dragOffset > 0.0) {
        _onScrollEnd();
      }
    }

    return false;
  }

  void _updateDrag(double delta) {
    setState(() {
      _dragOffset = math.max(0.0, _dragOffset + delta);
      if (_dragOffset >= widget.triggerThreshold) {
        _state = NaiviRefreshState.thresholdReached;
      } else if (_dragOffset > 0.0) {
        _state = NaiviRefreshState.pulling;
      } else {
        _state = NaiviRefreshState.idle;
      }
    });

    final progress = (_dragOffset / widget.triggerThreshold).clamp(0.0, 1.0);
    _positionController.value = progress;
  }

  void _onScrollEnd() {
    if (_dragOffset >= widget.triggerThreshold) {
      _startRefresh();
    } else if (_dragOffset > 0.0) {
      // Revert smoothly back to top
      _positionController.animateTo(0.0, curve: Curves.easeOut).then((_) {
        if (!mounted) return;
        setState(() {
          _dragOffset = 0.0;
          _state = NaiviRefreshState.idle;
        });
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final progress = (_dragOffset / widget.triggerThreshold).clamp(0.0, 1.0);

    return NotificationListener<ScrollNotification>(
      onNotification: _handleScrollNotification,
      child: Stack(
        children: [
          widget.child,
          if (widget.enabled)
            AnimatedBuilder(
              animation: Listenable.merge([
                _positionController,
                _scaleController,
                _spinController,
              ]),
              builder: (context, _) {
                final pos = _positionController.value;
                if (pos <= 0.0 && _state == NaiviRefreshState.idle) {
                  return const SizedBox.shrink();
                }

                final topOffset = widget.edgeOffset +
                    (pos * (widget.displacement + 8.0)) -
                    44.0;

                return Positioned(
                  top: topOffset,
                  left: 0,
                  right: 0,
                  child: Center(
                    child: ScaleTransition(
                      scale: _scaleController,
                      child: Semantics(
                        liveRegion: _isRefreshing,
                        label: _isRefreshing
                            ? widget.semanticsLabel
                            : 'Pull to refresh',
                        child: Container(
                          width: 48,
                          height: 48,
                          decoration: BoxDecoration(
                            color: widget.backgroundColor,
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: AppColors.divider.withValues(alpha: 0.8),
                              width: 1.0,
                            ),
                            boxShadow: AppShadows.elevated,
                          ),
                          child: Stack(
                            alignment: Alignment.center,
                            children: [
                              CustomPaint(
                                size: const Size(40, 40),
                                painter: _NaiviRefreshPainter(
                                  progress: _isRefreshing ? 1.0 : progress,
                                  rotation: _spinController.value * 2 * math.pi,
                                  state: _state,
                                  color: widget.color,
                                  accentColor: widget.accentColor,
                                ),
                              ),
                              const BrandLogo(size: 18, radius: 4),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
        ],
      ),
    );
  }
}

class _NaiviRefreshPainter extends CustomPainter {
  final double progress;
  final double rotation;
  final NaiviRefreshState state;
  final Color color;
  final Color accentColor;

  _NaiviRefreshPainter({
    required this.progress,
    required this.rotation,
    required this.state,
    required this.color,
    required this.accentColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = (size.width - 4.0) / 2;

    final trackPaint = Paint()
      ..color = AppColors.divider.withValues(alpha: 0.35)
      ..strokeWidth = 2.0
      ..style = PaintingStyle.stroke;

    canvas.drawCircle(center, radius, trackPaint);

    if (state == NaiviRefreshState.completed) {
      final successPaint = Paint()
        ..color = accentColor
        ..strokeWidth = 2.5
        ..strokeCap = StrokeCap.round
        ..style = PaintingStyle.stroke;
      canvas.drawCircle(center, radius, successPaint);
      return;
    }

    if (state == NaiviRefreshState.failed) {
      final failPaint = Paint()
        ..color = AppColors.softCoral
        ..strokeWidth = 2.5
        ..strokeCap = StrokeCap.round
        ..style = PaintingStyle.stroke;
      canvas.drawCircle(center, radius, failPaint);
      return;
    }

    final isSpinning = state == NaiviRefreshState.loading ||
        state == NaiviRefreshState.activating;

    final primaryPaint = Paint()
      ..color = color
      ..strokeWidth = 2.5
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;

    final mintPaint = Paint()
      ..color = accentColor
      ..strokeWidth = 2.5
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;

    final rect = Rect.fromCircle(center: center, radius: radius);

    if (isSpinning) {
      final startAngle1 = rotation;
      const sweepAngle1 = 1.1 * math.pi;
      canvas.drawArc(rect, startAngle1, sweepAngle1, false, primaryPaint);

      final startAngle2 = rotation + math.pi;
      const sweepAngle2 = 0.65 * math.pi;
      canvas.drawArc(rect, startAngle2, sweepAngle2, false, mintPaint);
    } else {
      // Pulling phase: Arcs grow with drag distance
      final sweep1 = progress * 1.35 * math.pi;
      canvas.drawArc(rect, -math.pi / 2, sweep1, false, primaryPaint);

      if (progress > 0.45) {
        final mintProgress = ((progress - 0.45) / 0.55).clamp(0.0, 1.0);
        final sweep2 = mintProgress * 0.75 * math.pi;
        canvas.drawArc(rect, math.pi / 2, sweep2, false, mintPaint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _NaiviRefreshPainter oldDelegate) {
    return oldDelegate.progress != progress ||
        oldDelegate.rotation != rotation ||
        oldDelegate.state != state ||
        oldDelegate.color != color ||
        oldDelegate.accentColor != accentColor;
  }
}
