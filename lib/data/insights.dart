import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/format.dart';
import '../state/providers.dart';
import 'models.dart';

final openingBalanceProvider = FutureProvider.autoDispose<int>((ref) {
  ref.watch(versionProvider);
  return ref
      .watch(repoProvider)
      .openingBalance(ref.watch(periodProvider).start);
});

final recurringSuggestionsProvider =
    FutureProvider.autoDispose<List<Txn>>((ref) async {
  ref.watch(versionProvider);
  final repo = ref.watch(repoProvider);
  final rows = await repo.db.rawQuery(
      '''SELECT title, category_id, account_id, MAX(occurred_at) AS latest
    FROM transactions WHERE deleted=0 AND ignored=0 AND kind='expense' AND investment=0
    AND (title<>'' OR is_fixed=1) GROUP BY title, category_id, account_id HAVING COUNT(*)>=2 OR MAX(is_fixed)=1
    ORDER BY COUNT(*) DESC LIMIT 4''');
  final result = <Txn>[];
  for (final row in rows) {
    final txns = await repo.db.query('transactions',
        where:
            "deleted=0 AND title=? AND account_id=? AND occurred_at=? AND kind='expense'",
        whereArgs: [row['title'], row['account_id'], row['latest']],
        limit: 1);
    if (txns.isNotEmpty) result.add(Txn.fromJson(txns.first));
  }
  return result;
});

final expectedExpenseProvider = FutureProvider.autoDispose<int>((ref) async {
  ref.watch(versionProvider);
  final repo = ref.watch(repoProvider);
  final anchor = ref.watch(monthProvider);
  final day = ref.watch(settingsProvider).startDay;
  var total = 0;
  for (var i = 1; i <= 3; i++) {
    final p = calendarPeriod(
        shiftCalendarMonth(anchor, -i,
            gregorian: ref.watch(settingsProvider).language == 'en'),
        day,
        gregorian: ref.watch(settingsProvider).language == 'en');
    total += (await repo.totals(p.start, p.end)).expense;
  }
  return total ~/ 3;
});

final eventTotalsProvider =
    FutureProvider.autoDispose<Map<String, int>>((ref) async {
  ref.watch(versionProvider);
  final rows = await ref
      .watch(repoProvider)
      .db
      .rawQuery('''SELECT event_id, SUM(amount) AS amount FROM transactions
    WHERE deleted=0 AND ignored=0 AND kind='expense' AND event_id IS NOT NULL GROUP BY event_id''');
  return {
    for (final row in rows)
      row['event_id'] as String: (row['amount'] as num).toInt()
  };
});
