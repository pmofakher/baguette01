import 'package:sqflite_sqlcipher/sqflite.dart';

import 'models.dart';

const _tables = [
  'accounts',
  'categories',
  'transactions',
  'assets',
  'debts',
  'imported_sms',
  'plans',
  'budget_rules',
  'transaction_splits',
  'settings',
];

class Totals {
  final int income;
  final int expense;
  const Totals(this.income, this.expense);
  int get balance => income - expense;
}

class Repo {
  final Database db;
  Repo(this.db);

  int get _now => DateTime.now().millisecondsSinceEpoch;

  Map<String, Object?> _stamp(Map<String, dynamic> m) =>
      {...m, 'updated_at': _now, 'deleted': 0};

  Future<void> _upsert(String table, Map<String, dynamic> m) =>
      db.insert(table, _stamp(m), conflictAlgorithm: ConflictAlgorithm.replace);

  Future<void> _softDelete(String table, String id) =>
      db.update(table, {'deleted': 1, 'updated_at': _now},
          where: 'id = ?', whereArgs: [id]);

  // ---------- settings ----------
  Future<Settings> loadSettings() async {
    final rows = await db.query('settings');
    final m = {for (final r in rows) r['key'] as String: r['value'] as String};
    return Settings(
      name: m['name'] ?? '',
      unit: m['unit'] == 'rial' ? Unit.rial : Unit.toman,
      startDay: (int.tryParse(m['start_day'] ?? '') ?? 1).clamp(1, 31),
      onboarded: m['onboarded'] == '1',
      autoSmsSync: m['auto_sms_sync'] != '0',
      gregorian: m['gregorian'] == '1',
      language: m['language'] == 'en' ? 'en' : 'fa',
    );
  }

  Future<void> saveSettings(Settings s) async {
    final b = db.batch();
    final kv = {
      'name': s.name,
      'unit': s.unit.name,
      'start_day': '${s.startDay}',
      'onboarded': s.onboarded ? '1' : '0',
      'auto_sms_sync': s.autoSmsSync ? '1' : '0',
      'gregorian': s.gregorian ? '1' : '0',
      'language': s.language,
    };
    kv.forEach((k, v) => b.insert('settings', {'key': k, 'value': v},
        conflictAlgorithm: ConflictAlgorithm.replace));
    await b.commit(noResult: true);
  }

  // ---------- imported_sms ----------
  Future<Set<String>> getImportedSmsIds() async {
    final rows = await db.query('imported_sms', columns: ['sms_id']);
    return {for (final r in rows) r['sms_id'] as String};
  }

