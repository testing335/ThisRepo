import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../core/domain.dart';
import '../core/l10n.dart';
import '../core/session.dart';
import '../core/theme.dart';

// Original export icon paths; Android supplies its own device chrome.
class PncIcon extends StatelessWidget {
  final String name;
  final double size;
  final Color? color;
  const PncIcon(this.name, {super.key, this.size = 24, this.color});
  @override
  Widget build(BuildContext context) => Image.asset(
    'assets/pnc-icons/$name.png',
    width: size,
    height: size,
    color: color ?? Theme.of(context).colorScheme.onSurfaceVariant,
    colorBlendMode: BlendMode.srcIn,
    excludeFromSemantics: true,
    filterQuality: FilterQuality.high,
  );
}

/// Custom-painted Park N Charge "P⚡" emblem + optional wordmark matching the
/// launch and sign-in brand identity.
class PncBrandMark extends StatelessWidget {
  final double size;
  final bool showWordmark;
  final bool darkSurface;
  const PncBrandMark({
    super.key,
    this.size = 44,
    this.showWordmark = true,
    this.darkSurface = false,
  });

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final colors = t.colorScheme;
    final dark = t.brightness == Brightness.dark;
    final letterColor =
        darkSurface || dark ? Colors.white : colors.primary;
    final boltColor = PncAccentTheme.of(context).lime;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          width: size * 1.15,
          height: size,
          child: CustomPaint(
            painter: _PncBoltMarkPainter(
              letterColor: letterColor,
              boltColor: boltColor,
            ),
          ),
        ),
        if (showWordmark) ...[
          const SizedBox(height: 6),
          Text(
            'Park N Charge',
            style: t.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w700,
              color: darkSurface || dark ? Colors.white : colors.onSurface,
              letterSpacing: -0.3,
            ),
          ),
        ],
      ],
    );
  }
}

class _PncBoltMarkPainter extends CustomPainter {
  final Color letterColor;
  final Color boltColor;
  const _PncBoltMarkPainter({
    required this.letterColor,
    required this.boltColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    // Bold slightly-italic geometric "P"
    final pPath = Path()
      ..moveTo(w * 0.14, h * 0.94)
      ..lineTo(w * 0.30, h * 0.08)
      ..lineTo(w * 0.64, h * 0.08)
      ..cubicTo(w * 0.84, h * 0.08, w * 0.88, h * 0.24, w * 0.84, h * 0.40)
      ..cubicTo(w * 0.80, h * 0.56, w * 0.68, h * 0.64, w * 0.50, h * 0.64)
      ..lineTo(w * 0.37, h * 0.64)
      ..lineTo(w * 0.32, h * 0.94)
      ..close();
    final counter = Path()
      ..moveTo(w * 0.44, h * 0.24)
      ..lineTo(w * 0.58, h * 0.24)
      ..cubicTo(w * 0.66, h * 0.24, w * 0.68, h * 0.31, w * 0.66, h * 0.38)
      ..cubicTo(w * 0.64, h * 0.45, w * 0.58, h * 0.48, w * 0.50, h * 0.48)
      ..lineTo(w * 0.40, h * 0.48)
      ..close();
    final combined = Path.combine(PathOperation.difference, pPath, counter);
    canvas.drawPath(combined, Paint()..color = letterColor);

    // Crisp lime lightning bolt nestled on the right
    final bolt = Path()
      ..moveTo(w * 0.78, h * 0.30)
      ..lineTo(w * 0.64, h * 0.63)
      ..lineTo(w * 0.75, h * 0.63)
      ..lineTo(w * 0.68, h * 0.96)
      ..lineTo(w * 0.92, h * 0.54)
      ..lineTo(w * 0.80, h * 0.54)
      ..close();
    canvas.drawPath(bolt, Paint()..color = boltColor);
  }

  @override
  bool shouldRepaint(covariant _PncBoltMarkPainter old) =>
      old.letterColor != letterColor || old.boltColor != boltColor;
}

/// Top-left Eng | اردو full-pill toggle with deep forest-teal active thumb
/// matching Screens 3 & 4 of the reference design. Always LTR so visual
/// position stays identical in English and Urdu.
class LanguagePill extends StatelessWidget {
  const LanguagePill({super.key});

