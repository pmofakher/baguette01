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

void main() {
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
    expect(tester.getCenter(find.byTooltip('ماه قبل')).dx,
        greaterThan(tester.getCenter(find.byTooltip('ماه بعد')).dx));
    await tester.tap(find.byTooltip('ماه قبل'));
    await tester.pump();
    expect(container.read(monthProvider).month, addMonths(current, -1).month);
    await tester.tap(find.byTooltip('ماه بعد'));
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
    expect(find.text('پول آزاد قابل خرج'), findsOneWidget);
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
