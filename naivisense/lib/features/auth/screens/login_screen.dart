import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl_phone_field/intl_phone_field.dart';
import 'package:naivisense/features/auth/widgets/responsive_error_banner.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/utils/responsive.dart';
import '../../../core/utils/validators.dart';
import '../../../shared/widgets/app_button.dart';
import '../../../shared/widgets/brand_logo.dart';
import '../providers/auth_provider.dart';

/// Substrings that show up in Dart/http network-failure `toString()`s
/// (`SocketException`, `TimeoutException`, dio's `DioException` on a
/// connection error, etc). UI-layer classification only — `authProvider`
/// still surfaces one generic `error` string for every failure exactly as
/// before; this just decides which of the approved design's two banner
/// styles (network / credentials) to paint it with. Worst case (no match)
/// falls back to the credentials style, i.e. today's only behavior.
bool _looksLikeNetworkError(String message) {
  final m = message.toLowerCase();
  return m.contains('socketexception') ||
      m.contains('timeoutexception') ||
      m.contains('failed host lookup') ||
      m.contains('connection refused') ||
      m.contains('connection closed') ||
      m.contains('network is unreachable') ||
      m.contains('handshakeexception');
}

class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key});

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  final _formKey = GlobalKey<FormState>();

  final _phoneCtr = TextEditingController();
  final _passCtr = TextEditingController();
  String _completePhone = '';
  String? _phoneError;

  bool _obscure = true;

  @override
  void dispose() {
    _phoneCtr.dispose();
    _passCtr.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final validForm = _formKey.currentState!.validate();
    final hasPhone = _phoneCtr.text.trim().isNotEmpty;
    setState(() => _phoneError = hasPhone ? null : 'Mobile number is required');
    if (!validForm || !hasPhone) return;

    await ref.read(authProvider.notifier).login(_completePhone, _passCtr.text);
  }

  @override
  Widget build(BuildContext context) {
    final r = Responsive(context);

    final authState = ref.watch(authProvider);

    final loading =
        authState.isLoading || (authState.valueOrNull?.loading ?? false);

    final error = authState.valueOrNull?.error;

    ref.listen(authProvider, (_, next) {
      final state = next.valueOrNull;

      if (state == null) return;

      if (state.status == AuthStatus.authenticated) {
        switch (state.user?.role) {
          case 'platform_admin':
            context.go('/platform-admin');
            break;
          case 'therapist':
            context.go('/therapist');
            break;

          case 'parent':
            context.go('/parent');
            break;

          case 'center_head':
            context.go('/center-head');
            break;

          case 'lead_therapist':
            context.go('/lead-therapist');
            break;

          case 'dietician':
            context.go('/dietician');
            break;

          case 'clinical_psychologist':
            context.go('/clinical-psychologist');
            break;
        }
      }
    });

    return Scaffold(
      backgroundColor: AppColors.background,
      resizeToAvoidBottomInset: true,
      body: SafeArea(
        child: Builder(
          builder: (context) {
            if (r.isDesktop) return _buildDesktopLayout(r, loading, error);
            if (r.isTablet) return _buildTabletLayout(r, loading, error);
            return _buildMobileLayout(r, loading, error);
          },
        ),
      ),
    );
  }

  /// Mobile — approved design's phone-frame composition: a gradient hero
  /// filling roughly the top third, and a white sheet with rounded top
  /// corners overlapping it, filling the rest of the viewport edge to
  /// edge (not a floating card centered on a differently-colored page).
  /// The sheet still scrolls internally (`SingleChildScrollView`) so a
  /// short viewport or an open keyboard never overflows — the design's
  /// "no scroll" is the common case, not a hard constraint we'd rather
  /// crash a small phone to preserve.
  ///
  /// Built with `Stack`/`Positioned` rather than a negative `Container`
  /// margin: `Container.margin` asserts non-negative
  /// (`margin.isNonNegative`), which crashed on viewport-size changes.
  /// `Positioned` achieves the same overlap by giving the sheet an
  /// explicit `top` 22px above where the hero ends — a real coordinate,
  /// never negative — instead of pulling it there via a negative offset.
  Widget _buildMobileLayout(Responsive r, bool loading, String? error) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final heroHeight = constraints.maxHeight * 0.36;

        return Stack(
          children: [
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              height: heroHeight,
              child: const _LoginHero(variant: _HeroVariant.mobile),
            ),
            Positioned(
              top: heroHeight - 22,
              left: 0,
              right: 0,
              bottom: 0,
              child: Container(
                decoration: BoxDecoration(
                  color: AppColors.surface,
                  borderRadius: const BorderRadius.only(
                    topLeft: Radius.circular(24),
                    topRight: Radius.circular(24),
                  ),
                  boxShadow: const [
                    BoxShadow(
                      color: Color(0x0F201D19),
                      blurRadius: 24,
                      offset: Offset(0, -8),
                    ),
                  ],
                ),
                child: SingleChildScrollView(
                  keyboardDismissBehavior:
                      ScrollViewKeyboardDismissBehavior.onDrag,
                  padding: EdgeInsets.fromLTRB(
                    r.w(22),
                    r.h(26),
                    r.w(22),
                    r.h(22),
                  ),
                  child: _buildForm(r, loading, error),
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  /// Tablet — a dedicated composition (not the mobile card stretched wide
  /// or the desktop split shrunk down): a narrower branding pane (38%)
  /// alongside a centered, width-capped form pane (62%), per the approved
  /// design's tablet spec.
  Widget _buildTabletLayout(Responsive r, bool loading, String? error) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Expanded(
          flex: 38,
          child: _LoginHero(variant: _HeroVariant.tablet),
        ),
        Expanded(
          flex: 62,
          child: ColoredBox(
            color: AppColors.surface,
            child: Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.symmetric(
                  horizontal: 40,
                  vertical: 36,
                ),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 340),
                  child: _buildForm(r, loading, error),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  /// Desktop: a real two-pane split (gradient hero pane + form pane) that
  /// fills the viewport, instead of the mobile card floating on a blank
  /// background. The form itself stays width-capped and centered in its
  /// pane so fields don't stretch across a wide monitor. Split ratio
  /// (58/42) and form max-width (380) per the approved design's desktop
  /// spec.
  Widget _buildDesktopLayout(Responsive r, bool loading, String? error) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Expanded(
          flex: 58,
          child: _LoginHero(variant: _HeroVariant.desktop),
        ),
        Expanded(
          flex: 42,
          child: ColoredBox(
            color: AppColors.surface,
            child: Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.symmetric(
                  horizontal: 48,
                  vertical: 40,
                ),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 380),
                  child: _buildForm(r, loading, error),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildForm(Responsive r, bool loading, String? error) {
    final isNetworkError = error != null && _looksLikeNetworkError(error);

    return Form(
      key: _formKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text("Sign in", style: Theme.of(context).textTheme.headlineSmall),

          r.gapH(20),

          if (error != null)
            ResponsiveErrorBanner(
              message: error,
              isNetworkStyle: isNetworkError,
            ),

          IntlPhoneField(
            autovalidateMode: AutovalidateMode.onUserInteraction,
            controller: _phoneCtr,
            initialCountryCode: 'IN',
            disableLengthCheck: false,
            keyboardType: TextInputType.phone,
            decoration: InputDecoration(labelText: "Mobile Number"),
            style: TextStyle(fontSize: r.sp(15, tablet: 16, desktop: 17)),
            dropdownIcon: const Icon(Icons.arrow_drop_down),
            onChanged: (phone) {
              _completePhone = phone.completeNumber;
              if (_phoneError != null && phone.number.isNotEmpty) {
                setState(() => _phoneError = null);
              }
            },
            validator: (phone) {
              if (phone == null || phone.number.trim().isEmpty) {
                return 'Please enter your mobile number';
              }
              _completePhone = phone.completeNumber;
              return null;
            },
          ),

          if (_phoneError != null)
            Padding(
              padding: const EdgeInsets.only(left: 16),
              child: Text(
                _phoneError!,
                style: TextStyle(
                  color: Theme.of(context).colorScheme.error,
                  fontSize: 12,
                ),
              ),
            ),

          r.gapH(14),

          TextFormField(
            autovalidateMode: AutovalidateMode.onUserInteraction,
            controller: _passCtr,
            obscureText: _obscure,
            decoration: InputDecoration(
              labelText: "Password",
              prefixIcon: Icon(
                Icons.lock_outline,
                size: r.icon(20, tablet: 22, desktop: 24),
              ),
              suffixIcon: IconButton(
                icon: Icon(
                  _obscure
                      ? Icons.visibility_outlined
                      : Icons.visibility_off_outlined,
                ),
                onPressed: () {
                  setState(() {
                    _obscure = !_obscure;
                  });
                },
              ),
            ),
            validator: Validators.password,
          ),

          r.gapH(8),

          Align(
            alignment: Alignment.centerRight,
            child: TextButton(
              onPressed: loading ? null : () => context.go('/forgot-password'),
              child: const Text('Forgot password?'),
            ),
          ),

          if (error?.contains('Verify your email') == true)
            TextButton(
              onPressed: loading ? null : () => context.go('/verify-email'),
              child: const Text('Resend verification email'),
            ),

          SizedBox(
            width: double.infinity,
            child: AppButton(
              label: "Sign In",
              loading: loading,
              onPressed: _submit,
            ),
          ),

          r.gapH(16),
          OutlinedButton(
            onPressed: loading ? null : () => context.push('/join-centre'),
            child: const Text('Parent or staff? Request to join your centre'),
          ),
          TextButton(
            onPressed: loading ? null : () => context.go('/register'),
            child: const Text('Register a new centre for approval'),
          ),
          Text(
            'Have an invitation? Open your private link to choose a password. Your centre enrolls children under their parent.',
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ],
      ),
    );
  }
}

/// Which of the three intentional layouts a [_LoginHero] is rendering in
/// — controls composition (stacked vs. inline logo/wordmark), decorative
/// elements, and copy density, not just size.
enum _HeroVariant { mobile, tablet, desktop }

/// Gradient hero — the approved login design's single surviving direction
/// (previously "2b"; the quiet-paper and dark-mode explorations from the
/// same design review are retired). `AppColors.therapistGradient` already
/// *is* that blue500→blue700 gradient, reused as-is rather than adding a
/// new token for the same two colors. Login-only; not a shared component.
class _LoginHero extends StatelessWidget {
  final _HeroVariant variant;

  const _LoginHero({required this.variant});

  @override
  Widget build(BuildContext context) {
    final r = Responsive(context);
    final isMobile = variant == _HeroVariant.mobile;
    final isDesktop = variant == _HeroVariant.desktop;
    final isCentered = variant != _HeroVariant.mobile;

    final logo = BrandLogo(size: r.w(48, tablet: 48, desktop: 44), radius: 15);

    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        // Desktop pairs the mark inline with the wordmark (design's
        // enterprise-entry composition); mobile/tablet stack the mark
        // above a larger "NaiviSense" heading.
        if (isDesktop)
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              logo,
              r.gapW(12),
              Text(
                "NaiviSense",
                style: Theme.of(context).textTheme.titleLarge?.copyWith(
                  color: Colors.white,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          )
        else ...[
          logo,
          r.gapH(18),
          Text(
            "NaiviSense",
            style: Theme.of(context).textTheme.headlineLarge?.copyWith(
              color: Colors.white,
              fontSize: r.sp(26, tablet: 26),
            ),
          ),
        ],

        r.gapH(isDesktop ? 16 : 6),

        Text(
          "Care that keeps everyone in step.",
          style: Theme.of(context).textTheme.bodyLarge?.copyWith(
            color: Colors.white.withValues(alpha: .88),
            fontSize: r.sp(14.5, tablet: 14.5, desktop: 22),
            fontWeight: isDesktop ? FontWeight.w700 : FontWeight.w400,
            height: 1.25,
          ),
        ),

        // Tablet/desktop only — mobile's hero stays to the compact
        // logo/name/tagline block per the approved design.
        if (!isMobile) ...[
          r.gapH(20),
          const _HeroBullet(text: 'Plans, sessions and progress in one place'),
          r.gapH(10),
          const _HeroBullet(text: 'Built with parents, therapists and centres'),
        ],
      ],
    );

    return Container(
      decoration: const BoxDecoration(gradient: AppColors.therapistGradient),
      padding: EdgeInsets.fromLTRB(
        r.w(22, tablet: 30, desktop: 48),
        r.h(28, tablet: 32, desktop: 40),
        r.w(22, tablet: 30, desktop: 48),
        r.h(32, tablet: 32, desktop: 40),
      ),
      alignment: isCentered ? Alignment.center : null,
      child: Stack(
        clipBehavior: Clip.none,
        alignment: isCentered
            ? Alignment.center
            : AlignmentDirectional.topStart,
        children: [
          // Decorative circles — same low-alpha-white pattern already used
          // by ChildDetailAppBar's gradient header. Tablet/desktop only,
          // matching the approved design (mobile's compact hero has none).
          if (!isMobile) ...[
            Positioned(
              top: -60,
              right: -40,
              child: Container(
                width: 180,
                height: 180,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: Colors.white.withValues(alpha: 0.06),
                ),
              ),
            ),
            Positioned(
              left: -50,
              bottom: -30,
              child: Container(
                width: 140,
                height: 140,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: Colors.white.withValues(alpha: 0.05),
                ),
              ),
            ),
          ],

          isCentered
              ? ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: isDesktop ? 460 : 300),
                  child: content,
                )
              : content,
        ],
      ),
    );
  }
}

/// One "✓ {text}" row in the tablet/desktop hero's feature checklist.
class _HeroBullet extends StatelessWidget {
  final String text;

  const _HeroBullet({required this.text});

  @override
  Widget build(BuildContext context) {
    final r = Responsive(context);

    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Container(
          width: 24,
          height: 24,
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: .18),
            borderRadius: BorderRadius.circular(7),
          ),
          alignment: Alignment.center,
          child: const Icon(Icons.check, color: Colors.white, size: 13),
        ),
        r.gapW(10),
        Expanded(
          child: Text(
            text,
            style: TextStyle(
              color: Colors.white.withValues(alpha: .88),
              fontSize: r.sp(12.5),
            ),
          ),
        ),
      ],
    );
  }
}
