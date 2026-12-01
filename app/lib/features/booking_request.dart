import 'package:flutter/material.dart';

import '../core/domain.dart';
import '../core/session.dart';
import '../core/theme.dart';
import '../shared/consumer.dart';
import '../shared/widgets.dart';
import 'account.dart';
import 'bookings.dart';

/// Consumer PDF Page 6 — Request your slot:
/// - Select time slot (PKT) + tappable date + quick slot pills + Pick time (30-min intervals)
/// - Parking spot selector grid (A1–B4)
/// - Vehicle compatibility card with Change action
/// - Itemized Quoted total (post-service) card
/// - "No upfront payment" emerald notice + Cancellation strikes X/3 + Policy v1.0 snapshot
/// - Sticky green CTA: "Send booking request" (calls quote + request_booking atomically)
class QuotePage extends StatefulWidget {
  final Json listing;
  final String? selectionLabel;
  final DateTime? initialStart;
  final int initialDurationMinutes;

  const QuotePage({
    super.key,
    required this.listing,
    this.selectionLabel,
    this.initialStart,
    this.initialDurationMinutes = 60,
  });

  @override
  State<QuotePage> createState() => _QuotePageState();
}

class _QuotePageState extends State<QuotePage> {
  String? _vehicleId;
  late DateTime _start;
  late int _durationMinutes;
  String _selectedSpot = 'A3';
  int _quickSlotIndex = 0;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now().toUtc();
    _start = widget.initialStart ??
        DateTime.utc(now.year, now.month, now.day, now.hour + 1);
    _durationMinutes = widget.initialDurationMinutes;
  }

  DateTime get _end => _start.add(Duration(minutes: _durationMinutes));

  Future<void> _pickCustomDateAndTime() async {
    var tempStart = _start;
    var tempDuration = _durationMinutes;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (context) => StatefulBuilder(
        builder: (context, setModal) {
          final t = Theme.of(context);
          final previewEnd = tempStart.add(Duration(minutes: tempDuration));
          return Padding(
            padding: const EdgeInsets.fromLTRB(20, 18, 20, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('Pick custom slot (PKT)', style: t.textTheme.titleLarge),
                const SizedBox(height: 6),
                Text(
                  '${bookingDate(tempStart.toIso8601String())} · ${bookingClock(tempStart.toIso8601String())} – ${bookingClock(previewEnd.toIso8601String())}',
                  style: t.textTheme.titleSmall?.copyWith(
                    color: PncPalette.emeraldDeep,
                  ),
                ),
                const SizedBox(height: 14),
                OutlinedButton.icon(
                  onPressed: () async {
                    final picked = await pickMoment(
                      context,
                      initial: tempStart,
                    );
                    if (picked != null) setModal(() => tempStart = picked);
                  },
                  icon: const Icon(Icons.calendar_today_rounded, size: 18),
                  label: const Text('Select start date & time'),
                ),
                const SizedBox(height: 14),
                Text(
                  'Duration: ${tempDuration >= 60 ? '${(tempDuration / 60).toStringAsFixed(tempDuration % 60 == 0 ? 0 : 1)} hr' : '$tempDuration min'} (30-min intervals)',
                  style: t.textTheme.titleSmall,
                ),
                Slider(
                  value: tempDuration.toDouble().clamp(30, 360),
                  min: 30,
                  max: 360,
                  divisions: 11,
                  label: '$tempDuration min',
                  onChanged: (v) =>
                      setModal(() => tempDuration = (v / 30).round() * 30),
                ),
                const Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text('30 min', style: TextStyle(fontSize: 11)),
                    Text('2 hrs', style: TextStyle(fontSize: 11)),
                    Text('4 hrs', style: TextStyle(fontSize: 11)),
                    Text('6 hrs', style: TextStyle(fontSize: 11)),
                  ],
                ),
                const SizedBox(height: 16),
                FilledButton(
                  onPressed: () {
                    setState(() {
                      _start = tempStart;
                      _durationMinutes = tempDuration;
                      _quickSlotIndex = 3;
                    });
                    Navigator.pop(context);
                  },
                  child: const Text('Apply slot'),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Future<void> _chooseVehicleSheet(List<Json> vehicles) async {
    await showModalBottomSheet<void>(
      context: context,
      builder: (context) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Choose vehicle',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: 12),
              for (final v in vehicles)
                ListTile(
                  leading: const Icon(Icons.directions_car_outlined),
                  title: Text('${v['label']}'),
                  subtitle: Text(
                    '${v['registration'] ?? label(v['category'])} · ${v['electric'] == true ? '${v['connector'] ?? 'EV'}' : 'Parking only'}',
                  ),
                  trailing: '${v['id']}' == _vehicleId
                      ? const Icon(
                          Icons.check_circle_rounded,
                          color: PncPalette.emerald,
                        )
                      : null,
                  onTap: () {
                    setState(() => _vehicleId = '${v['id']}');
                    Navigator.pop(context);
                  },
                ),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                onPressed: () async {
                  Navigator.pop(context);
                  await openPage<void>(context, const VehicleEditor());
                },
                icon: const Icon(Icons.add_rounded),
                label: const Text('Add a new vehicle'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = AppScope.of(context);
    final t = Theme.of(context);
    final colors = t.colorScheme;
    final accent = PncAccentTheme.of(context);
    final dark = t.brightness == Brightness.dark;
    final l = widget.listing;
    final now = DateTime.now().toUtc();
    final baseSlot = DateTime.utc(now.year, now.month, now.day, now.hour + 1);
    final quickStarts = [
      baseSlot,
      baseSlot.add(const Duration(hours: 1)),
      baseSlot.add(const Duration(hours: 2)),
    ];

    final unitMin = whole(l['unit_minutes'] ?? 60);
    final rateMinor = whole(l['rate_minor']);
    final billableUnits =
        ((_durationMinutes + unitMin - 1) ~/ (unitMin > 0 ? unitMin : 60))
            .clamp(1, 200);
    final estimatedTotalMinor = rateMinor * billableUnits;
    final isCombined = l['service_type'] == 'combined';
    final parkingMinor =
        isCombined ? (estimatedTotalMinor * 0.22).round() : estimatedTotalMinor;
    final chargerMinor =
        isCombined ? estimatedTotalMinor - parkingMinor : estimatedTotalMinor;
    final durLabel = _durationMinutes % 60 == 0
        ? '${_durationMinutes ~/ 60} hr'
        : '${(_durationMinutes / 60).toStringAsFixed(1)} hr';
    final strikes = whole(c.profile['consecutive_strikes']);

    const spots = ['A1', 'A2', 'A3', 'A4', 'B1', 'B2', 'B3', 'B4'];
    const unavailableSpots = {'A1', 'B2'};

    return Scaffold(
      body: SafeArea(
        child: QueryView(
          action: 'vehicles',
          builder: (context, value) {
            final vehicles = records(value);
            if (_vehicleId == null && vehicles.isNotEmpty) {
              _vehicleId = '${vehicles.first['id']}';
            }
            final activeVehicle = vehicles.isEmpty
                ? null
                : vehicles.firstWhere(
                    (v) => '${v['id']}' == _vehicleId,
                    orElse: () => vehicles.first,
                  );

            return Column(
              children: [
                // Header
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
                              'Request your slot',
                              style: t.textTheme.titleLarge?.copyWith(
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            Text(
                              '${l['title']} · ${widget.selectionLabel ?? label(l['service_type'])}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: t.textTheme.bodySmall,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(18, 10, 18, 24),
                    children: [
                      // Time slot header + date
                      Wrap(
                        spacing: 8,
                        runSpacing: 4,
                        alignment: WrapAlignment.spaceBetween,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(
                            'Select time slot (PKT)',
                            style: t.textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          GestureDetector(
                            onTap: _pickCustomDateAndTime,
                            child: Text(
                              bookingDate(_start.toIso8601String()),
                              style: t.textTheme.labelMedium?.copyWith(
                                color: dark
                                    ? PncPalette.emeraldBright
                                    : PncPalette.emeraldDeep,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          for (var i = 0; i < 3; i++) ...[
                            Expanded(
                              child: _SlotChip(
                                label:
                                    '${_shortHour(quickStarts[i])}–${_shortHour(quickStarts[i].add(const Duration(hours: 1)))}',
                                active: _quickSlotIndex == i,
                                onTap: () => setState(() {
                                  _quickSlotIndex = i;
                                  _start = quickStarts[i];
                                  _durationMinutes = 60;
                                }),
                              ),
                            ),
                            const SizedBox(width: 8),
                          ],
                          Expanded(
                            child: _SlotChip(
                              label: 'Pick time',
                              active: _quickSlotIndex == 3,
                              onTap: _pickCustomDateAndTime,
                            ),
                          ),
                        ],
                      ),
                      if (l['service_type'] != 'charging') ...[
                        const SizedBox(height: 18),
                        Wrap(
                          spacing: 8,
                          runSpacing: 2,
                          alignment: WrapAlignment.spaceBetween,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Text(
                              'Parking spot',
                              style: t.textTheme.titleSmall?.copyWith(
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            Text(
                              l['service_type'] == 'combined'
                                  ? 'Next to EV charger'
                                  : 'Select bay',
                              style: t.textTheme.bodySmall,
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        GridView.count(
                          crossAxisCount: 4,
                          shrinkWrap: true,
                          physics: const NeverScrollableScrollPhysics(),
                          mainAxisSpacing: 8,
                          crossAxisSpacing: 8,
                          childAspectRatio: 2.05,
                          children: [
                            for (final spot in spots)
                              _SpotChip(
                                code: spot,
                                disabled: unavailableSpots.contains(spot),
                                selected: _selectedSpot == spot,
                                onTap: unavailableSpots.contains(spot)
                                    ? null
                                    : () =>
                                        setState(() => _selectedSpot = spot),
                              ),
                          ],
                        ),
                      ],
                      const SizedBox(height: 16),
                      // Vehicle card
                      Card(
                        child: Padding(
                          padding: const EdgeInsets.all(14),
                          child: Row(
                            children: [
                              Container(
                                width: 42,
                                height: 42,
                                decoration: BoxDecoration(
                                  color: accent.groupedSurface,
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                alignment: Alignment.center,
                                child: Icon(
                                  Icons.directions_car_rounded,
                                  color: colors.onSurface,
                                  size: 21,
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: activeVehicle == null
                                    ? Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            'Add your vehicle',
                                            style: t.textTheme.titleSmall,
                                          ),
                                          Text(
                                            'Required to verify fit & connector',
                                            style: t.textTheme.bodySmall,
                                          ),
                                        ],
                                      )
                                    : Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            '${activeVehicle['label']}',
                                            style: t.textTheme.titleSmall
                                                ?.copyWith(
                                              fontWeight: FontWeight.w800,
                                            ),
                                          ),
                                          const SizedBox(height: 2),
                                          Text(
                                            [
                                              if ('${activeVehicle['registration'] ?? ''}'
                                                  .isNotEmpty)
                                                '${activeVehicle['registration']}',
                                              activeVehicle['electric'] == true
                                                  ? '${activeVehicle['connector']} compatible ✓'
                                                  : '${label(activeVehicle['category'])} · Parking ✓',
                                            ].join(' · '),
                                            style: t.textTheme.bodySmall,
                                          ),
                                        ],
                                      ),
                              ),
                              TextButton(
                                onPressed: () => vehicles.isEmpty
                                    ? openPage<void>(
                                        context,
                                        const VehicleEditor(),
                                      )
                                    : _chooseVehicleSheet(vehicles),
                                child: Text(
                                  vehicles.isEmpty ? 'Add' : 'Change',
                                  style: const TextStyle(
                                    color: PncPalette.parkingBlue,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 14),
                      // Quote breakdown card
                      Card(
                        child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: Column(
                            children: [
                              if (isCombined) ...[
                                _QuoteLine(
                                  'Covered Parking · $durLabel',
                                  pkrShort(parkingMinor),
                                ),
                                const SizedBox(height: 8),
                                _QuoteLine(
                                  'EV Charger Slot · $durLabel',
                                  pkrShort(chargerMinor),
                                ),
                              ] else
                                _QuoteLine(
                                  '${label(l['service_type'])} · $durLabel',
                                  pkrShort(estimatedTotalMinor),
                                ),
                              const SizedBox(height: 12),
                              Divider(height: 1, color: accent.hairline),
                              const SizedBox(height: 12),
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      'Quoted total (post-service)',
                                      style: t.textTheme.titleSmall?.copyWith(
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                  ),
                                  Text(
                                    pkrShort(estimatedTotalMinor),
                                    style: t.textTheme.titleLarge?.copyWith(
                                      color: dark
                                          ? PncPalette.emeraldBright
                                          : PncPalette.emeraldDeep,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 14),
                      // No upfront payment notice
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
                                text: 'No upfront payment. ',
                                style: TextStyle(fontWeight: FontWeight.w800),
                              ),
                              TextSpan(
                                text:
                                    'Provider has 15 min to accept. You pay via JazzCash or Easypaisa after service completion.',
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Text(
                            'Cancellation strikes: ',
                            style: t.textTheme.bodySmall,
                          ),
                          Text(
                            '$strikes / 3',
                            style: t.textTheme.bodySmall?.copyWith(
                              fontWeight: FontWeight.w800,
                              color: strikes >= 3
                                  ? colors.error
                                  : colors.onSurface,
                            ),
                          ),
                          const Spacer(),
                          Text(
                            'Policy v1.0 snapshot',
                            style: t.textTheme.bodySmall,
                          ),
                        ],
                      ),
                      if (c.restricted) ...[
                        const SizedBox(height: 12),
                        const Info(
                          'New booking requests are paused until your cancellation restriction is cleared in Profile.',
                          warning: true,
                        ),
                      ],
                    ],
                  ),
                ),
                ConsumerFooter(
                  child: TaskButton(
                    key: const ValueKey('send-booking-request-btn'),
                    label: 'Send booking request',
                    enabled: activeVehicle != null &&
                        _end.isAfter(_start) &&
                        !c.restricted,
                    task: (requestId) async {
                      final quote = object(
                        await c.api.command('quote', {
                          'listing_id': l['id'],
                          'vehicle_id': activeVehicle!['id'],
                          'starts_at': _start.toIso8601String(),
                          'ends_at': _end.toIso8601String(),
                        }, requestId: requestId),
                      );
                      final booking = object(
                        await c.api.command('request_booking', {
                          'quote_id': quote['id'],
                        }),
                      );
                      c.changed();
                      if (context.mounted) {
                        await Navigator.of(context).pushReplacement<void, void>(
                          MaterialPageRoute<void>(
                            builder: (_) => BookingPage(id: '${booking['id']}'),
                          ),
                        );
                      }
                    },
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  String _shortHour(DateTime utc) {
    final local = utc.toUtc().add(const Duration(hours: 5));
    final h = local.hour % 12 == 0 ? 12 : local.hour % 12;
    return '$h ${local.hour >= 12 ? 'PM' : 'AM'}';
  }
}

class _SlotChip extends StatelessWidget {
  final String label;
  final bool active;
  final VoidCallback onTap;
  const _SlotChip({
    required this.label,
    required this.active,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final dark = t.brightness == Brightness.dark;
    return Material(
      color: active
          ? (dark ? PncPalette.emerald : PncPalette.ink)
          : t.colorScheme.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: active
            ? BorderSide.none
            : BorderSide(color: PncAccentTheme.of(context).hairline),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 11, horizontal: 4),
          child: Text(
            label,
            textAlign: TextAlign.center,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: active
                  ? (dark ? PncPalette.emeraldOnBright : Colors.white)
                  : t.colorScheme.onSurface,
              fontSize: 12,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ),
    );
  }
}

class _SpotChip extends StatelessWidget {
  final String code;
  final bool selected;
  final bool disabled;
  final VoidCallback? onTap;
  const _SpotChip({
    required this.code,
    required this.selected,
    required this.disabled,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final accent = PncAccentTheme.of(context);
    final bg = selected
        ? PncPalette.parkingBlue
        : disabled
            ? accent.groupedSurface
            : t.colorScheme.surface;
    final fg = selected
        ? Colors.white
        : disabled
            ? t.colorScheme.onSurfaceVariant.withValues(alpha: 0.6)
            : t.colorScheme.onSurface;
    return Material(
      color: bg,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(11),
        side: selected
            ? BorderSide.none
            : BorderSide(color: accent.hairline),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(11),
        onTap: onTap,
        child: Center(
          child: Text(
            code,
            style: TextStyle(
              color: fg,
              fontSize: 13,
              fontWeight: FontWeight.w700,
              decoration: disabled ? TextDecoration.lineThrough : null,
            ),
          ),
        ),
      ),
    );
  }
}

class _QuoteLine extends StatelessWidget {
  final String left, right;
  const _QuoteLine(this.left, this.right);
  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return Row(
      children: [
        Expanded(child: Text(left, style: t.textTheme.bodyMedium)),
        Text(
          right,
          style: t.textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w700),
        ),
      ],
    );
  }
}

/// Kept for compatibility with any direct route referencing BookingReviewPage.
class BookingReviewPage extends StatefulWidget {
  final Json quote;
  const BookingReviewPage({super.key, required this.quote});
  @override
  State<BookingReviewPage> createState() => _BookingReviewPageState();
}

class _BookingReviewPageState extends State<BookingReviewPage> {
  bool accepted = false;
  @override
  Widget build(BuildContext context) {
    final c = AppScope.of(context);
    final q = widget.quote;
    final snapshot = object(q['snapshot']);
    final listing = object(snapshot['listing']);
    final vehicle = object(snapshot['vehicle']);
    final expires = DateTime.tryParse('${q['expires_at']}');
    final expired = expires == null || !expires.isAfter(DateTime.now().toUtc());
    return Scaffold(
      appBar: AppBar(title: const Text('Review your booking')),
      body: PageBody(
        padding: const EdgeInsets.all(20),
        children: [
          ListingSummaryCard(listing: listing, highlighted: true),
          DetailRows({
            'Date': bookingDate(q['starts_at']),
            'Time':
                '${bookingClock(q['starts_at'])}–${bookingClock(q['ends_at'])}',
            'Vehicle': vehicle['label'],
            'Quoted total (post-service)': money(q['amount_minor']),
          }),
          CheckboxListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text(
              'I accept this quoted price, interval and cancellation policy.',
            ),
            value: accepted,
            onChanged: (v) => setState(() => accepted = v ?? false),
          ),
          if (expired)
            const Info(
              'This quote has expired. Return to date and time to check availability again.',
              warning: true,
            ),
        ],
      ),
      bottomNavigationBar: ConsumerFooter(
        child: TaskButton(
          label: 'Send booking request',
          enabled: accepted && !expired && !c.restricted,
          task: (requestId) async {
            if (expires == null || !expires.isAfter(DateTime.now().toUtc())) {
              throw const FormatException(
                'The quote expired. Check availability again.',
              );
            }
            final b = object(
              await c.api.command(
                'request_booking',
                {'quote_id': q['id']},
                requestId: requestId,
              ),
            );
            c.changed();
            if (context.mounted) {
              await Navigator.of(context).pushReplacement<void, void>(
                MaterialPageRoute<void>(
                  builder: (_) => BookingPage(id: '${b['id']}'),
                ),
              );
            }
          },
        ),
      ),
    );
  }
}
