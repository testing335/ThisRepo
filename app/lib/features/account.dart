import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/domain.dart';
import '../core/session.dart';
import '../core/theme.dart';
import '../shared/consumer.dart';
import '../shared/forms.dart';
import '../shared/widgets.dart';
import 'auth.dart';
import 'explore.dart';
import 'messages.dart';
import 'payments.dart';
import 'push.dart';

/// Profile Screen matching the attached Profile screenshot:
/// - Bold "Profile" title
/// - Identity card: gradient initials avatar, Full Name, email, green role pill
/// - Grouped Card 1: My vehicles, Saved listings, Payments & receipts, Messages, Cancellation meter
/// - Grouped Card 2: Become a provider / Role switcher, Help & report a problem, Settings
class AccountPage extends StatelessWidget {
  final VoidCallback? onOpenMenu;
  const AccountPage({super.key, this.onOpenMenu});

  @override
  Widget build(BuildContext context) {
    final c = AppScope.of(context);
    final p = c.profile;
    final t = Theme.of(context);
    final accent = PncAccentTheme.of(context);
    final name = '${p['display_name'] ?? 'Your account'}';
    final email = '${c.api.client.auth.currentUser?.email ?? ''}';
    final strikes = whole(p['consecutive_strikes']);
    final roleLabel = c.administrator
        ? 'Admin'
        : c.provider
            ? 'Provider'
            : 'Consumer';

    return SafeArea(
      bottom: false,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(18, 12, 18, 28),
        children: [
          Row(
            children: [
              Text(
                'Profile',
                style: t.textTheme.headlineMedium?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
              ),
              const Spacer(),
              if (onOpenMenu != null) PncPillMenuButton(onPressed: onOpenMenu!),
            ],
          ),
          const SizedBox(height: 14),
          // User Identity Card (Screenshot Screen 1)
          Card(
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: () => openPage<void>(
                context,
                CommandForm(
                  title: 'Edit profile',
                  action: 'save_profile',
                  initial: p,
                  fields: const [
                    FieldSpec('display_name', 'Display name'),
                    FieldSpec('city', 'City'),
                    FieldSpec('phone', 'Phone', requiredValue: false),
                  ],
                  onSaved: (context, r) async {
                    Navigator.pop(context);
                    await c.refresh();
                  },
                ),
              ),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Row(
                  children: [
                    Container(
                      width: 52,
                      height: 52,
                      decoration: const BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: [
                            PncPalette.emerald,
                            PncPalette.parkingBlue,
                          ],
                        ),
                      ),
                      alignment: Alignment.center,
                      child: Text(
                        userInitials(name),
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: t.textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          if (email.isNotEmpty) ...[
                            const SizedBox(height: 2),
                            Text(
                              email,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: t.textTheme.bodySmall,
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    PncBadgePill(roleLabel, tone: PncTone.green),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 14),

          // Grouped Card 1 (My vehicles, Saved listings, Payments & receipts, Messages, Cancellation meter)
          Card(
            clipBehavior: Clip.antiAlias,
            child: Column(
              children: [
                _ProfileRow(
                  icon: Icons.directions_car_outlined,
                  title: 'My vehicles',
                  subtitle: 'Parking fit & EV connectors',
                  onTap: () => openPage<void>(context, const VehiclesPage()),
                ),
                Divider(height: 1, indent: 56, color: accent.hairline),
                _ProfileRow(
                  icon: Icons.favorite_border_rounded,
                  title: 'Saved listings',
                  onTap: () => openPage<void>(context, const SavedPage()),
                ),
                Divider(height: 1, indent: 56, color: accent.hairline),
                _ProfileRow(
                  icon: Icons.account_balance_wallet_outlined,
                  title: 'Payments & receipts',
                  subtitle: 'Direct payment confirmations & records',
                  onTap: () => openPage<void>(context, const PaymentsPage()),
                ),
                Divider(height: 1, indent: 56, color: accent.hairline),
                _ProfileRow(
                  icon: Icons.chat_bubble_outline_rounded,
                  title: 'Messages',
                  onTap: () => openPage<void>(
                    context,
                    Scaffold(
                      appBar: AppBar(title: const Text('Messages')),
                      body: const InboxPage(),
                    ),
                  ),
                ),
                Divider(height: 1, indent: 56, color: accent.hairline),
                _ProfileRow(
                  icon: Icons.shield_outlined,
                  title: 'Cancellation meter',
                  subtitle: '$strikes of 3 strikes',
                  onTap: () =>
                      openPage<void>(context, const RestrictionsPage()),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),

          // Grouped Card 2 (Become a provider / Switch workspace, Help & report, Settings)
          Card(
            clipBehavior: Clip.antiAlias,
            child: Column(
              children: [
                if (c.provider) ...[
                  _ProfileRow(
                    icon: Icons.swap_horiz_rounded,
                    title: c.workspace == 'provider'
                        ? 'Switch to Consumer'
                        : 'Switch to Provider',
                    subtitle: c.workspace == 'provider'
                        ? 'Book parking & EV charging'
                        : 'Manage hubs, requests & earnings',
                    onTap: () => c.setWorkspace(
                      c.workspace == 'provider' ? 'consumer' : 'provider',
                    ),
                  ),
                  Divider(height: 1, indent: 56, color: accent.hairline),
                  _ProfileRow(
                    icon: Icons.verified_outlined,
                    title: 'Provider verification status',
                    subtitle: 'View approval & private evidence',
                    onTap: () => openPage<void>(
                      context,
                      const ProviderApplicationPage(),
                    ),
                  ),
                ] else
                  _ProfileRow(
                    icon: Icons.swap_horiz_rounded,
                    title: 'Become a provider',
                    subtitle: 'Share your parking or charger',
                    onTap: () => openPage<void>(
                      context,
                      const ProviderApplicationPage(),
                    ),
                  ),
                if (c.administrator) ...[
                  Divider(height: 1, indent: 56, color: accent.hairline),
                  _ProfileRow(
                    icon: Icons.admin_panel_settings_outlined,
                    title: 'Admin workspace',
                    subtitle: 'Verification queues, reports & policies',
                    onTap: () => c.setWorkspace('admin'),
                  ),
                ],
                Divider(height: 1, indent: 56, color: accent.hairline),
                _ProfileRow(
                  icon: Icons.help_outline_rounded,
                  title: 'Help & report a problem',
                  onTap: () => openPage<void>(context, const MyReportsPage()),
                ),
                Divider(height: 1, indent: 56, color: accent.hairline),
                _ProfileRow(
                  icon: Icons.wb_sunny_outlined,
                  iconBg: const Color(0xFF0A1D13),
                  iconFg: PncPalette.chargingLime,
                  title: 'Settings',
                  onTap: () => openPage<void>(context, const PreferencesPage()),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ProfileRow extends StatelessWidget {
  final IconData icon;
  final Color? iconBg;
  final Color? iconFg;
  final String title;
  final String? subtitle;
  final VoidCallback onTap;

  const _ProfileRow({
    required this.icon,
    this.iconBg,
    this.iconFg,
    required this.title,
    this.subtitle,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final colors = t.colorScheme;
    final accent = PncAccentTheme.of(context);
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
        child: Row(
          children: [
            Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                color: iconBg ?? accent.groupedSurface,
                borderRadius: BorderRadius.circular(10),
              ),
              alignment: Alignment.center,
              child: Icon(
                icon,
                size: 18,
                color: iconFg ?? colors.onSurface,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: t.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  if (subtitle != null) ...[
                    const SizedBox(height: 1),
                    Text(subtitle!, style: t.textTheme.labelSmall),
                  ],
                ],
              ),
            ),
            Icon(
              Icons.chevron_right_rounded,
              size: 20,
              color: colors.onSurfaceVariant,
            ),
          ],
        ),
      ),
    );
  }
}

/// Settings Screen matching the attached Settings screenshot (middle phone):
/// - APPEARANCE: 3-segment Light | Dark | System control (FR-07)
/// - NOTIFICATIONS: Booking & payment updates (locked ON), Reminders, Offers & tips
/// - SECURITY: Change password, Active sessions
/// - PRIVACY & DATA: Request my data, Close my account (FR-08)
/// - Bottom red "Log out" pill button
class PreferencesPage extends StatefulWidget {
  const PreferencesPage({super.key});

  @override
  State<PreferencesPage> createState() => _PreferencesPageState();
}

class _PreferencesPageState extends State<PreferencesPage> {
  bool _offersEnabled = false;

  @override
  Widget build(BuildContext context) {
    final c = AppScope.of(context);
    final p = c.profile;
    final t = Theme.of(context);
    final colors = t.colorScheme;
    final accent = PncAccentTheme.of(context);
    final dark = t.brightness == Brightness.dark;
    final activeMode = switch (c.themeMode) {
      ThemeMode.light => 'light',
      ThemeMode.dark => 'dark',
      _ => 'system',
    };

    Widget modeChip(String value, String labelText, IconData? icon) {
      final selected = activeMode == value;
      return Expanded(
        child: GestureDetector(
          key: ValueKey('theme-$value'),
          onTap: () async {
            try {
              await c.selectTheme(value);
            } catch (e) {
              c.tell(friendlyError(e));
            }
          },
          child: AnimatedContainer(
            duration: MediaQuery.disableAnimationsOf(context)
                ? Duration.zero
                : const Duration(milliseconds: 160),
            padding: const EdgeInsets.symmetric(vertical: 10),
            decoration: BoxDecoration(
              color: selected ? colors.surface : Colors.transparent,
              borderRadius: BorderRadius.circular(11),
              boxShadow: selected
                  ? [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: dark ? 0.3 : 0.06),
                        blurRadius: 6,
                        offset: const Offset(0, 2),
                      ),
                    ]
                  : null,
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (icon != null) ...[
                  Icon(
                    icon,
                    size: 15,
                    color: selected
                        ? colors.onSurface
                        : colors.onSurfaceVariant,
                  ),
                  const SizedBox(width: 5),
                ],
                Text(
                  labelText,
                  style: t.textTheme.labelMedium?.copyWith(
                    fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                    color:
                        selected ? colors.onSurface : colors.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 8),
              child: Row(
                children: [
                  const PncBackButton(),
                  const SizedBox(width: 12),
                  Text(
                    'Settings',
                    style: t.textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(18, 10, 18, 24),
                children: [
                  Text(
                    'APPEARANCE',
                    style: t.textTheme.labelSmall?.copyWith(
                      letterSpacing: 0.8,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Container(
                    padding: const EdgeInsets.all(4),
                    decoration: BoxDecoration(
                      color: accent.controlTrack,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Row(
                      children: [
                        modeChip('light', 'Light', Icons.wb_sunny_outlined),
                        modeChip('dark', 'Dark', Icons.dark_mode_outlined),
                        modeChip('system', 'System', null),
                      ],
                    ),
                  ),
                  const SizedBox(height: 20),

                  Text(
                    'NOTIFICATIONS',
                    style: t.textTheme.labelSmall?.copyWith(
                      letterSpacing: 0.8,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Card(
                    clipBehavior: Clip.antiAlias,
                    child: Column(
                      children: [
                        ListTile(
                          title: Text(
                            'Booking & payment updates',
                            style: t.textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          subtitle: const Text(
                            'Always on — essential records',
                          ),
                          trailing: CupertinoSwitch(
                            value: true,
                            activeTrackColor: PncPalette.emerald,
                            onChanged: (_) => c.tell(
                              'Essential booking & payment records cannot be turned off (FR-07).',
                            ),
                          ),
                        ),
                        Divider(height: 1, indent: 16, color: accent.hairline),
                        ListTile(
                          title: Text(
                            'Reminders',
                            style: t.textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          trailing: CupertinoSwitch(
                            value: p['reminders_enabled'] == true,
                            activeTrackColor: PncPalette.emerald,
                            onChanged: (v) async {
                              try {
                                await c.api.command('save_preferences', {
                                  'reminders_enabled': v,
                                });
                                await c.refresh();
                              } catch (e) {
                                c.tell(friendlyError(e));
                              }
                            },
                          ),
                        ),
                        Divider(height: 1, indent: 16, color: accent.hairline),
                        ListTile(
                          title: Text(
                            'Push notifications',
                            style: t.textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          trailing: CupertinoSwitch(
                            value: p['push_enabled'] == true,
                            activeTrackColor: PncPalette.emerald,
                            onChanged: (v) async {
                              try {
                                if (v) {
                                  await enablePush(c);
                                } else {
                                  await disablePush(c);
                                }
                                await c.api.command('save_preferences', {
                                  'push_enabled': v,
                                });
                                await c.refresh();
                              } catch (e) {
                                c.tell(friendlyError(e));
                              }
                            },
                          ),
                        ),
                        Divider(height: 1, indent: 16, color: accent.hairline),
                        ListTile(
                          title: Text(
                            'Offers & tips',
                            style: t.textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          trailing: CupertinoSwitch(
                            value: _offersEnabled,
                            activeTrackColor: PncPalette.emerald,
                            onChanged: (v) =>
                                setState(() => _offersEnabled = v),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 20),

                  Text(
                    'SECURITY',
                    style: t.textTheme.labelSmall?.copyWith(
                      letterSpacing: 0.8,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Card(
                    clipBehavior: Clip.antiAlias,
                    child: Column(
                      children: [
                        _ProfileRow(
                          icon: Icons.key_outlined,
                          title: 'Change password',
                          onTap: () =>
                              openPage<void>(context, const PasswordPage()),
                        ),
                        Divider(height: 1, indent: 56, color: accent.hairline),
                        _ProfileRow(
                          icon: Icons.lock_outline_rounded,
                          title: 'Active sessions',
                          onTap: () =>
                              openPage<void>(context, const PrivacyPage()),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 20),

                  Text(
                    'PRIVACY & DATA',
                    style: t.textTheme.labelSmall?.copyWith(
                      letterSpacing: 0.8,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Card(
                    clipBehavior: Clip.antiAlias,
                    child: Column(
                      children: [
                        _ProfileRow(
                          icon: Icons.description_outlined,
                          title: 'Request my data',
                          onTap: () async {
                            try {
                              final data = await c.api.read('my_data');
                              await saveJson(
                                'Park_N_Charge_My_Data.json',
                                data,
                              );
                              await c.api.command('request_data', {});
                              c.tell('Personal data export ready.');
                            } catch (e) {
                              c.tell(friendlyError(e));
                            }
                          },
                        ),
                        Divider(height: 1, indent: 56, color: accent.hairline),
                        InkWell(
                          onTap: () async {
                            if (!await confirmDialog(
                              context,
                              'Close your account?',
                              'Closure stops new activity and revokes sessions. Required booking, payment and report records follow the retention policy (FR-08).',
                            )) {
                              return;
                            }
                            try {
                              await disablePush(c);
                            } catch (_) {}
                            try {
                              await c.api.edge('account', {
                                'action': 'close',
                                'request_id': newId(),
                              });
                              await c.logout();
                            } catch (e) {
                              c.tell(friendlyError(e));
                            }
                          },
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 13,
                            ),
                            child: Row(
                              children: [
                                Container(
                                  width: 34,
                                  height: 34,
                                  decoration: BoxDecoration(
                                    color: dark
                                        ? PncPalette.darkRedSoft
                                        : PncPalette.redSoft,
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                  alignment: Alignment.center,
                                  child: Icon(
                                    Icons.delete_outline_rounded,
                                    size: 18,
                                    color: dark
                                        ? PncPalette.darkRedInk
                                        : PncPalette.redInk,
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Text(
                                    'Close my account',
                                    style: t.textTheme.titleSmall?.copyWith(
                                      color: dark
                                          ? PncPalette.darkRedInk
                                          : PncPalette.redInk,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                                Icon(
                                  Icons.chevron_right_rounded,
                                  size: 20,
                                  color: colors.onSurfaceVariant,
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 18),
                  // Bottom Red "Log out" Pill Card (Settings Screenshot)
                  Card(
                    clipBehavior: Clip.antiAlias,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(99),
                      side: BorderSide(color: accent.hairline),
                    ),
                    child: InkWell(
                      onTap: () async => c.logout(),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(
                              Icons.logout_rounded,
                              size: 19,
                              color: dark
                                  ? PncPalette.darkRedInk
                                  : PncPalette.redInk,
                            ),
                            const SizedBox(width: 8),
                            Text(
                              'Log out',
                              style: t.textTheme.titleSmall?.copyWith(
                                color: dark
                                    ? PncPalette.darkRedInk
                                    : PncPalette.redInk,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      TextButton(
                        onPressed: () =>
                            openPage<void>(context, const LegalPage()),
                        child: const Text('Terms'),
                      ),
                      TextButton(
                        onPressed: () => openPage<void>(
                          context,
                          const LegalPage(privacy: true),
                        ),
                        child: const Text('Privacy'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class PrivacyPage extends StatelessWidget {
  const PrivacyPage({super.key});
  @override
  Widget build(BuildContext context) {
    final c = AppScope.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Active sessions & privacy')),
      body: PageBody(
        children: [
          Card(
            child: ListTile(
              leading: const Icon(
                Icons.smartphone_rounded,
                color: PncPalette.emeraldDeep,
              ),
              title: const Text('Current signed-in device'),
              subtitle: Text('${c.api.client.auth.currentUser?.email ?? ''}'),
              trailing: const PncBadgePill('Active'),
            ),
          ),
          TaskButton(
            label: 'Sign out of this device',
            outlined: true,
            destructive: true,
            task: (_) async => c.logout(),
          ),
          MenuRow(
            icon: Icons.password,
            title: 'Change password',
            onTap: () => openPage<void>(context, const PasswordPage()),
          ),
        ],
      ),
    );
  }
}

class PasswordPage extends StatefulWidget {
  const PasswordPage({super.key});
  @override
  State<PasswordPage> createState() => _PasswordPageState();
}

class _PasswordPageState extends State<PasswordPage> {
  final old = TextEditingController(),
      next = TextEditingController(),
      confirm = TextEditingController();
  @override
  void dispose() {
    old.dispose();
    next.dispose();
    confirm.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = AppScope.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Change password')),
      body: PageBody(
        children: [
          TextField(
            controller: old,
            obscureText: true,
            decoration: const InputDecoration(labelText: 'Current password'),
          ),
          TextField(
            controller: next,
            obscureText: true,
            decoration: const InputDecoration(
              labelText: 'New password · at least 12 characters',
            ),
          ),
          TextField(
            controller: confirm,
            obscureText: true,
            decoration: const InputDecoration(
              labelText: 'Confirm new password',
            ),
          ),
          TaskButton(
            label: 'Change password',
            task: (_) async {
              final err = validateStrongPassword(next.text);
              if (err != null) throw FormatException(err);
              if (next.text != confirm.text) {
                throw const FormatException('Passwords do not match.');
              }
              await c.api.client.auth.signInWithPassword(
                email: c.api.client.auth.currentUser!.email!,
                password: old.text,
              );
              await c.api.client.auth.updateUser(
                UserAttributes(password: next.text),
              );
              old.clear();
              next.clear();
              confirm.clear();
              c.tell('Password updated.');
              if (context.mounted) Navigator.pop(context);
            },
          ),
        ],
      ),
    );
  }
}

/// My Vehicles Screen matching the attached Screenshot (right phone):
/// - Back button + "My vehicles" + "Used to check parking fit and charger compatibility"
/// - Default vehicle highlighted with emerald border, emerald car icon square, & "Default" pill
/// - Rounded attribute chips (category, connector / Parking only)
/// - Sticky emerald "+ Add vehicle" CTA at bottom
class VehiclesPage extends StatelessWidget {
  const VehiclesPage({super.key});

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final accent = PncAccentTheme.of(context);
    final dark = t.brightness == Brightness.dark;

    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 8),
              child: Row(
                children: [
                  const PncBackButton(),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'My vehicles',
                          style: t.textTheme.titleLarge?.copyWith(
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        Text(
                          'Used to check parking fit and charger compatibility',
                          style: t.textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: QueryView(
                action: 'vehicles',
                builder: (context, value) {
                  final rows = records(value);
                  if (rows.isEmpty) {
                    return PageBody(
                      children: [
                        EmptyState(
                          title: 'Add your first vehicle',
                          message:
                              'Add your car, SUV, or EV so Park N\' Charge checks parking fit and connector compatibility (FR-06).',
                          icon: Icons.directions_car_outlined,
                        ),
                      ],
                    );
                  }
                  return ListView.separated(
                    padding: const EdgeInsets.fromLTRB(18, 10, 18, 24),
                    itemCount: rows.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 12),
                    itemBuilder: (context, index) {
                      final v = rows[index];
                      final isDefault = index == 0;
                      final isElectric = v['electric'] == true;
                      return Card(
                        clipBehavior: Clip.antiAlias,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(18),
                          side: BorderSide(
                            color: isDefault
                                ? PncPalette.emerald
                                : accent.hairline,
                            width: isDefault ? 1.5 : 1,
                          ),
                        ),
                        child: InkWell(
                          onTap: () =>
                              openPage<void>(context, VehicleEditor(vehicle: v)),
                          child: Padding(
                            padding: const EdgeInsets.all(15),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Container(
                                      width: 44,
                                      height: 44,
                                      decoration: BoxDecoration(
                                        color: isDefault
                                            ? PncPalette.emerald
                                            : accent.groupedSurface,
                                        borderRadius: BorderRadius.circular(13),
                                      ),
                                      alignment: Alignment.center,
                                      child: Icon(
                                        Icons.directions_car_rounded,
                                        color: isDefault
                                            ? PncPalette.emeraldOnBright
                                            : t.colorScheme.onSurface,
                                        size: 22,
                                      ),
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            '${v['label']}',
                                            style: t.textTheme.titleMedium
                                                ?.copyWith(
                                              fontWeight: FontWeight.w800,
                                            ),
                                          ),
                                          const SizedBox(height: 2),
                                          Text(
                                            [
                                              if ('${v['registration'] ?? ''}'
                                                  .isNotEmpty)
                                                '${v['registration']}',
                                              isElectric
                                                  ? 'Electric'
                                                  : 'Petrol / ICE',
                                            ].join(' · '),
                                            style: t.textTheme.bodySmall,
                                          ),
                                        ],
                                      ),
                                    ),
                                    if (isDefault)
                                      const PncBadgePill('Default')
                                    else
                                      IconButton(
                                        tooltip: 'Archive vehicle',
                                        icon: const Icon(
                                          Icons.delete_outline_rounded,
                                          size: 20,
                                        ),
                                        onPressed: () async {
                                          if (await confirmDialog(
                                                context,
                                                'Archive vehicle?',
                                                'Vehicle history remains attached to past bookings.',
                                              ) &&
                                              context.mounted) {
                                            await runCommand(
                                              context,
                                              'archive_vehicle',
                                              {'id': v['id']},
                                            );
                                          }
                                        },
                                      ),
                                  ],
                                ),
                                const SizedBox(height: 12),
                                Wrap(
                                  spacing: 8,
                                  runSpacing: 6,
                                  children: [
                                    _VehicleTag(label(v['category'])),
                                    if (isElectric && v['connector'] != null)
                                      _VehicleTag(
                                        '${v['connector']}',
                                        icon: Icons.bolt_rounded,
                                        highlight: dark
                                            ? PncPalette.emeraldBright
                                            : PncPalette.emeraldDeep,
                                      )
                                    else
                                      const _VehicleTag('Parking only'),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ),
                      );
                    },
                  );
                },
              ),
            ),
            ConsumerFooter(
              child: FilledButton(
                onPressed: () =>
                    openPage<void>(context, const VehicleEditor()),
                child: const Text('+ Add vehicle'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _VehicleTag extends StatelessWidget {
  final String text;
  final IconData? icon;
  final Color? highlight;
  const _VehicleTag(this.text, {this.icon, this.highlight});

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final accent = PncAccentTheme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: accent.groupedSurface,
        borderRadius: BorderRadius.circular(99),
        border: Border.all(color: accent.hairline),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 13, color: highlight ?? t.colorScheme.onSurface),
            const SizedBox(width: 4),
          ],
          Text(
            text,
            style: t.textTheme.labelSmall?.copyWith(
              fontWeight: FontWeight.w700,
              color: t.colorScheme.onSurface,
            ),
          ),
        ],
      ),
    );
  }
}

class VehicleEditor extends StatefulWidget {
  final Json vehicle;
  const VehicleEditor({super.key, this.vehicle = const {}});
  @override
  State<VehicleEditor> createState() => _VehicleEditorState();
}

class _VehicleEditorState extends State<VehicleEditor> {
  late bool electric;
  late String category, connector;
  late TextEditingController name, registration;
  @override
  void initState() {
    super.initState();
    electric = widget.vehicle['electric'] == true;
    category = '${widget.vehicle['category'] ?? 'car'}';
    connector = '${widget.vehicle['connector'] ?? connectors.first}';
    name = TextEditingController(text: '${widget.vehicle['label'] ?? ''}');
    registration = TextEditingController(
      text: '${widget.vehicle['registration'] ?? ''}',
    );
  }

  @override
  void dispose() {
    name.dispose();
    registration.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = AppScope.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Vehicle details')),
      body: PageBody(
        children: [
          TextField(
            controller: name,
            decoration: const InputDecoration(
              labelText: 'Vehicle name',
              hintText: 'e.g. Nissan Leaf',
            ),
          ),
          TextField(
            controller: registration,
            decoration: const InputDecoration(
              labelText: 'Registration plate · optional',
              hintText: 'e.g. LEA 1234',
            ),
          ),
          DropdownButtonFormField(
            initialValue: category,
            decoration: const InputDecoration(labelText: 'Vehicle category'),
            items: vehicleCategories
                .map((x) => DropdownMenuItem(value: x, child: Text(label(x))))
                .toList(),
            onChanged: (v) => category = v!,
          ),
          SwitchListTile(
            title: const Text('Electric vehicle'),
            value: electric,
            onChanged: (v) => setState(() => electric = v),
          ),
          if (electric)
            DropdownButtonFormField(
              initialValue: connector,
              decoration: const InputDecoration(
                labelText: 'Charging connector',
              ),
              items: connectors
                  .map((x) => DropdownMenuItem(value: x, child: Text(x)))
                  .toList(),
              onChanged: (v) => connector = v!,
            ),
          TaskButton(
            label: 'Save vehicle',
            task: (id) async {
              if (name.text.trim().isEmpty) {
                throw const FormatException('Enter a vehicle name.');
              }
              await c.api.command('save_vehicle', {
                if (widget.vehicle['id'] != null) 'id': widget.vehicle['id'],
                'label': name.text.trim(),
                'registration': registration.text.trim(),
                'category': category,
                'electric': electric,
                'connector': electric ? connector : null,
              }, requestId: id);
              c.changed();
              if (context.mounted) Navigator.pop(context);
            },
          ),
        ],
      ),
    );
  }
}

/// Provider PDF Pages 1 & 2 — Become a Provider & Application Status:
/// - Editable state (Page 1): 3-segment progress bar, APPLICANT DETAILS card,
///   Verification documents (CNIC, Ownership/NOC, Site & charger photos) with
///   Scanned ✓ / Ready ✓ pills, Private verification card, Submit button.
/// - Submitted / Approved state (Page 2): Dark status hero card, Review &
///   resubmission history timeline, FR-13 blue note, Open Provider workspace &
///   View uploaded evidence buttons.
class ProviderApplicationPage extends StatelessWidget {
  const ProviderApplicationPage({super.key});
  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      child: QueryView(
        action: 'provider_application',
        builder: (context, value) => _ProviderOnboardingBody(
          key: ValueKey(
            '${object(value)['id']}-${object(value)['revision']}-${object(value)['status']}-${records(object(value)['files']).length}',
          ),
          application: object(value),
        ),
      ),
    ),
  );
}

class _ProviderOnboardingBody extends StatefulWidget {
  final Json application;
  const _ProviderOnboardingBody({super.key, required this.application});

  @override
  State<_ProviderOnboardingBody> createState() =>
      _ProviderOnboardingBodyState();
}

class _ProviderOnboardingBodyState extends State<_ProviderOnboardingBody> {
  static const _liabilityVersion = '2026-11-26';
  late TextEditingController _legalName;
  late TextEditingController _phone;
  late TextEditingController _cnic;
  late TextEditingController _areaDetails;
  late bool _liabilityAccepted;
  bool _initializedFromProfile = false;
  String? _uploadingCategory;
  String? _inlineError;

  @override
  void initState() {
    super.initState();
    final a = widget.application;
    _legalName = TextEditingController(text: '${a['legal_name'] ?? ''}');
    _phone = TextEditingController(text: '${a['phone'] ?? ''}');
    _cnic = TextEditingController(text: '${a['identity_number'] ?? ''}');
    _areaDetails = TextEditingController(
      text: '${a['permission_description'] ?? ''}',
    );
    _liabilityAccepted = a['liability_consent'] == true;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_initializedFromProfile && widget.application.isEmpty) {
      final p = AppScope.of(context).profile;
      if (_legalName.text.isEmpty && p['display_name'] != null) {
        _legalName.text = '${p['display_name']}';
      }
      if (_phone.text.isEmpty && p['phone'] != null) {
        _phone.text = '${p['phone']}';
      }
      _initializedFromProfile = true;
    }
  }

  @override
  void dispose() {
    _legalName.dispose();
    _phone.dispose();
    _cnic.dispose();
    _areaDetails.dispose();
    super.dispose();
  }

  String _validateDetails() {
    if (_legalName.text.trim().length < 2) {
      return 'Enter your full legal name.';
    }
    final phoneDigits = _phone.text.trim().replaceAll(RegExp(r'[^0-9+]'), '');
    if (phoneDigits.length < 7) {
      return 'Enter a valid phone number (e.g. +92 300 1234567).';
    }
    if (_cnic.text.trim().length < 5) {
      return 'Enter your CNIC number (e.g. 35202-1234567-1).';
    }
    if (_areaDetails.text.trim().length < 10) {
      return 'Describe the parking/charging area and your ownership or permission (at least 10 characters).';
    }
    return '';
  }

  Future<String> _saveDraft(AppController c, {String? requestId}) async {
    final err = _validateDetails();
    if (err.isNotEmpty) throw FormatException(err);
    final res = object(
      await c.api.command('save_provider', {
        'legal_name': _legalName.text.trim(),
        'phone': _phone.text.trim(),
        'identity_number': _cnic.text.trim(),
        'permission_description': _areaDetails.text.trim(),
        'liability_consent': _liabilityAccepted,
        'liability_version': _liabilityVersion,
      }, requestId: requestId),
    );
    c.changed();
    return '${res['id'] ?? widget.application['id'] ?? ''}';
  }

  Future<void> _pickAndUpload(String category) async {
    final c = AppScope.of(context);
    if (!_liabilityAccepted) {
      setState(
        () => _inlineError =
            'Accept the Provider Consent & Liability checkbox below before uploading verification documents.',
      );
      return;
    }
    setState(() {
      _inlineError = null;
      _uploadingCategory = category;
    });
    try {
      var appId = '${widget.application['id'] ?? ''}';
      if (appId.isEmpty) {
        appId = await _saveDraft(c);
      }
      final file = await FilePicker.pickFile(
        type: FileType.custom,
        allowedExtensions: const ['jpg', 'jpeg', 'png', 'pdf'],
      );
      if (file == null) return;
      final buffer = BytesBuilder();
      await for (final chunk in file.readAsByteStream()) {
        if (buffer.length + chunk.length > 10 * 1024 * 1024) {
          throw const FormatException('Choose a file up to 10 MB.');
        }
        buffer.add(chunk);
      }
      final bytes = buffer.takeBytes();
      final mime = switch (file.extension?.toLowerCase()) {
        'pdf' => 'application/pdf',
        'png' => 'image/png',
        _ => 'image/jpeg',
      };
      await c.api.upload(
        bytes,
        mime,
        'provider',
        appId,
        category,
        consent: _liabilityAccepted,
      );
      c.changed();
      c.tell('Verification document uploaded privately (FR-10).');
    } catch (e) {
      if (mounted) setState(() => _inlineError = friendlyError(e));
    } finally {
      if (mounted) setState(() => _uploadingCategory = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = AppScope.of(context);
    final t = Theme.of(context);
    final accent = PncAccentTheme.of(context);
    final dark = t.brightness == Brightness.dark;
    final a = widget.application;
    final status = '${a['status'] ?? ''}';
    final editable = a.isEmpty ||
        const ['draft', 'changes_requested', 'rejected'].contains(status);

    final activeFiles = records(a['files'])
        .where((f) => f['superseded_at'] == null && f['removed_at'] == null)
        .toList();
    Json? fileFor(String category) {
      for (final f in activeFiles) {
        if (f['category'] == category) return f;
      }
      return null;
    }

    final areaFile = fileFor('resource');
    final cnicFile = fileFor('identity');
    final permissionFile = fileFor('permission');
    final detailsReady = _validateDetails().isEmpty;
    final canSubmit = editable &&
        detailsReady &&
        areaFile != null &&
        cnicFile != null &&
        permissionFile != null &&
        _liabilityAccepted;

    // Provider PDF Page 2 — Verification Status (Pending or Approved)
    if (!editable) {
      final approved = status == 'approved';
      return Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 8),
            child: Row(
              children: [
                const PncBackButton(),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Application status',
                        style: t.textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      Text(
                        'App #PRV-${identifier(a['id']).toUpperCase()} · ${shortDisplayName('${a['legal_name'] ?? 'Applicant'}')}',
                        style: t.textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
                PncBadgePill(
                  approved ? 'Approved ✓' : stateText(status),
                  tone: approved ? PncTone.green : PncTone.amber,
                ),
              ],
            ),
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(18, 10, 18, 24),
              children: [
                // Dark Status Hero Card (Provider PDF Page 2)
                Container(
                  padding: const EdgeInsets.all(22),
                  decoration: BoxDecoration(
                    color: const Color(0xFF0A1410),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: PncPalette.darkHairline),
                  ),
                  child: Column(
                    children: [
                      Container(
                        width: 58,
                        height: 58,
                        decoration: const BoxDecoration(
                          color: PncPalette.emeraldSoftDark,
                          shape: BoxShape.circle,
                        ),
                        alignment: Alignment.center,
                        child: Icon(
                          approved
                              ? Icons.check_rounded
                              : Icons.hourglass_top_rounded,
                          color: PncPalette.emeraldBright,
                          size: 30,
                        ),
                      ),
                      const SizedBox(height: 14),
                      Text(
                        approved
                            ? 'Provider privileges active'
                            : 'Application under review',
                        textAlign: TextAlign.center,
                        style: t.textTheme.titleLarge?.copyWith(
                          color: Colors.white,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        approved
                            ? 'You can now create and submit listings. Consumer workspace access remains active.'
                            : 'An administrator is verifying your CNIC, ownership proof, and site photos.',
                        textAlign: TextAlign.center,
                        style: t.textTheme.bodySmall?.copyWith(
                          color: PncPalette.darkMuted,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 18),
                Text(
                  'Review & resubmission history',
                  style: t.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 10),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (records(a['history']).isEmpty)
                          Text(
                            'Submitted ${dateTimeText(a['submitted_at'] ?? a['created_at'])} · Revision ${a['revision'] ?? 1}',
                            style: t.textTheme.bodySmall,
                          )
                        else
                          for (final h in records(a['history'])) ...[
                            Row(
                              children: [
                                Container(
                                  width: 9,
                                  height: 9,
                                  decoration: BoxDecoration(
                                    color: '${h['action']}'.contains('approve')
                                        ? PncPalette.emerald
                                        : PncPalette.darkAmberInk,
                                    shape: BoxShape.circle,
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    label(h['action']),
                                    style: t.textTheme.titleSmall?.copyWith(
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                ),
                                Text(
                                  bookingDate(h['created_at']),
                                  style: t.textTheme.labelSmall,
                                ),
                              ],
                            ),
                            if ('${object(h['detail'])['reason'] ?? ''}'
                                .isNotEmpty) ...[
                              const SizedBox(height: 4),
                              Padding(
                                padding: const EdgeInsets.only(left: 17),
                                child: Text(
                                  '"${object(h['detail'])['reason']}"',
                                  style: t.textTheme.bodySmall,
                                ),
                              ),
                            ],
                            const SizedBox(height: 12),
                          ],
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                // Blue FR-13 note card
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: dark
                        ? PncPalette.parkingSoftDark
                        : PncPalette.parkingSoftLight,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: PncPalette.parkingBlue.withValues(alpha: 0.3),
                    ),
                  ),
                  child: RichText(
                    text: TextSpan(
                      style: t.textTheme.bodySmall?.copyWith(
                        color: dark
                            ? PncPalette.parkingBlueLight
                            : PncPalette.parkingInkLight,
                        height: 1.4,
                      ),
                      children: const [
                        TextSpan(
                          text: 'Note (FR-13): ',
                          style: TextStyle(fontWeight: FontWeight.w800),
                        ),
                        TextSpan(
                          text:
                              'Provider approval enables listing drafts, but each individual listing still requires administrator review before going live.',
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
          ConsumerFooter(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (approved)
                  FilledButton(
                    onPressed: () {
                      c.setWorkspace('provider');
                      Navigator.of(context).popUntil((r) => r.isFirst);
                    },
                    child: const Text('Open Provider workspace'),
                  ),
                if (activeFiles.isNotEmpty) ...[
                  if (approved) const SizedBox(height: 10),
                  OutlinedButton(
                    onPressed: () => openPage<void>(
                      context,
                      FilePage(file: activeFiles.first),
                    ),
                    child: const Text('View uploaded evidence'),
                  ),
                ],
              ],
            ),
          ),
        ],
      );
    }

    // Provider PDF Page 1 — Become a Provider Application Form
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 8),
          child: Row(
            children: [
              const PncBackButton(),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Become a provider',
                      style: t.textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    Text(
                      'Keep consumer access · Lahore Pilot',
                      style: t.textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        // 3-segment green progress bar
        Padding(
          padding: const EdgeInsets.fromLTRB(18, 4, 18, 8),
          child: Column(
            children: [
              Row(
                children: [
                  Expanded(
                    child: Container(
                      height: 4,
                      decoration: BoxDecoration(
                        color: PncPalette.emerald,
                        borderRadius: BorderRadius.circular(99),
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Container(
                      height: 4,
                      decoration: BoxDecoration(
                        color: detailsReady
                            ? PncPalette.emerald
                            : accent.controlTrack,
                        borderRadius: BorderRadius.circular(99),
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Container(
                      height: 4,
                      decoration: BoxDecoration(
                        color: canSubmit
                            ? PncPalette.emerald
                            : accent.controlTrack,
                        borderRadius: BorderRadius.circular(99),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Row(
                children: [
                  Text(
                    'Step ${canSubmit ? 3 : detailsReady ? 2 : 1} of 3 · Private evidence',
                    style: t.textTheme.labelSmall,
                  ),
                  const Spacer(),
                  Text(
                    'Encrypted storage',
                    style: t.textTheme.labelSmall?.copyWith(
                      color: dark
                          ? PncPalette.emeraldBright
                          : PncPalette.emeraldDeep,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(18, 6, 18, 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
              if ('${a['feedback'] ?? ''}'.isNotEmpty) ...[
                Info('Admin feedback: ${a['feedback']}', warning: true),
                const SizedBox(height: 12),
              ],
              if (_inlineError != null) ...[
                Info(_inlineError!, warning: true),
                const SizedBox(height: 12),
              ],
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        'APPLICANT DETAILS',
                        style: t.textTheme.labelSmall?.copyWith(
                          letterSpacing: 0.8,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        key: const ValueKey('provider-legal-name'),
                        controller: _legalName,
                        onChanged: (_) => setState(() {}),
                        decoration: const InputDecoration(
                          labelText: 'Full legal name',
                          hintText: 'e.g. Tariq Mahmood',
                        ),
                      ),
                      const SizedBox(height: 10),
                      TextField(
                        key: const ValueKey('provider-phone'),
                        controller: _phone,
                        keyboardType: TextInputType.phone,
                        onChanged: (_) => setState(() {}),
                        decoration: const InputDecoration(
                          labelText: 'Phone number',
                          hintText: '+92 300 1234567',
                        ),
                      ),
                      const SizedBox(height: 10),
                      TextField(
                        key: const ValueKey('provider-cnic'),
                        controller: _cnic,
                        onChanged: (_) => setState(() {}),
                        decoration: const InputDecoration(
                          labelText: 'CNIC number',
                          hintText: '35202-1234567-1',
                        ),
                      ),
                      const SizedBox(height: 10),
                      TextField(
                        key: const ValueKey('provider-area-details'),
                        controller: _areaDetails,
                        minLines: 2,
                        maxLines: 4,
                        onChanged: (_) => setState(() {}),
                        decoration: const InputDecoration(
                          labelText: 'Parking / charger site & ownership proof',
                          hintText:
                              'Address, bays/charger specs, and ownership/NOC summary',
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Text(
                    'Verification documents',
                    style: t.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const Spacer(),
                  Text('JPG, PNG, PDF · Max 10 MB', style: t.textTheme.labelSmall),
                ],
              ),
              const SizedBox(height: 10),
              _DocUploadCard(
                key: const ValueKey('upload-cnic-photo'),
                title: 'Identity proof (CNIC)',
                subtitle: cnicFile != null
                    ? '${(whole(cnicFile['size_bytes']) / 1024).ceil()} KB · Uploaded'
                    : 'Front & back of valid CNIC (Required)',
                done: cnicFile != null,
                donePill: 'Scanned ✓',
                uploading: _uploadingCategory == 'identity',
                onTap: () => _pickAndUpload('identity'),
              ),
              const SizedBox(height: 10),
              _DocUploadCard(
                key: const ValueKey('upload-permission-doc'),
                title: 'Ownership / NOC permission',
                subtitle: permissionFile != null
                    ? '${(whole(permissionFile['size_bytes']) / 1024).ceil()} KB · Uploaded'
                    : 'Property NOC, lease, or utility proof (Required)',
                done: permissionFile != null,
                donePill: 'Scanned ✓',
                uploading: _uploadingCategory == 'permission',
                onTap: () => _pickAndUpload('permission'),
              ),
              const SizedBox(height: 10),
              _DocUploadCard(
                key: const ValueKey('upload-area-photo'),
                title: 'Site & charger photos',
                subtitle: areaFile != null
                    ? '${(whole(areaFile['size_bytes']) / 1024).ceil()} KB · Uploaded'
                    : 'Clear photo of parking bay / EV charger (Required)',
                done: areaFile != null,
                donePill: 'Ready ✓',
                uploading: _uploadingCategory == 'resource',
                onTap: () => _pickAndUpload('resource'),
              ),
              const SizedBox(height: 14),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: dark
                      ? PncPalette.emeraldSoftDark
                      : PncPalette.emeraldSoftLight,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: dark
                        ? PncPalette.emeraldBorderDark
                        : PncPalette.emeraldBorderLight,
                  ),
                ),
                child: RichText(
                  text: TextSpan(
                    style: t.textTheme.bodySmall?.copyWith(
                      color: dark
                          ? PncPalette.darkTealOnTint
                          : PncPalette.tealOnTint,
                      height: 1.4,
                    ),
                    children: const [
                      TextSpan(
                        text: 'Private verification: ',
                        style: TextStyle(fontWeight: FontWeight.w800),
                      ),
                      TextSpan(
                        text:
                            'Documents are visible only to authorised administrators and are never shown on your public profile.',
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 10),
              CheckboxListTile(
                key: const ValueKey('provider-liability-checkbox'),
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                activeColor: PncPalette.emerald,
                value: _liabilityAccepted,
                onChanged: (v) =>
                    setState(() => _liabilityAccepted = v ?? false),
                title: Text(
                  'I confirm ownership/permission and accept the Provider Consent & Liability Terms.',
                  style: t.textTheme.bodySmall?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: t.colorScheme.onSurface,
                  ),
                ),
              ),
            ],
            ),
          ),
        ),
        ConsumerFooter(
          child: FilledButton(
            key: const ValueKey('provider-submit-request'),
            onPressed: canSubmit
                ? () async {
                    setState(() => _inlineError = null);
                    try {
                      final appId = await _saveDraft(c);
                      await c.api.command('submit_provider', {'id': appId});
                      await c.refresh();
                      c.tell('Provider application submitted for admin review.');
                    } catch (e) {
                      if (mounted) {
                        setState(() => _inlineError = friendlyError(e));
                      }
                    }
                  }
                : null,
            child: const Text('Submit provider application'),
          ),
        ),
      ],
    );
  }
}

class _DocUploadCard extends StatelessWidget {
  final String title;
  final String subtitle;
  final bool done;
  final String donePill;
  final bool uploading;
  final VoidCallback onTap;

  const _DocUploadCard({
    super.key,
    required this.title,
    required this.subtitle,
    required this.done,
    required this.donePill,
    required this.uploading,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final accent = PncAccentTheme.of(context);
    final dark = t.brightness == Brightness.dark;
    return Material(
      color: done
          ? (dark ? PncPalette.emeraldSoftDark : const Color(0xFFF2FCF6))
          : t.colorScheme.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(
          color: done
              ? (dark
                  ? PncPalette.emeraldBorderDark
                  : PncPalette.emeraldBorderLight)
              : accent.hairline,
        ),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: uploading ? null : onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: done
                      ? PncPalette.emerald.withValues(alpha: 0.2)
                      : accent.groupedSurface,
                  borderRadius: BorderRadius.circular(11),
                ),
                alignment: Alignment.center,
                child: uploading
                    ? const CupertinoActivityIndicator(radius: 9)
                    : Icon(
                        done
                            ? Icons.check_rounded
                            : Icons.upload_file_outlined,
                        color: done
                            ? PncPalette.emeraldBright
                            : t.colorScheme.onSurfaceVariant,
                        size: 20,
                      ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: t.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    Text(subtitle, style: t.textTheme.labelSmall),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              PncBadgePill(
                done ? donePill : 'Upload',
                tone: done ? PncTone.green : PncTone.neutral,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class MyReportsPage extends StatelessWidget {
  const MyReportsPage({super.key});
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Help & reports')),
    body: PagedRecords(
      action: 'cases',
      emptyTitle: 'No reports yet',
      empty:
          'Issues you report from a booking, listing, chat, review, or payment appear here (FR-56).',
      emptyIcon: Icons.support_agent,
      tile: (context, r) => Card(
        child: ListTile(
          title: Text(
            '${r['category']}',
            style: Theme.of(context).textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          subtitle: Text(
            '${stateText('${r['status']}')} · ${dateTimeText(r['created_at'])}',
          ),
          trailing: const Icon(Icons.chevron_right_rounded, size: 18),
          onTap: () => openPage<void>(context, ReportDetail(id: '${r['id']}')),
        ),
      ),
    ),
  );
}
