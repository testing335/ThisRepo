import 'dart:math';

typedef Json = Map<String, dynamic>;
Json object(dynamic value) =>
    value is Map ? Map<String, dynamic>.from(value) : <String, dynamic>{};
List<Json> records(dynamic value) =>
    value is List ? value.map(object).toList() : <Json>[];
int whole(dynamic value) =>
    value is num ? value.toInt() : int.tryParse('$value') ?? 0;
double number(dynamic value) =>
    value is num ? value.toDouble() : double.tryParse('$value') ?? 0;
String label(dynamic value) => '${value ?? ''}'.replaceAll('_', ' ');
String minuteText(dynamic value) {
  final minutes = whole(value);
  return '${(minutes ~/ 60).toString().padLeft(2, '0')}:${(minutes % 60).toString().padLeft(2, '0')}';
}

String identifier(dynamic value) {
  final s = '${value ?? ''}';
  return s.length > 8 ? s.substring(0, 8).toUpperCase() : s;
}

String money(dynamic minor) {
  final value = whole(minor);
  final negative = value < 0 ? '-' : '';
  final digits = (value.abs() ~/ 100).toString();
  final grouped = digits.replaceAllMapped(
    RegExp(r'\B(?=(\d{3})+(?!\d))'),
    (_) => ',',
  );
  return '${negative}PKR $grouped.${(value.abs() % 100).toString().padLeft(2, '0')}';
}

int minorFromInput(String value) {
  final match = RegExp(r'^(\d{1,8})(?:\.(\d{1,2}))?$').firstMatch(value.trim());
  if (match == null)
    throw const FormatException(
      'Enter a positive amount with at most two decimal places.',
    );
  return int.parse(match.group(1)!) * 100 +
      int.parse((match.group(2) ?? '').padRight(2, '0'));
}

String decimalInput(dynamic minor) => (whole(minor) / 100).toStringAsFixed(2);
String ratingText(dynamic rating, dynamic count) => whole(count) == 0
    ? 'No reviews yet'
    : '★ ${number(rating).toStringAsFixed(1)} · ${whole(count)} ${whole(count) == 1 ? 'review' : 'reviews'}';
DateTime karachiNow() => DateTime.now().toUtc().add(const Duration(hours: 5));
DateTime karachiDate(dynamic utc) =>
    DateTime.parse('$utc').toUtc().add(const Duration(hours: 5));
DateTime pickerToUtc(DateTime day, int hour, int minute) => DateTime.utc(
  day.year,
  day.month,
  day.day,
  hour,
  minute,
).subtract(const Duration(hours: 5));
String dateTimeText(dynamic utc) {
  if (utc == null) return '—';
  final d = karachiDate(utc);
  const months = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];
  return '${d.day} ${months[d.month - 1]} ${d.year}, ${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')} PKT';
}

/// Formats a Karachi calendar date as Today / Tomorrow / "D Mon" (#24).
String karachiDayLabel(dynamic utc) {
  if (utc == null) return '—';
  final d = utc is DateTime
      ? utc.toUtc().add(const Duration(hours: 5))
      : karachiDate(utc);
  final now = karachiNow();
  final today = DateTime.utc(now.year, now.month, now.day);
  final target = DateTime.utc(d.year, d.month, d.day);
  final diff = target.difference(today).inDays;
  if (diff == 0) return 'Today';
  if (diff == 1) return 'Tomorrow';
  const months = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];
  return d.year == now.year
      ? '${d.day} ${months[d.month - 1]}'
      : '${d.day} ${months[d.month - 1]} ${d.year}';
}

