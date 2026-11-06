import 'package:flutter/material.dart';
import 'package:naivisense/core/utils/responsive.dart';

/// Coral accent-ramp steps for the error banner (credentials/generic
/// errors). Sourced from the approved Claude Design system doc (§1.1
/// softCoral ramp / §2 error banner instance) — not part of the shared
/// [AppColors] token set, so this stays scoped to this login-only widget.
const _coral50 = Color(0xFFFFF0F0);
const _coral100 = Color(0xFFFFDADA);
const _coral700 = Color(0xFFE04C4C);
const _coral900 = Color(0xFF8C2626);

/// Yellow accent-ramp steps for the banner's network-error style, per the
/// same approved design doc's login network-error state.
const _yellow50 = Color(0xFFFFF9EA);
const _yellow100 = Color(0xFFFFEFC7);
const _yellow700 = Color(0xFFD9A32E);
const _yellow900 = Color(0xFF8A6414);

class ResponsiveErrorBanner extends StatelessWidget {
  final String message;
  final EdgeInsetsGeometry? margin;

  /// True for a network/connectivity failure (approved design's distinct
  /// yellow "can't reach the server" style) vs. the default coral style
  /// used for invalid-credentials and any other error. Callers decide this
  /// purely from the error text — the underlying auth error handling is
  /// unchanged, this only picks which of the two approved visual styles to
  /// paint the same [message] with.
  final bool isNetworkStyle;

  const ResponsiveErrorBanner({
    super.key,
    required this.message,
    this.margin,
    this.isNetworkStyle = false,
  });

  @override
  Widget build(BuildContext context) {
    final r = Responsive(context);

    final bg = isNetworkStyle ? _yellow50 : _coral50;
    final border = isNetworkStyle ? _yellow100 : _coral100;
    final badge = isNetworkStyle ? _yellow700 : _coral700;
    final text = isNetworkStyle ? _yellow900 : _coral900;

    return Semantics(
      liveRegion: true,
      child: Container(
        margin: margin ?? EdgeInsets.only(bottom: r.h(18)),
        padding: EdgeInsets.all(r.w(13, tablet: 15, desktop: 16)),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: r.borderRadius(12),
          border: Border.all(color: border),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: r.w(18),
              height: r.w(18),
              margin: const EdgeInsets.only(top: 1),
              decoration: BoxDecoration(color: badge, shape: BoxShape.circle),
              alignment: Alignment.center,
              child: Text(
                '!',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: r.sp(12),
                  fontWeight: FontWeight.bold,
                  height: 1,
                ),
              ),
            ),

            r.gapW(10),

            Expanded(
              child: Text(
                message,
                style: TextStyle(
                  color: text,
                  fontSize: r.sp(13.5),
                  fontWeight: FontWeight.w400,
                  height: 1.45,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
