import 'dart:async';

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/domain.dart';
import '../core/session.dart';
import '../core/theme.dart';
import '../shared/consumer.dart';
import '../shared/widgets.dart';
import '../shared/forms.dart';
import 'admin_sections.dart';

/// Web-only Administrator Operations Console entry point (`kIsWeb`).
/// Enforces:
/// 1. Dedicated Step 1 of 2 Admin Sign-In screen (no consumer signup/UI)
/// 2. Server-verified `is_admin` role check (non-admins are denied on web)
/// 3. Step 2 of 2 Authenticator MFA verification (`AdminGate`)
/// 4. Full 8-screen Operations Console (`AdminConsole`)
class AdminWebEntry extends StatefulWidget {
  const AdminWebEntry({super.key});

  @override
  State<AdminWebEntry> createState() => _AdminWebEntryState();
}

class _AdminWebEntryState extends State<AdminWebEntry> {
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _obscure = true;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Widget _heroShell(BuildContext context, {required Widget rightCard}) =>
      Scaffold(
        body: Container(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [Color(0xFF061710), Color(0xFF0A1410), Color(0xFF08110E)],
            ),
          ),
          child: SafeArea(
            child: LayoutBuilder(
              builder: (context, box) {
                final wide = box.maxWidth >= 860;
                final hero = _AdminAuthHero();
                return SingleChildScrollView(
                  padding: EdgeInsets.all(wide ? 36 : 18),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Align(
                        alignment: Alignment.centerRight,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(0xFF101C17),
                            borderRadius: BorderRadius.circular(999),
                            border: Border.all(color: const Color(0xFF21372D)),
                          ),
                          child: const Text(
                            '1 / 8 · ADMIN AUTH & MFA',
                            style: TextStyle(
                              color: Color(0xFF9EB3A8),
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 0.5,
                            ),
                          ),
                        ),
                      ),
                      SizedBox(height: wide ? 28 : 16),
                      if (wide)
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            Expanded(flex: 6, child: hero),
                            const SizedBox(width: 36),
                            Expanded(flex: 5, child: rightCard),
                          ],
                        )
                      else ...[
                        hero,
                        const SizedBox(height: 20),
                        rightCard,
                      ],
                    ],
                  ),
                );
              },
            ),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final c = AppScope.of(context);

    // Step 1 of 2: Signed out -> Dedicated Administrator Sign-In
    if (!c.signedIn) {
      return _heroShell(
        context,
        rightCard: Container(
          padding: const EdgeInsets.all(24),
          decoration: BoxDecoration(
            color: const Color(0xFF101C17),
            borderRadius: BorderRadius.circular(22),
            border: Border.all(color: const Color(0xFF21372D)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Wrap(
                spacing: 8,
                runSpacing: 6,
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Administrator Sign-In',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 20,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      SizedBox(height: 2),
                      Text(
                        'Step 1 of 2 · Administrator Credentials',
                        style: TextStyle(
                          color: Color(0xFF8AA297),
                          fontSize: 12.5,
                        ),
                      ),
                    ],
                  ),
                  PncBadgePill('Staging', tone: PncTone.amber),
                ],
              ),
              const SizedBox(height: 18),
              TextField(
                key: const ValueKey('admin-web-email'),
                controller: _email,
                keyboardType: TextInputType.emailAddress,
                style: const TextStyle(color: Colors.white),
                decoration: const InputDecoration(
                  labelText: 'Administrator email',
                  hintText: 'admin.ops@parkncharge.pk',
                  labelStyle: TextStyle(color: Color(0xFF9EB3A8)),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                key: const ValueKey('admin-web-password'),
                controller: _password,
                obscureText: _obscure,
                style: const TextStyle(color: Colors.white),
                decoration: InputDecoration(
                  labelText: 'Password',
                  labelStyle: const TextStyle(color: Color(0xFF9EB3A8)),
                  suffixIcon: IconButton(
                    icon: Icon(
                      _obscure
                          ? Icons.visibility_outlined
                          : Icons.visibility_off_outlined,
                      color: const Color(0xFF9EB3A8),
                    ),
                    onPressed: () => setState(() => _obscure = !_obscure),
                  ),
                ),
              ),
              const SizedBox(height: 18),
              TaskButton(
                key: const ValueKey('admin-web-signin-btn'),
                label: 'Continue to MFA verification',
                task: (_) async {
                  final e = _email.text.trim();
                  if (!e.contains('@') || _password.text.length < 8) {
                    throw const FormatException(
                      'Enter your administrator email and password.',
                    );
                  }
                  await c.api.client.auth.signInWithPassword(
                    email: e,
                    password: _password.text,
                  );
                  _password.clear();
                  await c.refresh();
                },
              ),
              const SizedBox(height: 14),
              const Wrap(
                spacing: 8,
                runSpacing: 4,
                alignment: WrapAlignment.spaceBetween,
                children: [
                  Text(
                    'Rate-limited login protection active',
                    style: TextStyle(color: Color(0xFF7B9488), fontSize: 11.5),
                  ),
                  Text(
                    'Web Desktop Console Only',
                    style: TextStyle(color: Color(0xFF7B9488), fontSize: 11.5),
                  ),
                ],
              ),
            ],
          ),
        ),
      );
    }

    if (c.error != null) {
      return _heroShell(
        context,
        rightCard: Container(
          padding: const EdgeInsets.all(24),
          decoration: BoxDecoration(
            color: const Color(0xFF101C17),
            borderRadius: BorderRadius.circular(22),
            border: Border.all(color: const Color(0xFF21372D)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'Session error',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 10),
              Info(c.error!, warning: true),
              const SizedBox(height: 14),
              TaskButton(
                label: 'Reload administrator session',
                task: (_) async => c.refresh(),
              ),
              const SizedBox(height: 8),
              OutlinedButton(
                onPressed: () => c.logout(),
                child: const Text('Sign out'),
              ),
            ],
          ),
        ),
      );
    }

    if (c.profile.isEmpty) {
      return const Scaffold(
        backgroundColor: Color(0xFF0A1410),
        body: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              CircularProgressIndicator(color: PncPalette.emerald),
              SizedBox(height: 14),
              Text(
                'Verifying administrator privileges…',
                style: TextStyle(color: Color(0xFF9EB3A8)),
              ),
            ],
          ),
        ),
      );
    }

    // Non-admin accounts are denied access on the web Admin Console.
    if (!c.administrator) {
      return _heroShell(
        context,
        rightCard: Container(
          padding: const EdgeInsets.all(24),
          decoration: BoxDecoration(
            color: const Color(0xFF101C17),
            borderRadius: BorderRadius.circular(22),
            border: Border.all(color: PncPalette.redInk.withValues(alpha: 0.5)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Row(
                children: [
                  Icon(Icons.lock_outline_rounded, color: Color(0xFFF87171)),
                  SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Administrator role required',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 19,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              const Text(
                'This desktop web workspace is restricted to role-assigned Park N\' Charge administrators. Consumer and Provider accounts should use the Park N\' Charge Android app.',
                style: TextStyle(color: Color(0xFF9EB3A8), height: 1.45),
              ),
              const SizedBox(height: 18),
              TaskButton(
                key: const ValueKey('admin-web-denied-signout'),
                label: 'Sign out',
                destructive: true,
                task: (_) async => c.logout(),
              ),
            ],
          ),
        ),
      );
    }

    // Authorised admin -> Step 2 of 2 MFA Gate -> Full 8-screen Operations Console
    return const Scaffold(
      body: AdminGate(child: AdminConsole()),
    );
  }
}

