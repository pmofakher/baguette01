import 'package:baguette/core/format.dart';
import 'package:baguette/core/theme.dart';
import 'package:baguette/core/widgets.dart';
import 'package:baguette/data/insights.dart';
import 'package:baguette/data/models.dart';
import 'package:baguette/data/plans.dart';
import 'package:baguette/data/repo.dart';
import 'package:baguette/features/home.dart';
import 'package:baguette/services/market_service.dart';
import 'package:baguette/state/providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shamsi_date/shamsi_date.dart';
import 'package:baguette/core/security.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

void main() {
  testWidgets(
      'closing the PIN dialog keeps controllers valid through the transition',
      (tester) async {
    String? result;
    await tester.pumpWidget(MaterialApp(
        home: Builder(
            builder: (context) => Scaffold(
                body: TextButton(
                    onPressed: () async {
                      result = await askSecret(context,
                          title: 'رمز', pin: true, confirm: true);
                    },
                    child: const Text('تنظیم رمز'))))));
    await tester.tap(find.text('تنظیم رمز'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).at(0), '2468');
    await tester.enterText(find.byType(TextField).at(4), '2468');
    await tester.pumpAndSettle();
    expect(result, '2468');
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'locking and unlocking preserve the underlying navigator and draft',
      (tester) async {
    FlutterSecureStorage.setMockInitialValues({});
    final navigator = GlobalKey<NavigatorState>();
    final draft = TextEditingController(text: 'draft');
    await tester.pumpWidget(MaterialApp(
        navigatorKey: navigator,
        builder: (context, child) => LockGate(child: child!),
        home: Scaffold(body: TextField(controller: draft))));
    await tester.pumpAndSettle();
    final state = navigator.currentState;
    FlutterSecureStorage.setMockInitialValues(
        {'pin_record': '{"salt":"AA==","hash":"AA=="}'});
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    await tester.pumpAndSettle();
    expect(find.text('Enter your PIN'), findsOneWidget);
    expect(navigator.currentState, same(state));
    await AppSecurity.disable();
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(navigator.currentState, same(state));
    expect(draft.text, 'draft');
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    draft.dispose();
  });
  testWidgets(
      'RTL month arrows go to the previous month on the right and return on the left',
      (tester) async {
    final current = currentAnchor(1);
    final container = ProviderContainer(overrides: [
      initialSettingsProvider.overrideWithValue(const Settings())
    ]);
    addTearDown(container.dispose);
    await tester.pumpWidget(UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(
            home: Directionality(
                textDirection: TextDirection.rtl,
                child: Scaffold(body: MonthPager())))));
    expect(tester.getCenter(find.byTooltip('Previous month')).dx,
        greaterThan(tester.getCenter(find.byTooltip('Next month')).dx));
    await tester.tap(find.byTooltip('Previous month'));
    await tester.pump();
    expect(container.read(monthProvider).month, addMonths(current, -1).month);
    await tester.tap(find.byTooltip('Next month'));
    await tester.pump();
    expect(container.read(monthProvider).month, current.month);
  });

  testWidgets(
      'home fits a narrow screen with larger system text and large balances',
      (tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(ProviderScope(
        overrides: [
          initialSettingsProvider.overrideWithValue(
              const Settings(name: 'کاربر', onboarded: true)),
          totalsProvider.overrideWith(
              (ref) async => const Totals(900000000000, 700000000000)),
          recentTxnsProvider.overrideWith((ref) async => []),
          openingBalanceProvider.overrideWith((ref) async => 300000000000),
          spendableProvider.overrideWith(
              (ref) async => const Spendable(200000000000, 10000000000, 20)),
          netWorthProvider.overrideWith(
              (ref) async => const NetWorth(300000000000, 1000000, 0, 0)),
          leaksProvider.overrideWith((ref) async => []),
          recurringSuggestionsProvider.overrideWith((ref) async => []),
          plansProvider.overrideWith((ref) async => <FinancialPlan>[]),
          marketProvider.overrideWith((ref) async =>
              {'usd': MarketQuote('usd', 100000, DateTime.now(), false)}),
        ],
        child: MaterialApp(
            theme: buildTheme(),
            home: const MediaQuery(
                data: MediaQueryData(
                    size: Size(360, 800), textScaler: TextScaler.linear(1.3)),
                child: Directionality(
                    textDirection: TextDirection.rtl,
                    child: Scaffold(body: HomePage()))))));
    await tester.pumpAndSettle();
    expect(find.text('Available balance'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.drag(find.byType(ListView).first, const Offset(0, -1800));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  test('financial month start clamps to the last day of shorter Jalali months',
      () {
    final range = periodOf(Jalali(1405, 12, 1), 31);
    expect(
        Jalali.fromDateTime(range.start).day, Jalali(1405, 12, 1).monthLength);
    expect(Jalali.fromDateTime(range.end).day, 31);
  });
}
