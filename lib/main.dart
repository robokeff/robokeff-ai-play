import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'auth/pin_store.dart';
import 'gesture_rules/gesture.dart';
import 'm5_protocol/m5_repl.dart';
import 'robot_transport/m5_ble_controller.dart';
import 'ui/welcome_screen.dart';
import 'ui/theme.dart';

/// מצב משותף לאפליקציה.
class AppState extends ChangeNotifier {
  final PinStore pins;
  GestureMapping mapping = GestureMapping.standard;
  final M5BleController m5 = M5BleController();
  Player? current;
  AppState(this.pins);

  void setMapping(GestureMapping m) {
    mapping = m;
    notifyListeners();
  }

  /// הגדרות רובוט M5 נשמרות במכשיר. תנועה פיזית תמיד מתחילה כבויה.
  void loadM5() {
    final raw = pins.prefs.getString('m5_config_v1');
    if (raw != null) m5.config = M5MotorConfig.fromJson(jsonDecode(raw) as Map<String, dynamic>);
  }

  Future<void> saveM5() => pins.prefs.setString('m5_config_v1', jsonEncode(m5.config.toJson()));
}

late AppState app;

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
  app = AppState(await PinStore.open());
  app.loadM5();
  await app.pins.countAppOpen();
  runApp(const RobokeffApp());
}

class RobokeffApp extends StatelessWidget {
  const RobokeffApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Aikeff',
      debugShowCheckedModeBanner: false,
      locale: const Locale('he'),
      supportedLocales: const [Locale('he'), Locale('en')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      theme: buildTheme(),
      home: const WelcomeScreen(),
    );
  }
}
