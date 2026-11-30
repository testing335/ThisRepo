import 'package:flutter_test/flutter_test.dart';
import 'package:park_n_charge/core/domain.dart';

void main() {
  test('Shared schedule formatting preserves midnight and end-of-day labels', () {
    expect(minuteText(0), '00:00');
    expect(minuteText(1439), '23:59');
    expect(minuteText(1440), '24:00');
  });
  test('PKR formatting and decimal entry preserve exact paisa', () {
    expect(money(12345), 'PKR 123.45');
    expect(money(-100001), '-PKR 1,000.01');
    expect(minorFromInput('0.01'), 1);
    expect(minorFromInput('100.2'), 10020);
    expect(() => minorFromInput('1.234'), throwsFormatException);
    expect(() => minorFromInput('-1'), throwsFormatException);
  });
  test(
    'Pakistan time conversion is independent of Android device timezone',
    () {
      final value = pickerToUtc(DateTime(2026, 10, 7), 1, 30);
      expect(value.toIso8601String(), '2026-10-06T20:30:00.000Z');
      expect(dateTimeText(value.toIso8601String()), '7 Oct 2026, 01:30 PKT');
    },
  );
  test('command UUIDs are valid v4 identifiers and unique', () {
    final ids = List.generate(1000, (_) => newId());
    expect(ids.toSet().length, 1000);
    for (final id in ids)
      expect(
        RegExp(
          r'^[a-f0-9]{8}-[a-f0-9]{4}-4[a-f0-9]{3}-[89ab][a-f0-9]{3}-[a-f0-9]{12}$',
        ).hasMatch(id),
        isTrue,
      );
  });
}