  @override
  Widget build(BuildContext context) {
    final controller = AppScope.maybeOf(context);
    final isUrdu = controller?.isUrdu ?? false;
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final accent = PncAccentTheme.of(context);
    final duration = MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : const Duration(milliseconds: 180);

    Widget segment(String text, bool active, String code) => Semantics(
      button: true,
      selected: active,
      label: code == 'ur'
          ? 'Switch language to Urdu'
          : 'Switch language to English',
      child: GestureDetector(
        key: ValueKey('lang-$code'),
        behavior: HitTestBehavior.opaque,
        onTap: () => controller?.selectLanguage(code),
        child: AnimatedContainer(
          duration: duration,
          curve: Curves.easeOutCubic,
          constraints: const BoxConstraints(minHeight: 30, minWidth: 44),
          alignment: Alignment.center,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
          decoration: BoxDecoration(
            color: active ? colors.primary : Colors.transparent,
            borderRadius: BorderRadius.circular(20),
          ),
          child: Text(
            text,
            style: theme.textTheme.labelMedium?.copyWith(
              fontSize: 12.5,
              color: active ? colors.onPrimary : colors.onSurfaceVariant,
              fontWeight: active ? FontWeight.w700 : FontWeight.w500,
            ),
          ),
        ),
      ),
    );

    return Directionality(
      textDirection: TextDirection.ltr,
      child: Container(
        key: const ValueKey('language-pill'),
        padding: const EdgeInsets.all(3),
        decoration: BoxDecoration(
          color: accent.controlTrack,
          borderRadius: BorderRadius.circular(22),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            segment('Eng', !isUrdu, 'en'),
            segment('اردو', isUrdu, 'ur'),
          ],
        ),
      ),
    );
  }
}

/// Consistent top bar for the signed-in booking flow:
/// Eng | اردو stays at physical top-left and the three-bar menu stays at
/// physical top-right, even when the interface switches to Urdu (RTL).
class GuidedTopBar extends StatelessWidget {
  final VoidCallback onOpenMenu;
  final Widget? center;
  final EdgeInsets padding;
  final bool floating;

  const GuidedTopBar({
    super.key,
    required this.onOpenMenu,
    this.center,
    this.padding = const EdgeInsets.fromLTRB(20, 10, 14, 6),
    this.floating = false,
  });

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final l10n = PncStrings.of(context);
    final menuBtn = IconButton(
      key: const ValueKey('top-right-menu'),
      tooltip: l10n.openMenu,
      onPressed: onOpenMenu,
      constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
      icon: Icon(Icons.menu_rounded, color: colors.onSurface, size: 26),
    );

    return Directionality(
      textDirection: TextDirection.ltr,
      child: Padding(
        padding: floating ? const EdgeInsets.fromLTRB(16, 8, 16, 8) : padding,
        child: Row(
          children: [
            if (floating)
              Container(
                decoration: BoxDecoration(
                  color: colors.surface,
                  borderRadius: BorderRadius.circular(24),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.12),
                      blurRadius: 10,
                      offset: const Offset(0, 2),
                    ),
                  ],
                ),
                child: const LanguagePill(),
              )
            else
              const LanguagePill(),
            if (center != null) ...[
              const SizedBox(width: 8),
              Expanded(child: center!),
              const SizedBox(width: 8),
            ] else
              const Spacer(),
            if (floating)
              Container(
                decoration: BoxDecoration(
                  color: colors.surface,
                  shape: BoxShape.circle,
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.12),
                      blurRadius: 10,
                      offset: const Offset(0, 2),
                    ),
                  ],
                ),
                child: menuBtn,
              )
            else
              menuBtn,
          ],
        ),
      ),
    );
  }
}

class ConsumerFooter extends StatelessWidget {
  final Widget child;
  const ConsumerFooter({super.key, required this.child});
  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final accent = PncAccentTheme.of(context);
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: t.scaffoldBackgroundColor,
        border: Border(top: BorderSide(color: accent.hairline, width: 0.6)),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
          child: SizedBox(width: double.infinity, child: child),
        ),
      ),
    );
  }
}

