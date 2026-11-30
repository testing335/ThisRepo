import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/domain.dart';
import '../core/session.dart';
import '../core/theme.dart';
import '../shared/widgets.dart';
import '../shared/forms.dart';
import 'auth.dart';
import 'payments.dart';
import 'push.dart';
import 'bookings.dart';
import 'provider.dart';

class AccountPage extends StatelessWidget {
  const AccountPage({super.key});
  @override
  Widget build(BuildContext context) {
    final c = AppScope.of(context), p = c.profile, t = Theme.of(context);
    final name = '${p['display_name'] ?? 'Your account'}';
    return PageBody(
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                CircleAvatar(
                  radius: 28,
                  backgroundColor: t.colorScheme.primaryContainer,
                  foregroundColor: t.colorScheme.onPrimaryContainer,
                  child: Text(
                    name.trim().isEmpty
                        ? 'P'
                        : name.trim().characters.first.toUpperCase(),
                    style: t.textTheme.titleLarge,
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(name, style: t.textTheme.titleLarge),
                      const SizedBox(height: 4),
                      Text(
                        '${c.api.client.auth.currentUser?.email ?? ''}',
                        style: t.textTheme.bodySmall,
                      ),
                      const SizedBox(height: 8),
                      Text(
                        '${p['city'] ?? 'Lahore'} · ${c.provider ? 'Verified provider' : 'Consumer'}',
                        style: t.textTheme.labelLarge?.copyWith(
                          color: t.colorScheme.primary,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        Text('Your account', style: t.textTheme.titleMedium),
        MenuRow(
          icon: Icons.person_outline,
          title: 'Edit profile',
          subtitle: 'Your name, city and contact details',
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
        ),
        MenuRow(
          icon: Icons.history_rounded,
          title: 'Booking history',
          subtitle: 'Past bookings, receipts, and post-booking issue reports',
          onTap: () => openPage<void>(
            context,
            Scaffold(
              appBar: AppBar(title: const Text('Booking history')),
              body: const BookingsPage(),
            ),
          ),
        ),
        MenuRow(
          icon: Icons.directions_car_outlined,
          title: 'My vehicles',
          subtitle: 'Parking suitability and EV connectors',
          onTap: () => openPage<void>(context, const VehiclesPage()),
        ),
        MenuRow(
          icon: Icons.receipt_long_outlined,
          title: 'Payments and receipts',
          onTap: () => openPage<void>(context, const PaymentsPage()),
        ),
        MenuRow(
          icon: Icons.policy_outlined,
          title: 'Restrictions and appeals',
          subtitle:
              '${p['consecutive_strikes'] ?? 0} of 3 qualifying cancellations',
          onTap: () => openPage<void>(context, const RestrictionsPage()),
        ),
        MenuRow(
          icon: Icons.business_outlined,
          title: c.provider ? 'Provider verification' : 'Become a provider',
          subtitle: c.provider
              ? 'View your approval and evidence'
              : 'Offer parking or EV charging',
          onTap: () => openPage<void>(context, const ProviderApplicationPage()),
        ),
        if (object(p['provider_application']).isNotEmpty) ...[
          MenuRow(
            icon: Icons.calendar_month_outlined,
            title: 'Provider reservation history',
            onTap: () => openPage<void>(
              context,
              Scaffold(
                appBar: AppBar(
                  title: const Text('Provider reservation history'),
                ),
                body: const BookingsPage(provider: true),
              ),
            ),
          ),
          MenuRow(
            icon: Icons.account_balance_wallet_outlined,
            title: 'Provider earnings history',
            onTap: () => openPage<void>(
              context,
              Scaffold(
                appBar: AppBar(title: const Text('Provider earnings history')),
                body: const EarningsPage(),
              ),
            ),
          ),
        ],
        Text('Preferences and support', style: t.textTheme.titleMedium),
        MenuRow(
          icon: Icons.tune,
          title: 'Appearance and notifications',
          onTap: () => openPage<void>(context, const PreferencesPage()),
        ),
        MenuRow(
          icon: Icons.support_agent,
          title: 'My reports',
          onTap: () => openPage<void>(context, const MyReportsPage()),
        ),
        MenuRow(
          icon: Icons.lock_outline,
          title: 'Security and privacy',
          subtitle: 'Password, data export and account closure',
          onTap: () => openPage<void>(context, const PrivacyPage()),
        ),
        MenuRow(
          icon: Icons.description_outlined,
          title: 'Service terms',
          onTap: () => openPage<void>(context, const LegalPage()),
        ),
        MenuRow(
          icon: Icons.privacy_tip_outlined,
          title: 'Privacy notice',
          onTap: () => openPage<void>(context, const LegalPage(privacy: true)),
        ),
        TaskButton(label: 'Sign out', task: (_) async => c.logout()),
      ],
    );
  }
}

class PreferencesPage extends StatelessWidget {
  const PreferencesPage({super.key});
  @override
  Widget build(BuildContext context) {
    final c = AppScope.of(context), p = c.profile;
    return Scaffold(
      appBar: AppBar(title: const Text('Preferences')),
      body: PageBody(
        children: [
          const PageHeading(
            'Make it yours',
            subtitle: 'Choose how Park N Charge looks and keeps you updated.',
          ),
          SectionCard(
            title: 'Appearance',
            children: [
              DropdownButtonFormField<String>(
                key: ValueKey(c.themeMode),
                initialValue: switch (c.themeMode) {
                  ThemeMode.light => 'light',
                  ThemeMode.dark => 'dark',
                  _ => 'system',
                },
                decoration: const InputDecoration(labelText: 'Theme'),
                items: const [
                  DropdownMenuItem(
                    value: 'system',
                    child: Text('Follow system'),
                  ),
                  DropdownMenuItem(value: 'light', child: Text('Light mode')),
                  DropdownMenuItem(value: 'dark', child: Text('Dark mode')),
                ],
                onChanged: (v) async {
                  try {
                    await c.selectTheme(v!);
                  } catch (e) {
                    c.tell(friendlyError(e));
                  }
                },
              ),
            ],
          ),
          SectionCard(
            title: 'Notifications',
            children: [
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Push notifications'),
                subtitle: const Text(
                  'Events always remain in your in-app inbox.',
                ),
                value: p['push_enabled'] == true,
                onChanged: (v) async {
                  try {
                    if (v)
                      await enablePush(c);
                    else
                      await disablePush(c);
                    await c.api.command('save_preferences', {
                      'push_enabled': v,
                    });
                    await c.refresh();
                  } catch (e) {
                    c.tell(friendlyError(e));
                  }
                },
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Booking reminders'),
                value: p['reminders_enabled'] == true,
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
            ],
          ),
        ],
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
      appBar: AppBar(title: const Text('Security and privacy')),
      body: PageBody(
        children: [
          const PageHeading(
            'You control your account',
            subtitle: 'Manage your password, request your data or close your account.',
          ),
          MenuRow(
            icon: Icons.password,
            title: 'Change password',
            onTap: () => openPage<void>(context, const PasswordPage()),
          ),
          SectionCard(
            title: 'Your personal data',
            children: [
              const Text(
                'Download a copy of your account records or ask for a review of your personal data.',
              ),
              TaskButton(
                label: 'Save a copy of my account data',
                task: (_) async {
                  final data = await c.api.read('my_data');
                  await saveJson('Park_N_Charge_My_Data.json', data);
                },
              ),
              TaskButton(
                label: 'Request account data review',
                task: (id) async {
                  await c.api.command('request_data', {}, requestId: id);
                  c.tell('Data access request submitted.');
                },
              ),
            ],
          ),
          SectionCard(
            title: 'Close your account',
            children: [
              const Text(
                'Closure stops new activity and revokes access. Required booking, financial and investigation records follow the retention policy.',
              ),
              TaskButton(
                label: 'Close my account',
                destructive: true,
                task: (_) async {
                  if (!await confirmDialog(
                    context,
                    'Close your account?',
                    'This prevents new activity and revokes your app access. Required booking, payment and investigation records may be retained under the stated retention policy.',
                  ))
                    return;
                  try {
                    await disablePush(c);
                  } catch (_) {
                    /* Closure must remain available if push registration is offline. */
                  }
                  await c.api.edge('account', {
                    'action': 'close',
                    'request_id': newId(),
                  });
                  await c.logout();
                },
              ),
            ],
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
              if (next.text.length < 12 || next.text != confirm.text)
                throw const FormatException(
                  'Use at least 12 characters and matching passwords.',
                );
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

class VehiclesPage extends StatelessWidget {
  const VehiclesPage({super.key});
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('My vehicles'),
      actions: [
        IconButton(
          tooltip: 'Add vehicle',
          icon: const Icon(Icons.add),
          onPressed: () => openPage<void>(context, const VehicleEditor()),
        ),
      ],
    ),
    body: PagedRecords(
      action: 'vehicles',
      emptyTitle: 'Add your first vehicle',
      empty: 'A vehicle helps us check parking suitability and charging compatibility before you book.',
      emptyIcon: Icons.directions_car_outlined,
      emptyAction: FilledButton.icon(
        onPressed: () => openPage<void>(context, const VehicleEditor()),
        icon: const Icon(Icons.add),
        label: const Text('Add a vehicle'),
      ),
      tile: (context, v) => Card(
        child: ListTile(
          title: Text('${v['label']}'),
          subtitle: Text(
            '${label(v['category'])} · ${v['electric'] == true ? 'Electric · ${v['connector']}' : 'Non-electric'}',
          ),
          onTap: () => openPage<void>(context, VehicleEditor(vehicle: v)),
          trailing: IconButton(
            tooltip: 'Archive vehicle',
            icon: const Icon(Icons.archive_outlined),
            onPressed: () async {
              if (await confirmDialog(
                    context,
                    'Archive vehicle?',
                    'Vehicle history remains attached to previous bookings. Active bookings must be resolved first.',
                  ) &&
                  context.mounted)
                await runCommand(context, 'archive_vehicle', {'id': v['id']});
            },
          ),
        ),
      ),
    ),
  );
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
            decoration: const InputDecoration(labelText: 'Vehicle name'),
          ),
          TextField(
            controller: registration,
            decoration: const InputDecoration(
              labelText: 'Registration · optional',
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
              if (name.text.trim().isEmpty)
                throw const FormatException('Enter a vehicle name.');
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

class ProviderApplicationPage extends StatelessWidget {
  const ProviderApplicationPage({super.key});
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Become a provider')),
    body: QueryView(
      action: 'provider_application',
      builder: (context, value) => _ProviderOnboardingBody(
        key: ValueKey(
          '${object(value)['id']}-${object(value)['revision']}-${object(value)['status']}-${records(object(value)['files']).length}',
        ),
        application: object(value),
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
      await c.api.upload(bytes, mime, 'provider', appId, category);
      c.changed();
      c.tell(
        category == 'resource'
            ? 'Area picture uploaded.'
            : category == 'identity'
                ? 'CNIC photo uploaded.'
                : 'Permission document uploaded.',
      );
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
    final colors = t.colorScheme;
    final accent = PncAccentTheme.of(context);
    final a = widget.application;
    final status = '${a['status'] ?? ''}';
    final editable =
        a.isEmpty ||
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
    final canSubmit =
        editable &&
        detailsReady &&
        areaFile != null &&
        cnicFile != null &&
        _liabilityAccepted;

    return PageBody(
      children: [
        // Top status banner
        Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            color: colors.surface,
            borderRadius: BorderRadius.circular(PncRadius.control),
            border: Border.all(color: accent.hairline),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 42,
                    height: 42,
                    decoration: BoxDecoration(
                      color: colors.primaryContainer,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(
                      status == 'approved'
                          ? Icons.verified_rounded
                          : Icons.add_business_rounded,
                      color: colors.primary,
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          status == 'approved'
                              ? 'Verified provider'
                              : status == 'pending'
                                  ? 'Application under review'
                                  : 'Host parking or EV charging',
                          style: t.textTheme.titleMedium,
                        ),
                        const SizedBox(height: 2),
                        Text(
                          status == 'approved'
                              ? 'Your account is approved to publish bays and accept bookings.'
                              : status == 'pending'
                                  ? 'Our team is reviewing your CNIC, area photo, and liability consent.'
                                  : 'Submit your details, CNIC, a picture of your area, and consent form.',
                          style: t.textTheme.bodySmall?.copyWith(
                            color: colors.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              if (a.isNotEmpty) ...[
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    StatusPill(status),
                    if (a['revision'] != null)
                      Text(
                        'Revision ${a['revision']}',
                        style: t.textTheme.bodySmall?.copyWith(
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                  ],
                ),
              ],
              if ('${a['feedback'] ?? ''}'.isNotEmpty) ...[
                const SizedBox(height: 12),
                Info('Reviewer feedback: ${a['feedback']}', warning: status != 'approved'),
              ],
            ],
          ),
        ),

        if (_inlineError != null) Info(_inlineError!, warning: true),

        if (!editable) ...[
          Facts({
            'Legal name': a['legal_name'],
            'Phone number': a['phone'],
            'CNIC / ID': a['identity_number'],
            'Area & permission': a['permission_description'],
            'Consent & liability': a['liability_consent'] == true
                ? 'Signed (${a['liability_version'] ?? _liabilityVersion})'
                : 'Not signed',
            if (a['submitted_at'] != null)
              'Submitted': dateTimeText(a['submitted_at']),
          }),
          for (final f in activeFiles)
            Card(
              child: ListTile(
                leading: Icon(
                  f['category'] == 'resource'
                      ? Icons.photo_camera_outlined
                      : Icons.badge_outlined,
                  color: colors.primary,
                ),
                title: Text(
                  f['category'] == 'resource'
                      ? 'Picture of the area'
                      : f['category'] == 'identity'
                          ? 'CNIC / Identity photo'
                          : 'Ownership / permission proof',
                ),
                subtitle: Text(
                  '${(whole(f['size_bytes']) / 1024).ceil()} KB · ${label(f['scan_status'])}',
                ),
                trailing: const Icon(Icons.open_in_new_rounded, size: 18),
                onTap: () => openPage<void>(context, FilePage(file: f)),
              ),
            ),
        ] else ...[
          // Step 1: Contact & Identity
          _SectionCard(
            step: '1',
            title: 'Your details & contact',
            subtitle: 'Private verification details for host approval.',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextField(
                  key: const ValueKey('provider-legal-name'),
                  controller: _legalName,
                  onChanged: (_) => setState(() {}),
                  decoration: const InputDecoration(
                    labelText: 'Full legal name',
                    hintText: 'e.g. Ayesha Khan',
                    prefixIcon: Icon(Icons.person_outline_rounded, size: 20),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  key: const ValueKey('provider-phone'),
                  controller: _phone,
                  keyboardType: TextInputType.phone,
                  onChanged: (_) => setState(() {}),
                  decoration: const InputDecoration(
                    labelText: 'Phone number',
                    hintText: '+92 300 1234567',
                    prefixIcon: Icon(Icons.phone_outlined, size: 20),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  key: const ValueKey('provider-cnic'),
                  controller: _cnic,
                  onChanged: (_) => setState(() {}),
                  decoration: const InputDecoration(
                    labelText: 'CNIC number',
                    hintText: '35202-1234567-1',
                    prefixIcon: Icon(Icons.badge_outlined, size: 20),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  key: const ValueKey('provider-area-details'),
                  controller: _areaDetails,
                  minLines: 3,
                  maxLines: 5,
                  onChanged: (_) => setState(() {}),
                  decoration: const InputDecoration(
                    labelText: 'Parking / charging area & permission',
                    hintText:
                        'Describe the address, bay capacity, charger type, and confirm you own or have permission to host.',
                    alignLabelWithHint: true,
                  ),
                ),
              ],
            ),
          ),

          // Step 2: Required Photos (Picture of the Area + CNIC)
          _SectionCard(
            step: '2',
            title: 'Upload verification photos',
            subtitle: 'Attach a clear photo of your area and your CNIC.',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _UploadSlot(
                  key: const ValueKey('upload-area-photo'),
                  icon: Icons.photo_camera_outlined,
                  title: 'Picture of the area',
                  subtitle: 'Show the parking bay, entrance, or EV charger clearly.',
                  requiredTag: 'Required',
                  file: areaFile,
                  uploading: _uploadingCategory == 'resource',
                  onUpload: () => _pickAndUpload('resource'),
                  onView: areaFile == null
                      ? null
                      : () => openPage<void>(context, FilePage(file: areaFile)),
                  onRemove: areaFile == null
                      ? null
                      : () async {
                          await c.api.command('remove_file', {
                            'id': areaFile['id'],
                          });
                          c.changed();
                        },
                ),
                const SizedBox(height: 10),
                _UploadSlot(
                  key: const ValueKey('upload-cnic-photo'),
                  icon: Icons.credit_card_outlined,
                  title: 'CNIC photo',
                  subtitle: 'Front side of your valid CNIC (JPG, PNG, or PDF).',
                  requiredTag: 'Required',
                  file: cnicFile,
                  uploading: _uploadingCategory == 'identity',
                  onUpload: () => _pickAndUpload('identity'),
                  onView: cnicFile == null
                      ? null
                      : () => openPage<void>(context, FilePage(file: cnicFile)),
                  onRemove: cnicFile == null
                      ? null
                      : () async {
                          await c.api.command('remove_file', {
                            'id': cnicFile['id'],
                          });
                          c.changed();
                        },
                ),
                const SizedBox(height: 10),
                _UploadSlot(
                  key: const ValueKey('upload-permission-doc'),
                  icon: Icons.description_outlined,
                  title: 'Ownership or permission proof',
                  subtitle: 'Optional utility bill, lease, or written consent.',
                  requiredTag: 'Optional',
                  file: permissionFile,
                  uploading: _uploadingCategory == 'permission',
                  onUpload: () => _pickAndUpload('permission'),
                  onView: permissionFile == null
                      ? null
                      : () => openPage<void>(
                            context,
                            FilePage(file: permissionFile),
                          ),
                  onRemove: permissionFile == null
                      ? null
                      : () async {
                          await c.api.command('remove_file', {
                            'id': permissionFile['id'],
                          });
                          c.changed();
                        },
                ),
              ],
            ),
          ),

          // Step 3: Consent & Liability Form
          _SectionCard(
            step: '3',
            title: 'Consent & liability form',
            subtitle: 'Required before submitting your provider request.',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: colors.surfaceContainerHighest.withValues(alpha: 0.45),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: accent.hairline),
                  ),
                  child: Text(
                    '1. Ownership & Authority: I confirm I legally own or hold written permission to offer this parking or EV charging space.\n'
                    '2. Safety & Electrical Compliance: I will keep the bay clear, well-lit, and ensure any charging equipment is safely wired and maintained.\n'
                    '3. Liability & Conduct: I accept responsibility for accurate listing details, safe site access, and compliance with local regulations during confirmed bookings.\n'
                    '4. Private Verification: I consent to Park N Charge administrators securely auditing my CNIC, phone number, and area photos for verification.',
                    style: t.textTheme.bodySmall?.copyWith(
                      color: colors.onSurfaceVariant,
                      height: 1.45,
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                CheckboxListTile(
                  key: const ValueKey('provider-liability-checkbox'),
                  contentPadding: EdgeInsets.zero,
                  controlAffinity: ListTileControlAffinity.leading,
                  activeColor: colors.primary,
                  value: _liabilityAccepted,
                  onChanged: (v) =>
                      setState(() => _liabilityAccepted = v ?? false),
                  title: Text(
                    'I have read and accept the Provider Consent & Liability Form.',
                    style: t.textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          ),

          // Readiness checklist chips
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _CheckChip(label: 'Details & phone', done: detailsReady),
              _CheckChip(label: 'Area photo', done: areaFile != null),
              _CheckChip(label: 'CNIC photo', done: cnicFile != null),
              _CheckChip(label: 'Liability form', done: _liabilityAccepted),
            ],
          ),

          // Save Draft + Submit Request
          TaskButton(
            key: const ValueKey('provider-save-draft'),
            label: a.isEmpty ? 'Save draft' : 'Save changes',
            outlined: true,
            task: (id) async {
              await _saveDraft(c, requestId: id);
              c.tell('Provider draft saved.');
            },
          ),
          FilledButton(
            key: const ValueKey('provider-submit-request'),
            style: FilledButton.styleFrom(
              backgroundColor: accent.lime,
              foregroundColor: accent.onLime,
              disabledBackgroundColor: colors.surfaceContainerHighest,
              disabledForegroundColor: colors.onSurfaceVariant,
            ),
            onPressed: canSubmit
                ? () async {
                    setState(() => _inlineError = null);
                    try {
                      final appId = await _saveDraft(c);
                      await c.api.command('submit_provider', {'id': appId});
                      await c.refresh();
                      c.tell('Provider request submitted for review.');
                    } catch (e) {
                      if (mounted) {
                        setState(() => _inlineError = friendlyError(e));
                      }
                    }
                  }
                : null,
            child: const Text('Submit provider request'),
          ),
        ],

        if (records(a['history']).isNotEmpty) ...[
          Text('Application history', style: t.textTheme.titleMedium),
          for (final h in records(a['history']))
            Card(
              child: ListTile(
                title: Text(label(h['action'])),
                subtitle: Text(
                  '${object(h['detail'])['reason'] ?? ''}\n${dateTimeText(h['created_at'])}'
                      .trim(),
                ),
              ),
            ),
        ],
      ],
    );
  }
}

class _SectionCard extends StatelessWidget {
  final String step;
  final String title;
  final String subtitle;
  final Widget child;
  const _SectionCard({
    required this.step,
    required this.title,
    required this.subtitle,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final colors = t.colorScheme;
    final accent = PncAccentTheme.of(context);
    return Material(
      color: colors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(PncRadius.control),
        side: BorderSide(color: accent.hairline),
      ),
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Container(
                  width: 26,
                  height: 26,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: colors.primary.withValues(alpha: 0.16),
                    shape: BoxShape.circle,
                  ),
                  child: Text(
                    step,
                    style: t.textTheme.labelMedium?.copyWith(
                      color: colors.primary,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(title, style: t.textTheme.titleMedium),
                      Text(
                        subtitle,
                        style: t.textTheme.bodySmall?.copyWith(
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            child,
          ],
        ),
      ),
    );
  }
}

class _UploadSlot extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final String requiredTag;
  final Json? file;
  final bool uploading;
  final VoidCallback onUpload;
  final VoidCallback? onView;
  final VoidCallback? onRemove;

  const _UploadSlot({
    super.key,
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.requiredTag,
    required this.file,
    required this.uploading,
    required this.onUpload,
    this.onView,
    this.onRemove,
  });

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final colors = t.colorScheme;
    final accent = PncAccentTheme.of(context);
    final uploaded = file != null;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: uploaded
            ? colors.primary.withValues(alpha: 0.08)
            : colors.surfaceContainerHighest.withValues(alpha: 0.35),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: uploaded ? colors.primary.withValues(alpha: 0.5) : accent.hairline,
        ),
      ),
      child: Row(
        children: [
          Icon(
            uploaded ? Icons.check_circle_rounded : icon,
            color: uploaded ? colors.primary : colors.onSurfaceVariant,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        title,
                        style: t.textTheme.titleSmall,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      requiredTag,
                      style: t.textTheme.labelSmall?.copyWith(
                        color: requiredTag == 'Required'
                            ? colors.primary
                            : colors.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  uploaded
                      ? '${(whole(file!['size_bytes']) / 1024).ceil()} KB · Uploaded'
                      : subtitle,
                  style: t.textTheme.bodySmall?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          if (uploading)
            const SizedBox(
              width: 22,
              height: 22,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          else if (uploaded) ...[
            IconButton(
              tooltip: 'Preview file',
              icon: const Icon(Icons.visibility_outlined, size: 20),
              onPressed: onView,
            ),
            IconButton(
              tooltip: 'Remove file',
              icon: const Icon(Icons.delete_outline, size: 20),
              onPressed: onRemove,
            ),
          ] else
            OutlinedButton(
              onPressed: onUpload,
              style: OutlinedButton.styleFrom(
                minimumSize: const Size(0, 38),
                padding: const EdgeInsets.symmetric(horizontal: 14),
              ),
              child: const Text('Upload'),
            ),
        ],
      ),
    );
  }
}

class _CheckChip extends StatelessWidget {
  final String label;
  final bool done;
  const _CheckChip({required this.label, required this.done});

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final colors = t.colorScheme;
    final accent = PncAccentTheme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: done
            ? colors.primary.withValues(alpha: 0.14)
            : colors.surface,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(
          color: done ? colors.primary : accent.hairline,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            done ? Icons.check_circle_rounded : Icons.radio_button_unchecked,
            size: 15,
            color: done ? colors.primary : colors.onSurfaceVariant,
          ),
          const SizedBox(width: 6),
          Text(
            label,
            style: t.textTheme.labelSmall?.copyWith(
              color: done ? colors.primary : colors.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}

class MyReportsPage extends StatelessWidget {
  const MyReportsPage({super.key});
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('My reports')),
    body: PagedRecords(
      action: 'cases',
      emptyTitle: 'No reports yet',
      empty: 'Reports you submit from a booking, listing, review or payment will appear here.',
      emptyIcon: Icons.support_agent,
      tile: (context, r) => Card(
        child: ListTile(
          title: Text('${r['category']}'),
          subtitle: Text(
            '${stateText('${r['status']}')} · ${dateTimeText(r['created_at'])}',
          ),
          onTap: () => openPage<void>(context, ReportDetail(id: '${r['id']}')),
        ),
      ),
    ),
  );
}
