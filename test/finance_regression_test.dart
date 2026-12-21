import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shamsi_date/shamsi_date.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:baguette/core/db.dart';
import 'package:baguette/core/security.dart';
import 'package:baguette/data/budgets.dart';
import 'package:baguette/data/models.dart';
import 'package:baguette/data/plans.dart';
import 'package:baguette/data/repo.dart';
import 'package:baguette/state/providers.dart';
import 'package:baguette/services/market_service.dart';
import 'package:baguette/services/report_export.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();
  late Database db;
  late Repo repo;
  final date = Jalali(1405, 5, 10).toDateTime();
  setUp(() async {
    db = await databaseFactoryFfi.openDatabase(inMemoryDatabasePath);
    await createBaguetteSchema(db, 4);
    repo = Repo(db);
    await repo.upsertAccount(
        const Account(id: 'test-bank-one', name: 'Test bank one'));
    await repo.upsertAccount(
        const Account(id: 'test-bank-two', name: 'Test bank two'));
  });
  tearDown(() async => db.close());

  test('v3 migration preserves accounts, transactions and categories',
      () async {
    final before = await repo.exportAll();
    for (final table in ['plans', 'budget_rules', 'transaction_splits']) {
      await db.execute('DROP TABLE $table');
    }
    await db.execute('ALTER TABLE categories DROP COLUMN enabled');
    for (final column in ['ignored', 'approved', 'investment', 'event_id']) {
      await db.execute('ALTER TABLE transactions DROP COLUMN $column');
    }
    await db.execute('ALTER TABLE assets DROP COLUMN instrument');
    await db.execute('ALTER TABLE assets DROP COLUMN quantity');
    await upgradeBaguetteSchema(db, 3, 4);
    expect((await repo.exportAll())['tables'], before['tables']);
  });

  test('split, ignored and investment totals preserve actual account balance',
      () async {
    final account = (await repo.accounts()).first;
    final cats = await repo.categories(TxnKind.expense);
    final txn = Txn(
        id: 'split',
        kind: TxnKind.expense,
        amount: 1000,
        accountId: account.id,
        categoryId: cats[0].id,
        occurredAt: date);
    await repo.upsertTxn(txn);
    await repo.splitTxn(txn, {cats[0].id: 300, cats[1].id: 700});
    final from = date.subtract(const Duration(days: 1));
    final to = date.add(const Duration(days: 1));
    expect(
        await repo.categorySpend(from, to), {cats[0].id: 300, cats[1].id: 700});
    expect((await repo.totals(from, to)).expense, 1000);
    await repo.upsertTxn(txn.copyWith(ignored: true));
    expect((await repo.totals(from, to)).expense, 0);
    expect((await repo.balances())[account.id], -1000);
    await repo.upsertTxn(txn.copyWith(investment: true));
    expect((await repo.totals(from, to)).expense, 0);
    expect(await repo.categorySpend(from, to), isEmpty);
    await repo.upsertTxn(txn.copyWith(amount: 2000));
    expect(await repo.splits(txn.id), isEmpty);
  });

  test(
      'repeated or concurrent installment settlement records one payment and one next occurrence',
      () async {
    final account = (await repo.accounts()).first;
    final category = (await repo.categories(TxnKind.expense)).first;
    final plan = FinancialPlan(
        id: 'installment',
        type: 'installment',
        title: 'قسط',
        amount: 1000,
        accountId: account.id,
        categoryId: category.id,
        dueAt: date,
        cadence: 'monthly');
    await repo.savePlan(plan.toJson());
    await Future.wait([settlePlan(repo, plan), settlePlan(repo, plan)]);
    expect(await db.query('transactions'), hasLength(1));
    expect(await repo.plans(), hasLength(2));
    expect((await repo.balances())[account.id], -1000);
  });

  test('SMS imports are atomic and idempotent', () async {
    final account = (await repo.accounts()).first;
    final txn = Txn(
        id: 'sms',
        kind: TxnKind.income,
        amount: 200,
        accountId: account.id,
        occurredAt: date);
    expect(await repo.importSms(txn, ['1', '2']), isTrue);
    expect(await repo.importSms(txn.copyWith(id: 'duplicate'), ['1']), isFalse);
    expect(await db.query('transactions'), hasLength(1));
    expect(await repo.getImportedSmsIds(), {'1', '2'});
  });

  test('opening balance handles transfers and deleted accounts at the cutoff',
      () async {
    final accounts = await repo.accounts();
    await repo.upsertAccount(accounts[0].copyWith(initialBalance: 1000));
    await repo.upsertTxn(Txn(
        id: 'old-income',
        kind: TxnKind.income,
        amount: 200,
        accountId: accounts[0].id,
        occurredAt: date.subtract(const Duration(days: 3))));
    await repo.upsertTxn(Txn(
        id: 'old-transfer',
        kind: TxnKind.transfer,
        amount: 300,
        accountId: accounts[0].id,
        toAccountId: accounts[1].id,
        occurredAt: date.subtract(const Duration(days: 2))));
    await repo.upsertTxn(Txn(
        id: 'new-expense',
        kind: TxnKind.expense,
        amount: 100,
        accountId: accounts[1].id,
        occurredAt: date.add(const Duration(days: 1))));
    await repo.deleteAccount(accounts[0].id);
    expect(await repo.openingBalance(date), 300);
    expect((await repo.balances()).values.fold<int>(0, (a, b) => a + b), 200);
  });

  test(
      'Persian PDF export renders real repository records using the bundled font',
      () async {
    final account = (await repo.accounts()).first;
    await repo.upsertTxn(Txn(
        id: 'pdf',
        kind: TxnKind.expense,
        title: 'خرید روزانه',
        amount: 1000,
        accountId: account.id,
        occurredAt: date));
    final bytes = await buildReportPdf(
        repo,
        date.subtract(const Duration(days: 1)),
        date.add(const Duration(days: 1)),
        Unit.toman,
        'گزارش آزمایشی');
    expect(utf8.decode(bytes.take(4).toList()), '%PDF');
    expect(bytes.length, greaterThan(3000));
  });

  test('a later incoming SMS attaches to an existing own-account transfer',
      () async {
    final accounts = await repo.accounts();
    final transfer = Txn(
        id: 'transfer',
        kind: TxnKind.transfer,
        amount: 500,
        accountId: accounts[0].id,
        toAccountId: accounts[1].id,
        occurredAt: date);
    await repo.importSms(transfer, ['outgoing']);
    expect(
        await repo.linkIncomingTransferSms('incoming', accounts[1].id, 500,
            date.add(const Duration(minutes: 1))),
        isTrue);
    expect(await repo.getImportedSmsIds(), {'outgoing', 'incoming'});
    expect(await db.query('transactions'), hasLength(1));
    expect(
        await repo.linkIncomingTransferSms('other', accounts[1].id, 500, date),
        isFalse);
  });

  test(
      'linked installments reduce the debt without double counting and stop when settled',
      () async {
    final account = (await repo.accounts()).first;
    await repo.upsertDebt(DebtItem(
        id: 'loan',
        direction: DebtDir.debt,
        person: 'بانک',
        amount: 1000,
        dueAt: date));
    final plan = FinancialPlan(
        id: 'loan-payment',
        type: 'installment',
        title: 'قسط',
        amount: 1000,
        accountId: account.id,
        debtId: 'loan',
        dueAt: date,
        cadence: 'monthly');
    await repo.savePlan(plan.toJson());
    expect(await repo.scheduledLiabilities(), 0);
    expect(await repo.dueDebts(date.add(const Duration(days: 1))), 1000);
    expect(await settlePlan(repo, plan), isNull);
    expect((await repo.debts(DebtDir.debt)).first.remaining, 0);
    expect(await repo.dueDebts(date.add(const Duration(days: 40))), 0);
    expect(await repo.plans(), hasLength(1));
    expect(
        FinancialPlan.fromJson((await repo.plans()).first).paidAt, isNotNull);
  });

  test('recurring Jalali dates retain the intended day across shorter months',
      () {
    final first = Jalali(1405, 6, 31).toDateTime();
    final shorter = nextPlanDate(first, 'monthly', anchorDay: 31);
    expect(Jalali.fromDateTime(shorter).day, 30);
    final newYear = nextPlanDate(Jalali(1405, 12, 29).toDateTime(), 'monthly',
        anchorDay: 31);
    expect(Jalali.fromDateTime(newYear).day, 31);
  });

  test(
      'market quantities use toman quotes and return rial with an offline fallback',
      () {
    const asset = Asset(
        id: 'gold',
        name: 'طلا',
        group: AssetGroup.gold,
        amount: 500,
        instrument: 'gold-18k',
        quantity: 1.5);
    expect(
        assetValue(
            asset, {'gold-18k': MarketQuote('gold-18k', 200, date, false)}),
        3000);
    expect(assetValue(asset, {}), 500);
  });

  test(
      'restore validation rejects invalid references without modifying local data',
      () async {
    final original = await repo.exportAll();
    final bad = jsonDecode(jsonEncode(original)) as Map<String, dynamic>;
    (bad['tables'] as Map)['transactions'] = [
      Txn(
              id: 'bad',
              kind: TxnKind.expense,
              amount: 10,
              accountId: 'missing',
              occurredAt: date)
          .toJson()
    ];
    await expectLater(repo.importAll(bad), throwsFormatException);
    expect((await repo.exportAll())['tables'], original['tables']);
  });

  test(
      'monthly rollover accumulates only actual unused budget and remains stable on reread',
      () async {
    final cat = (await repo.categories(TxnKind.expense)).first;
    final account = (await repo.accounts()).first;
    final start = Jalali(1405, 4, 1).toDateTime();
    await saveBudget(repo, cat, 1000, 'monthly', true, start, 1);
    await repo.upsertTxn(Txn(
        id: 'old',
        kind: TxnKind.expense,
        amount: 300,
        categoryId: cat.id,
        accountId: account.id,
        occurredAt: start.add(const Duration(days: 3))));
    final container = ProviderContainer(overrides: [
      repoProvider.overrideWithValue(repo),
      initialSettingsProvider.overrideWithValue(const Settings()),
      periodProvider.overrideWithValue(DateTimeRange(
          start: Jalali(1405, 5, 1).toDateTime(),
          end: Jalali(1405, 6, 1).toDateTime()))
    ]);
    addTearDown(container.dispose);
    final first = (await container.read(budgetsProvider.future))
        .firstWhere((b) => b.category.id == cat.id);
    expect(first.carried, 700);
    expect(first.limit, 1700);
    container.invalidate(budgetsProvider);
    expect(
        (await container.read(budgetsProvider.future))
            .firstWhere((b) => b.category.id == cat.id)
            .carried,
        700);
  });

  test('backup encryption authenticates contents and rejects wrong password',
      () async {
    final encrypted = jsonDecode(await AppSecurity.encryptBackup(
        '{"money":1000}', 'correct-password')) as Map<String, dynamic>;
    expect(await AppSecurity.decryptBackup(encrypted, 'correct-password'),
        '{"money":1000}');
    await expectLater(AppSecurity.decryptBackup(encrypted, 'wrong-password'),
        throwsA(anything));
  });

  test('PIN stores one salted hash record and accepts Persian digits',
      () async {
    FlutterSecureStorage.setMockInitialValues({});
    await AppSecurity.setPin('۱۲۳۴');
    expect(await AppSecurity.enabled(), isTrue);
    final first = await AppSecurity.storage.read(key: 'pin_record');
    final record = jsonDecode(first!) as Map<String, dynamic>;
    expect(record.keys.toSet(), {'hash', 'salt'});
    expect(record['hash'], isNot('1234'));
    expect(await AppSecurity.verify('1234'), isTrue);
    await AppSecurity.setPin('4321');
    expect(await AppSecurity.storage.read(key: 'pin_record'), isNot(first));
    expect(await AppSecurity.verify('1234'), isFalse);
    expect(await AppSecurity.verify('4321'), isTrue);
    await AppSecurity.disable();
    expect(await AppSecurity.enabled(), isFalse);
  });
}
