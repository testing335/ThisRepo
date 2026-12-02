import 'package:flutter/material.dart';

import '../core/domain.dart';
import '../core/l10n.dart';
import '../core/location.dart';
import '../core/session.dart';
import '../core/theme.dart';
import '../shared/consumer.dart';
import '../shared/widgets.dart';
import 'account.dart';
import 'admin.dart';
import 'bookings.dart';
import 'explore.dart';
import 'guided_booking.dart';
import 'messages.dart';
import 'payments.dart';
import 'provider.dart';

class Shell extends StatefulWidget {
  final Future<GeoPoint> Function()? gpsLoader;
  final Future<List<GeoPoint>> Function(GeoPoint origin, GeoPoint destination)?
      routePreviewLoader;
  const Shell({super.key, this.gpsLoader, this.routePreviewLoader});
  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> {
  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();
  int consumerTabIndex = 0;
  int workspaceTabIndex = 0;
  final visited = <int>{0};
  String lastWorkspace = 'consumer';

  void _openMenu() {
    final state = _scaffoldKey.currentState;
    if (state == null) return;
    if (Directionality.of(context) == TextDirection.rtl) {
      state.openDrawer();
    } else {
      state.openEndDrawer();
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = AppScope.of(context);
    final l10n = PncStrings.of(context);
    if (c.error != null) {
      return Scaffold(
        appBar: AppBar(title: Text(l10n.appTitle)),
        body: PageBody(
          children: [
            const PageHeading(
              'Let’s reconnect',
              subtitle:
                  'We couldn’t load your account. Your saved records are still on the server.',
            ),
            Info(c.error!, warning: true),
            TaskButton(label: 'Reload account', task: (_) async => c.refresh()),
            TaskButton(label: l10n.signOut, task: (_) async => c.logout()),
          ],
        ),
      );
    }
    if (c.profile.isEmpty) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    if (lastWorkspace != c.workspace) {
      lastWorkspace = c.workspace;
      workspaceTabIndex = 0;
      consumerTabIndex = 0;
      visited
        ..clear()
        ..add(0);
    }

    final isRtl = Directionality.of(context) == TextDirection.rtl;
    final menuDrawer = PncDrawer(
      onSelectWorkspace: (next) {
        Navigator.of(context).pop();
        c.setWorkspace(next);
      },
    );

    // Consumer Workspace — 3 bottom tabs (Home, Bookings, Profile) matching
    // Consumer PDF Pages 2 & 4 + attached Profile screenshot!
    if (c.workspace == 'consumer') {
      final consumerPages = [
        GuidedBookingFlow(
          onOpenMenu: _openMenu,
          gpsLoader: widget.gpsLoader,
          routePreviewLoader: widget.routePreviewLoader,
        ),
        SafeArea(
          bottom: false,
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 10, 16, 0),
                child: Row(
                  children: [
                    const LanguagePill(),
                    const Spacer(),
                    PncPillMenuButton(onPressed: _openMenu),
                  ],
                ),
              ),
              const Expanded(child: BookingsPage()),
            ],
          ),
        ),
        AccountPage(onOpenMenu: _openMenu),
      ];

      final hideNav =
          consumerTabIndex == 0 && c.bookingFlow.step == BookingStep.route;