class ServiceBadge extends StatelessWidget {
  final String service;
  const ServiceBadge(this.service, {super.key});
  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final accent = PncAccentTheme.of(context);
    final l10n = PncStrings.of(context);
    final isCharging = service == 'charging' || service == 'combined';
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: c.primaryContainer,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (isCharging) ...[
            Container(
              width: 7,
              height: 7,
              decoration: BoxDecoration(
                color: accent.lime,
                shape: BoxShape.circle,
              ),
            ),
            const SizedBox(width: 6),
          ],
          Flexible(
            child: Text(
              l10n.serviceName(service),
              softWrap: true,
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                color: c.onPrimaryContainer,
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

String listingRate(Json l) =>
    '${money(l['rate_minor'])} / ${whole(l['unit_minutes'] ?? 60) == 60 ? 'hr' : '${whole(l['unit_minutes'] ?? 60)} min'}';

String compactRate(Json l) {
  final major = whole(l['rate_minor']) ~/ 100;
  final unit = whole(l['unit_minutes'] ?? 60);
  final suffix = unit == 60
      ? 'hr'
      : unit == 1440
          ? 'day'
          : '${unit}m';
  return 'PKR $major/$suffix';
}

// Uses the same authenticated signing and download checks as existing file views.
class ListingPhoto extends StatefulWidget {
  final Json listing;
  final double height;
  const ListingPhoto({super.key, required this.listing, this.height = 116});
  @override
  State<ListingPhoto> createState() => _ListingPhotoState();
}

class _ListingPhotoState extends State<ListingPhoto> {
  Future<Uint8List>? photo;
  Object? apiIdentity;
  String? fileId;
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _load();
  }

  @override
  void didUpdateWidget(covariant ListingPhoto oldWidget) {
    super.didUpdateWidget(oldWidget);
    _load();
  }

  void _load() {
    final api = AppScope.of(context).api;
    final files = records(widget.listing['photos'])
        .where(
          (f) =>
              f['scan_status'] == 'clean' &&
              f['removed_at'] == null &&
              f['superseded_at'] == null,
        )
        .toList();
    final id = files.isEmpty ? null : '${files.first['id']}';
    if (apiIdentity == api && fileId == id) return;
    apiIdentity = api;
    fileId = id;
    photo = id == null
        ? null
        : () async {
            final signed = await api.edge('files', {'id': id});
            return api.downloadEvidence(Uri.parse('${signed['url']}'));
          }();
  }

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final placeholder = Semantics(
      label: 'Listing photo unavailable',
      child: ColoredBox(
        color: c.primaryContainer,
        child: Center(
          child: PncIcon(
            widget.listing['service_type'] == 'parking' ? 'park' : 'bolt',
            size: 32,
            color: c.primary,
          ),
        ),
      ),
    );
    return ClipRRect(
      borderRadius: BorderRadius.circular(14),
      child: SizedBox(
        height: widget.height,
        width: double.infinity,
        child: photo == null
            ? placeholder
            : FutureBuilder<Uint8List>(
                future: photo,
                builder: (context, state) => state.hasData
                    ? Image.memory(
                        state.data!,
                        fit: BoxFit.cover,
                        semanticLabel: 'Listing photo',
                        errorBuilder: (_, e, s) => placeholder,
                      )
                    : placeholder,
              ),
      ),
    );
  }
}

class ListingSummaryCard extends StatelessWidget {
  final Json listing;
  final VoidCallback? onTap;
  const ListingSummaryCard({super.key, required this.listing, this.onTap});
  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context), l = listing;
    final details = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ServiceBadge('${l['service_type']}'),
        const SizedBox(height: 8),
        Text(
          '${l['title'] ?? 'Saved space'}',
          style: t.textTheme.titleMedium?.copyWith(
            fontSize: 16,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          ratingText(l['rating'], l['review_count']),
          style: t.textTheme.bodySmall?.copyWith(fontSize: 12),
        ),
        if (l['distance_km'] != null)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(
              '${number(l['distance_km']).toStringAsFixed(1)} km · straight-line distance',
              style: t.textTheme.bodySmall?.copyWith(fontSize: 12),
            ),
          ),
        const SizedBox(height: 8),
        Text(
          listingRate(l),
          style: t.textTheme.titleSmall?.copyWith(
            color: t.colorScheme.primary,
            fontWeight: FontWeight.w700,
          ),
        ),
        if (l['available'] == false)
          Text(
            'Currently unavailable',
            style: t.textTheme.bodySmall?.copyWith(color: t.colorScheme.error),
          ),
      ],
    );
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: LayoutBuilder(
            builder: (context, size) =>
                size.maxWidth >= 290 &&
                        MediaQuery.textScalerOf(context).scale(14) <= 20
                    ? Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          SizedBox(width: 98, child: ListingPhoto(listing: l)),
                          const SizedBox(width: 14),
                          Expanded(child: details),
                        ],
                      )
                    : Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          ListingPhoto(listing: l),
                          const SizedBox(height: 14),
                          details,
                        ],
                      ),
          ),
        ),
      ),
    );
  }
}

