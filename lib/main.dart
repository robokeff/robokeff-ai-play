import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'auth/pin_store.dart';
import 'gesture_rules/gesture.dart';
import 'robot_transport/m5_ble_controller.dart';
import 'ui/login_screen.dart';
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
}

late AppState app;

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  app = AppState(await PinStore.open());
  runApp(const RobokeffApp());
}

class RobokeffApp extends StatelessWidget {
  const RobokeffApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Robokeff AI Play',
      debugShowCheckedModeBanner: false,
      locale: const Locale('he'),
      supportedLocales: const [Locale('he'), Locale('en')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      theme: buildTheme(),
      home: const LoginScreen(),
    );
  }
}