      return PopScope(
        canPop: consumerTabIndex == 0,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) setState(() => consumerTabIndex = 0);
        },
        child: Scaffold(
          key: _scaffoldKey,
          drawer: isRtl ? menuDrawer : null,
          endDrawer: isRtl ? null : menuDrawer,
          body: IndexedStack(index: consumerTabIndex, children: consumerPages),
          bottomNavigationBar: hideNav
              ? null
              : DecoratedBox(
                  decoration: BoxDecoration(
                    border: Border(
                      top: BorderSide(
                        color: PncAccentTheme.of(context).hairline,
                        width: 0.7,
                      ),
                    ),
                  ),
                  child: NavigationBar(
                    height: 66,
                    selectedIndex: consumerTabIndex,
                    onDestinationSelected: (idx) {
                      FocusScope.of(context).unfocus();
                      setState(() => consumerTabIndex = idx);
                    },
                    destinations: const [
                      NavigationDestination(
                        icon: Icon(Icons.home_outlined),
                        selectedIcon: Icon(Icons.home_rounded),
                        label: 'Home',
                      ),
                      NavigationDestination(
                        icon: Icon(Icons.calendar_today_outlined),
                        selectedIcon: Icon(Icons.calendar_today_rounded),
                        label: 'Bookings',
                      ),
                      NavigationDestination(
                        icon: Icon(Icons.person_outline_rounded),
                        selectedIcon: Icon(Icons.person_rounded),
                        label: 'Profile',
                      ),
                    ],
                  ),
                ),
        ),
      );
    }

    // Provider Workspace (4 bottom tabs matching Provider PDF Pages 3, 9, 10:
    // Dashboard, Requests, Earnings, Profile) & Admin Workspace!
    final pages = switch (c.workspace) {
      'provider' => [
        ProviderDashboard(onOpenMenu: _openMenu),
        const SafeArea(bottom: false, child: BookingsPage(provider: true)),
        const SafeArea(bottom: false, child: EarningsPage()),
        PublicProviderPage(id: c.userId ?? '', embedded: true),
      ],
      _ => const [
        AdminDashboard(),
        AdminQueues(),
        AdminList(kind: 'cases'),
        AdminSettings(),
      ],
    };
    final labels = switch (c.workspace) {
      'provider' => ['Dashboard', 'Requests', 'Earnings', 'Profile'],
      _ => ['Overview', 'Queues', 'Cases', 'Settings'],
    };
    final icons = switch (c.workspace) {
      'provider' => const [
        Icons.home_outlined,
        Icons.calendar_today_outlined,
        Icons.attach_money_rounded,
        Icons.person_outline_rounded,
      ],
      _ => const [
        Icons.dashboard_outlined,
        Icons.fact_check_outlined,
        Icons.support_agent,
        Icons.settings_outlined,
      ],
    };

    final content = IndexedStack(
      key: ValueKey(c.workspace),
      index: workspaceTabIndex,
      children: [
        for (var i = 0; i < pages.length; i++)
          visited.contains(i) ? pages[i] : const SizedBox.shrink(),
      ],
    );
    final workspaceBody =
        c.workspace == 'admin' ? AdminGate(child: content) : content;

    return PopScope(
      canPop: workspaceTabIndex == 0,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop) setState(() => workspaceTabIndex = 0);
      },
      child: Scaffold(
        key: _scaffoldKey,
        drawer: isRtl ? menuDrawer : null,
        endDrawer: isRtl ? null : menuDrawer,
        body: c.workspace == 'provider'
            ? workspaceBody
            : SafeArea(
                child: Column(
                  children: [
                    GuidedTopBar(
                      onOpenMenu: _openMenu,
                      center: Center(
                        child: Text(
                          l10n.adminWorkspace,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                      ),
                    ),
                    Expanded(
                      child: LayoutBuilder(
                        builder: (context, size) {
                          if (size.maxWidth < 700) return workspaceBody;
                          return Row(
                            children: [
                              NavigationRail(
                                selectedIndex: workspaceTabIndex,
                                onDestinationSelected: (v) => setState(() {
                                  workspaceTabIndex = v;
                                  visited.add(v);
                                }),
                                labelType: NavigationRailLabelType.all,
                                destinations: List.generate(
                                  labels.length,
                                  (i) => NavigationRailDestination(
                                    icon: Icon(icons[i]),
                                    label: Text(labels[i]),
                                  ),
                                ),
                              ),
                              const VerticalDivider(width: 1),
                              Expanded(child: workspaceBody),
                            ],
                          );
                        },
                      ),
                    ),
                  ],
                ),
              ),
        bottomNavigationBar: MediaQuery.sizeOf(context).width < 700
            ? DecoratedBox(
                decoration: BoxDecoration(
                  border: Border(
                    top: BorderSide(
                      color: PncAccentTheme.of(context).hairline,
                      width: 0.7,
                    ),
                  ),
                ),
                child: NavigationBar(
                  height: 66,
                  selectedIndex: workspaceTabIndex,
                  onDestinationSelected: (v) {
                    FocusScope.of(context).unfocus();
                    setState(() {
                      workspaceTabIndex = v;
                      visited.add(v);
                    });
                  },
                  destinations: List.generate(
                    labels.length,
                    (i) => NavigationDestination(
                      icon: Icon(icons[i]),
                      label: labels[i],
                    ),
                  ),
                ),
              )
            : null,
      ),
    );
  }
}

