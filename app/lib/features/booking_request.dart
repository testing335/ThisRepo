import 'package:flutter/material.dart';

import '../core/domain.dart';
import '../core/session.dart';
import '../shared/consumer.dart';
import '../shared/widgets.dart';
import 'account.dart';
import 'bookings.dart';

class QuotePage extends StatefulWidget {
  final Json listing;
  const QuotePage({super.key, required this.listing});
  @override
  State<QuotePage> createState() => _QuotePageState();
}
class _QuotePageState extends State<QuotePage> {
  String? vehicle;
  late DateTime start, end;
  @override
  void initState() {
    super.initState();
    final now = DateTime.now().toUtc();
    start = DateTime.utc(now.year, now.month, now.day, now.hour + 1, now.minute);
    end = start.add(const Duration(hours: 1));
  }
  @override
  Widget build(BuildContext context) {
    final c = AppScope.of(context), t = Theme.of(context);
    final local = start.toUtc().add(const Duration(hours: 5)), today = karachiNow();
    final firstDate = DateTime(today.year, today.month, today.day), selectedDate = DateTime(local.year, local.month, local.day);
    return Scaffold(appBar: AppBar(title: const Text('Choose date & time')),
      body: PageBody(padding: const EdgeInsets.all(24), children: [
        Text('${widget.listing['title']} · ${label(widget.listing['service_type'])}', style: t.textTheme.bodyMedium?.copyWith(color: t.colorScheme.onSurfaceVariant)),
        if (MediaQuery.textScalerOf(context).scale(14) > 21)
          OutlinedButton.icon(icon: const PncIcon('calendar'), label: Text('Choose date · ${bookingDate(start.toIso8601String())}'),
            onPressed: () async {final value = await pickMoment(context, initial: start); if (value != null && mounted) setState(() {final duration = end.difference(start); start = value; end = start.add(duration.isNegative || duration == Duration.zero ? const Duration(hours: 1) : duration);});})
        else Card(child: CalendarDatePicker(initialDate: selectedDate.isBefore(firstDate) ? firstDate : selectedDate,
          firstDate: firstDate, lastDate: DateTime(today.year + 1, today.month, today.day), onDateChanged: (day) => setState(() {
            final duration = end.difference(start); start = pickerToUtc(day, local.hour, local.minute);
            end = start.add(duration.isNegative || duration == Duration.zero ? const Duration(hours: 1) : duration);
          }))),
        DetailRows({'Time zone': 'Pakistan time (UTC+5)', 'Rate': listingRate(widget.listing)}),
        Card(child: Column(children: [
          ListTile(leading: const PncIcon('clock'), title: const Text('Start time'), subtitle: Text('${bookingDate(start.toIso8601String())} · ${bookingClock(start.toIso8601String())}'), trailing: const PncIcon('next', size: 18),
            onTap: () async {final value = await pickMoment(context, initial: start); if (value != null && mounted) setState(() {start = value; if (!end.isAfter(start)) end = start.add(const Duration(hours: 1));});}),
          const Divider(height: 1),
          ListTile(leading: const PncIcon('clock'), title: const Text('End time'), subtitle: Text('${bookingDate(end.toIso8601String())} · ${bookingClock(end.toIso8601String())}'), trailing: const PncIcon('next', size: 18),
            onTap: () async {final value = await pickMoment(context, initial: end); if (value != null && mounted) setState(() => end = value);}),
        ])),
        QueryView(action: 'vehicles', builder: (context, value) {
          final rows = records(value);
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            if (rows.isEmpty) OutlinedButton(onPressed: () => openPage<void>(context, const VehiclesPage()), child: const Text('Add your vehicle')),
            DropdownButtonFormField<String>(key: ValueKey('booking-vehicle-$vehicle'), initialValue: rows.any((v) => v['id'] == vehicle) ? vehicle : null,
              isExpanded: true, itemHeight: null, decoration: const InputDecoration(labelText: 'Vehicle', prefixIcon: Padding(padding: EdgeInsets.all(13), child: PncIcon('car'))),
              items: rows.map((v) => DropdownMenuItem(value: '${v['id']}', child: Text('${v['label']} · ${label(v['category'])}'))).toList(), onChanged: (value) => setState(() => vehicle = value)),
          ]);
        }),
        if (!end.isAfter(start)) const Info('End must follow start.', warning: true),
        if (c.restricted) const Info('Resolve your booking restriction in Profile before requesting a booking.', warning: true),
        const Info('Your provider approves the request first. Payment becomes due after the service is completed.'),
      ]),
      bottomNavigationBar: ConsumerFooter(child: TaskButton(label: 'Check availability & review', enabled: vehicle != null && end.isAfter(start) && !c.restricted,
        task: (requestId) async {
          final quote = object(await c.api.command('quote', {'listing_id': widget.listing['id'], 'vehicle_id': vehicle,
            'starts_at': start.toIso8601String(), 'ends_at': end.toIso8601String()}, requestId: requestId));
          if (context.mounted) await openPage<void>(context, BookingReviewPage(quote: quote));
        })),
    );
  }
}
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
    final c = AppScope.of(context), q = widget.quote, snapshot = object(q['snapshot']);
    final listing = object(snapshot['listing']), vehicle = object(snapshot['vehicle']), policy = object(snapshot['policy']);
    final expires = DateTime.tryParse('${q['expires_at']}');
    final expired = expires == null || !expires.isAfter(DateTime.now().toUtc());
    final begin = DateTime.tryParse('${q['starts_at']}'), finish = DateTime.tryParse('${q['ends_at']}');
    return Scaffold(appBar: AppBar(title: const Text('Review your booking')),
      body: PageBody(padding: const EdgeInsets.all(24), children: [
        ListingSummaryCard(listing: listing),
        DetailRows({'Date': bookingDate(q['starts_at']), 'Time': '${bookingClock(q['starts_at'])}–${bookingClock(q['ends_at'])}',
          'Duration': begin != null && finish != null ? '${finish.difference(begin).inMinutes} minutes' : null,
          'Vehicle': vehicle['label'], 'Rate': listingRate(listing), 'Total service price': money(q['amount_minor']), 'Payment': 'After completed service'}),
        Card(child: ExpansionTile(title: const Text('Booking and cancellation policy'), childrenPadding: const EdgeInsets.all(16), children: [
          DetailRows({'Cancellation fine': policy['cancellation_fine_minor'] == null ? 'No fine configured' : money(policy['cancellation_fine_minor']),
            'Request hold': '${policy['hold_minutes'] ?? '—'} minutes', 'Quote valid until': dateTimeText(q['expires_at']), 'Policy version': policy['revision']}),
          const SizedBox(height: 16), const Text('Three consecutive qualifying cancellations of confirmed bookings restrict new bookings. Provider declines, provider cancellations and cancellations while awaiting approval do not count. An approved appeal or verified fine payment clears the related restriction.'),
        ])),
        CheckboxListTile(contentPadding: EdgeInsets.zero, title: const Text('I accept this quoted price, interval and cancellation policy.'), value: accepted, onChanged: (value) => setState(() => accepted = value!)),
        if (expired) const Info('This quote has expired. Return to date and time to check availability again.', warning: true),
        if (c.restricted) const Info('Resolve your booking restriction in Profile before requesting a booking.', warning: true),
      ]),
      bottomNavigationBar: ConsumerFooter(child: TaskButton(label: 'Send booking request', enabled: accepted && !expired && !c.restricted,
        task: (requestId) async {
          if (expires == null || !expires.isAfter(DateTime.now().toUtc())) throw const FormatException('The quote expired. Check availability again.');
          final b = object(await c.api.command('request_booking', {'quote_id': q['id']}, requestId: requestId));
          c.changed();
          if (context.mounted) Navigator.of(context).pushReplacement<void, void>(MaterialPageRoute<void>(builder: (_) => BookingPage(id: '${b['id']}')));
        })),
    );
  }
}