class DetailRows extends StatelessWidget {
  final Map<String, dynamic> values;
  const DetailRows(this.values, {super.key});
  @override
  Widget build(BuildContext context) => Card(
    child: Padding(
      padding: const EdgeInsets.all(18),
      child: Column(
        children: [
          for (final e in values.entries.where((e) => e.value != null))
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Text(
                      e.key,
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Text(
                      '${e.value}',
                      textAlign: TextAlign.end,
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    ),
  );
}

DateTime? _local(dynamic value) =>
    DateTime.tryParse('$value')?.toUtc().add(const Duration(hours: 5));
String bookingDate(dynamic value) {
  final d = _local(value);
  return d == null
      ? '—'
      : '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}';
}

String bookingClock(dynamic value) {
  final d = _local(value);
  return d == null
      ? '—'
      : '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';
}

/// Booking Confirmation header matching Screens 7 (Awaiting provider approval)
/// and 9 (Confirmed) of the reference design: large lime checkmark circle,
/// clear heading, amber awaiting banner or pastel-lime Confirmed pill.
class BookingStatusHeader extends StatelessWidget {
  final Json booking;
  const BookingStatusHeader({super.key, required this.booking});
  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final colors = t.colorScheme;
    final accent = PncAccentTheme.of(context);
    final l10n = PncStrings.of(context);
    final pending = booking['status'] == 'pending';
    final dark = t.brightness == Brightness.dark;
    final amberBg = dark ? PncPalette.darkAmberSoft : PncPalette.amberSoft;
    final amberFg = dark ? PncPalette.darkAmberInk : PncPalette.amberInk;
    final confirmedFg = dark
        ? PncPalette.darkLimeOnSoft
        : colors.onSecondaryContainer;
    final confirmedIcon = dark ? accent.lime : PncPalette.limeBadgeInk;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Column(
        children: [
          Container(
            width: 68,
            height: 68,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: accent.lime,
            ),
            child: Icon(
              Icons.check_rounded,
              size: 36,
              color: accent.onLime,
            ),
          ),
          const SizedBox(height: 14),
          Text(
            pending ? l10n.awaitingApproval : l10n.confirmedStatus,
            textAlign: TextAlign.center,
            style: t.textTheme.headlineMedium,
          ),
          const SizedBox(height: 6),
          Text(
            pending ? l10n.awaitingApprovalBody : l10n.confirmedBody,
            textAlign: TextAlign.center,
            style: t.textTheme.bodyMedium?.copyWith(
              color: colors.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 16),
          if (pending)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
              decoration: BoxDecoration(
                color: amberBg,
                borderRadius: BorderRadius.circular(14),
                border: dark
                    ? Border.all(color: amberFg.withValues(alpha: 0.3))
                    : null,
              ),
              child: Column(
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.hourglass_top_rounded,
                        size: 16,
                        color: amberFg,
                      ),
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text(
                          l10n.awaitingApproval,
                          textAlign: TextAlign.center,
                          style: t.textTheme.labelLarge?.copyWith(
                            color: amberFg,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 3),
                  Text(
                    '${bookingDate(booking['starts_at'])} · ${bookingClock(booking['starts_at'])}–${bookingClock(booking['ends_at'])}',
                    textAlign: TextAlign.center,
                    style: t.textTheme.bodySmall?.copyWith(color: amberFg),
                  ),
                ],
              ),
            )
          else
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
              decoration: BoxDecoration(
                color: accent.limeContainer,
                borderRadius: BorderRadius.circular(20),
                border: dark
                    ? Border.all(color: accent.lime.withValues(alpha: 0.35))
                    : null,
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.check_circle_rounded,
                    size: 16,
                    color: confirmedIcon,
                  ),
                  const SizedBox(width: 6),
                  Flexible(
                    child: Text(
                      '${l10n.confirmedStatus} · ${bookingDate(booking['starts_at'])} · ${bookingClock(booking['starts_at'])}–${bookingClock(booking['ends_at'])}',
                      textAlign: TextAlign.center,
                      style: t.textTheme.labelMedium?.copyWith(
                        color: confirmedFg,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