/// Top-right 3-horizontal-pill slide-over menu drawer expanding the Profile &
/// Settings experience from the attached screenshot (plus workspace switching
/// for approved Providers and Admins!).
class PncDrawer extends StatelessWidget {
  final ValueChanged<String> onSelectWorkspace;
  const PncDrawer({super.key, required this.onSelectWorkspace});

  @override
  Widget build(BuildContext context) {
    final c = AppScope.of(context);
    final p = c.profile;
    final t = Theme.of(context);
    final colors = t.colorScheme;
    final accent = PncAccentTheme.of(context);
    final dark = t.brightness == Brightness.dark;
    final displayName = '${p['display_name'] ?? "Park N' Charge"}';
    final email = '${c.api.client.auth.currentUser?.email ?? ''}';
    final strikes = whole(p['consecutive_strikes']);
    final roleLabel = c.administrator
        ? 'Admin'
        : c.provider
            ? 'Provider'
            : 'Consumer';

    Future<void> openFromDrawer(Widget page) async {
      Navigator.of(context).pop();
      await openPage<void>(context, page);
    }

    return Drawer(
      key: const ValueKey('pnc-menu-drawer'),
      width: 318,
      backgroundColor: dark ? PncPalette.darkCanvas : PncPalette.canvas,
      child: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
          children: [
            Row(
              children: [
                Text(
                  'Profile & Menu',
                  style: t.textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const Spacer(),
                IconButton(
                  tooltip: 'Close menu',
                  onPressed: () => Navigator.of(context).pop(),
                  icon: Icon(Icons.close_rounded, color: colors.onSurface),
                ),
              ],
            ),
            const SizedBox(height: 8),
            // Identity card matching screenshot
            Card(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Row(
                  children: [
                    Container(
                      width: 46,
                      height: 46,
                      decoration: const BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: LinearGradient(
                          colors: [PncPalette.emerald, PncPalette.parkingBlue],
                        ),
                      ),
                      alignment: Alignment.center,
                      child: Text(
                        userInitials(displayName),
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w800,
                          fontSize: 16,
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            displayName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: t.textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          if (email.isNotEmpty)
                            Text(
                              email,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: t.textTheme.labelSmall,
                            ),
                        ],
                      ),
                    ),
                    PncBadgePill(roleLabel),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),
            // Grouped Card 1 matching screenshot
            Card(
              clipBehavior: Clip.antiAlias,
              child: Column(
                children: [
                  _DrawerRow(
                    key: const ValueKey('drawer-vehicles'),
                    icon: Icons.directions_car_outlined,
                    title: 'My vehicles',
                    onTap: () => openFromDrawer(const VehiclesPage()),
                  ),
                  Divider(height: 1, indent: 48, color: accent.hairline),
                  _DrawerRow(
                    key: const ValueKey('drawer-saved'),
                    icon: Icons.favorite_border_rounded,
                    title: 'Saved listings',
                    onTap: () => openFromDrawer(const SavedPage()),
                  ),
                  Divider(height: 1, indent: 48, color: accent.hairline),
                  _DrawerRow(
                    key: const ValueKey('drawer-payments'),
                    icon: Icons.account_balance_wallet_outlined,
                    title: 'Payments & receipts',
                    onTap: () => openFromDrawer(const PaymentsPage()),
                  ),
                  Divider(height: 1, indent: 48, color: accent.hairline),
                  _DrawerRow(
                    key: const ValueKey('drawer-messages'),
                    icon: Icons.chat_bubble_outline_rounded,
                    title: 'Messages',
                    onTap: () => openFromDrawer(
                      Scaffold(
                        appBar: AppBar(title: const Text('Messages')),
                        body: const InboxPage(),
                      ),
                    ),
                  ),
                  Divider(height: 1, indent: 48, color: accent.hairline),
                  _DrawerRow(
                    key: const ValueKey('drawer-strikes'),
                    icon: Icons.shield_outlined,
                    title: 'Cancellation meter',
                    subtitle: '$strikes of 3 strikes',
                    onTap: () => openFromDrawer(const RestrictionsPage()),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            // Grouped Card 2 matching screenshot + Workspace Switching
            Card(
              clipBehavior: Clip.antiAlias,
              child: Column(
                children: [
                  if (!c.canViewProviderWorkspace)
                    _DrawerRow(
                      key: const ValueKey('drawer-become-provider'),
                      icon: Icons.swap_horiz_rounded,
                      title: 'Become a provider',
                      subtitle: 'Share your parking or charger',
                      onTap: () =>
                          openFromDrawer(const ProviderApplicationPage()),
                    ),
                  if (c.canViewProviderWorkspace || c.administrator) ...[
                    _DrawerRow(
                      key: const ValueKey('drawer-workspace-consumer'),
                      icon: Icons.directions_car_outlined,
                      title: 'Consumer workspace',
                      active: c.workspace == 'consumer',
                      onTap: () => onSelectWorkspace('consumer'),
                    ),
                    if (c.canViewProviderWorkspace) ...[
                      Divider(height: 1, indent: 48, color: accent.hairline),
                      _DrawerRow(
                        key: const ValueKey('drawer-workspace-provider'),
                        icon: Icons.storefront_outlined,
                        title: c.providerSuspended
                            ? 'Provider workspace (Read-only)'
                            : 'Provider workspace',
                        subtitle: c.providerSuspended
                            ? 'View existing bookings & payment history'
                            : null,
                        active: c.workspace == 'provider',
                        onTap: () => onSelectWorkspace('provider'),
                      ),
                    ],
                    if (c.administrator) ...[
                      Divider(height: 1, indent: 48, color: accent.hairline),
                      _DrawerRow(
                        key: const ValueKey('drawer-workspace-admin'),
                        icon: Icons.admin_panel_settings_outlined,
                        title: 'Admin workspace',
                        active: c.workspace == 'admin',
                        onTap: () => onSelectWorkspace('admin'),
                      ),
                    ],
                  ],
                  Divider(height: 1, indent: 48, color: accent.hairline),
                  _DrawerRow(
                    key: const ValueKey('drawer-reports'),
                    icon: Icons.help_outline_rounded,
                    title: 'Help & report a problem',
                    onTap: () => openFromDrawer(const MyReportsPage()),
                  ),
                  Divider(height: 1, indent: 48, color: accent.hairline),
                  _DrawerRow(
                    key: const ValueKey('drawer-settings'),
                    icon: Icons.wb_sunny_outlined,
                    iconBg: const Color(0xFF0A1D13),
                    iconFg: PncPalette.chargingLime,
                    title: 'Settings',
                    subtitle: 'Appearance, notifications, security',
                    onTap: () => openFromDrawer(const PreferencesPage()),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                const LanguagePill(),
                const Spacer(),
                TextButton.icon(
                  key: const ValueKey('drawer-sign-out'),
                  onPressed: () async {
                    Navigator.of(context).pop();
                    await c.logout();
                  },
                  icon: Icon(
                    Icons.logout_rounded,
                    size: 18,
                    color: dark ? PncPalette.darkRedInk : PncPalette.redInk,
                  ),
                  label: Text(
                    'Log out',
                    style: TextStyle(
                      color: dark ? PncPalette.darkRedInk : PncPalette.redInk,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _DrawerRow extends StatelessWidget {
  final IconData icon;
  final Color? iconBg;
  final Color? iconFg;
  final String title;
  final String? subtitle;
  final bool active;
  final VoidCallback onTap;

  const _DrawerRow({
    super.key,
    required this.icon,
    this.iconBg,
    this.iconFg,
    required this.title,
    this.subtitle,
    this.active = false,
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
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
        child: Row(
          children: [
            Container(
              width: 30,
              height: 30,
              decoration: BoxDecoration(
                color: iconBg ?? accent.groupedSurface,
                borderRadius: BorderRadius.circular(9),
              ),
              alignment: Alignment.center,
              child: Icon(
                icon,
                size: 16,
                color: iconFg ?? colors.onSurface,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: t.textTheme.bodyMedium?.copyWith(
                      fontWeight: active ? FontWeight.w800 : FontWeight.w600,
                    ),
                  ),
                  if (subtitle != null)
                    Text(subtitle!, style: t.textTheme.labelSmall),
                ],
              ),
            ),
            if (active)
              Container(
                width: 8,
                height: 8,
                decoration: const BoxDecoration(
                  color: PncPalette.emerald,
                  shape: BoxShape.circle,
                ),
              )
            else
              Icon(
                Icons.chevron_right_rounded,
                size: 18,
                color: colors.onSurfaceVariant,
              ),
          ],
        ),
      ),
    );
  }
}