class _AdminAuthHero extends StatelessWidget {
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: PncPalette.emerald,
              borderRadius: BorderRadius.circular(13),
            ),
            child: const Icon(
              Icons.bolt_rounded,
              color: Color(0xFF042214),
              size: 26,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                RichText(
                  text: const TextSpan(
                    style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w800,
                      color: Colors.white,
                    ),
                    children: [
                      TextSpan(text: 'Park '),
                      TextSpan(
                        text: "N' ",
                        style: TextStyle(color: PncPalette.emerald),
                      ),
                      TextSpan(text: 'Charge'),
                    ],
                  ),
                ),
                const Text(
                  'Administrator Operations Console · Lahore pilot · Staging',
                  style: TextStyle(color: Color(0xFF8AA297), fontSize: 12),
                ),
              ],
            ),
          ),
        ],
      ),
      const SizedBox(height: 28),
      const Text(
        'Authorised governance for verification, moderation & case resolution.',
        style: TextStyle(
          color: Colors.white,
          fontSize: 28,
          fontWeight: FontWeight.w800,
          height: 1.18,
          letterSpacing: -0.6,
        ),
      ),
      const SizedBox(height: 14),
      const Text(
        'Restricted to role-assigned administrators. Every verification, listing approval, moderation action, and payment confirmation case decision is recorded in the append-only audit log.',
        style: TextStyle(
          color: Color(0xFF9EB3A8),
          fontSize: 14,
          height: 1.5,
        ),
      ),
      const SizedBox(height: 22),
      LayoutBuilder(
        builder: (context, box) {
          final cols = box.maxWidth >= 420 ? 2 : 1;
          final tileW = (box.maxWidth - 12 * (cols - 1)) / cols;
          Widget card(String title, String body, Color accent) => Container(
            width: tileW,
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: const Color(0xFF101C17),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: const Color(0xFF1F332A)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    color: accent,
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 5),
                Text(
                  body,
                  style: const TextStyle(
                    color: Color(0xFF9EB3A8),
                    fontSize: 12,
                    height: 1.4,
                  ),
                ),
              ],
            ),
          );
          return Wrap(
            spacing: 12,
            runSpacing: 12,
            children: [
              card(
                'MFA Enforced',
                '6-digit authenticator code required on every admin sign-in',
                PncPalette.emeraldBright,
              ),
              card(
                'Server-Side RBAC',
                'Admin privileges verified by backend on every action',
                PncPalette.emeraldBright,
              ),
              card(
                'Desktop Workspace',
                'Chrome, Edge & Firefox desktop (1024–1920 px)',
                const Color(0xFF60A5FA),
              ),
              card(
                'Lahore pilot · Staging',
                'Defence build · Isolated staging database & keys',
                const Color(0xFFFBBF24),
              ),
            ],
          );
        },
      ),
    ],
  );
}

/// Page 1 / 8 — Admin Auth & MFA:
/// Authorised desktop/responsive MFA verification screen matching the
/// Administrator Operations Console PDF (Page 1/8).
class AdminGate extends StatefulWidget {
  final Widget child;
  const AdminGate({super.key, required this.child});
  @override
  State<AdminGate> createState() => _AdminGateState();
}

class _AdminGateState extends State<AdminGate> {
  final code = TextEditingController();
  String? factor, secret;
  List<Json> factors = [];
  bool loaded = false;
  Timer? _tick;
  int _secondsLeft = 30 - (DateTime.now().second % 30);

