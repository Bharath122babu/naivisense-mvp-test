import 'package:flutter/material.dart';

/// The supplied NaiviSense artwork for compact brand marks.
class BrandLogo extends StatelessWidget {
  const BrandLogo({super.key, required this.size, this.radius = 12});

  static const asset = 'assets/brand/naivisense-logo.png';
  final double size;
  final double radius;

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(radius),
    child: Image.asset(
      asset,
      width: size,
      height: size,
      fit: BoxFit.cover,
      semanticLabel: 'NaiviSense logo',
      errorBuilder: (context, error, stackTrace) => Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: const Color(0xFF2869B2),
          borderRadius: BorderRadius.circular(radius),
        ),
        alignment: Alignment.center,
        child: Icon(
          Icons.spa_rounded,
          size: size * 0.7,
          color: Colors.white,
        ),
      ),
    ),
  );
}
