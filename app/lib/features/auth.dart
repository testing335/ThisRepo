import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/l10n.dart';
import '../core/session.dart';
import '../core/theme.dart';
import '../shared/consumer.dart';
import '../shared/widgets.dart';

const authRedirect = 'pk.parkncharge.app://login-callback/';
String get authRedirectUrl => kIsWeb ? '${Uri.base.origin}/' : authRedirect;

/// Validates password strength (NFR-08: minimum 12 chars with letters, digits,
/// and special symbol).
String? validateStrongPassword(String? value) {
  final v = value ?? '';
  if (v.length < 12) {
    return 'Password must be at least 12 characters.';
  }
  final hasLetter = RegExp(r'[A-Za-z]').hasMatch(v);
  final hasDigit = RegExp(r'[0-9]').hasMatch(v);
  final hasSpecial = RegExp(r'[^A-Za-z0-9]').hasMatch(v);
  if (!hasLetter || !hasDigit || !hasSpecial) {
    return 'Include letters, numbers, and a special character (e.g. !@#\$%).';
  }
  return null;
}

class LegalPage extends StatelessWidget {
  final bool privacy;
  const LegalPage({super.key, this.privacy = false});
  @override
  Widget build(BuildContext context) {
    final l10n = PncStrings.of(context);
    return Scaffold(
      appBar: AppBar(
        title: Text(privacy ? l10n.privacyNotice : l10n.serviceTerms),
      ),
      body: FutureBuilder<String>(
        future: rootBundle.loadString(
          privacy ? 'assets/privacy.txt' : 'assets/terms.txt',
        ),
        builder: (context, s) =>
            PageBody(children: [SelectableText(s.data ?? 'Loading…')]),
      ),
    );
  }
}

/// Login & Sign-up screen matching Consumer PDF Page 1:
/// Emerald bolt badge, "Park N' Charge" wordmark, EV silhouette,
/// segmented Log in | Sign up card, Verified email cue, Min. 12 chars cue,
/// Keep session signed in + Forgot password, and 3 pilot value bullets.
class AuthPage extends StatefulWidget {
  const AuthPage({super.key});
  @override
  State<AuthPage> createState() => _AuthPageState();
}

class _AuthPageState extends State<AuthPage> {
  GlobalKey<FormState> form = GlobalKey<FormState>();
  final firstName = TextEditingController(),
      lastName = TextEditingController(),
      phone = TextEditingController(),
      cnic = TextEditingController(),
      email = TextEditingController(),
      password = TextEditingController(),
      otp = TextEditingController();
  String mode = 'login'; // 'login' | 'signup' | 'verify_otp' | 'reset'
  String? gender;
  bool accepted = false, obscure = true, keepSignedIn = true;
  String? sent;

  void changeMode(String next) {
    setState(() {
      form = GlobalKey<FormState>();
      mode = next;
      if (next != 'verify_otp') {
        sent = null;
        otp.clear();
        password.clear();
      }
      if (next != 'signup') {
        accepted = false;
      }
      obscure = true;
    });
  }

  bool get _emailLooksValid =>
      RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(email.text.trim());