  @override
  void initState() {
    super.initState();
    _tick = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      setState(() => _secondsLeft = 30 - (DateTime.now().second % 30));
    });
  }

  @override
  void dispose() {
    _tick?.cancel();
    code.dispose();
    super.dispose();
  }

  Widget _brandMark() => Container(
    width: 44,
    height: 44,
    decoration: BoxDecoration(
      color: PncPalette.emerald,
      borderRadius: BorderRadius.circular(13),
    ),
    child: const Icon(
      Icons.bolt_rounded,
      color: Color(0xFF042214),
      size: 26,
    ),
  );

  Widget _featureCard(
    BuildContext context, {
    required String title,
    required String body,
    required Color accentColor,
  }) => Container(
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(
      color: const Color(0xFF101C17),
      borderRadius: BorderRadius.circular(14),
      border: Border.all(color: const Color(0xFF1F332A)),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: TextStyle(
            color: accentColor,
            fontSize: 13,
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: 5),
        Text(
          body,
          style: const TextStyle(
            color: Color(0xFF9EB3A8),
            fontSize: 12,
            height: 1.4,
          ),
        ),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    final c = AppScope.of(context);
    final auth = c.api.client.auth;
    final assurance = auth.mfa.getAuthenticatorAssuranceLevel();
    if ('${assurance.currentLevel}'.split('.').last == 'aal2') {
      return widget.child;
    }
    final email = auth.currentUser?.email ?? '${c.profile['display_name'] ?? 'admin@parkncharge.pk'}';
    final digits = code.text.padRight(6, ' ').substring(0, 6);

    final heroPanel = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            _brandMark(),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  RichText(
                    text: const TextSpan(
                      style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                        color: Colors.white,
                      ),
                      children: [
                        TextSpan(text: 'Park '),
                        TextSpan(
                          text: "N' ",
                          style: TextStyle(color: PncPalette.emerald),
                        ),
                        TextSpan(text: 'Charge'),
                      ],
                    ),
                  ),
                  const Text(
                    'Administrator Operations Console · Lahore pilot · Staging',
                    style: TextStyle(color: Color(0xFF8AA297), fontSize: 12),
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 28),
        const Text(
          'Authorised governance for verification, moderation & case resolution.',
          style: TextStyle(
            color: Colors.white,
            fontSize: 28,
            fontWeight: FontWeight.w800,
            height: 1.18,
            letterSpacing: -0.6,
          ),
        ),
        const SizedBox(height: 14),
        const Text(
          'Restricted to role-assigned administrators. Every verification, listing approval, moderation action, and payment confirmation case decision is recorded in the append-only audit log.',
          style: TextStyle(
            color: Color(0xFF9EB3A8),
            fontSize: 14,
            height: 1.5,
          ),
        ),
        const SizedBox(height: 22),
        LayoutBuilder(
          builder: (context, box) {
            final cols = box.maxWidth >= 420 ? 2 : 1;
            final tileW = (box.maxWidth - 12 * (cols - 1)) / cols;
            return Wrap(
              spacing: 12,
              runSpacing: 12,
              children: [
                SizedBox(
                  width: tileW,
                  child: _featureCard(
                    context,
                    title: 'MFA Enforced',
                    body: '6-digit authenticator code required on every admin sign-in',
                    accentColor: PncPalette.emeraldBright,
                  ),
                ),
                SizedBox(
                  width: tileW,
                  child: _featureCard(
                    context,
                    title: 'Server-Side RBAC',
                    body: 'Admin privileges verified by backend on every action',
                    accentColor: PncPalette.emeraldBright,
                  ),
                ),
                SizedBox(
                  width: tileW,
                  child: _featureCard(
                    context,
                    title: 'Desktop Workspace',
                    body: 'Chrome, Edge & Firefox desktop (1024–1920 px)',
                    accentColor: const Color(0xFF60A5FA),
                  ),
                ),
                SizedBox(
                  width: tileW,
                  child: _featureCard(
                    context,
                    title: 'Lahore pilot · Staging',
                    body: 'Defence build · Isolated staging database & keys',
                    accentColor: const Color(0xFFFBBF24),
                  ),
                ),
              ],
            );
          },
        ),
      ],
    );

    final mfaCard = Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: const Color(0xFF101C17),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: const Color(0xFF21372D)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 6,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              const Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Administrator Sign-In',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 20,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  SizedBox(height: 2),
                  Text(
                    'Step 2 of 2 · Authenticator Verification',
                    style: TextStyle(color: Color(0xFF8AA297), fontSize: 12.5),
                  ),
                ],
              ),
              const PncBadgePill('Staging', tone: PncTone.amber),
            ],
          ),
          const SizedBox(height: 18),
          const Text(
            'Admin account',
            style: TextStyle(color: Color(0xFF8AA297), fontSize: 12),
          ),
          const SizedBox(height: 6),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(
              color: const Color(0xFF0A1410),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: const Color(0xFF20352B)),
            ),
            child: Wrap(
              spacing: 8,
              runSpacing: 4,
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  email,
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w600,
                    fontSize: 13.5,
                  ),
                ),
                const Text(
                  'Password verified ✓',
                  style: TextStyle(
                    color: PncPalette.emeraldBright,
                    fontWeight: FontWeight.w700,
                    fontSize: 12,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          if (!loaded)
            TaskButton(
              label: 'Load my authenticators',
              task: (_) async {
                final result = await auth.mfa.listFactors();
                if (mounted) {
                  setState(() {
                    factors = result.totp
                        .map(
                          (f) => {
                            'id': f.id,
                            'name': f.friendlyName ?? 'Authenticator',
                          },
                        )
                        .toList();
                    factor = factors.isEmpty ? null : '${factors.first['id']}';
                    loaded = true;
                  });
                }
              },
            ),
          if (loaded && factors.isEmpty && secret == null)
            TaskButton(
              label: 'Set up an authenticator',
              task: (_) async {
                final result = await auth.mfa.enroll(
                  factorType: FactorType.totp,
                  friendlyName: 'Park N Charge administrator',
                );
                final totp = result.totp;
                if (totp == null) {
                  throw const FormatException(
                    'Authenticator enrolment did not return a TOTP secret. Try again.',
                  );
                }
                if (mounted) {
                  setState(() {
                    factor = result.id;
                    secret = totp.secret;
                  });
                }
              },
            ),
          if (factors.isNotEmpty) ...[
            DropdownButtonFormField<String>(
              initialValue: factor,
              dropdownColor: const Color(0xFF101C17),
              style: const TextStyle(color: Colors.white),
              decoration: const InputDecoration(
                labelText: 'Authenticator',
                labelStyle: TextStyle(color: Color(0xFF9EB3A8)),
              ),
              items: factors
                  .map(
                    (f) => DropdownMenuItem(
                      value: '${f['id']}',
                      child: Text('${f['name']}'),
                    ),
                  )
                  .toList(),
              onChanged: (v) => factor = v,
            ),
            const SizedBox(height: 14),
          ],
          if (secret != null) ...[
            const Info(
              'Add a time-based authenticator entry using this secret. Keep it private. The secret disappears after successful verification.',
            ),
            const SizedBox(height: 8),
            SelectableText(
              secret!,
              style: const TextStyle(
                color: PncPalette.emeraldBright,
                fontFamily: 'monospace',
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 14),
          ],
          if (factor != null) ...[
            Wrap(
              spacing: 8,
              runSpacing: 4,
              alignment: WrapAlignment.spaceBetween,
              children: [
                const Text(
                  'Enter 6-digit authenticator code',
                  style: TextStyle(color: Color(0xFF9EB3A8), fontSize: 12.5),
                ),
                Text(
                  'Expires in ${_secondsLeft}s',
                  style: const TextStyle(
                    color: PncPalette.emeraldBright,
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                for (var i = 0; i < 6; i++) ...[
                  Expanded(
                    child: Container(
                      height: 48,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: const Color(0xFF0A1410),
                        borderRadius: BorderRadius.circular(11),
                        border: Border.all(
                          color: digits[i] != ' '
                              ? PncPalette.emerald
                              : const Color(0xFF243B30),
                          width: digits[i] != ' ' ? 1.5 : 1,
                        ),
                      ),
                      child: Text(
                        digits[i],
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 20,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ),
                  if (i < 5) const SizedBox(width: 8),
                ],
              ],
            ),
            const SizedBox(height: 12),
            TextField(
              controller: code,
              keyboardType: TextInputType.number,
              maxLength: 6,
              style: const TextStyle(color: Colors.white),
              onChanged: (_) => setState(() {}),
              decoration: const InputDecoration(
                labelText: 'Six-digit authenticator code',
                labelStyle: TextStyle(color: Color(0xFF9EB3A8)),
                counterStyle: TextStyle(color: Color(0xFF8AA297)),
              ),
            ),
            const SizedBox(height: 8),
            TaskButton(
              label: 'Verify MFA & open workspace',
              task: (_) async {
                if (!RegExp(r'^\d{6}$').hasMatch(code.text)) {
                  throw const FormatException('Enter a six-digit code.');
                }
                await auth.mfa.challengeAndVerify(
                  factorId: factor!,
                  code: code.text,
                );
                code.clear();
                secret = null;
                await c.refresh();
                if (mounted) setState(() {});
              },
            ),
          ],
          const SizedBox(height: 14),
          const Wrap(
            spacing: 8,
            runSpacing: 4,
            alignment: WrapAlignment.spaceBetween,
            children: [
              Text(
                'Rate-limited login protection active',
                style: TextStyle(color: Color(0xFF7B9488), fontSize: 11.5),
              ),
              Text(
                'Lahore pilot · Staging',
                style: TextStyle(color: Color(0xFF7B9488), fontSize: 11.5),
              ),
            ],
          ),
        ],
      ),
    );

    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF061710), Color(0xFF0A1410), Color(0xFF08110E)],
        ),
      ),
      child: SafeArea(
        child: LayoutBuilder(
          builder: (context, box) {
            final wide = box.maxWidth >= 860;
            return SingleChildScrollView(
              padding: EdgeInsets.all(wide ? 36 : 18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Align(
                    alignment: Alignment.centerRight,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFF101C17),
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(color: const Color(0xFF21372D)),
                      ),
                      child: const Text(
                        '1 / 8 · ADMIN AUTH & MFA',
                        style: TextStyle(
                          color: Color(0xFF9EB3A8),
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 0.5,
                        ),
                      ),
                    ),
                  ),
                  SizedBox(height: wide ? 28 : 16),
                  if (wide)
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        Expanded(flex: 6, child: heroPanel),
                        const SizedBox(width: 36),
                        Expanded(flex: 5, child: mfaCard),
                      ],
                    )
                  else ...[
                    heroPanel,
                    const SizedBox(height: 20),
                    mfaCard,
                  ],
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}

/// Full 8-screen Administrator Operations Console matching the Admin PDF
/// (Pages 2–8) with persistent desktop sidebar rail and responsive mobile layout.
class AdminConsole extends StatefulWidget {
  final VoidCallback? onOpenMenu;
  final AdminSection initialSection;