/// Computes the 7-state direct-payment confirmation status (#65).
String directPaymentStatusOf(Json obligation) {
  final c = obligation['consumer_confirmed'];
  final p = obligation['provider_confirmed'];
  if (c == true && p == true) return 'confirmed_by_both';
  if (c == false && p == false) return 'both_report_unpaid';
  if ((c == true && p == false) || (c == false && p == true)) {
    return 'disagreement';
  }
  if (c == true && p == null) return 'consumer_reported_paid';
  if (c == null && p == true) return 'provider_reported_received';
  if ((c == false && p == null) || (c == null && p == false)) {
    return 'one_reports_unpaid';
  }
  final explicit = '${obligation['confirmation_status'] ?? ''}';
  if (explicit.isNotEmpty) return explicit;
  if ('${obligation['status']}' == 'paid' &&
      '${obligation['payment_mode']}' == 'gateway') {
    return 'confirmed_by_both';
  }
  return 'awaiting_confirmations';
}

String directPaymentStatusLabel(String status) => switch (status) {
  'confirmed_by_both' => 'Payment confirmed by both',
  'consumer_reported_paid' => 'Consumer reports paid · awaiting provider',
  'provider_reported_received' => 'Provider reports receipt · awaiting consumer',
  'both_report_unpaid' => 'Both report unpaid',
  'disagreement' => 'Payment reports disagree',
  'one_reports_unpaid' => 'One reports unpaid · awaiting the other',
  _ => 'Awaiting payment confirmations',
};

String newId() {
  final random = Random.secure();
  final bytes = List<int>.generate(16, (_) => random.nextInt(256));
  bytes[6] = (bytes[6] & 15) | 64;
  bytes[8] = (bytes[8] & 63) | 128;
  final s = bytes.map((x) => x.toRadixString(16).padLeft(2, '0')).join();
  return '${s.substring(0, 8)}-${s.substring(8, 12)}-${s.substring(12, 16)}-${s.substring(16, 20)}-${s.substring(20)}';
}

String friendlyError(Object error) {
  var s = error.toString();
  if (s.contains('SocketException') ||
      s.contains('TimeoutException') ||
      s.contains('ClientException'))
    return 'The connection was interrupted. Your form is still here. Retry the same operation to check its result.';
  if (s.contains('MFA_REQUIRED'))
    return 'Verify your administrator authenticator code to continue.';
  if (s.contains('SESSION_REVOKED') || s.contains('AUTH_REQUIRED'))
    return 'Your session has ended. Sign in again.';
  final match = RegExp(r'[A-Z_]{4,}: ([^}]+)').firstMatch(s);
  if (match != null) s = match.group(1)!.split(', code:').first;
  s = s.replaceFirst(RegExp(r'^(Exception|FormatException):\s*'), '');
  return s.length > 400
      ? 'The operation could not be completed. Please retry or open a report.'
      : s;
}

const activeBookingStates = [
  'pending',
  'confirmed',
  'checked_in',
  'in_progress',
  'completion_pending',
];
const connectors = ['Type 2', 'CCS2', 'CHAdeMO', 'GB/T', 'Standard socket'];
const vehicleCategories = ['car', 'motorcycle', 'scooter', 'van'];
const weekdays = [
  'Sunday',
  'Monday',
  'Tuesday',
  'Wednesday',
  'Thursday',
  'Friday',
  'Saturday',
];
const openChatBookingStates = [
  'confirmed',
  'checked_in',
  'in_progress',
  'completion_pending',
];

bool bookingAllowsChat(dynamic status) =>
    openChatBookingStates.contains('$status');

String stateText(String state) => switch (state) {
  'pending' => 'Awaiting provider approval',
  'confirmed' => 'Confirmed',
  'checked_in' => 'Arrived',
  'in_progress' => 'Service in progress',
  'completion_pending' => 'Confirm completion',
  'completed' => 'Service completed',
  'paid' => 'Payment verified',
  'due' => 'Payment due',
  'unknown' => 'Outcome unconfirmed',
  'settled' => 'Settlement verified',
  _ =>
    label(state).isEmpty
        ? '—'
        : '${label(state)[0].toUpperCase()}${label(state).substring(1)}',
};
