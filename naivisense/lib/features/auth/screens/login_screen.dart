import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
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
/// connection error, etc). UI-layer classification only â€” `authProvider`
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
      m.contains('handshakeexception') ||
      m.contains('cannot reach the server') ||
      m.contains('check your connection') ||
      m.contains('connection timed out');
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
    if (ref.read(authProvider).isLoading) return;
    final validForm = _formKey.currentState!.validate();
    final hasPhone = _phoneCtr.text.trim().isNotEmpty;
    setState(() => _phoneError = hasPhone ? null : 'Mobile number is required');
    if (!validForm || !hasPhone) return;

    var phone = _completePhone.isNotEmpty ? _completePhone : _phoneCtr.text.trim();
    phone = phone.replaceAll(RegExp(r'[\s\-()]'), '');
    while (phone.startsWith('+91+91') || phone.startsWith('+9191')) {
      phone = '+91${phone.substring(phone.startsWith('+91+91') ? 6 : 5)}';
    }
    if (phone.startsWith('+91+') || phone.startsWith('++')) {
      phone = '+${phone.replaceAll('+', '')}';
    }
    if (RegExp(r'^[6-9]\d{9}$').hasMatch(phone)) {
      phone = '+91$phone';
    }

    await ref.read(authProvider.notifier).login(phone, _passCtr.text);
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
            if (MediaQuery.textScalerOf(context).scale(1) > 1.3 ||
                MediaQuery.sizeOf(context).height < 500) {
              return _buildMobileLayout(r, loading, error);
            }
            if (r.isDesktop) return _buildDesktopLayout(r, loading, error);
            if (r.isTablet) return _buildTabletLayout(r, loading, error);
            return _buildMobileLayout(r, loading, error);
          },
        ),
      ),
    );
  }

  // One scroll surface preserves the form when the keyboard or large text
  // leaves too little height for a fixed hero and an independently pinned sheet.
  Widget _buildMobileLayout(Responsive r, bool loading, String? error) {
    return LayoutBuilder(
      builder: (context, constraints) {
        return SingleChildScrollView(
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: constraints.maxHeight),
            child: ColoredBox(
              color: AppColors.primaryBlue,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const _LoginHero(variant: _HeroVariant.mobile),
                  Container(
                    padding: const EdgeInsets.fromLTRB(24, 28, 24, 32),
                    decoration: const BoxDecoration(
                      color: AppColors.surface,
                      borderRadius: BorderRadius.vertical(
                        top: Radius.circular(24),
                      ),
                    ),
                    child: Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 520),
                        child: _buildForm(r, loading, error),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  /// Tablet â€” a dedicated composition (not the mobile card stretched wide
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
                  horizontal: 24,
                  vertical: 36,
                ),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 400),
                  child: _buildForm(r, loading, error),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  /// Desktop keeps branding beside a centered, width-capped sign-in form.
  Widget _buildDesktopLayout(Responsive r, bool loading, String? error) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Expanded(
          flex: 52,
          child: _LoginHero(variant: _HeroVariant.desktop),
        ),
        Expanded(
          flex: 48,
          child: ColoredBox(
            color: AppColors.surface,
            child: Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.symmetric(
                  horizontal: 48,
                  vertical: 40,
                ),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 440),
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
      child: AutofillGroup(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Sign in', style: Theme.of(context).textTheme.headlineLarge),
            const SizedBox(height: 8),
            Text(
              'Use your mobile number and password.',
              style: Theme.of(
                context,
              ).textTheme.bodyLarge?.copyWith(color: AppColors.textSecondary),
            ),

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
              enabled: !loading,
              textInputAction: TextInputAction.next,
              flagsButtonPadding: const EdgeInsets.only(left: 12, right: 8),
              dropdownTextStyle: const TextStyle(
                fontSize: 16,
                letterSpacing: 0,
                color: AppColors.textPrimary,
              ),
              dropdownIconPosition: IconPosition.trailing,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              decoration: const InputDecoration(
                labelText: 'Mobile Number',
                hintText: 'Enter mobile number',
                counterText: '',
                floatingLabelBehavior: FloatingLabelBehavior.always,
              ),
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
              enabled: !loading,
              autofillHints: const [AutofillHints.password],
              textInputAction: TextInputAction.done,
              onFieldSubmitted: (_) => loading ? null : _submit(),
              decoration: InputDecoration(
                labelText: "Password",
                prefixIcon: Icon(
                  Icons.lock_outline,
                  size: r.icon(20, tablet: 22, desktop: 24),
                ),
                suffixIcon: IconButton(
                  tooltip: _obscure ? 'Show password' : 'Hide password',
                  icon: Icon(
                    _obscure
                        ? Icons.visibility_outlined
                        : Icons.visibility_off_outlined,
                  ),
                  onPressed: loading
                      ? null
                      : () {
                          setState(() => _obscure = !_obscure);
                        },
                ),
              ),
              validator: Validators.password,
            ),

            r.gapH(8),

            Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                onPressed: loading
                    ? null
                    : () => context.go('/forgot-password'),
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

            const SizedBox(height: 28),
            const Divider(),
            const SizedBox(height: 16),
            Text(
              'New to NaiviSense?',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.titleSmall,
            ),
            const SizedBox(height: 12),
            OutlinedButton(
              onPressed: loading ? null : () => context.push('/join-centre'),
              child: const Text(
                'Join your centre',
                textAlign: TextAlign.center,
              ),
            ),
            const SizedBox(height: 12),
            Text(
              'Invited by your centre? Open the private invitation link to set your password.',
              textAlign: TextAlign.center,
              style: Theme.of(
                context,
              ).textTheme.bodySmall?.copyWith(height: 1.5),
            ),
          ],
        ),
      ),
    );
  }
}

/// Which of the three intentional layouts a [_LoginHero] is rendering in
/// â€” controls composition (stacked vs. inline logo/wordmark), decorative
/// elements, and copy density, not just size.
enum _HeroVariant { mobile, tablet, desktop }

/// Gradient hero â€” the approved login design's single surviving direction
/// (previously "2b"; the quiet-paper and dark-mode explorations from the
/// same design review are retired). `AppColors.therapistGradient` already
/// *is* that blue500â†’blue700 gradient, reused as-is rather than adding a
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

        // Tablet/desktop only â€” mobile's hero stays to the compact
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
          // Decorative circles â€” same low-alpha-white pattern already used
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

/// One "âœ“ {text}" row in the tablet/desktop hero's feature checklist.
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
