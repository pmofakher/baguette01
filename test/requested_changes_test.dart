import 'package:baguette/core/bank_parser.dart';
import 'package:baguette/core/db.dart';
import 'package:baguette/core/format.dart';
import 'package:baguette/core/localization.dart';
import 'package:baguette/core/pin_field.dart';
import 'package:baguette/core/widgets.dart';
import 'package:baguette/data/budgets.dart';
import 'package:baguette/features/budget.dart';
import 'package:baguette/features/transactions.dart';
import 'package:baguette/state/providers.dart';
import 'package:shamsi_date/shamsi_date.dart';
import 'package:baguette/data/models.dart';
import 'package:baguette/data/repo.dart';
import 'package:baguette/data/plans.dart';
import 'package:baguette/services/sms_inbox.dart';
import 'package:baguette/services/sms_sync_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('bank identity disambiguates accounts sharing the same suffix', () {
    final message = BankSmsParser.parse(
        id: 'same',
        body: 'بانک ملت برداشت 200000 ریال کارت 1234',
        sender: 'Mellat',
        date: DateTime(2026))!;
    final match = SmsSyncService.matchAccount(message, const [
      Account(
          id: 's', name: 'بانک سامان', bank: 'بانک سامان', cardSuffix: '1234'),
      Account(id: 'm', name: 'بانک ملت', bank: 'بانک ملت', cardSuffix: '1234'),
    ]);
    expect(match?.id, 'm');
  });
  testWidgets('PIN confirmation does not steal initial focus', (tester) async {
    final first = TextEditingController(), second = TextEditingController();
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: Column(children: [
      PinField(controller: first, onCompleted: () {}),
      PinField(controller: second, onCompleted: () {}, autofocus: false),
    ]))));
    await tester.pumpAndSettle();
    expect(
        (tester.widget<TextField>(find.byType(TextField).first))
            .focusNode!
            .hasFocus,
        true);
    await tester.pumpWidget(const SizedBox());
    first.dispose();
    second.dispose();
  });
  test('full destination card does not replace the source account suffix', () {
    final sms = BankSmsParser.parse(
        id: 'transfer',
        body:
            'بانک ملت برداشت 200000 ریال از کارت 1234 به کارت 6037991234565678',
        sender: 'Mellat',
        date: DateTime(2026));
    expect(sms?.cardSuffix, '1234');
    expect(sms?.toCardSuffix, '5678');
  });
  test('SMS reader keeps paging past the old 200-message limit', () async {
    final calls = <int>[];
    const channel = MethodChannel('com.camros.baguette/sms');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
      final after = (call.arguments as Map)['afterId'] as int;
      calls.add(after);
      if (after >= 201) return [];
      return [
        for (var id = after + 1; id <= (after == 0 ? 200 : 201); id++)
          {'id': id, 'address': 'Mellat', 'body': 'message', 'date': 1000}
      ];
    });
    addTearDown(() => TestDefaultBinaryMessengerBinding
        .instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null));
    expect((await SmsInbox().read()).length, 201);
    expect(calls, [0, 200, 201]);
  });
  test('v4 databases gain a recurrence calendar without losing plans',
      () async {
    sqfliteFfiInit();
    final db = await databaseFactoryFfi.openDatabase(inMemoryDatabasePath);
    addTearDown(db.close);
    await createBaguetteSchema(db, 5);
    final repo = Repo(db);
    await repo.savePlan(const FinancialPlan(
            id: 'old', type: 'bill', title: 'old plan', cadence: 'monthly')
        .toJson());
    await db.execute('ALTER TABLE plans DROP COLUMN calendar');
    await upgradeBaguetteSchema(db, 4, 5);
    final plans = await repo.plans();
    expect(plans.single['title'], 'old plan');
    expect(plans.single['calendar'], 'jalali');
  });
  testWidgets('month title opens a picker and applies a selected year',
      (tester) async {
    final container = ProviderContainer(overrides: [
      initialSettingsProvider.overrideWithValue(const Settings())
    ]);
    addTearDown(container.dispose);
    container.read(monthProvider.notifier).state = Jalali(1405, 9, 1);
    await tester.pumpWidget(UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(home: Scaffold(body: MonthPager()))));
    await tester.tap(find.text('Azar 1405'));
    await tester.pumpAndSettle();
    expect(find.text('Select month and year'), findsOneWidget);
    await tester.tap(find.byType(DropdownButtonFormField<int>).first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('1404').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Select'));
    await tester.pumpAndSettle();
    expect(container.read(monthProvider).year, 1404);
  });
  testWidgets('budget rows filter by cadence and contain no progress bar',
      (tester) async {
    final period =
        DateTimeRange(start: DateTime(2026, 1), end: DateTime(2026, 2));
    await tester.pumpWidget(ProviderScope(overrides: [
      initialSettingsProvider.overrideWithValue(const Settings()),
      budgetsProvider.overrideWith((ref) async => [
            CategoryBudget(
                const Category(
                    id: 'monthly',
                    name: 'Monthly category',
                    kind: TxnKind.expense,
                    emoji: '',
                    budget: 1000,
                    leak: true),
                'monthly',
                false,
                0,
                500,
                0,
                period),
            CategoryBudget(
                const Category(
                    id: 'daily',
                    name: 'Daily category',
                    kind: TxnKind.expense,
                    emoji: '',
                    budget: 2000,
                    leak: true),
                'daily',
                false,
                0,
                100,
                0,
                period),
          ]),
    ], child: const MaterialApp(home: Scaffold(body: BudgetPage()))));
    await tester.pumpAndSettle();
    expect(find.textContaining('Monthly category'), findsOneWidget);
    await tester.tap(find.text('Daily'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Monthly category'), findsNothing);
    expect(find.textContaining('Daily category'), findsOneWidget);
    expect(find.byType(LinearProgressIndicator), findsNothing);
    expect(tester.takeException(), isNull);
  });
  testWidgets(
      'income and expense tabs filter transactions and preserve transfers in all view',
      (tester) async {
    final income = Txn(
        id: 'i',
        kind: TxnKind.income,
        title: 'Salary entry',
        amount: 1000,
        accountId: 'a',
        occurredAt: DateTime.now());
    final expense = Txn(
        id: 'e',
        kind: TxnKind.expense,
        title: 'Expense entry',
        amount: 500,
        accountId: 'a',
        occurredAt: DateTime.now());
    await tester.pumpWidget(ProviderScope(overrides: [
      initialSettingsProvider.overrideWithValue(const Settings()),
      periodTxnsProvider.overrideWith((ref) async => [income, expense]),
      totalsProvider.overrideWith((ref) async => const Totals(1000, 500)),
      uncategorizedCountProvider.overrideWith((ref) async => 0),
      categoryMapProvider.overrideWith((ref) async => {}),
      accountsProvider.overrideWith((ref) async => []),
      txnSplitsProvider('i').overrideWith((ref) async => {}),
      txnSplitsProvider('e').overrideWith((ref) async => {}),
    ], child: const MaterialApp(home: Scaffold(body: TransactionsPage()))));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Monthly income 100'));
    await tester.pumpAndSettle();
    expect(find.text('Salary entry'), findsOneWidget);
    expect(find.text('Expense entry'), findsNothing);
    await tester.tap(find.text('Monthly expenses 50'));
    await tester.pumpAndSettle();
    expect(find.text('Expense entry'), findsOneWidget);
    expect(find.text('Salary entry'), findsNothing);
    expect(tester.takeException(), isNull);
  });
  test(
      'bank message normalization handles directional marks and full account numbers',
      () {
    final sms = BankSmsParser.parse(
        id: '1',
        body:
            'بانک ملت\nحساب 1234567890123\nبرداشت \u202a۲۵۰٬۰۰۰\u202c ریال\nمانده 900000',
        sender: 'MELLAT',
        date: DateTime(2026));
    expect(sms?.amount, 250000);
    expect(sms?.cardSuffix, '0123');
  });
  test('Gregorian month periods clamp the start day and roll across years', () {
    final february = nextPlanDate(DateTime(2026, 1, 31), 'monthly',
        anchorDay: 31, gregorian: true);
    expect(february, DateTime(2026, 2, 28));
    expect(nextPlanDate(february, 'monthly', anchorDay: 31, gregorian: true),
        DateTime(2026, 3, 31));
    final anchor =
        calendarAnchor(31, gregorian: true, now: DateTime(2026, 3, 1));
    final period = calendarPeriod(anchor, 31, gregorian: true);
    expect(period.start, DateTime(2026, 2, 28));
    expect(period.end, DateTime(2026, 3, 31));
    expect(
        calendarMonthLabel(shiftCalendarMonth(anchor, -2, gregorian: true),
            gregorian: true),
        'December 2025');
  });
  test('SMS creates accounts once and the most used account comes first',
      () async {
    sqfliteFfiInit();
    final db = await databaseFactoryFfi.openDatabase(inMemoryDatabasePath);
    addTearDown(db.close);
    await createBaguetteSchema(db, 4);
    final repo = Repo(db);
    final messages = [
      for (var i = 1; i <= 3; i++)
        InboxMessage({
          'id': i,
          'address': i == 1 ? 'Saman' : 'Mellat',
          'body':
              '${i == 1 ? 'بانک سامان' : 'بانک ملت'} برداشت 200000 ریال کارت ${i == 1 ? '1111' : '2222'}',
          'date': DateTime(2026).millisecondsSinceEpoch
        })
    ];
    await discoverSmsAccounts(repo, messages);
    await discoverSmsAccounts(repo, messages);
    final accounts = await repo.accounts();
    expect(accounts.first.bank, 'بانک ملت');
    expect(accounts.where((a) => a.kind != 'cash').length, 2);
    for (final m in messages) {
      final a = accounts
          .firstWhere((a) => a.cardSuffix == (m.id == 1 ? '1111' : '2222'));
      await repo.importSms(
          Txn(
              id: 'txn-${m.id}',
              kind: TxnKind.expense,
              title: '',
              amount: 200000,
              categoryId: null,
              accountId: a.id,
              necessity: Necessity.essential,
              isFixed: false,
              note: '',
              occurredAt: m.date),
          ['${m.id}']);
    }
    expect((await repo.accounts()).first.bank, 'بانک ملت');
    await repo.selectCategories({(await repo.allCategories()).first.id});
    expect((await repo.categories(TxnKind.expense)).length, 1);
  });
  testWidgets('four PIN cells automatically submit and support pasting',
      (tester) async {
    final controller = TextEditingController();
    var submitted = 0;
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: PinField(
                controller: controller, onCompleted: () => submitted++))));
    expect(find.byType(TextField), findsNWidgets(4));
    await tester.enterText(find.byType(TextField).first, '۱۲۳۴');
    await tester.pump();
    expect(controller.text, '۱۲۳۴');
    expect(submitted, 1);
    controller.clear();
    await tester.pump();
    expect(
        find
            .byType(TextField)
            .evaluate()
            .every((e) => (e.widget as TextField).controller!.text.isEmpty),
        true);
    await tester.pumpWidget(const SizedBox());
    controller.dispose();
  });
  testWidgets('English app copy is rendered left to right', (tester) async {
    await tester.pumpWidget(const MaterialApp(
        locale: Locale('en'),
        home: Scaffold(body: AppText('موجودی قابل‌استفاده'))));
    expect(find.text('Available balance'), findsOneWidget);
    expect(Directionality.of(tester.element(find.text('Available balance'))),
        TextDirection.ltr);
  });
}
