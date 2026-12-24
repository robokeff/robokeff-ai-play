import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:robokeff_ai_play/auth/pin_store.dart';
import 'package:robokeff_ai_play/m5_protocol/m5_repl.dart';
import 'package:robokeff_ai_play/main.dart';
import 'package:robokeff_ai_play/ui/m5_settings.dart';
import 'package:robokeff_ai_play/ui/theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/fake_m5.dart';

void main() {
  testWidgets('כיול פנייה בלחיצה אחת, במסך טלפון צר', (t) async {
    SharedPreferences.setMockInitialValues({});
    t.view.physicalSize = const Size(360, 4000);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    app = AppState(await PinStore.open());
    FakeM5(app.m5);
    await t.pumpWidget(MaterialApp(
      theme: buildTheme(),
      home: const Directionality(textDirection: TextDirection.rtl, child: Scaffold(body: SingleChildScrollView(child: M5DriveSettings()))),
    ));
    expect(find.byType(TurnCalibrator), findsOneWidget);
    expect(t.takeException(), isNull); // בלי גלישה מהמסך

    await t.tap(find.text('45°'));
    await t.pump();
    expect(app.m5.config.turnCal, 2.0);
    expect(find.textContaining('1.00 ← 2.00'), findsOneWidget);
    expect(M5MotorConfig.fromJson(app.m5.config.toJson()).turnCal, 2.0);

    await t.tap(find.text('90° ✓'));
    await t.pump();
    expect(app.m5.config.turnCal, 2.0);

    for (var i = 0; i < 3; i++) {
      await t.tap(find.text('20°'));
      await t.pump();
    }
    expect(app.m5.config.turnCal, M5MotorConfig.maxTurnCal);
    expect(find.textContaining('בקצה הטווח'), findsOneWidget);

    await t.tap(find.text('איפוס'));
    await t.pump();
    expect(app.m5.config.turnCal, 1.0);
  });
}