  Future<void> recordImportedSms(String smsId, String txnId) async {
    await db.insert(
      'imported_sms',
      {
        'sms_id': smsId,
        'txn_id': txnId,
        'imported_at': _now,
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<bool> importSms(Txn txn, List<String> smsIds) async =>
      db.transaction((tx) async {
        for (final id in smsIds) {
          if ((await tx
                  .query('imported_sms', where: 'sms_id=?', whereArgs: [id]))
              .isNotEmpty) {
            return false;
          }
        }
        await tx.insert('transactions', _stamp(txn.toJson()));
        for (final id in smsIds) {
          await tx.insert('imported_sms',
              {'sms_id': id, 'txn_id': txn.id, 'imported_at': _now});
        }
        return true;
      });

  Future<bool> linkIncomingTransferSms(
          String smsId, String accountId, int amount, DateTime date) =>
      db.transaction((tx) async {
        if ((await tx
                .query('imported_sms', where: 'sms_id=?', whereArgs: [smsId]))
            .isNotEmpty) {
          return true;
        }
        final candidates = await tx.rawQuery(
            '''SELECT t.id FROM transactions t WHERE t.deleted=0 AND t.kind='transfer'
      AND t.to_account_id=? AND t.amount=? AND ABS(t.occurred_at-?)<=300000
      AND (SELECT COUNT(*) FROM imported_sms s WHERE s.txn_id=t.id)=1''',
            [accountId, amount, date.millisecondsSinceEpoch]);
        if (candidates.length != 1) return false;
        await tx.insert('imported_sms', {
          'sms_id': smsId,
          'txn_id': candidates.first['id'],
          'imported_at': _now
        });
        return true;
      });

  Future<int> uncategorizedCount(DateTime from, DateTime to) async {
    final r = await db.rawQuery('''
SELECT COUNT(*) AS c FROM transactions
WHERE deleted=0 AND kind IN ('income','expense') AND category_id IS NULL AND ignored=0
AND NOT EXISTS(SELECT 1 FROM transaction_splits s WHERE s.txn_id=transactions.id)
AND occurred_at>=? AND occurred_at<?''',
        [from.millisecondsSinceEpoch, to.millisecondsSinceEpoch]);
    return (r.first['c'] as num?)?.toInt() ?? 0;
  }

  // ---------- accounts ----------
  Future<List<Account>> accounts() async =>
      (await db.rawQuery('''SELECT a.* FROM accounts a WHERE a.deleted=0
        ORDER BY CAST(COALESCE((SELECT value FROM settings WHERE key='sms-count-' || a.id), '0') AS INTEGER) DESC,
          (SELECT COUNT(*) FROM imported_sms s JOIN transactions t ON t.id=s.txn_id
          WHERE t.account_id=a.id) DESC, a.rowid'''))
          .map(Account.fromJson)
          .toList();
  Future<void> upsertAccount(Account a) => _upsert('accounts', a.toJson());
  Future<void> deleteAccount(String id) => _softDelete('accounts', id);

  /// موجودی هر حساب = اولیه + دخل − خرج − انتقال خروجی + انتقال ورودی
  Future<Map<String, int>> balances({DateTime? before}) async {
    final cutoff = before == null ? '' : ' AND t.occurred_at < ?';
    final rows = await db.rawQuery('''
SELECT a.id AS id, a.initial_balance
 + COALESCE((SELECT SUM(amount) FROM transactions t WHERE t.deleted=0 AND t.account_id=a.id AND t.kind='income'$cutoff),0)
 - COALESCE((SELECT SUM(amount) FROM transactions t WHERE t.deleted=0 AND t.account_id=a.id AND t.kind='expense'$cutoff),0)
 - COALESCE((SELECT SUM(amount) FROM transactions t WHERE t.deleted=0 AND t.account_id=a.id AND t.kind='transfer'$cutoff),0)
 + COALESCE((SELECT SUM(amount) FROM transactions t WHERE t.deleted=0 AND t.to_account_id=a.id AND t.kind='transfer'$cutoff),0) AS bal
FROM accounts a WHERE a.deleted=0''',
        before == null ? [] : List.filled(4, before.millisecondsSinceEpoch));
    return {for (final r in rows) r['id'] as String: (r['bal'] as num).toInt()};
  }

  // ---------- categories ----------
  /// دسته‌ها بر اساس تعداد دفعات انتخاب در تراکنش‌ها و سپس ترتیب پیش‌فرض مرتب می‌شوند
  Future<List<Category>> categories(TxnKind kind) async =>
      (await db.rawQuery('''
SELECT c.*, (
  SELECT COUNT(*) FROM transactions t
  WHERE t.deleted = 0 AND t.category_id = c.id
) AS usage_count
FROM categories c
WHERE c.deleted = 0 AND c.enabled = 1 AND c.kind = ?
ORDER BY usage_count DESC, c.rowid ASC''', [kind.name]))
          .map(Category.fromJson)
          .toList();

  Future<List<Category>> allCategories() async =>
      (await db.query('categories')).map(Category.fromJson).toList();

  Future<void> upsertCategory(Category c) async {
    await db.transaction((tx) async {
      final old =
          await tx.query('categories', where: 'id=?', whereArgs: [c.id]);
      if (old.isNotEmpty && old.first['budget'] != c.budget) {
        await tx.update('budget_rules', {'starts_at': _now},
            where: 'category_id=?', whereArgs: [c.id]);
      }
      await tx.insert('categories', _stamp(c.toJson()),
          conflictAlgorithm: ConflictAlgorithm.replace);
    });
  }

  Future<void> deleteCategory(String id) => _softDelete('categories', id);

  // ---------- transactions ----------
  Future<List<Txn>> transactions(DateTime from, DateTime to) async =>
      (await db.query('transactions',
              where: 'deleted = 0 AND occurred_at >= ? AND occurred_at < ?',
              whereArgs: [
                from.millisecondsSinceEpoch,
                to.millisecondsSinceEpoch
              ],
              orderBy: 'occurred_at DESC'))
          .map(Txn.fromJson)
          .toList();

  Future<List<Txn>> recent(int n) async => (await db.query('transactions',
          where: 'deleted = 0', orderBy: 'occurred_at DESC', limit: n))
      .map(Txn.fromJson)
      .toList();

  Future<Txn?> txn(String id) async {
    final r = await db.query('transactions',
        where: 'id = ? AND deleted = 0', whereArgs: [id], limit: 1);
    return r.isEmpty ? null : Txn.fromJson(r.first);
  }

  Future<void> upsertTxn(Txn t) async {
    await db.transaction((tx) async {
      final old =
          await tx.query('transactions', where: 'id=?', whereArgs: [t.id]);
      if (old.isNotEmpty &&
          (old.first['amount'] != t.amount ||
              t.kind != TxnKind.expense ||
              old.first['category_id'] != t.categoryId)) {
        await tx
            .delete('transaction_splits', where: 'txn_id=?', whereArgs: [t.id]);
      }
      await tx.insert('transactions', _stamp(t.toJson()),
          conflictAlgorithm: ConflictAlgorithm.replace);
    });
  }

  Future<void> deleteTxn(String id) => _softDelete('transactions', id);

  Future<Totals> totals(DateTime from, DateTime to) async {
    final rows = await db.rawQuery('''
SELECT kind, SUM(amount) AS s FROM transactions
WHERE deleted=0 AND ignored=0 AND investment=0 AND kind IN ('income','expense') AND occurred_at>=? AND occurred_at<?
GROUP BY kind''', [from.millisecondsSinceEpoch, to.millisecondsSinceEpoch]);
    var inc = 0, exp = 0;
    for (final r in rows) {
      final s = (r['s'] as num?)?.toInt() ?? 0;
      if (r['kind'] == 'income') inc = s;
      if (r['kind'] == 'expense') exp = s;
    }
    return Totals(inc, exp);
  }

  Future<Map<String, int>> categorySpend(DateTime from, DateTime to,
      {Necessity? necessity}) async {
    final args = <Object?>[
      from.millisecondsSinceEpoch,
      to.millisecondsSinceEpoch,
    ];
    final necClause = necessity != null ? ' AND necessity=?' : '';
    if (necessity != null) args.add(necessity.name);
    final rows = await db.rawQuery('''
SELECT cid, SUM(value) AS s FROM (
 SELECT COALESCE(s.category_id,t.category_id,'') AS cid, COALESCE(s.amount,t.amount) AS value
 FROM transactions t LEFT JOIN transaction_splits s ON s.txn_id=t.id
 WHERE t.deleted=0 AND t.ignored=0 AND t.investment=0 AND t.kind='expense'
 AND t.occurred_at>=? AND t.occurred_at<?$necClause)
GROUP BY cid''', args);
    return {for (final r in rows) r['cid'] as String: (r['s'] as num).toInt()};
  }

  Future<Map<Necessity, int>> necessitySpend(DateTime from, DateTime to) async {
    final rows = await db.rawQuery('''
SELECT necessity, SUM(amount) AS s FROM transactions
WHERE deleted=0 AND ignored=0 AND investment=0 AND kind='expense' AND occurred_at>=? AND occurred_at<?
GROUP BY necessity''',
        [from.millisecondsSinceEpoch, to.millisecondsSinceEpoch]);
    return {
      for (final r in rows)
        enumByName(Necessity.values, r['necessity'], Necessity.essential):
            (r['s'] as num).toInt()
    };
  }

  // ---------- assets ----------
  Future<List<Asset>> assets() async =>
      (await db.query('assets', where: 'deleted = 0', orderBy: 'rowid'))
          .map(Asset.fromJson)
          .toList();
  Future<void> upsertAsset(Asset a) => _upsert('assets', a.toJson());
  Future<void> deleteAsset(String id) => _softDelete('assets', id);

  // ---------- debts / credits ----------
  Future<List<DebtItem>> debts(DebtDir dir) async => (await db.query('debts',
          where: 'deleted = 0 AND direction = ?',
          whereArgs: [dir.name],
          orderBy: 'rowid'))
      .map(DebtItem.fromJson)
      .toList();
  Future<void> upsertDebt(DebtItem d) => _upsert('debts', d.toJson());
  Future<void> deleteDebt(String id) => _softDelete('debts', id);

  /// جمع مانده بدهی‌هایی که سررسیدشان قبل از [before] است
  Future<int> dueDebts(DateTime before) async {
    final r = await db.rawQuery('''
SELECT SUM(amount - paid) AS s FROM debts
WHERE deleted=0 AND direction='debt' AND due_at IS NOT NULL AND due_at < ? AND amount > paid''',
        [before.millisecondsSinceEpoch]);
    final scheduled = await db.rawQuery(
        '''SELECT COALESCE(SUM(p.amount),0) AS s FROM plans p
      WHERE p.deleted=0 AND p.paid=0 AND p.due_at<? AND p.type IN ('installment','check','credit_card','rent','bill')
      AND NOT EXISTS(SELECT 1 FROM debts d WHERE d.id=p.debt_id AND d.deleted=0 AND d.direction='debt'
        AND d.due_at IS NOT NULL AND d.due_at<? AND d.amount>d.paid)''',
        [before.millisecondsSinceEpoch, before.millisecondsSinceEpoch]);
    return ((r.first['s'] as num?)?.toInt() ?? 0) +
        (scheduled.first['s'] as num).toInt();
  }

  Future<int> scheduledLiabilities() async {
    final rows =
        await db.rawQuery('''SELECT COALESCE(SUM(p.amount),0) AS s FROM plans p
      WHERE p.deleted=0 AND p.paid=0 AND p.type IN ('installment','check','credit_card')
      AND NOT EXISTS(SELECT 1 FROM debts d WHERE d.id=p.debt_id AND d.deleted=0 AND d.direction='debt')''');
    return (rows.first['s'] as num).toInt();
  }

  // ---------- backup ----------
  Future<Map<String, dynamic>> exportAll() async =>
      db.transaction((tx) async => {
            'app': 'baguette',
            'version': 2,
            'exported_at': DateTime.now().toIso8601String(),
            'tables': {for (final t in _tables) t: await tx.query(t)},
          });

  Future<void> importAll(Map<String, dynamic> data) async {
    if (data['app'] != 'baguette' ||
        data['tables'] is! Map ||
        ![1, 2].contains(data['version'])) {
      throw const FormatException('فایل پشتیبان معتبر نیست');
    }
    final tables = data['tables'] as Map<String, dynamic>;
    await validateBackup(tables);
    await db.transaction((tx) async {
      for (final t in _tables) {
        if (!tables.containsKey(t) && t == 'settings') continue;
        await tx.delete(t);
        for (final row in (tables[t] as List? ?? const [])) {
          await tx.insert(t, Map<String, Object?>.from(row as Map));
        }
      }
    });
  }

  Future<void> validateBackup(Map<String, dynamic> tables) async {
    for (final table in [
      'accounts',
      'categories',
      'transactions',
      'assets',
      'debts'
    ]) {
      if (tables[table] is! List) {
        throw FormatException('جدول $table در فایل پشتیبان نیست');
      }
    }
    for (final entry in tables.entries) {
      if (!_tables.contains(entry.key) || entry.value is! List) {
        throw const FormatException('ساختار جدول معتبر نیست');
      }
      final columns = (await db.rawQuery('PRAGMA table_info(${entry.key})'))
          .map((r) => r['name'])
          .toSet();
      final keys = <String>{};
      for (final raw in entry.value as List) {
        final row = Map<String, dynamic>.from(raw as Map);
        if (!row.keys.every(columns.contains)) {
          throw FormatException('ستون ناشناخته در ${entry.key}');
        }
        final key = row['id'] ??
            row['key'] ??
            row['sms_id'] ??
            (entry.key == 'budget_rules'
                ? row['category_id']
                : '${row['txn_id']}/${row['category_id']}');
        if (key is! String || key.isEmpty || !keys.add(key)) {
          throw const FormatException('شناسهٔ تکراری یا خالی');
        }
        if (row.containsKey('amount') &&
            (row['amount'] is! num || (row['amount'] as num) <= 0) &&
            entry.key != 'plans' &&
            entry.key != 'assets') {
          throw const FormatException('مبلغ معتبر نیست');
        }
        if (entry.key == 'transactions') {
          final txn = Txn.fromJson(row);
          if (!TxnKind.values.map((k) => k.name).contains(row['kind']) ||
              txn.amount <= 0 ||
              txn.occurredAt.year < 1900 ||
              txn.occurredAt.year > 2200) {
            throw const FormatException('تراکنش معتبر نیست');
          }
          if (txn.kind == TxnKind.transfer &&
              (txn.toAccountId == null || txn.toAccountId == txn.accountId)) {
            throw const FormatException('حساب مقصد معتبر نیست');
          }
        }
        if (entry.key == 'accounts') Account.fromJson(row);
        if (entry.key == 'categories') Category.fromJson(row);
        if (entry.key == 'assets') {
          final asset = Asset.fromJson(row);
          if (!asset.quantity.isFinite ||
              asset.quantity < 0 ||
              asset.amount < 0 ||
              !['', 'usd', 'gold-18k'].contains(asset.instrument)) {
            throw const FormatException('دارایی معتبر نیست');
          }
        }
        if (entry.key == 'settings' &&
            (row['key'] is! String || row['value'] is! String)) {
          throw const FormatException('تنظیمات معتبر نیست');
        }
        if (entry.key == 'plans') {
          if (![
                'installment',
                'check',
                'rent',
                'bill',
                'salary',
                'reminder',
                'credit_card',
                'event',
                'goal'
              ].contains(row['type']) ||
              !['once', 'monthly', 'weekly', 'yearly']
                  .contains(row['cadence']) ||
              row['title'] is! String ||
              row['amount'] is! num ||
              (row['amount'] as num) < 0 ||
              row['saved'] is! num ||
              (row['saved'] as num) < 0) {
            throw const FormatException('برنامهٔ مالی معتبر نیست');
          }
        }
        if (entry.key == 'budget_rules' &&
            (!['daily', 'weekly', 'monthly', 'yearly']
                    .contains(row['cadence']) ||
                row['starts_at'] is! int)) {
          throw const FormatException('دورهٔ بودجه معتبر نیست');
        }
        if (entry.key == 'debts') {
          final debt = DebtItem.fromJson(row);
          if (debt.paid < 0 || debt.paid > debt.amount) {
            throw const FormatException('مبلغ تسویه معتبر نیست');
          }
        }
      }
    }
    final accounts =
        (tables['accounts'] as List).map((a) => (a as Map)['id']).toSet();
    final categories =
        (tables['categories'] as List).map((a) => (a as Map)['id']).toSet();
    final transactions = {
      for (final t in tables['transactions'] as List) (t as Map)['id']: t
    };
    final debts =
        (tables['debts'] as List).map((d) => (d as Map)['id']).toSet();
    for (final raw in tables['plans'] as List? ?? []) {
      final p = raw as Map;
      if ((p['account_id'] != null && !accounts.contains(p['account_id'])) ||
          (p['category_id'] != null &&
              !categories.contains(p['category_id'])) ||
          (p['debt_id'] != null && !debts.contains(p['debt_id']))) {
        throw const FormatException('ارجاع برنامهٔ مالی معتبر نیست');
      }
    }
    for (final raw in tables['budget_rules'] as List? ?? []) {
      if (!categories.contains((raw as Map)['category_id'])) {
        throw const FormatException('دستهٔ بودجه معتبر نیست');
      }
    }
    for (final raw in tables['imported_sms'] as List? ?? []) {
      if (!transactions.containsKey((raw as Map)['txn_id'])) {
        throw const FormatException('ارجاع پیامک معتبر نیست');
      }
    }
    for (final raw in transactions.values) {
      final t = raw;
      if (!accounts.contains(t['account_id']) ||
          (t['to_account_id'] != null &&
              !accounts.contains(t['to_account_id'])) ||
          (t['category_id'] != null &&
              !categories.contains(t['category_id']))) {
        throw const FormatException('ارجاع تراکنش معتبر نیست');
      }
    }
    final splitSums = <String, int>{};
    for (final raw in tables['transaction_splits'] as List? ?? []) {
      final s = raw as Map;
      if (!transactions.containsKey(s['txn_id']) ||
          !categories.contains(s['category_id'])) {
        throw const FormatException('تقسیم‌بندی معتبر نیست');
      }
      final id = s['txn_id'] as String;
      splitSums[id] = (splitSums[id] ?? 0) + (s['amount'] as num).toInt();
    }
    for (final entry in splitSums.entries) {
      if ((transactions[entry.key] as Map)['amount'] != entry.value) {
        throw const FormatException('جمع قسمت‌های خرج درست نیست');
      }
    }
  }

  Future<void> selectCategories(Set<String> ids) async {
    await db.transaction((tx) async {
      await tx.update('categories', {'enabled': 0}, where: 'deleted=0');
      for (final id in ids) {
        await tx.update('categories', {'enabled': 1},
            where: 'id=?', whereArgs: [id]);
      }
    });
  }

  Future<int> openingBalance(DateTime before) async {
    return (await balances(before: before))
        .values
        .fold<int>(0, (sum, value) => sum + value);
  }

  Future<void> splitTxn(Txn txn, Map<String, int> parts) async {
    if (txn.kind != TxnKind.expense ||
        parts.length < 2 ||
        parts.values.any((v) => v <= 0) ||
        parts.values.fold<int>(0, (a, b) => a + b) != txn.amount) {
      throw const FormatException(
          'جمع قسمت‌ها باید دقیقاً برابر مبلغ خرج باشه');
    }
    await db.transaction((tx) async {
      final current = await tx.query('transactions',
          where: "id=? AND deleted=0 AND kind='expense'", whereArgs: [txn.id]);
      if (current.isEmpty || current.first['amount'] != txn.amount) {
        throw const FormatException('تراکنش تغییر کرده. دوباره بازش کن');
      }
      final categories =
          await tx.query('categories', where: "deleted=0 AND kind='expense'");
      final ids = categories.map((c) => c['id']).toSet();
      if (!parts.keys.every(ids.contains)) {
        throw const FormatException('دسته معتبر نیست');
      }
      await tx
          .delete('transaction_splits', where: 'txn_id=?', whereArgs: [txn.id]);
      for (final part in parts.entries) {
        await tx.insert('transaction_splits',
            {'txn_id': txn.id, 'category_id': part.key, 'amount': part.value});
      }
    });
  }

  Future<Map<String, int>> splits(String id) async => {
        for (final row in await db
            .query('transaction_splits', where: 'txn_id=?', whereArgs: [id]))
          row['category_id'] as String: (row['amount'] as num).toInt(),
      };

  Future<List<Map<String, Object?>>> plans() =>
      db.query('plans', where: 'deleted=0', orderBy: 'due_at ASC');
  Future<void> savePlan(Map<String, dynamic> item) => _upsert('plans', item);
  Future<void> deletePlan(String id) => _softDelete('plans', id);
}
