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

/// Validates password strength:
/// - At least 9 characters
/// - Contains at least one letter (A-Z / a-z)
/// - Contains at least one digit (0-9)
/// - Contains at least one special character
String? validateStrongPassword(String? value) {
  final v = value ?? '';
  if (v.length < 9) {
    return 'Password must be at least 9 characters.';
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
  bool accepted = false, obscure = true;
  String? sent;

  void changeMode(String next) {
    setState(() {
      form = GlobalKey<FormState>();
      mode = next;
      if (next != 'verify_otp') {
        sent = null;
        otp.clear();
      }
      if (next != 'verify_otp') {
        password.clear();
      }
      if (next != 'signup') {
        accepted = false;
      }
      obscure = true;
    });
  }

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

    final title = switch (mode) {
      'signup' => l10n.createAccountTitle,
      'verify_otp' => l10n.pick('Verify your email', 'اپنا ای میل تصدیق کریں'),
      'reset' => l10n.resetPasswordTitle,
      _ => l10n.signInTitle,
    };
    final subtitle = switch (mode) {
      'signup' => l10n.createAccountSubtitle,
      'verify_otp' => l10n.pick(
        'Enter the verification code sent to ${email.text.trim()}',
        '${email.text.trim()} پر بھیجا گیا تصدیقی کوڈ درج کریں',
      ),
      'reset' => l10n.resetPasswordSubtitle,
      _ => l10n.signInSubtitle,
    };

    return PopScope(
      canPop: mode == 'login',
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop) changeMode('login');
      },
      child: Scaffold(
        body: SafeArea(
          child: Column(
            children: [
              Directionality(
                textDirection: TextDirection.ltr,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 10, 20, 0),
                  child: Row(
                    children: const [LanguagePill(), Spacer()],
                  ),
                ),
              ),
              Expanded(
                child: SingleChildScrollView(
                  keyboardDismissBehavior:
                      ScrollViewKeyboardDismissBehavior.onDrag,
                  padding: const EdgeInsets.fromLTRB(24, 18, 24, 24),
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 420),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          const SizedBox(height: 6),
                          const Center(child: PncBrandMark(size: 46)),
                          const SizedBox(height: 22),
                          Text(
                            title,
                            textAlign: TextAlign.center,
                            style: t.textTheme.headlineMedium,
                          ),
                          const SizedBox(height: 6),
                          Text(
                            subtitle,
                            textAlign: TextAlign.center,
                            style: t.textTheme.bodyMedium?.copyWith(
                              color: colors.onSurfaceVariant,
                            ),
                          ),
                          const SizedBox(height: 22),
                          if (sent != null) ...[
                            Info(sent!),
                            const SizedBox(height: 16),
                          ],
                          AutofillGroup(
                            child: Form(
                              key: form,
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  if (mode == 'verify_otp') ...[
                                    TextFormField(
                                      key: const ValueKey('auth-otp'),
                                      controller: otp,
                                      keyboardType: TextInputType.number,
                                      textAlign: TextAlign.center,
                                      style: t.textTheme.headlineSmall?.copyWith(
                                        letterSpacing: 6,
                                      ),
                                      inputFormatters: [
                                        FilteringTextInputFormatter.digitsOnly,
                                        LengthLimitingTextInputFormatter(8),
                                      ],
                                      decoration: InputDecoration(
                                        hintText: 'Enter email OTP code',
                                        prefixIcon: Icon(
                                          Icons.pin_outlined,
                                          size: 20,
                                          color: colors.onSurfaceVariant,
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
                                                prefixIcon: Icon(
                                                  Icons.person_outline_rounded,
                                                  size: 20,
                                                  color:
                                                      colors.onSurfaceVariant,
                                                ),
                                              ),
                                              validator: (v) =>
                                                  (v?.trim().length ?? 0) < 2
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
                                                  (v?.trim().length ?? 0) < 2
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
                                        textInputAction: TextInputAction.next,
                                        decoration: InputDecoration(
                                          hintText: l10n.pick(
                                            'Phone number (+92 300 1234567)',
                                            'فون نمبر (+92 300 1234567)',
                                          ),
                                          prefixIcon: Icon(
                                            Icons.phone_outlined,
                                            size: 20,
                                            color: colors.onSurfaceVariant,
                                          ),
                                        ),
                                        validator: (v) {
                                          final digits = (v ?? '').replaceAll(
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
                                        textInputAction: TextInputAction.next,
                                        decoration: InputDecoration(
                                          hintText: l10n.pick(
                                            'CNIC (35202-1234567-1)',
                                            'شناختی کارڈ (35202-1234567-1)',
                                          ),
                                          prefixIcon: Icon(
                                            Icons.badge_outlined,
                                            size: 20,
                                            color: colors.onSurfaceVariant,
                                          ),
                                        ),
                                        validator: (v) {
                                          final digits = (v ?? '').replaceAll(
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
                                          prefixIcon: Icon(
                                            Icons.wc_rounded,
                                            size: 20,
                                            color: colors.onSurfaceVariant,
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
                                            child: Text('Prefer not to say'),
                                          ),
                                        ],
                                        onChanged: (v) =>
                                            setState(() => gender = v),
                                        validator: (v) => v == null
                                            ? 'Select your gender.'
                                            : null,
                                      ),
                                      const SizedBox(height: 12),
                                    ],
                                    TextFormField(
                                      key: const ValueKey('auth-email'),
                                      controller: email,
                                      keyboardType: TextInputType.emailAddress,
                                      textInputAction: mode == 'reset'
                                          ? TextInputAction.done
                                          : TextInputAction.next,
                                      autofillHints: const [
                                        AutofillHints.email,
                                      ],
                                      decoration: InputDecoration(
                                        hintText: l10n.emailLabel,
                                        prefixIcon: Icon(
                                          Icons.mail_outline_rounded,
                                          size: 20,
                                          color: colors.onSurfaceVariant,
                                        ),
                                      ),
                                      validator: (v) =>
                                          RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$')
                                                  .hasMatch(v?.trim() ?? '')
                                              ? null
                                              : 'Enter a valid email.',
                                    ),
                                    if (mode != 'reset') ...[
                                      const SizedBox(height: 12),
                                      TextFormField(
                                        key: const ValueKey('auth-password'),
                                        controller: password,
                                        obscureText: obscure,
                                        autofillHints: [
                                          mode == 'signup'
                                              ? AutofillHints.newPassword
                                              : AutofillHints.password,
                                        ],
                                        decoration: InputDecoration(
                                          hintText: l10n.passwordLabel,
                                          helperText: mode == 'signup'
                                              ? l10n.passwordHelper
                                              : null,
                                          helperMaxLines: 2,
                                          prefixIcon: Icon(
                                            Icons.lock_outline_rounded,
                                            size: 20,
                                            color: colors.onSurfaceVariant,
                                          ),
                                          suffixIcon: IconButton(
                                            tooltip: obscure
                                                ? 'Show password'
                                                : 'Hide password',
                                            onPressed: () => setState(
                                              () => obscure = !obscure,
                                            ),
                                            icon: Icon(
                                              obscure
                                                  ? Icons.visibility_outlined
                                                  : Icons
                                                      .visibility_off_outlined,
                                              size: 19,
                                              color: colors.onSurfaceVariant,
                                            ),
                                          ),
                                        ),
                                        validator: (v) {
                                          if (mode == 'signup') {
                                            return validateStrongPassword(v);
                                          }
                                          return (v?.isEmpty ?? true)
                                              ? 'Enter your password.'
                                              : null;
                                        },
                                      ),
                                    ],
                                  ],
                                ],
                              ),
                            ),
                          ),
                          if (mode == 'login')
                            Align(
                              alignment: AlignmentDirectional.centerEnd,
                              child: TextButton(
                                onPressed: () => changeMode('reset'),
                                style: TextButton.styleFrom(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 4,
                                    vertical: 6,
                                  ),
                                ),
                                child: Text(
                                  l10n.forgotPassword,
                                  style: t.textTheme.labelMedium?.copyWith(
                                    color: colors.primary,
                                  ),
                                ),
                              ),
                            ),
                          if (mode == 'signup') ...[
                            const SizedBox(height: 14),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 10,
                              ),
                              decoration: BoxDecoration(
                                color: colors.surface,
                                borderRadius: BorderRadius.circular(
                                  PncRadius.control,
                                ),
                                border: Border.all(color: accent.hairline),
                              ),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      l10n.acceptTerms,
                                      style: t.textTheme.bodySmall?.copyWith(
                                        color: colors.onSurface,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  CupertinoSwitch(
                                    value: accepted,
                                    activeTrackColor: colors.primary,
                                    onChanged: (v) =>
                                        setState(() => accepted = v),
                                  ),
                                ],
                              ),
                            ),
                          ],
                          const SizedBox(height: 14),
                          TaskButton(
                            key: ValueKey('auth-submit-$mode'),
                            label: switch (mode) {
                              'signup' => l10n.createAccountSubmit,
                              'verify_otp' => l10n.pick(
                                'Verify code & sign in',
                                'کوڈ کی تصدیق کریں اور سائن ان کریں',
                              ),
                              'reset' => l10n.sendResetLink,
                              _ => l10n.signInAction,
                            },
                            enabled: mode != 'signup' || accepted,
                            task: (_) async {
                              if (!form.currentState!.validate()) return;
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
                                    'first_name': firstName.text.trim(),
                                    'last_name': lastName.text.trim(),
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
                            const SizedBox(height: 12),
                            TaskButton(
                              key: const ValueKey('auth-resend-otp'),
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
                            const SizedBox(height: 16),
                            Row(
                              children: [
                                Expanded(
                                  child: Divider(color: accent.hairline),
                                ),
                                Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 12,
                                  ),
                                  child: Text(
                                    'or',
                                    style: t.textTheme.bodySmall,
                                  ),
                                ),
                                Expanded(
                                  child: Divider(color: accent.hairline),
                                ),
                              ],
                            ),
                            const SizedBox(height: 16),
                            OutlinedButton(
                              onPressed: () => changeMode('signup'),
                              child: Text(l10n.createAccountAction),
                            ),
                            const SizedBox(height: 14),
                            Text(
                              'Verify your email with the OTP sent after registering.',
                              textAlign: TextAlign.center,
                              style: t.textTheme.bodySmall,
                            ),
                          ] else ...[
                            const SizedBox(height: 12),
                            Center(
                              child: TextButton(
                                onPressed: () => changeMode('login'),
                                child: Text(
                                  mode == 'signup'
                                      ? l10n.alreadyHaveAccount
                                      : l10n.returnToSignIn,
                                ),
                              ),
                            ),
                            if (mode == 'signup')
                              Center(
                                child: TextButton(
                                  onPressed: () => changeMode('reset'),
                                  child: Text(l10n.forgotPassword),
                                ),
                              ),
                          ],
                          const SizedBox(height: 8),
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
                                  style: t.textTheme.bodySmall?.copyWith(
                                    color: colors.onSurfaceVariant,
                                  ),
                                ),
                              ),
                              TextButton(
                                onPressed: () => openPage<void>(
                                  context,
                                  const LegalPage(privacy: true),
                                ),
                                child: Text(
                                  l10n.privacyNotice,
                                  style: t.textTheme.bodySmall?.copyWith(
                                    color: colors.onSurfaceVariant,
                                  ),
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
            labelText: 'New password · 9+ chars with letters, numbers & symbol',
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
