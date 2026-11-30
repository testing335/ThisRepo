import 'package:flutter/material.dart';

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
  int workspaceTabIndex = 0;
  final visited = <int>{0};
  String lastWorkspace = 'consumer';

  void _openMenu() {
    final state = _scaffoldKey.currentState;
    if (state == null) return;
    // In LTR the physical right edge is endDrawer; in RTL it is drawer.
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

    if (c.workspace == 'consumer') {
      return Scaffold(
        key: _scaffoldKey,
        drawer: isRtl ? menuDrawer : null,
        endDrawer: isRtl ? null : menuDrawer,
        body: GuidedBookingFlow(
          onOpenMenu: _openMenu,
          gpsLoader: widget.gpsLoader,
          routePreviewLoader: widget.routePreviewLoader,
        ),
      );
    }

    // Provider and Administrator workspaces share the exact same iOS design
    // system, language toggle, and top-right menu drawer.
    final pages = switch (c.workspace) {
      'provider' => const [
        ProviderDashboard(),
        ProviderListingsPage(),
        BookingsPage(provider: true),
        EarningsPage(),
      ],
      _ => const [
        AdminDashboard(),
        AdminQueues(),
        AdminList(kind: 'cases'),
        AdminSettings(),
      ],
    };
    final labels = switch (c.workspace) {
      'provider' => ['Overview', 'Listings', 'Reservations', 'Earnings'],
      _ => ['Overview', 'Queues', 'Cases', 'Settings'],
    };
    final icons = switch (c.workspace) {
      'provider' => [
        Icons.dashboard_outlined,
        Icons.storefront_outlined,
        Icons.calendar_month_outlined,
        Icons.account_balance_wallet_outlined,
      ],
      _ => [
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
        body: SafeArea(
          child: Column(
            children: [
              GuidedTopBar(
                onOpenMenu: _openMenu,
                center: Center(
                  child: Text(
                    c.workspace == 'provider'
                        ? l10n.providerWorkspace
                        : l10n.adminWorkspace,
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
                      width: 0.5,
                    ),
                  ),
                ),
                child: NavigationBar(
                  height: MediaQuery.textScalerOf(context).scale(14) > 21
                      ? 96
                      : 66,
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

/// Top-right slide-in menu drawer containing profile setup, booking history,
/// reports, authorized workspaces, and sign-out while preserving booking flow
/// progress underneath.
class PncDrawer extends StatelessWidget {
  final ValueChanged<String> onSelectWorkspace;
  const PncDrawer({super.key, required this.onSelectWorkspace});

  @override
  Widget build(BuildContext context) {
    final c = AppScope.of(context);
    final p = c.profile;
    final l10n = PncStrings.of(context);
    final t = Theme.of(context);
    final displayName = '${p['display_name'] ?? 'Park N Charge'}';
    final email = '${c.api.client.auth.currentUser?.email ?? ''}';

    Future<void> openFromDrawer(Widget page) async {
      Navigator.of(context).pop();
      await openPage<void>(context, page);
    }

    // Deep forest-teal App Menu Drawer matching Screen 10 of reference design.
    final drawerDivider = Divider(
      color: Colors.white.withValues(alpha: 0.14),
      height: 24,
      thickness: 0.8,
      indent: 24,
      endIndent: 24,
    );

    return Drawer(
      key: const ValueKey('pnc-menu-drawer'),
      width: 304,
      backgroundColor: PncPalette.drawerTeal,
      child: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 24, 16, 16),
              child: Row(
                children: [
                  Container(
                    width: 48,
                    height: 48,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.86),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.person_rounded,
                      size: 28,
                      color: PncPalette.drawerTeal,
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          displayName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: t.textTheme.titleMedium?.copyWith(
                            color: Colors.white,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        if (email.isNotEmpty)
                          Text(
                            email,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: t.textTheme.bodySmall?.copyWith(
                              color: Colors.white.withValues(alpha: 0.72),
                            ),
                          ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: l10n.closeMenu,
                    onPressed: () => Navigator.of(context).pop(),
                    icon: Icon(
                      Icons.close_rounded,
                      size: 20,
                      color: Colors.white.withValues(alpha: 0.75),
                    ),
                  ),
                ],
              ),
            ),
            drawerDivider,
            Expanded(
              child: ListView(
                padding: const EdgeInsets.symmetric(vertical: 4),
                children: [
                  _DrawerTile(
                    key: const ValueKey('drawer-profile'),
                    icon: Icons.person_outline_rounded,
                    title: l10n.menuProfile,
                    onTap: () => openFromDrawer(
                      Scaffold(
                        appBar: AppBar(title: Text(l10n.menuProfile)),
                        body: const AccountPage(),
                      ),
                    ),
                  ),
                  _DrawerTile(
                    key: const ValueKey('drawer-bookings'),
                    icon: Icons.history_rounded,
                    title: l10n.menuBookingHistory,
                    onTap: () => openFromDrawer(
                      Scaffold(
                        appBar: AppBar(
                          title: Text(l10n.menuBookingHistory),
                        ),
                        body: const BookingsPage(),
                      ),
                    ),
                  ),
                  _DrawerTile(
                    key: const ValueKey('drawer-reports'),
                    icon: Icons.bar_chart_rounded,
                    title: l10n.menuReports,
                    onTap: () => openFromDrawer(const MyReportsPage()),
                  ),
                  _DrawerTile(
                    key: const ValueKey('drawer-notifications'),
                    icon: Icons.notifications_none_rounded,
                    title: l10n.menuNotifications,
                    onTap: () => openFromDrawer(const NotificationsPage()),
                  ),
                  _DrawerTile(
                    key: const ValueKey('drawer-saved'),
                    icon: Icons.favorite_border_rounded,
                    title: l10n.menuSaved,
                    onTap: () => openFromDrawer(const SavedPage()),
                  ),
                  if (!c.provider)
                    _DrawerTile(
                      key: const ValueKey('drawer-become-provider'),
                      icon: Icons.add_business_outlined,
                      iconColor: PncAccentTheme.of(context).lime,
                      title: l10n.menuBecomeProvider,
                      onTap: () =>
                          openFromDrawer(const ProviderApplicationPage()),
                    ),
                  if (c.provider || c.administrator) ...[
                    drawerDivider,
                    _DrawerTile(
                      key: const ValueKey('drawer-workspace-consumer'),
                      icon: Icons.directions_car_outlined,
                      title: l10n.consumerWorkspace,
                      active: c.workspace == 'consumer',
                      onTap: () => onSelectWorkspace('consumer'),
                    ),
                    if (c.provider)
                      _DrawerTile(
                        key: const ValueKey('drawer-workspace-provider'),
                        icon: Icons.storefront_outlined,
                        title: l10n.providerWorkspace,
                        active: c.workspace == 'provider',
                        onTap: () => onSelectWorkspace('provider'),
                      ),
                    if (c.administrator)
                      _DrawerTile(
                        key: const ValueKey('drawer-workspace-admin'),
                        icon: Icons.settings_outlined,
                        title: l10n.adminWorkspace,
                        active: c.workspace == 'admin',
                        onTap: () => onSelectWorkspace('admin'),
                      ),
                  ],
                  drawerDivider,
                  _DrawerTile(
                    key: const ValueKey('drawer-sign-out'),
                    icon: Icons.logout_rounded,
                    iconColor: PncPalette.coralLogout,
                    title: l10n.signOut,
                    onTap: () async {
                      Navigator.of(context).pop();
                      await c.logout();
                    },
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

class _DrawerTile extends StatelessWidget {
  final IconData icon;
  final Color? iconColor;
  final String title;
  final bool active;
  final VoidCallback onTap;

  const _DrawerTile({
    super.key,
    required this.icon,
    this.iconColor,
    required this.title,
    this.active = false,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final accent = PncAccentTheme.of(context);
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
          child: Row(
            children: [
              Icon(
                icon,
                size: 21,
                color: iconColor ?? Colors.white.withValues(alpha: 0.88),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Text(
                  title,
                  style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                    color: Colors.white,
                    fontWeight: active ? FontWeight.w700 : FontWeight.w500,
                  ),
                ),
              ),
              if (active)
                Container(
                  width: 8,
                  height: 8,
                  decoration: BoxDecoration(
                    color: accent.lime,
                    shape: BoxShape.circle,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
