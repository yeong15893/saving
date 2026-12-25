import 'package:flutter/material.dart';
import 'state/ledger_controller.dart';
import 'ui/auth_screen.dart';
import 'ui/home_shell.dart';
import 'ui/theme.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const SmartLedgerApp());
}

class SmartLedgerApp extends StatefulWidget {
  const SmartLedgerApp({super.key});

  @override
  State<SmartLedgerApp> createState() => _SmartLedgerAppState();
}

class _SmartLedgerAppState extends State<SmartLedgerApp> {
  final LedgerController _ctrl = LedgerController();

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _ctrl,
      builder: (context, _) {
        return MaterialApp(
          title: '我的智能记账本',
          debugShowCheckedModeBanner: false,
          theme: buildAppTheme(),
          home: _ctrl.isLoggedIn ? HomeShell(ctrl: _ctrl) : AuthScreen(ctrl: _ctrl),
        );
      },
    );
  }
}
