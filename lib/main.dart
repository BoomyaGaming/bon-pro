import 'package:flutter/material.dart';

import 'db.dart';
import 'i18n.dart';
import 'screens/home.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await DB.init();
  appLang.value = DB.get('lang', 'fr');
  runApp(const BonApp());
}

class BonApp extends StatelessWidget {
  const BonApp({super.key});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<String>(
      valueListenable: appLang,
      builder: (context, lang, _) => MaterialApp(
        key: ValueKey(lang),
        title: 'Bon Pro',
        debugShowCheckedModeBanner: false,
        theme: ThemeData(
          useMaterial3: true,
          colorSchemeSeed: const Color(0xFF0D47A1),
          fontFamily: 'Tajawal',
          inputDecorationTheme: const InputDecorationTheme(
            border: OutlineInputBorder(),
            isDense: true,
          ),
        ),
        builder: (ctx, child) => Directionality(
          textDirection: appDir,
          child: child ?? const SizedBox(),
        ),
        home: const HomeScreen(),
      ),
    );
  }
}