  const AdminConsole({
    super.key,
    this.onOpenMenu,
    this.initialSection = AdminSection.priorityQueues,
  });

  @override
  State<AdminConsole> createState() => _AdminConsoleState();
}

class _AdminConsoleState extends State<AdminConsole> {
  late AdminSection _section;
  String? _selectedId;

  @override
  void initState() {
    super.initState();
    _section = widget.initialSection;
  }

  void _navigate(AdminSection next, {String? selectId}) {
    setState(() {
      _section = next;
      _selectedId = selectId;
    });
  }

  @override
  Widget build(BuildContext context) {
    final c = AppScope.of(context);
    final t = Theme.of(context);
    final dark = t.brightness == Brightness.dark;
    final accent = PncAccentTheme.of(context);

    return QueryView(
      action: 'admin_dashboard',
      builder: (context, value) {
        final d = object(value);
        final providers = whole(d['providers']);
        final listings = whole(d['listings']);
        final appeals = whole(d['appeals']);
        final cases = whole(d['cases']);
        final disagreements = whole(d['payment_disagreements']);
        final totalPriority =
            providers + listings + appeals + cases + disagreements;

        final navItems = <(AdminSection, String, int?, bool)>[
          (AdminSection.priorityQueues, 'Priority Queues', totalPriority, false),
          (AdminSection.providerKyc, 'Provider KYC', providers, false),
          (AdminSection.listingReviews, 'Listing Reviews', listings, false),
          (AdminSection.appealsStrikes, 'Appeals & Strikes', appeals, false),
          (AdminSection.reportsModeration, 'Reports & Moderation', cases, false),
          (
            AdminSection.paymentConfirmations,
            'Payment Confirmations',
            disagreements,
            true,
          ),
          (AdminSection.policies, 'Policies (v1.0)', null, false),
          (AdminSection.auditExports, 'Audit & Exports', null, false),
        ];

        final activeContent = switch (_section) {
          AdminSection.priorityQueues => AdminPriorityQueuesView(
            dashboard: d,
            onNavigate: _navigate,
          ),
          AdminSection.providerKyc => AdminProviderKycView(
            initialId: _selectedId,
          ),
          AdminSection.listingReviews => AdminListingReviewsView(
            initialId: _selectedId,
          ),
          AdminSection.appealsStrikes => AdminAppealsView(
            initialId: _selectedId,
          ),
          AdminSection.reportsModeration => AdminModerationView(
            dashboard: d,
            initialId: _selectedId,
            onNavigate: _navigate,
          ),
          AdminSection.paymentConfirmations => AdminPaymentConfirmationsView(
            dashboard: d,
            initialId: _selectedId,
          ),
          AdminSection.policies => const PolicyPage(embedded: true),
          AdminSection.auditExports => AdminAuditMetricsView(dashboard: d),
        };

        final adminLabel =
            '${c.profile['display_name'] ?? 'Admin #${identifier(c.userId)}'}';

        Widget buildSidebar({bool inDrawer = false}) => Container(
          width: 248,
          decoration: BoxDecoration(
            color: dark ? const Color(0xFF0A1210) : Colors.white,
            border: inDrawer
                ? null
                : Border(right: BorderSide(color: accent.hairline)),
          ),
          child: SafeArea(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 14),
                  child: Row(
                    children: [
                      Container(
                        width: 34,
                        height: 34,
                        decoration: BoxDecoration(
                          color: PncPalette.emerald,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: const Icon(
                          Icons.bolt_rounded,
                          color: Color(0xFF042214),
                          size: 20,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            RichText(
                              text: TextSpan(
                                style: t.textTheme.titleSmall?.copyWith(
                                  fontWeight: FontWeight.w800,
                                ),
                                children: const [
                                  TextSpan(text: 'Park '),
                                  TextSpan(
                                    text: "N' ",
                                    style: TextStyle(color: PncPalette.emerald),
                                  ),
                                  TextSpan(text: 'Charge'),
                                ],
                              ),
                            ),
                            Text(
                              'Admin Console',
                              style: t.textTheme.labelSmall,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                Divider(height: 1, color: accent.hairline),
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 10,
                    ),
                    children: [
                      for (final (sec, title, count, urgent) in navItems)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 4),
                          child: _AdminSidebarTile(
                            title: title,
                            count: count,
                            urgent: urgent,
                            selected: _section == sec,
                            onTap: () {
                              _navigate(sec);
                              if (inDrawer) Navigator.of(context).pop();
                            },
                          ),
                        ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.all(12),
                  child: Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: accent.groupedSurface,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: accent.hairline),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    adminLabel,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: t.textTheme.labelLarge?.copyWith(
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                  Text(
                                    'Lahore pilot · Staging',
                                    style: t.textTheme.labelSmall,
                                  ),
                                ],
                              ),
                            ),
                            IconButton(
                              tooltip: dark ? 'Switch to light theme' : 'Switch to dark theme',
                              icon: Icon(
                                dark
                                    ? Icons.light_mode_outlined
                                    : Icons.dark_mode_outlined,
                                size: 18,
                              ),
                              onPressed: () =>
                                  c.selectTheme(dark ? 'light' : 'dark'),
                            ),
                            IconButton(
                              tooltip: 'Sign out',
                              icon: const Icon(Icons.logout_rounded, size: 18),
                              onPressed: () => c.logout(),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        );

        return LayoutBuilder(
          builder: (context, box) {
            final desktop = box.maxWidth >= 900;
            if (desktop) {
              return Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  buildSidebar(),
                  Expanded(child: activeContent),
                ],
              );
            }
            return SafeArea(
              child: Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 8, 12, 6),
                    child: Row(
                      children: [
                        Container(
                          width: 30,
                          height: 30,
                          decoration: BoxDecoration(
                            color: PncPalette.emerald,
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: const Icon(
                            Icons.bolt_rounded,
                            color: Color(0xFF042214),
                            size: 18,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'Admin Console',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: t.textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                        IconButton(
                          tooltip: dark ? 'Light theme' : 'Dark theme',
                          icon: Icon(
                            dark
                                ? Icons.light_mode_outlined
                                : Icons.dark_mode_outlined,
                            size: 20,
                          ),
                          onPressed: () =>
                              c.selectTheme(dark ? 'light' : 'dark'),
                        ),
                        IconButton(
                          tooltip: 'Sign out',
                          icon: const Icon(Icons.logout_rounded, size: 20),
                          onPressed: () => c.logout(),
                        ),
                      ],
                    ),
                  ),
                  SizedBox(
                    height: 44,
                    child: ListView(
                      scrollDirection: Axis.horizontal,
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      children: [
                        for (final (sec, title, count, urgent) in navItems)
                          Padding(
                            padding: const EdgeInsets.only(right: 6),
                            child: ChoiceChip(
                              selected: _section == sec,
                              label: Text(
                                count != null && count > 0
                                    ? '$title ($count)'
                                    : title,
                                style: TextStyle(
                                  fontWeight: FontWeight.w700,
                                  color: urgent && (count ?? 0) > 0 && _section != sec
                                      ? PncPalette.redInk
                                      : null,
                                ),
                              ),
                              onSelected: (_) => _navigate(sec),
                            ),
                          ),
                      ],
                    ),
                  ),
                  Divider(height: 1, color: accent.hairline),
                  Expanded(child: activeContent),
                ],
              ),
            );
          },
        );
      },
    );
  }
}

