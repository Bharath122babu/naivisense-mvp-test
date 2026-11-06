import 'package:flutter/material.dart';

/// Clinical page transition builder providing a restrained 220ms fade-and-micro-slide.
///
/// Designed specifically for medical applications where excessive motion can disorient
/// patients, clinicians, or neurodivergent users.
///
/// Automatically respects [MediaQuery.disableAnimationsOf] or reduced-motion OS preferences.
class NaiviPageTransitionsBuilder extends PageTransitionsBuilder {
  const NaiviPageTransitionsBuilder();

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    final disableAnimations = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    if (disableAnimations) {
      return child;
    }

    final curved = CurvedAnimation(
      parent: animation,
      curve: Curves.easeOutCubic,
      reverseCurve: Curves.easeInCubic,
    );

    return FadeTransition(
      opacity: curved,
      child: SlideTransition(
        position: Tween<Offset>(
          begin: const Offset(0.0, 0.02),
          end: Offset.zero,
        ).animate(curved),
        child: child,
      ),
    );
  }
}
