import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'core/router.dart';
import 'core/theme.dart';
import 'core/security.dart';
import 'state/providers.dart';

class BaguetteApp extends ConsumerWidget {
  const BaguetteApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsProvider);
    return MaterialApp.router(
      title: 'باگت',
      debugShowCheckedModeBanner: false,
      theme: buildTheme(),
      builder: (context, child) => DecoratedBox(
        decoration: const BoxDecoration(
            gradient: LinearGradient(
                begin: Alignment.topRight,
                end: Alignment.bottomLeft,
                colors: [
              Color(0xFFFFF0CD),
              Color(0xFFFFFAEF),
              Color(0xFFFFE7AC)
            ])),
        child: LockGate(child: child ?? const SizedBox.shrink()),
      ),
      locale: settings.language == 'en'
          ? const Locale('en')
          : const Locale('fa', 'IR'),
      supportedLocales: const [Locale('fa', 'IR'), Locale('en')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      routerConfig: ref.watch(routerProvider),
    );
  }
}
