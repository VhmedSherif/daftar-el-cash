import 'package:flutter/material.dart';

import 'data/cash_database.dart';
import 'services/native_bridge.dart';
import 'ui/home_screen.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(
    DaftarElCashApp(
      database: CashDatabase.instance,
      nativeBridge: const MethodChannelNativeBridge(),
    ),
  );
}

class DaftarElCashApp extends StatelessWidget {
  final CashDatabase database;
  final NativeBridge nativeBridge;

  const DaftarElCashApp({
    super.key,
    required this.database,
    required this.nativeBridge,
  });

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'دفتر الكاش',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF0F766E)),
        scaffoldBackgroundColor: const Color(0xFFF1F5F9),
      ),
      builder: (BuildContext context, Widget? child) {
        return Directionality(
          textDirection: TextDirection.rtl,
          child: child ?? const SizedBox.shrink(),
        );
      },
      home: CashHomeScreen(
        database: database,
        nativeBridge: nativeBridge,
      ),
    );
  }
}
