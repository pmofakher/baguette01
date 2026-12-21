import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sqflite_sqlcipher/sqflite.dart';
import '../data/budgets.dart';
import '../data/models.dart';
import '../data/plans.dart';
import '../state/providers.dart';
import '../core/format.dart';
import '../core/localization.dart';
import 'reminders.dart';

final alertsProvider = FutureProvider<void>((ref) async {
  ref.watch(versionProvider);
  final repo = ref.watch(repoProvider);
  final profile = ref.watch(activeProfileProvider);
  final day = ref.watch(settingsProvider).startDay;
  final language = ref.watch(settingsProvider).language;
  String text(String value) => translate(value, language: language);
  final period = calendarPeriod(
      calendarAnchor(day, gregorian: language == 'en'), day,
      gregorian: language == 'en');
  final budgets = ref.watch(isCurrentPeriodProvider)
      ? await ref.watch(budgetsProvider.future)
      : <CategoryBudget>[];
  await Reminders.initialize();
  final allowed = await Reminders.allowed();
  for (final budget
      in budgets.where((b) => allowed && b.limit > 0 && b.ratio >= .8)) {
    final level = budget.ratio >= 1 ? 100 : 80;
    final key =
        'budget-alert-${budget.category.id}-${budget.period.start.millisecondsSinceEpoch}-$level';
    final exists =
        await repo.db.query('settings', where: 'key=?', whereArgs: [key]);
    if (exists.isNotEmpty) continue;
    await Reminders.show(
        '$profile-$key',
        text(level == 100 ? 'بودجه تموم شد' : 'بودجه رو به تموم شدنه'),
        text('${budget.category.name} به $level٪ بودجه رسیده'));
    await repo.db.insert('settings', {'key': key, 'value': '1'},
        conflictAlgorithm: ConflictAlgorithm.ignore);
  }
  final desired = <String, ({String title, DateTime date})>{};
  final plans = await repo.plans();
  for (final row in plans) {
    final plan = FinancialPlan.fromJson(row);
    if (!plan.paid && plan.reminder && plan.dueAt != null) {
      desired['$profile-${plan.id}'] = (title: plan.title, date: plan.dueAt!);
    }
  }
  for (final debt in await repo.debts(DebtDir.debt)) {
    if (debt.dueAt != null && debt.remaining > 0) {
      desired['$profile-debt-${debt.id}'] =
          (title: text('بدهی ${debt.person}'), date: debt.dueAt!);
    }
  }
  desired['$profile-recap'] = (
    title: text('وقت مرور خرج‌های ماهه. کدوم خرج‌ها مورد تأییدتن؟'),
    date: period.end.subtract(const Duration(hours: 12))
  );
  await Reminders.reconcile(profile, desired, language: language);
});