  @override
  void dispose() {
    firstName.dispose();
    lastName.dispose();
    phone.dispose();
    cnic.dispose();
    email.dispose();
    password.dispose();
    otp.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = AppScope.of(context);
    final l10n = PncStrings.of(context);
    final t = Theme.of(context);
    final colors = t.colorScheme;
    final accent = PncAccentTheme.of(context);
    final dark = t.brightness == Brightness.dark;

    Widget modePill(String labelText, String target) {
      final active = mode == target;
      return Expanded(
        child: GestureDetector(
          key: ValueKey('auth-tab-$target'),
          onTap: () => changeMode(target),
          child: AnimatedContainer(
            duration: MediaQuery.disableAnimationsOf(context)
                ? Duration.zero
                : const Duration(milliseconds: 180),
            padding: const EdgeInsets.symmetric(vertical: 11),
            decoration: BoxDecoration(
              color: active ? PncPalette.emerald : Colors.transparent,
              borderRadius: BorderRadius.circular(12),
            ),
            alignment: Alignment.center,
            child: Text(
              labelText,
              style: t.textTheme.labelLarge?.copyWith(
                color: active
                    ? PncPalette.emeraldOnBright
                    : colors.onSurfaceVariant,
                fontWeight: active ? FontWeight.w800 : FontWeight.w600,
              ),
            ),
          ),
        ),
      );
    }

    Widget fieldHeader(String left, {String? right, Color? rightColor}) => Row(
      children: [
        Text(
          left,
          style: t.textTheme.bodySmall?.copyWith(
            fontWeight: FontWeight.w600,
            color: colors.onSurfaceVariant,
          ),
        ),
        const Spacer(),
        if (right != null)
          Text(
            right,
            style: t.textTheme.labelSmall?.copyWith(
              fontWeight: FontWeight.w700,
              color: rightColor ?? colors.onSurfaceVariant,
            ),
          ),
      ],
    );

    return PopScope(
      canPop: mode == 'login',
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop) changeMode('login');
      },
      child: Scaffold(
        body: Container(
          decoration: BoxDecoration(
            gradient: RadialGradient(
              center: const Alignment(0, -0.78),
              radius: 1.05,
              colors: dark
                  ? const [Color(0xFF0B2A1A), PncPalette.darkCanvas]
                  : const [Color(0xFFE3F8EC), PncPalette.canvas],
            ),
          ),
          child: SafeArea(
            child: Column(
              children: [
                Directionality(
                  textDirection: TextDirection.ltr,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(18, 10, 18, 0),
                    child: Row(
                      children: [
                        if (mode == 'reset' || mode == 'verify_otp')
                          PncBackButton(onPressed: () => changeMode('login'))
                        else
                          const LanguagePill(),
                        const Spacer(),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 5,
                          ),
                          decoration: BoxDecoration(
                            color: colors.surface.withValues(alpha: 0.72),
                            borderRadius: BorderRadius.circular(99),
                            border: Border.all(color: accent.hairline),
                          ),
                          child: Text(
                            'LAHORE PILOT',
                            style: t.textTheme.labelSmall?.copyWith(
                              fontSize: 10.5,
                              letterSpacing: 0.8,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                Expanded(
                  child: SingleChildScrollView(
                    keyboardDismissBehavior:
                        ScrollViewKeyboardDismissBehavior.onDrag,
                    padding: const EdgeInsets.fromLTRB(20, 14, 20, 24),
                    child: Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 420),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            const Center(
                              child: PncBrandMark(
                                size: 64,
                                subtitle: 'Park. Plug in. Go. · Lahore Pilot',
                              ),
                            ),
                            const SizedBox(height: 12),
                            const Center(child: EvSilhouetteGraphic()),
                            const SizedBox(height: 16),
                            if (sent != null) ...[
                              Info(sent!),
                              const SizedBox(height: 12),
                            ],
                            Container(
                              padding: const EdgeInsets.all(18),
                              decoration: BoxDecoration(
                                color: colors.surface,
                                borderRadius: BorderRadius.circular(22),
                                border: Border.all(color: accent.hairline),
                                boxShadow: [
                                  BoxShadow(
                                    color: Colors.black.withValues(
                                      alpha: dark ? 0.28 : 0.05,
                                    ),
                                    blurRadius: 20,
                                    offset: const Offset(0, 8),
                                  ),
                                ],
                              ),
                              child: AutofillGroup(
                                child: Form(
                                  key: form,
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    children: [
                                      if (mode == 'login' ||
                                          mode == 'signup') ...[
                                        Container(
                                          padding: const EdgeInsets.all(4),
                                          decoration: BoxDecoration(
                                            color: accent.controlTrack,
                                            borderRadius:
                                                BorderRadius.circular(15),
                                          ),
                                          child: Row(
                                            children: [
                                              modePill(
                                                l10n.pick('Log in', 'لاگ ان'),
                                                'login',
                                              ),
                                              modePill(
                                                l10n.pick('Sign up', 'سائن اپ'),
                                                'signup',
                                              ),
                                            ],
                                          ),
                                        ),
                                        const SizedBox(height: 18),
                                      ] else ...[
                                        Text(
                                          mode == 'verify_otp'
                                              ? 'Verify your email'
                                              : l10n.resetPasswordTitle,
                                          style: t.textTheme.titleLarge,
                                        ),
                                        const SizedBox(height: 4),
                                        Text(
                                          mode == 'verify_otp'
                                              ? 'Enter the verification code sent to ${email.text.trim()}'
                                              : l10n.resetPasswordSubtitle,
                                          style: t.textTheme.bodySmall,
                                        ),
                                        const SizedBox(height: 16),
                                      ],
                                      if (mode == 'verify_otp') ...[
                                        TextFormField(
                                          key: const ValueKey('auth-otp'),
                                          controller: otp,
                                          keyboardType: TextInputType.number,
                                          textAlign: TextAlign.center,
                                          style: t.textTheme.headlineSmall
                                              ?.copyWith(letterSpacing: 6),
                                          inputFormatters: [
                                            FilteringTextInputFormatter
                                                .digitsOnly,
                                            LengthLimitingTextInputFormatter(8),
                                          ],
                                          decoration: const InputDecoration(
                                            hintText: 'Enter email OTP code',
                                            prefixIcon: Icon(
                                              Icons.pin_outlined,
                                              size: 20,
                                            ),
                                          ),
                                          validator: (v) =>
                                              (v?.trim().length ?? 0) < 6
                                                  ? 'Enter the 6 to 8 digit OTP from your email.'
                                                  : null,
                                        ),
                                      ] else ...[
                                        if (mode == 'signup') ...[
                                          Row(
                                            children: [
                                              Expanded(
                                                child: TextFormField(
                                                  key: const ValueKey(
                                                    'auth-first-name',
                                                  ),
                                                  controller: firstName,
                                                  autofillHints: const [
                                                    AutofillHints.givenName,
                                                  ],
                                                  textInputAction:
                                                      TextInputAction.next,
                                                  decoration: InputDecoration(
                                                    hintText: l10n.pick(
                                                      'First name',
                                                      'پہلا نام',
                                                    ),
                                                  ),
                                                  validator: (v) =>
                                                      (v?.trim().length ?? 0) <
                                                              2
                                                          ? 'Enter first name.'
                                                          : null,
                                                ),
                                              ),
                                              const SizedBox(width: 10),
                                              Expanded(
                                                child: TextFormField(
                                                  key: const ValueKey(
                                                    'auth-last-name',
                                                  ),
                                                  controller: lastName,
                                                  autofillHints: const [
                                                    AutofillHints.familyName,
                                                  ],
                                                  textInputAction:
                                                      TextInputAction.next,
                                                  decoration: InputDecoration(
                                                    hintText: l10n.pick(
                                                      'Last name',
                                                      'آخری نام',
                                                    ),
                                                  ),
                                                  validator: (v) =>
                                                      (v?.trim().length ?? 0) <
                                                              2
                                                          ? 'Enter last name.'
                                                          : null,
                                                ),
                                              ),
                                            ],
                                          ),
                                          const SizedBox(height: 12),
                                          TextFormField(
                                            key: const ValueKey('auth-phone'),
                                            controller: phone,
                                            keyboardType: TextInputType.phone,
                                            autofillHints: const [
                                              AutofillHints.telephoneNumber,
                                            ],
                                            textInputAction:
                                                TextInputAction.next,
                                            decoration: InputDecoration(
                                              hintText: l10n.pick(
                                                'Phone (+92 300 1234567)',
                                                'فون نمبر (+92 300 1234567)',
                                              ),
                                              prefixIcon: const Icon(
                                                Icons.phone_outlined,
                                                size: 19,
                                              ),
                                            ),
                                            validator: (v) {
                                              final digits = (v ?? '')
                                                  .replaceAll(
                                                    RegExp(r'[^0-9]'),
                                                    '',
                                                  );
                                              return digits.length < 10
                                                  ? 'Enter a valid phone number.'
                                                  : null;
                                            },
                                          ),
                                          const SizedBox(height: 12),
                                          TextFormField(
                                            key: const ValueKey('auth-cnic'),
                                            controller: cnic,
                                            keyboardType: TextInputType.number,
                                            textInputAction:
                                                TextInputAction.next,
                                            decoration: InputDecoration(
                                              hintText: l10n.pick(
                                                'CNIC (35202-1234567-1)',
                                                'شناختی کارڈ',
                                              ),
                                              prefixIcon: const Icon(
                                                Icons.badge_outlined,
                                                size: 19,
                                              ),
                                            ),
                                            validator: (v) {
                                              final digits = (v ?? '')
                                                  .replaceAll(
                                                    RegExp(r'[^0-9]'),
                                                    '',
                                                  );
                                              return digits.length != 13
                                                  ? 'Enter a valid 13-digit CNIC.'
                                                  : null;
                                            },
                                          ),
                                          const SizedBox(height: 12),
                                          DropdownButtonFormField<String>(
                                            key: const ValueKey('auth-gender'),
                                            initialValue: gender,
                                            decoration: InputDecoration(
                                              hintText: l10n.pick(
                                                'Gender',
                                                'جنس',
                                              ),
                                              prefixIcon: const Icon(
                                                Icons.wc_rounded,
                                                size: 19,
                                              ),
                                            ),
                                            items: const [
                                              DropdownMenuItem(
                                                value: 'male',
                                                child: Text('Male'),
                                              ),
                                              DropdownMenuItem(
                                                value: 'female',
                                                child: Text('Female'),
                                              ),
                                              DropdownMenuItem(
                                                value: 'other',
                                                child: Text('Other'),
                                              ),
                                              DropdownMenuItem(
                                                value: 'prefer_not_to_say',
                                                child: Text(
                                                  'Prefer not to say',
                                                ),
                                              ),
                                            ],
                                            onChanged: (v) =>
                                                setState(() => gender = v),
                                            validator: (v) => v == null
                                                ? 'Select your gender.'
                                                : null,
                                          ),
                                          const SizedBox(height: 14),
                                        ],
                                        fieldHeader(
                                          'Email address',
                                          right: _emailLooksValid
                                              ? 'Verified'
                                              : null,
                                          rightColor: dark
                                              ? PncPalette.emeraldBright
                                              : PncPalette.emeraldDeep,
                                        ),
                                        const SizedBox(height: 6),
                                        TextFormField(
                                          key: const ValueKey('auth-email'),
                                          controller: email,
                                          onChanged: (_) => setState(() {}),
                                          keyboardType:
                                              TextInputType.emailAddress,
                                          textInputAction: mode == 'reset'
                                              ? TextInputAction.done
                                              : TextInputAction.next,
                                          autofillHints: const [
                                            AutofillHints.email,
                                          ],
                                          decoration: InputDecoration(
                                            hintText: 'you@example.com',
                                            suffixIcon: _emailLooksValid
                                                ? const Icon(
                                                    Icons.check_rounded,
                                                    color: PncPalette
                                                        .emeraldBright,
                                                    size: 20,
                                                  )
                                                : null,
                                          ),
                                          validator: (v) =>
                                              RegExp(
                                                    r'^[^\s@]+@[^\s@]+\.[^\s@]+$',
                                                  ).hasMatch(v?.trim() ?? '')
                                                  ? null
                                                  : 'Enter a valid email.',
                                        ),
                                        if (mode != 'reset') ...[
                                          const SizedBox(height: 14),
                                          fieldHeader(
                                            'Password',
                                            right: 'Min. 12 chars',
                                          ),
                                          const SizedBox(height: 6),
                                          TextFormField(
                                            key:
                                                const ValueKey('auth-password'),
                                            controller: password,
                                            obscureText: obscure,
                                            autofillHints: [
                                              mode == 'signup'
                                                  ? AutofillHints.newPassword
                                                  : AutofillHints.password,
                                            ],
                                            decoration: InputDecoration(
                                              hintText: '••••••••••••',
                                              suffixIcon: IconButton(
                                                tooltip: obscure
                                                    ? 'Show password'
                                                    : 'Hide password',
                                                onPressed: () => setState(
                                                  () => obscure = !obscure,
                                                ),
                                                icon: Icon(
                                                  obscure
                                                      ? Icons
                                                          .visibility_outlined
                                                      : Icons
                                                          .visibility_off_outlined,
                                                  size: 19,
                                                  color:
                                                      colors.onSurfaceVariant,
                                                ),
                                              ),
                                            ),
                                            validator: (v) {
                                              if (mode == 'signup') {
                                                return validateStrongPassword(
                                                  v,
                                                );
                                              }
                                              return (v?.isEmpty ?? true)
                                                  ? 'Enter your password.'
                                                  : null;
                                            },
                                          ),
                                        ],
                                      ],
                                      if (mode == 'login') ...[
                                        const SizedBox(height: 10),
                                        Wrap(
                                          spacing: 8,
                                          runSpacing: 4,
                                          alignment: WrapAlignment.spaceBetween,
                                          crossAxisAlignment:
                                              WrapCrossAlignment.center,
                                          children: [
                                            GestureDetector(
                                              onTap: () => setState(
                                                () => keepSignedIn =
                                                    !keepSignedIn,
                                              ),
                                              child: Row(
                                                mainAxisSize: MainAxisSize.min,
                                                children: [
                                                  Icon(
                                                    keepSignedIn
                                                        ? Icons
                                                            .check_circle_rounded
                                                        : Icons
                                                            .radio_button_unchecked,
                                                    size: 16,
                                                    color: keepSignedIn
                                                        ? PncPalette.emerald
                                                        : colors
                                                            .onSurfaceVariant,
                                                  ),
                                                  const SizedBox(width: 6),
                                                  Text(
                                                    'Keep session signed in',
                                                    style: t.textTheme.bodySmall,
                                                  ),
                                                ],
                                              ),
                                            ),
                                            TextButton(
                                              onPressed: () =>
                                                  changeMode('reset'),
                                              style: TextButton.styleFrom(
                                                padding: EdgeInsets.zero,
                                                minimumSize: const Size(0, 36),
                                              ),
                                              child: Text(
                                                l10n.forgotPassword,
                                                style: t.textTheme.labelMedium
                                                    ?.copyWith(
                                                  color: dark
                                                      ? PncPalette.emeraldBright
                                                      : PncPalette.emeraldDeep,
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ],
                                      if (mode == 'signup') ...[
                                        const SizedBox(height: 14),
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 12,
                                            vertical: 10,
                                          ),
                                          decoration: BoxDecoration(
                                            color: accent.groupedSurface,
                                            borderRadius: BorderRadius.circular(
                                              12,
                                            ),
                                            border: Border.all(
                                              color: accent.hairline,
                                            ),
                                          ),
                                          child: Row(
                                            children: [
                                              Expanded(
                                                child: Text(
                                                  l10n.acceptTerms,
                                                  style: t.textTheme.bodySmall
                                                      ?.copyWith(
                                                    color: colors.onSurface,
                                                  ),
                                                ),
                                              ),
                                              const SizedBox(width: 10),
                                              CupertinoSwitch(
                                                value: accepted,
                                                activeTrackColor:
                                                    PncPalette.emerald,
                                                onChanged: (v) => setState(
                                                  () => accepted = v,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ],
                                      const SizedBox(height: 16),
                                      TaskButton(
                                        key: ValueKey('auth-submit-$mode'),
                                        label: switch (mode) {
                                          'signup' => 'Create consumer account',
                                          'verify_otp' =>
                                            'Verify code & sign in',
                                          'reset' => l10n.sendResetLink,
                                          _ => "Log in to Park N' Charge",
                                        },
                                        enabled: mode != 'signup' || accepted,
                                        task: (_) async {
                                          if (!form.currentState!.validate()) {
                                            return;
                                          }
                                          FocusScope.of(context).unfocus();
                                          final auth = c.api.client.auth;
                                          if (mode == 'signup') {
                                            final fullName =
                                                '${firstName.text.trim()} ${lastName.text.trim()}'
                                                    .trim();
                                            final res = await auth.signUp(
                                              email: email.text.trim(),
                                              password: password.text,
                                              data: {
                                                'display_name': fullName,
                                                'first_name':
                                                    firstName.text.trim(),
                                                'last_name':
                                                    lastName.text.trim(),
                                                'phone': phone.text.trim(),
                                                'cnic': cnic.text.trim(),
                                                'gender': gender,
                                                'terms_accepted': true,
                                                'terms_version': '2026-10-06',
                                                'privacy_version': '2026-10-06',
                                              },
                                              emailRedirectTo: authRedirectUrl,
                                            );
                                            password.clear();
                                            if (res.session != null) {
                                              await c.refresh();
                                            } else if (mounted) {
                                              setState(() {
                                                form = GlobalKey<FormState>();
                                                mode = 'verify_otp';
                                                sent =
                                                    'We emailed a verification OTP to ${email.text.trim()}. Enter the code below to activate your account.';
                                              });
                                            }
                                          } else if (mode == 'verify_otp') {
                                            await auth.verifyOTP(
                                              type: OtpType.signup,
                                              email: email.text.trim(),
                                              token: otp.text.trim(),
                                            );
                                            otp.clear();
                                            await c.refresh();
                                          } else if (mode == 'reset') {
                                            await auth.resetPasswordForEmail(
                                              email.text.trim(),
                                              redirectTo: authRedirectUrl,
                                            );
                                            if (mounted) {
                                              setState(
                                                () => sent =
                                                    'If the address has an account, a reset link has been sent. Open it to set a new password.',
                                              );
                                            }
                                          } else {
                                            await auth.signInWithPassword(
                                              email: email.text.trim(),
                                              password: password.text,
                                            );
                                            password.clear();
                                            await c.refresh();
                                          }
                                        },
                                      ),
                                      if (mode == 'verify_otp') ...[
                                        const SizedBox(height: 10),
                                        TaskButton(
                                          key: const ValueKey(
                                            'auth-resend-otp',
                                          ),
                                          label: l10n.resendVerification,
                                          outlined: true,
                                          task: (_) async {
                                            await c.api.client.auth.resend(
                                              type: OtpType.signup,
                                              email: email.text.trim(),
                                              emailRedirectTo: authRedirectUrl,
                                            );
                                            c.tell('Verification OTP resent.');
                                          },
                                        ),
                                      ],
                                      if (mode == 'login') ...[
                                        const SizedBox(height: 14),
                                        Center(
                                          child: GestureDetector(
                                            onTap: () => changeMode('signup'),
                                            child: RichText(
                                              text: TextSpan(
                                                style: t.textTheme.bodySmall,
                                                children: [
                                                  const TextSpan(
                                                    text: 'New here? ',
                                                  ),
                                                  TextSpan(
                                                    text:
                                                        'Create consumer account',
                                                    style: TextStyle(
                                                      color: colors.onSurface,
                                                      fontWeight:
                                                          FontWeight.w700,
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            ),
                                          ),
                                        ),
                                      ] else if (mode == 'signup') ...[
                                        const SizedBox(height: 12),
                                        Center(
                                          child: TextButton(
                                            onPressed: () =>
                                                changeMode('login'),
                                            child: Text(
                                              l10n.alreadyHaveAccount,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ],
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(height: 18),
                            // Bottom 3 pilot value highlights (Consumer PDF Page 1)
                            for (final bullet in const [
                              'Reserve parking, charging, or both in one booking',
                              'Time-based PKR pricing — pay after completion',
                              'Pay securely via JazzCash or Easypaisa',
                            ])
                              Padding(
                                padding: const EdgeInsets.only(bottom: 8),
                                child: Row(
                                  children: [
                                    const Icon(
                                      Icons.check_rounded,
                                      size: 16,
                                      color: PncPalette.emeraldBright,
                                    ),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: Text(
                                        bullet,
                                        style: t.textTheme.bodySmall?.copyWith(
                                          color: colors.onSurface
                                              .withValues(alpha: 0.85),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            const SizedBox(height: 4),
                            Wrap(
                              alignment: WrapAlignment.center,
                              spacing: 8,
                              children: [
                                TextButton(
                                  onPressed: () => openPage<void>(
                                    context,
                                    const LegalPage(),
                                  ),
                                  child: Text(
                                    l10n.serviceTerms,
                                    style: t.textTheme.bodySmall,
                                  ),
                                ),
                                TextButton(
                                  onPressed: () => openPage<void>(
                                    context,
                                    const LegalPage(privacy: true),
                                  ),
                                  child: Text(
                                    l10n.privacyNotice,
                                    style: t.textTheme.bodySmall,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class RecoveryPage extends StatefulWidget {
  const RecoveryPage({super.key});
  @override
  State<RecoveryPage> createState() => _RecoveryPageState();
}

class _RecoveryPageState extends State<RecoveryPage> {
  final password = TextEditingController(), confirm = TextEditingController();
  @override
  void dispose() {
    password.dispose();
    confirm.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Set a new password')),
    body: PageBody(
      children: [
        TextField(
          controller: password,
          obscureText: true,
          decoration: const InputDecoration(
            labelText: 'New password · 12+ chars with letters, numbers & symbol',
          ),
        ),
        TextField(
          controller: confirm,
          obscureText: true,
          decoration: const InputDecoration(labelText: 'Confirm password'),
        ),
        TaskButton(
          label: 'Update password',
          task: (_) async {
            final err = validateStrongPassword(password.text);
            if (err != null) throw FormatException(err);
            if (password.text != confirm.text) {
              throw const FormatException('Passwords do not match.');
            }
            final c = AppScope.of(context);
            await c.api.client.auth.updateUser(
              UserAttributes(password: password.text),
            );
            c.tell('Password updated.');
            if (context.mounted) Navigator.pop(context);
          },
        ),
      ],
    ),
  );
}
