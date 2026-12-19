import 'package:flutter_test/flutter_test.dart';
import 'package:yoldashmoto/core/models.dart';

Bike bike({int? odo, int? every, int? last, DateTime? ins, DateTime? insp}) => Bike(
    id: 'b', make: 'Honda', model: 'CB125F', year: 2022,
    odometerKm: odo, oilEveryKm: every, oilLastKm: last, insuranceUntil: ins, inspectionUntil: insp);

void main() {
  final today = DateTime.now();

  test('no data, no reminders', () {
    expect(bike().reminders, isEmpty);
    expect(bike(odo: 1000, every: 3000).oilLeftKm, isNull);
  });

  test('oil: due within 300 km, overdue is negative', () {
    expect(bike(odo: 10000, every: 3000, last: 8000).reminders, isEmpty); // 1000 km left
    expect(bike(odo: 10800, every: 3000, last: 8000).reminders, [('oil', 200)]);
    expect(bike(odo: 11500, every: 3000, last: 8000).reminders, [('oil', -500)]);
  });

  test('dates: within 14 days, today is 0, past is negative', () {
    expect(bike(ins: today.add(const Duration(days: 30))).reminders, isEmpty);
    expect(bike(ins: today.add(const Duration(days: 10))).reminders, [('insurance', 10)]);
    expect(bike(insp: today).reminders, [('inspection', 0)]);
    expect(bike(insp: today.subtract(const Duration(days: 3))).reminders, [('inspection', -3)]);
  });

  test('renaming keeps the service data', () {
    final b = bike(odo: 5000, every: 3000, last: 4000, ins: today).withName('Yamaha', 'MT-07');
    expect(b.title, 'Yamaha MT-07');
    expect(b.oilLeftKm, 2000);
    expect(b.insuranceUntil, today);
  });
}
