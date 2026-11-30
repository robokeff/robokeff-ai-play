import 'package:flutter_test/flutter_test.dart';
import 'package:robokeff_ai_play/diagnostics/error_journal.dart';
import 'package:robokeff_ai_play/ui/battery.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('יומן תקלות: מקבץ תקלות זהות וסופר, ומתריע על תקלה חוזרת', () async {
    SharedPreferences.setMockInitialValues({});
    ErrorJournal.init(await SharedPreferences.getInstance(), '0.1.41');
    var alerted = 0;
    ErrorJournal.onRecurring = (_) => alerted++;
    ErrorJournal.record('connect 1 failed: FlutterBluePlusException | connect | fbp-code: 1 | Timed out after 10s');
    ErrorJournal.record('connect 2 failed: FlutterBluePlusException | connect | fbp-code: 1 | Timed out after 8s');
    ErrorJournal.record('connect 3 failed: FlutterBluePlusException | connect | fbp-code: 1 | Timed out after 10s');
    ErrorJournal.record('motion error: PlatformException(writeCharacteristic, ERROR_GATT_WRITE_REQUEST_BUSY)');
    expect(ErrorJournal.entries.length, 2);
    final top = ErrorJournal.sorted().first;
    expect(top.count, 3);
    expect(top.recurring, isTrue);
    expect(top.category, 'bluetooth');
    expect(alerted, 1);
    expect(ErrorJournal.report(), contains('×3 (חוזרת)'));
    // נשמר בין הפעלות
    ErrorJournal.init(await SharedPreferences.getInstance(), '0.1.41');
    expect(ErrorJournal.entries.length, 2);
  });

  test('אחוזי סוללה לפי סוג', () {
    expect(batteryPercent(8.4, 'li2s'), 100);
    expect(batteryPercent(7.4, 'li2s'), 50);
    expect(batteryPercent(6.0, 'li2s'), 0);
    expect(batteryPercent(5.2, 'aa4'), 50);
  });
}