class _AdminSidebarTile extends StatelessWidget {
  final String title;
  final int? count;
  final bool urgent;
  final bool selected;
  final VoidCallback onTap;

  const _AdminSidebarTile({
    required this.title,
    required this.count,
    required this.urgent,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final dark = t.brightness == Brightness.dark;
    final bg = selected
        ? (dark ? PncPalette.emeraldSoftDark : PncPalette.ink)
        : Colors.transparent;
    final fg = selected
        ? (dark ? PncPalette.emeraldBright : Colors.white)
        : t.colorScheme.onSurface;
    final badgeBg = urgent && (count ?? 0) > 0
        ? const Color(0xFFEF4444)
        : selected
            ? PncPalette.emerald
            : PncAccentTheme.of(context).groupedSurface;
    final badgeFg = urgent && (count ?? 0) > 0
        ? Colors.white
        : selected
            ? const Color(0xFF042214)
            : t.colorScheme.onSurfaceVariant;

    return Material(
      color: bg,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: t.textTheme.bodyMedium?.copyWith(
                    color: fg,
                    fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                  ),
                ),
              ),
              if (count != null)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: badgeBg,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    '$count',
                    style: TextStyle(
                      color: badgeFg,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w800,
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

/// Public AdminDashboard entry point (mounts the full 8-screen AdminConsole).
class AdminDashboard extends StatelessWidget {
  const AdminDashboard({super.key});
  @override
  Widget build(BuildContext context) => const AdminConsole();
}

class AdminQueues extends StatelessWidget {
  const AdminQueues({super.key});
  @override
  Widget build(BuildContext context) => PageBody(
    children: [
      const PageHeading(
        'Review queues',
        subtitle:
            'Open a queue to inspect its records and supporting evidence.',
      ),
      for (final entry in const {
        'providers': 'Provider verification',
        'listings': 'Listing reviews',
        'appeals': 'Cancellation appeals',
        'payments': 'Payments and reconciliation',
        'restrictions': 'Account restrictions',
        'users': 'Account search',
        'data_requests': 'Privacy requests',
        'audit': 'Audit history',
      }.entries)
        OutlinedButton.icon(
          icon: const Icon(Icons.chevron_right),
          label: Text(entry.value),
          onPressed: () => openPage<void>(context, AdminList(kind: entry.key)),
        ),
    ],
  );
}

class AdminList extends StatefulWidget {
  final String kind;
  const AdminList({super.key, required this.kind});
  @override
  State<AdminList> createState() => _AdminListState();
}

class _AdminListState extends State<AdminList> {
  final search = TextEditingController();
  String status = 'all', term = '';
  @override
  void dispose() {
    search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final k = widget.kind;
    final statuses = switch (k) {
      'providers' => [
        'all',
        'pending',
        'approved',
        'changes_requested',
        'rejected',
        'suspended',
      ],
      'listings' => [
        'all',
        'pending',
        'approved',
        'draft',
        'changes_requested',
        'rejected',
      ],
      'appeals' => ['all', 'pending', 'approved', 'rejected'],
      'cases' => ['all', 'open', 'investigating', 'resolved', 'dismissed'],
      'payments' => [
        'all',
        'initiated',
        'pending',
        'unknown',
        'failed',
        'paid',
        'reversed',
      ],
      _ => ['all'],
    };
    return Scaffold(
      appBar: AppBar(title: Text(label(k))),
      body: Column(
        children: [
          if (statuses.length > 1)
            Padding(
              padding: const EdgeInsets.all(16),
              child: DropdownButtonFormField<String>(
                initialValue: status,
                decoration: const InputDecoration(labelText: 'Status'),
                items: statuses
                    .map(
                      (s) =>
                          DropdownMenuItem(value: s, child: Text(stateText(s))),
                    )
                    .toList(),
                onChanged: (v) => setState(() => status = v!),
              ),
            ),
          if (['users', 'audit'].contains(k))
            Padding(
              padding: const EdgeInsets.all(16),
              child: TextField(
                controller: search,
                decoration: InputDecoration(
                  labelText: k == 'users' ? 'Name' : 'Audit action',
                  suffixIcon: IconButton(
                    tooltip: 'Search',
                    icon: const Icon(Icons.search),
                    onPressed: () => setState(() => term = search.text.trim()),
                  ),
                ),
                onSubmitted: (v) => setState(() => term = v.trim()),
              ),
            ),
          Expanded(
            child: PagedRecords(
              action: 'admin_$k',
              data: {
                'status': status,
                if (k == 'users') 'name': term,
                if (k == 'audit') 'action': term,
              },
              tile: (context, r) => Card(
                child: ListTile(
                  title: Text(
                    '${r['legal_name'] ?? r['title'] ?? r['category'] ?? r['display_name'] ?? r['reference'] ?? r['action'] ?? label(r['kind'] ?? r['reason'] ?? 'Appeal')}',
                  ),
                  subtitle: Text(
                    '${stateText('${r['status'] ?? r['account_state'] ?? (r['active'] == true ? 'active' : 'recorded')}')} · ${identifier(r['id'])}\n${dateTimeText(r['created_at'])}',
                  ),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () =>
                      openPage<void>(context, AdminDetail(kind: k, record: r)),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class AdminDetail extends StatelessWidget {
  final String kind;
  final Json record;
  const AdminDetail({super.key, required this.kind, required this.record});
  @override
  Widget build(BuildContext context) {
    final action = switch (kind) {
      'providers' => 'admin_provider',
      'listings' => 'admin_listing',
      'appeals' => 'admin_appeal',
      'cases' => 'admin_case',
      'payments' => 'admin_payment',
      _ => null,
    };
    return Scaffold(
      appBar: AppBar(title: Text('${label(kind)} ${identifier(record['id'])}')),
      body: action == null
          ? detail(context, record)
          : QueryView(
              action: action,
              data: {
                'id': record['id'],
                'purpose':
                    'Review the assigned $kind record and supporting evidence.',
              },
              builder: (context, r) => detail(context, object(r)),
            ),
    );
  }

  Widget detail(BuildContext context, Json r) {
    final c = AppScope.of(context);
    final id = '${r['id']}';
    final widgets = <Widget>[
      StatusPill(
        r['status'] ??
            r['account_state'] ??
            (r['active'] == true ? 'active' : 'recorded'),
      ),
    ];
    if (kind == 'providers') {
      widgets.addAll([
        Facts({
          'Legal name': r['legal_name'],
          'Identity document': r['identity_number'],
          'Permission': r['permission_description'],
          'Revision': r['revision'],
          'Previous feedback': r['feedback'],
        }),
        EvidencePanel(
          type: 'provider',
          id: id,
          files: records(r['files']),
          editable: false,
          purpose:
              'Verify identity and ownership for this provider application.',
        ),
        for (final h in records(r['revisions']))
          Card(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Facts({
                'Historical version': h['revision'],
                'Legal name': object(h['snapshot'])['legal_name'],
                'Identity number': object(h['snapshot'])['identity_number'],
                'Permission': object(h['snapshot'])['permission_description'],
                'Feedback': object(h['snapshot'])['feedback'],
              }),
            ),
          ),
        if (['pending', 'suspended'].contains(r['status']))
          ...decisionButtons(context, 'provider_decision', id),
      ]);
    }
    if (kind == 'listings') {
      widgets.addAll([
        Facts({
          'Title': r['title'],
          'Description': r['description'],
          'Address': r['address'],
          'Service': label(r['service_type']),
          'Price': '${money(r['rate_minor'])} / ${r['unit_minutes']} minutes',
          'Coordinates': '${r['latitude']}, ${r['longitude']}',
          'Vehicle categories': (r['vehicle_types'] as List? ?? []).join(', '),
          'Access': r['access_instructions'],
          'Feedback': r['feedback'],
        }),
        for (final s in records(r['resources']))
          Facts({
            'Resource': s['label'],
            'Kind': s['kind'],
            'Capacity': s['capacity'],
            'Connector': s['connector'],
            'Power': s['power_kw'],
          }),
        EvidencePanel(
          type: 'listing',
          id: id,
          files: records(r['files']),
          editable: false,
          purpose: 'Inspect resource photos for listing approval.',
        ),
        if (r['status'] == 'pending')
          ...decisionButtons(context, 'listing_decision', id),
      ]);
    }
    if (kind == 'appeals') {
      widgets.addAll([
        Facts({
          'Explanation': r['explanation'],
          'Restriction': object(r['restriction'])['explanation'],
          'Decision': r['decision_reason'],
        }),
        EvidencePanel(
          type: 'appeal',
          id: id,
          files: records(r['files']),
          editable: false,
          purpose: 'Review evidence for a cancellation appeal.',
        ),
        if (r['status'] == 'pending')
          ...decisionButtons(context, 'appeal_decision', id, changes: false),
      ]);
    }
    if (kind == 'cases') {
      widgets.addAll([
        Facts({
          'Category': r['category'],
          'Report': r['explanation'],
          'Record type': r['entity_type'],
          'Record': identifier(r['entity_id']),
          'Resolution': r['resolution'],
        }),
        EvidencePanel(
          type: 'case',
          id: id,
          files: records(r['files']),
          editable: false,
          purpose: 'Review evidence supplied with this reported case.',
        ),
        if (object(r['reported_message']).isNotEmpty)
          Facts({'Reported message': object(r['reported_message'])['body']}),
        if (object(r['review']).isNotEmpty)
          Facts({
            'Rating': object(r['review'])['rating'],
            'Reported review': object(r['review'])['body'],
          }),
        if (object(r['booking']).isNotEmpty)
          Facts({
            'Booking state': object(r['booking'])['status'],
            'Price': money(object(r['booking'])['amount_minor']),
            'Consumer': object(r['booking'])['consumer_name'],
            'Provider': object(r['booking'])['provider_name'],
          }),
        if (records(r['chat_evidence']).isNotEmpty)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'Retained booking chat evidence (audited)',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 10),
                  for (final msg in records(r['chat_evidence']))
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Facts({
                            '${msg['sender_name'] ?? 'Participant'} · ${dateTimeText(msg['created_at'])}':
                                msg['body'],
                          }),
                          if (r['entity_type'] == 'conversation' &&
                              msg['id'] != null)
                            Align(
                              alignment: Alignment.centerRight,
                              child: TextButton(
                                onPressed: () => runCommand(
                                  context,
                                  'moderate_content',
                                  {
                                    'id': msg['id'],
                                    'case_id': id,
                                    'hidden': msg['hidden'] != true,
                                  },
                                  reasonTitle: msg['hidden'] == true
                                      ? 'Restore message'
                                      : 'Hide message',
                                ),
                                child: Text(
                                  msg['hidden'] == true
                                      ? 'Restore message'
                                      : 'Hide message',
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
        if (r['entity_type'] == 'completion' &&
            object(r['booking'])['status'] == 'completion_pending') ...[
          FilledButton(
            onPressed: () => runCommand(
              context,
              'case_decision',
              {
                'id': id,
                'status': 'resolved',
                'booking_disposition': 'complete',
              },
              reasonTitle: 'Resolve & complete booking',
              detail:
                  'Closes this dispute, marks the booking completed, and opens direct payment confirmations.',
            ),
            child: const Text('Resolve dispute & complete booking'),
          ),
          OutlinedButton(
            onPressed: () => runCommand(
              context,
              'case_decision',
              {
                'id': id,
                'status': 'resolved',
                'booking_disposition': 'cancel',
              },
              reasonTitle: 'Resolve & cancel booking',
              detail:
                  'Closes this dispute and cancels the booking without a consumer strike.',
            ),
            child: const Text('Resolve dispute & cancel booking'),
          ),
        ],
        if (r['entity_type'] == 'booking' &&
            object(r['booking'])['strike_applied'] == true)
          OutlinedButton(
            onPressed: () => runCommand(context, 'exempt_cancellation', {
              'id': r['entity_id'],
            }, reasonTitle: 'Approve emergency exemption'),
            child: const Text('Approve qualifying cancellation exemption'),
          ),
        if (['review', 'message'].contains(r['entity_type'])) ...[
          OutlinedButton(
            onPressed: () => runCommand(context, 'moderate_content', {
              'id': r['entity_id'],
              'case_id': id,
              'hidden': true,
            }, reasonTitle: 'Restrict reported content'),
            child: const Text('Hide reported content'),
          ),
          OutlinedButton(
            onPressed: () => runCommand(context, 'moderate_content', {
              'id': r['entity_id'],
              'case_id': id,
              'hidden': false,
            }, reasonTitle: 'Restore reported content'),
            child: const Text('Restore reported content'),
          ),
        ],
        for (final status in (r['entity_type'] == 'completion' &&
                object(r['booking'])['status'] == 'completion_pending')
            ? ['investigating']
            : ['investigating', 'resolved', 'dismissed'])
          OutlinedButton(
            onPressed: () => runCommand(context, 'case_decision', {
              'id': id,
              'status': status,
            }, reasonTitle: 'Mark case $status'),
            child: Text('Mark $status'),
          ),
        for (final e in records(r['events']))
          ListTile(
            title: Text(label(e['action'])),
            subtitle: Text('${e['note']}\n${dateTimeText(e['created_at'])}'),
          ),
      ]);
    }
    if (kind == 'payments') {
      widgets.addAll([
        Facts({
          'Gateway': r['provider'],
          'Reference': r['reference'],
          'Amount': money(r['amount_minor']),
          'Environment': r['environment'],
          'Bank transaction': r['gateway_transaction_id'],
          'Obligation state': object(r['obligation'])['status'],
          'Refund state': r['refund_state'],
        }),
        TaskButton(
          label: 'Reconcile with payment gateway',
          task: (_) async {
            final result = await c.api.edge('payments', {
              'action': 'admin_reconcile',
              'attempt_id': id,
            });
            c.changed();
            c.tell(stateText('${result['status']}'));
          },
        ),
        if (r['status'] == 'paid')
          TaskButton(
            label: 'Request verified refund',
            destructive: true,
            task: (requestId) async {
              final reason = await reasonDialog(
                context,
                'Request a gateway refund',
                explanation: 'The original ledger entry remains. Earnings reverse only after gateway verification.',
              );
              if (reason == null) return;
              final result = await c.api.edge('payments', {
                'action': 'refund',
                'attempt_id': id,
                'reason': reason,
                'request_id': requestId,
              });
              c.changed();
              c.tell(stateText('${result['status']}'));
            },
          ),
      ]);
    }
    if (kind == 'restrictions') {
      widgets.addAll([
        Facts({
          'Account': r['display_name'],
          'Reason': r['reason'],
          'Explanation': r['explanation'],
          'Issued': dateTimeText(r['created_at']),
        }),
        if (r['active'] == true &&
            ['suspension', 'provider_suspension'].contains(r['reason']))
          OutlinedButton(
            onPressed: () => runCommand(context, 'clear_suspension', {
              'id': id,
            }, reasonTitle: 'Reinstate account privilege'),
            child: const Text('Clear this suspension'),
          ),
      ]);
    }
    if (kind == 'users') {
      widgets.addAll([
        Facts({
          'Name': r['display_name'],
          'City': r['city'],
          'Account state': r['account_state'],
          'Consecutive strikes': r['consecutive_strikes'],
          'Approved provider': r['is_provider'],
        }),
        for (final type in ['suspension', 'provider_suspension'])
          OutlinedButton(
            onPressed: () => runCommand(context, 'suspend_user', {
              'user_id': id,
              'restriction_type': type,
            }, reasonTitle: 'Issue ${label(type)}'),
            child: Text('Issue ${label(type)}'),
          ),
        OutlinedButton(
          onPressed: () => openPage<void>(
            context,
            CommandForm(
              title: 'Approved settlement destination',
              action: 'set_payout_destination',
              extra: {'provider_id': id},
              fields: const [
                FieldSpec(
                  'recipient_reference',
                  'Merchant recipient reference',
                ),
                FieldSpec('reason', 'Verification reason', lines: 3),
              ],
              introduction: 'Use the recipient reference verified under the approved merchant arrangement. This does not initiate a transfer.',
            ),
          ),
          child: const Text('Configure verified payout destination'),
        ),
        OutlinedButton(
          onPressed: () =>
              openPage<void>(context, SettlementPage(providerId: id)),
          child: const Text('Reconcile actual settlement'),
        ),
      ]);
    }
    if (kind == 'data_requests') {
      widgets.addAll([
        Facts({
          'Request': r['kind'],
          'Account': identifier(r['user_id']),
          'Reason': r['reason'],
        }),
        for (final status in ['held', 'completed'])
          OutlinedButton(
            onPressed: () => runCommand(
              context,
              'data_request_decision',
              {'id': id, 'status': status},
              reasonTitle: 'Mark data request $status',
              detail: 'Document any retention basis and actual processing completed before recording this decision.',
            ),
            child: Text('Mark $status'),
          ),
      ]);
    }
    if (kind == 'audit')
      widgets.add(
        Facts({
          'Action': r['action'],
          'Actor': r['actor_id'],
          'Record type': r['entity_type'],
          'Record': r['entity_id'],
          'Timestamp': dateTimeText(r['created_at']),
          'Correlation': r['correlation_id'],
          'Recorded detail': r['detail'],
        }),
      );
    return PageBody(children: widgets);
  }
}

List<Widget> decisionButtons(
  BuildContext context,
  String action,
  String id, {
  bool changes = true,
}) => [
  for (final decision in [
    'approved',
    if (changes) 'changes_requested',
    'rejected',
  ])
    OutlinedButton(
      onPressed: () => runCommand(context, action, {
        'id': id,
        'decision': decision,
      }, reasonTitle: 'Record ${label(decision)} decision'),
      child: Text(switch (decision) {
        'approved' => 'Approve',
        'changes_requested' => 'Request changes',
        _ => 'Reject',
      }),
    ),
];

class AdminSettings extends StatelessWidget {
  const AdminSettings({super.key});
  @override
  Widget build(BuildContext context) => PageBody(
    children: [
      OutlinedButton(
        onPressed: () => openPage<void>(context, const PolicyPage()),
        child: const Text('Operational policy versions'),
      ),
      OutlinedButton(
        onPressed: () =>
            openPage<void>(context, const AdminList(kind: 'audit')),
        child: const Text('Audit history'),
      ),
      OutlinedButton(
        onPressed: () =>
            openPage<void>(context, const AdminList(kind: 'data_requests')),
        child: const Text('Data access and closure requests'),
      ),
      OutlinedButton(
        onPressed: () => openPage<void>(context, const MetricsPage()),
        child: const Text('Aggregate reports'),
      ),
      const Info(
        'Merchant secrets, environment changes, initial administrator provisioning and deployment settings remain server administration operations. They are never included in the Android application.',
      ),
    ],
  );
}

class PolicyPage extends StatelessWidget {
  final bool embedded;
  const PolicyPage({super.key, this.embedded = false});
  @override
  Widget build(BuildContext context) {
    final content = QueryView(
      action: 'admin_policies',
      builder: (context, value) {
        final policies = records(value);
        final latest = policies.isEmpty ? <String, dynamic>{} : policies.first;
        final initial = <String, dynamic>{
          'fee_basis_points': 0,
          'hold_minutes': 30,
          'holds_enabled': true,
          'reminder_minutes': 30,
          'turnaround_minutes': 0,
          'unpaid_blocks_new': false,
          'emergency_exemptions': true,
          'verification_retention_days': 90,
          'chat_retention_days': 180,
          'record_retention_days': 365,
          ...latest,
          'reason': '',
          'accept_policy': false,
          'cancellation_fine_pkr': policies.isEmpty
              ? '200'
              : (latest['cancellation_fine_minor'] == null
                    ? ''
                    : decimalInput(latest['cancellation_fine_minor'])),
        };
        return PageBody(
          children: [
            if (embedded)
              AdminHeaderBar(
                title: 'Operational Policies',
                subtitle:
                    'Versioned booking, retention, strike & direct-payment rules (immutable once approved)',
                pageBadge: 'POLICIES (v${latest['revision'] ?? 1})',
              ),
            const Info(
              'Approve a new policy version to update operational settings. Existing bookings and issued restrictions retain their accepted policy snapshot.',
            ),
            OutlinedButton(
              onPressed: () => openPage<void>(
                context,
                CommandForm(
                  title: 'Approve a new policy version',
                  action: 'save_policy',
                  button: 'Approve policy version',
                  fields: const [
                    FieldSpec(
                      'fee_basis_points',
                      'Provider fee · basis points',
                      numeric: true,
                      hint: '100 basis points = 1%; range 0–10000',
                    ),
                    FieldSpec(
                      'cancellation_fine_pkr',
                      'Cancellation fine · PKR',
                      requiredValue: false,
                      hint: 'Leave blank for no fine',
                    ),
                    FieldSpec(
                      'hold_minutes',
                      'Pending request expiry · minutes',
                      numeric: true,
                    ),
                    FieldSpec(
                      'holds_enabled',
                      'Hold capacity while awaiting provider',
                      toggle: true,
                    ),
                    FieldSpec(
                      'reminder_minutes',
                      'Reminder lead time · minutes',
                      numeric: true,
                    ),
                    FieldSpec(
                      'turnaround_minutes',
                      'Turnaround buffer · minutes',
                      numeric: true,
                    ),
                    FieldSpec(
                      'unpaid_blocks_new',
                      'Block new bookings for unpaid completed services',
                      toggle: true,
                    ),
                    FieldSpec(
                      'emergency_exemptions',
                      'Allow audited emergency exemptions',
                      toggle: true,
                    ),
                    FieldSpec(
                      'verification_retention_days',
                      'Superseded evidence retention · days',
                      numeric: true,
                    ),
                    FieldSpec(
                      'chat_retention_days',
                      'Chat retention · days',
                      numeric: true,
                    ),
                    FieldSpec(
                      'record_retention_days',
                      'Required record retention · days',
                      numeric: true,
                    ),
                    FieldSpec(
                      'effective_at_pkt',
                      'Effective date & time (PKT, optional)',
                      requiredValue: false,
                      hint:
                          'YYYY-MM-DD HH:MM (PKT) for future scheduling; blank = immediate',
                    ),
                    FieldSpec('reason', 'Approval rationale', lines: 4),
                    FieldSpec(
                      'accept_policy',
                      'I approve these explicit policy values',
                      toggle: true,
                    ),
                  ],
                  initial: initial,
                  transform: (data) {
                    final fine = data.remove('cancellation_fine_pkr');
                    data['cancellation_fine_minor'] = fine == null
                        ? null
                        : minorFromInput('$fine');
                    final rawEff = '${data.remove('effective_at_pkt') ?? ''}'.trim();
                    if (rawEff.isNotEmpty) {
                      final m = RegExp(
                        r'^(\d{4})-(\d{2})-(\d{2})[ T](\d{2}):(\d{2})$',
                      ).firstMatch(rawEff);
                      if (m == null) {
                        throw const FormatException(
                          'Enter Effective date & time as YYYY-MM-DD HH:MM (PKT).',
                        );
                      }
                      final utc = pickerToUtc(
                        DateTime(
                          int.parse(m.group(1)!),
                          int.parse(m.group(2)!),
                          int.parse(m.group(3)!),
                        ),
                        int.parse(m.group(4)!),
                        int.parse(m.group(5)!),
                      );
                      data['effective_at'] = utc.toIso8601String();
                    }
                    return data;
                  },
                ),
              ),
              child: const Text('Create and approve policy version'),
            ),
            for (final p in policies)
              () {
                final eff = DateTime.tryParse('${p['effective_at'] ?? ''}');
                final scheduled =
                    eff != null && eff.isAfter(DateTime.now().toUtc());
                return Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Facts({
                      'Version': p['revision'],
                      'Status': scheduled ? 'Scheduled (future)' : 'Effective',
                      'Effective': dateTimeText(p['effective_at']),
                      'Provider fee': '${number(p['fee_basis_points']) / 100}%',
                      'Cancellation fine': p['cancellation_fine_minor'] == null
                          ? 'None'
                          : money(p['cancellation_fine_minor']),
                      'Hold expiry': '${p['hold_minutes']} minutes',
                      'Capacity hold': p['holds_enabled'],
                      'Unpaid blocks bookings': p['unpaid_blocks_new'],
                      'Emergency exemptions': p['emergency_exemptions'],
                      'Turnaround': '${p['turnaround_minutes']} minutes',
                      'Reason': p['reason'],
                    }),
                  ),
                );
              }(),
          ],
        );
      },
    );
    return embedded
        ? content
        : Scaffold(
            appBar: AppBar(title: const Text('Operational policy')),
            body: content,
          );
  }
}

class MetricsPage extends StatefulWidget {
  const MetricsPage({super.key});
  @override
  State<MetricsPage> createState() => _MetricsPageState();
}

class _MetricsPageState extends State<MetricsPage> {
  DateTime start = DateTime.now().toUtc().subtract(const Duration(days: 30)),
      end = DateTime.now().toUtc();
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Aggregate operational reports')),
    body: QueryView(
      action: 'admin_metrics',
      data: {
        'starts_at': start.toIso8601String(),
        'ends_at': end.toIso8601String(),
      },
      builder: (context, value) {
        final m = object(value);
        return PageBody(
          children: [
            OutlinedButton.icon(
              icon: const Icon(Icons.date_range),
              label: const Text('Choose report date range'),
              onPressed: () async {
                final now = karachiNow();
                final range = await showDateRangePicker(
                  context: context,
                  firstDate: DateTime(2020),
                  lastDate: DateTime(now.year, now.month, now.day),
                  initialDateRange: DateTimeRange(
                    start: karachiDate(start.toIso8601String()),
                    end: karachiDate(end.toIso8601String()),
                  ),
                );
                if (range == null || !mounted || !context.mounted) return;
                if (range.duration.inDays > 365) {
                  AppScope.of(context)
                      .tell('Choose a reporting interval up to one year.');
                  return;
                }
                setState(() {
                  start = pickerToUtc(range.start, 0, 0);
                  end = pickerToUtc(
                    range.end.add(const Duration(days: 1)),
                    0,
                    0,
                  );
                });
              },
            ),
            const Info(
              'This report contains aggregate activity. Private chat and identity evidence are excluded.',
            ),
            Facts({
              'Period from': dateTimeText(m['starts_at']),
              'Period until': dateTimeText(m['ends_at']),
              'Confirmed direct payments (period)': money(
                m['confirmed_direct_minor'] ?? m['paid_service_minor'],
              ),
            }),
            Text(
              'Period bookings by status',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            Facts(object(m['bookings_by_status'])),
            Text(
              'Period direct-payment confirmations',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            Facts(object(m['direct_payments_by_status'])),
            Text(
              'New listings created in period',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            Facts(object(m['new_listings_by_type'])),
            Text(
              'Current approved listing inventory (all-time)',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            Facts(
              object(
                m['current_approved_listings_by_type'] ?? m['listings_by_type'],
              ),
            ),
            TaskButton(
              label: 'Export aggregate report',
              task: (_) async =>
                  saveJson('Park_N_Charge_Operational_Report.json', m),
            ),
          ],
        );
      },
    ),
  );
}

class SettlementPage extends StatefulWidget {
  final String providerId;
  const SettlementPage({super.key, required this.providerId});
  @override
  State<SettlementPage> createState() => _SettlementPageState();
}

class _SettlementPageState extends State<SettlementPage> {
  final reference = TextEditingController();
  final selected = <String>{};
  @override
  void dispose() {
    reference.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Verify actual provider settlement')),
    body: QueryView(
      action: 'admin_settlement_context',
      data: {'provider_id': widget.providerId},
      builder: (context, value) {
        final d = object(value);
        return PageBody(
          children: [
            const Info(
              'Reconciliation checks an existing merchant settlement reference. It does not initiate or assume an instant payout.',
            ),
            Facts({
              'Approved recipient': object(
                d['destination'],
              )['recipient_reference'],
            }),
            for (final e in records(d['earnings']))
              CheckboxListTile(
                value: selected.contains('${e['id']}'),
                onChanged: (v) => setState(() {
                  if (v == true)
                    selected.add('${e['id']}');
                  else
                    selected.remove('${e['id']}');
                }),
                title: Text(
                  '${identifier(e['booking_id'])} · ${money(e['net_minor'])}',
                ),
              ),
            TextField(
              controller: reference,
              decoration: const InputDecoration(
                labelText: 'Existing settlement reference',
              ),
            ),
            TaskButton(
              label: 'Verify settlement against merchant records',
              task: (_) async {
                final c = AppScope.of(context);
                await c.api.edge('settlements', {
                  'provider_id': widget.providerId,
                  'reference': reference.text.trim(),
                  'earning_ids': selected.toList(),
                });
                c.changed();
                c.tell('Settlement evidence recorded.');
              },
            ),
          ],
        );
      },
    ),
  );
}
