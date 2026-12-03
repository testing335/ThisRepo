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
  final String? initialVehicleId;
  final DateTime? initialStart;
  final int initialDurationMinutes;

  const QuotePage({
    super.key,
    required this.listing,
    this.selectionLabel,
    this.initialVehicleId,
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
  int _quickSlotIndex = 0;
  Json? _serverQuote;
  String _bookingRequestId = newId();
  bool _quoteAccepted = false;
  String? _pendingSubmissionQuoteId;
  bool _bookingAttemptUncertain = false;

  static const _deterministicBookingErrors = {
    'QUOTE_EXPIRED',
    'SLOT_UNAVAILABLE',
    'BOOKING_RESTRICTED',
    'LISTING_CHANGED',
    'LISTING_UNAVAILABLE',
    'OUTSIDE_AVAILABILITY',
    'VEHICLE_INCOMPATIBLE',
    'CONNECTOR_INCOMPATIBLE',
    'UNPAID_SERVICE',
    'INVALID_INTERVAL',
  };

  bool _isDeterministicBookingError(Object error) {
    final s = '$error';
    return _deterministicBookingErrors.any(s.contains);
  }

  @override
  void initState() {
    super.initState();
    final now = DateTime.now().toUtc();
    _vehicleId = widget.initialVehicleId;
    _start = widget.initialStart ??
        DateTime.utc(now.year, now.month, now.day, now.hour + 1);
    _durationMinutes = widget.initialDurationMinutes;
    _quickSlotIndex = widget.initialStart != null ? 3 : 0;
  }

  void _invalidateQuote() {
    _serverQuote = null;
    _quoteAccepted = false;
    _bookingRequestId = newId();
    _pendingSubmissionQuoteId = null;
    _bookingAttemptUncertain = false;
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
                      _invalidateQuote();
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
                    setState(() {
                      _vehicleId = '${v['id']}';
                      _invalidateQuote();
                    });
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
    final durLabel = _durationMinutes % 60 == 0
        ? '${_durationMinutes ~/ 60} hr'
        : '${(_durationMinutes / 60).toStringAsFixed(1)} hr';
    final strikes = whole(c.profile['consecutive_strikes']);
    final resources = records(l['resources']);
    final quote = _serverQuote;
    final quoteExpires = quote == null
        ? null
        : DateTime.tryParse('${quote['expires_at']}');
    final quoteActive = quote != null &&
        quoteExpires != null &&
        quoteExpires.isAfter(DateTime.now().toUtc());
    final quotedAmountMinor =
        quoteActive ? whole(quote['amount_minor']) : estimatedTotalMinor;
    final quotePriceChanged =
        quoteActive && quotedAmountMinor != estimatedTotalMinor;
    final policySnap = quoteActive
        ? object(object(quote['snapshot'])['policy'])
        : object(c.config['policy']);
    final policyRevision = whole(policySnap['revision']);
    final holdMinutes =
        whole(policySnap['hold_minutes']) > 0 ? whole(policySnap['hold_minutes']) : 30;
    final holdsEnabled = policySnap['holds_enabled'] != false;

    return Scaffold(
      body: SafeArea(
        child: QueryView(
          action: 'vehicles',
          data: const {'limit': 50, 'offset': 0},
          builder: (context, value) {
            final vehicles = records(value);
            if (_vehicleId == null &&
                widget.initialVehicleId == null &&
                vehicles.isNotEmpty) {
              _vehicleId = '${vehicles.first['id']}';
            }
            Json? activeVehicle;
            if (_vehicleId != null) {
              for (final v in vehicles) {
                if ('${v['id']}' == _vehicleId) {
                  activeVehicle = v;
                  break;
                }
              }
            }
            final missingSelectedVehicle =
                _vehicleId != null && activeVehicle == null && vehicles.isNotEmpty;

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
                                  _invalidateQuote();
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
                      if (resources.isNotEmpty) ...[
                        const SizedBox(height: 18),
                        Wrap(
                          spacing: 8,
                          runSpacing: 2,
                          alignment: WrapAlignment.spaceBetween,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Text(
                              'Pooled resource capacity',
                              style: t.textTheme.titleSmall?.copyWith(
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            Text(
                              'Assigned on arrival',
                              style: t.textTheme.bodySmall,
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        Card(
                          child: Padding(
                            padding: const EdgeInsets.all(14),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                for (final res in resources) ...[
                                  Row(
                                    children: [
                                      Icon(
                                        res['kind'] == 'charging'
                                            ? Icons.bolt_rounded
                                            : Icons.local_parking_rounded,
                                        size: 18,
                                        color: PncPalette.emerald,
                                      ),
                                      const SizedBox(width: 8),
                                      Expanded(
                                        child: Text(
                                          res['kind'] == 'charging'
                                              ? '${res['label']} (${res['connector'] ?? 'EV'} · ${res['power_kw'] ?? ''} kW)'
                                              : '${res['label']}',
                                          style: t.textTheme.bodyMedium
                                              ?.copyWith(
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                      ),
                                      Text(
                                        res['remaining_capacity'] != null
                                            ? '${whole(res['remaining_capacity'])}/${whole(res['capacity'])} free'
                                            : '${whole(res['capacity'])} pooled',
                                        style: t.textTheme.labelMedium,
                                      ),
                                    ],
                                  ),
                                  if (res != resources.last)
                                    const SizedBox(height: 8),
                                ],
                              ],
                            ),
                          ),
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
                                            missingSelectedVehicle
                                                ? 'Selected vehicle not found'
                                                : 'Add your vehicle',
                                            style: t.textTheme.titleSmall,
                                          ),
                                          Text(
                                            missingSelectedVehicle
                                                ? 'Choose a vehicle from your garage before quoting'
                                                : 'Required to verify fit & connector',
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
                      // Quote breakdown card (single accepted rate, no invented split #21)
                      Card(
                        child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              _QuoteLine(
                                '${label(l['service_type'])} · $durLabel ($billableUnits × ${unitMin}m)',
                                pkrShort(quotedAmountMinor),
                              ),
                              const SizedBox(height: 8),
                              _QuoteLine(
                                'Slot window',
                                '${karachiDayLabel(_start)} · ${bookingClock(_start.toIso8601String())}–${bookingClock(_end.toIso8601String())}',
                              ),
                              if (quoteActive) ...[
                                const SizedBox(height: 8),
                                _QuoteLine(
                                  'Server quote expires',
                                  bookingClock(quote['expires_at']),
                                ),
                              ],
                              const SizedBox(height: 12),
                              Divider(height: 1, color: accent.hairline),
                              const SizedBox(height: 12),
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      quoteActive
                                          ? 'Confirmed server quote (pay after completion)'
                                          : 'Estimated total (pay after completion)',
                                      style: t.textTheme.titleSmall?.copyWith(
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                  ),
                                  Text(
                                    money(quotedAmountMinor),
                                    style: t.textTheme.titleLarge?.copyWith(
                                      color: dark
                                          ? PncPalette.emeraldBright
                                          : PncPalette.emeraldDeep,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                ],
                              ),
                              if (quotePriceChanged) ...[
                                const SizedBox(height: 10),
                                Info(
                                  'The listing price updated to ${money(quotedAmountMinor)} since discovery (was ${money(estimatedTotalMinor)}). Review before confirming.',
                                  warning: true,
                                ),
                              ],
                              if (quoteActive) ...[
                                const SizedBox(height: 8),
                                CheckboxListTile(
                                  key: const ValueKey('accept-server-quote-checkbox'),
                                  contentPadding: EdgeInsets.zero,
                                  value: _quoteAccepted,
                                  onChanged: (v) => setState(
                                    () => _quoteAccepted = v ?? false,
                                  ),
                                  title: Text(
                                    'I accept this confirmed server quote (${money(quotedAmountMinor)}), slot window, and direct post-service payment terms.',
                                    style: t.textTheme.bodySmall?.copyWith(
                                      color: colors.onSurface,
                                    ),
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 14),
                      // No upfront payment notice (real policy hold window #20, direct pay #66)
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
                        child: Text.rich(
                          TextSpan(
                            style: t.textTheme.bodySmall?.copyWith(
                              color: dark
                                  ? PncPalette.darkTealOnTint
                                  : PncPalette.tealOnTint,
                              height: 1.4,
                            ),
                            children: [
                              const TextSpan(
                                text: 'No upfront payment. ',
                                style: TextStyle(fontWeight: FontWeight.w800),
                              ),
                              TextSpan(
                                text:
                                    'Provider has up to $holdMinutes min (capped at slot start${holdsEnabled ? ', slot held while pending' : ''}) to accept. After service completion, pay the provider directly and both confirm in-app.',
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
                            policyRevision > 0
                                ? 'Policy rev #$policyRevision'
                                : 'Active policy snapshot',
                            style: t.textTheme.bodySmall,
                          ),
                        ],
                      ),
                      if (c.restricted) ...[
                        const SizedBox(height: 12),
                        const Info(
                          'New booking requests are paused while an account restriction is active.',
                          warning: true,
                        ),
                      ],
                    ],
                  ),
                ),
                ConsumerFooter(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (_bookingAttemptUncertain &&
                          _pendingSubmissionQuoteId != null) ...[
                        const Info(
                          'Your previous booking request lost connection before confirming. Check or retry that exact request first so a duplicate booking is not created.',
                          warning: true,
                        ),
                        const SizedBox(height: 8),
                        TaskButton(
                          key: const ValueKey('retry-uncertain-booking-btn'),
                          label: 'Check / retry previous booking request',
                          enabled: !c.restricted,
                          task: (_) async {
                            try {
                              final booking = object(
                                await c.api.command(
                                  'request_booking',
                                  {'quote_id': _pendingSubmissionQuoteId},
                                  requestId: _bookingRequestId,
                                ),
                              );
                              if (mounted) {
                                setState(() {
                                  _bookingAttemptUncertain = false;
                                  _pendingSubmissionQuoteId = null;
                                });
                              }
                              c.changed();
                              if (context.mounted) {
                                await Navigator.of(context)
                                    .pushReplacement<void, void>(
                                  MaterialPageRoute<void>(
                                    builder: (_) =>
                                        BookingPage(id: '${booking['id']}'),
                                  ),
                                );
                              }
                            } catch (error) {
                              if (_isDeterministicBookingError(error) &&
                                  mounted) {
                                setState(_invalidateQuote);
                              }
                              rethrow;
                            }
                          },
                        ),
                        const SizedBox(height: 6),
                        TextButton(
                          key: const ValueKey('discard-uncertain-booking-btn'),
                          onPressed: () => setState(_invalidateQuote),
                          child: const Text('Start a new quote'),
                        ),
                      ] else if (!quoteActive)
                        TaskButton(
                          key: const ValueKey('get-confirmed-quote-btn'),
                          label: 'Get confirmed quote',
                          enabled: activeVehicle != null &&
                              _end.isAfter(_start) &&
                              !c.restricted,
                          task: (_) async {
                            // Fresh requestId on every quote refresh so expired cached quotes are never returned (#16).
                            final q = object(
                              await c.api.command('quote', {
                                'listing_id': l['id'],
                                'vehicle_id': activeVehicle!['id'],
                                'starts_at': _start.toUtc().toIso8601String(),
                                'ends_at': _end.toUtc().toIso8601String(),
                              }, requestId: newId()),
                            );
                            if (mounted) {
                              setState(() {
                                _serverQuote = q;
                                _quoteAccepted = false;
                                _bookingRequestId = newId();
                                _pendingSubmissionQuoteId = null;
                                _bookingAttemptUncertain = false;
                              });
                            }
                          },
                        )
                      else ...[
                        TaskButton(
                          key: const ValueKey('send-booking-request-btn'),
                          label: 'Confirm & send booking request',
                          enabled: _quoteAccepted && !c.restricted,
                          task: (_) async {
                            // Retain _bookingRequestId + quoteId across uncertain failures even if quote.expires_at passes (#16).
                            final qId = '${quote['id']}';
                            try {
                              final booking = object(
                                await c.api.command(
                                  'request_booking',
                                  {'quote_id': qId},
                                  requestId: _bookingRequestId,
                                ),
                              );
                              if (mounted) {
                                setState(() {
                                  _bookingAttemptUncertain = false;
                                  _pendingSubmissionQuoteId = null;
                                });
                              }
                              c.changed();
                              if (context.mounted) {
                                await Navigator.of(context)
                                    .pushReplacement<void, void>(
                                  MaterialPageRoute<void>(
                                    builder: (_) =>
                                        BookingPage(id: '${booking['id']}'),
                                  ),
                                );
                              }
                            } catch (error) {
                              final deterministic =
                                  _isDeterministicBookingError(error);
                              if (mounted) {
                                setState(() {
                                  if (deterministic) {
                                    _bookingAttemptUncertain = false;
                                    _pendingSubmissionQuoteId = null;
                                  } else {
                                    _pendingSubmissionQuoteId = qId;
                                    _bookingAttemptUncertain = true;
                                  }
                                });
                              }
                              rethrow;
                            }
                          },
                        ),
                        const SizedBox(height: 6),
                        TextButton(
                          onPressed: () => setState(_invalidateQuote),
                          child: const Text('Refresh quote'),
                        ),
                      ],
                    ],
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
