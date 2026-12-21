import 'dart:math';
import 'package:flutter/material.dart' show DateTimeRange;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shamsi_date/shamsi_date.dart';
import 'package:sqflite_sqlcipher/sqflite.dart';
import '../core/format.dart';
import '../state/providers.dart';
import 'models.dart';
import 'repo.dart';

const budgetCadences = {
  'daily': 'روزانه',
  'weekly': 'هفتگی',
  'monthly': 'ماهانه',
  'yearly': 'سالانه'
};

DateTimeRange budgetPeriod(DateTime date, String cadence, int startDay,
    {bool gregorian = false}) {
  final day = DateTime(date.year, date.month, date.day);
  if (cadence == 'daily') {
    return DateTimeRange(start: day, end: day.add(const Duration(days: 1)));
  }
  if (cadence == 'weekly') {
    final start = day.subtract(
        Duration(days: gregorian ? day.weekday - 1 : (day.weekday + 1) % 7));
    return DateTimeRange(start: start, end: start.add(const Duration(days: 7)));
  }
  final j = Jalali.fromDateTime(date);
  if (cadence == 'yearly') {
    if (gregorian) {
      return DateTimeRange(
          start: DateTime(date.year), end: DateTime(date.year + 1));
    }
    return DateTimeRange(
        start: Jalali(j.year, 1, 1).toDateTime(),
        end: Jalali(j.year + 1, 1, 1).toDateTime());
  }
  if (gregorian) {
    return calendarPeriod(
        calendarAnchor(startDay, gregorian: true, now: date), startDay,
        gregorian: true);
  }
  var anchor = Jalali(j.year, j.month, 1);
  if (j.day < startDay.clamp(1, j.monthLength)) anchor = addMonths(anchor, -1);
  return periodOf(anchor, startDay);
}

class CategoryBudget {
  final Category category;
  final String cadence;
  final bool rollover;
  final int carried, spent, dailySuggestion;
  final DateTimeRange period;
  const CategoryBudget(this.category, this.cadence, this.rollover, this.carried,
      this.spent, this.dailySuggestion, this.period);
  int get limit => category.budget + carried;
  int get remaining => limit - spent;
  double get ratio => limit > 0 ? spent / limit : 0;
}

final budgetsProvider =
    FutureProvider.autoDispose<List<CategoryBudget>>((ref) async {
  ref.watch(versionProvider);
  final repo = ref.watch(repoProvider);
  final startDay = ref.watch(settingsProvider).startDay;
  final gregorian = ref.watch(settingsProvider).language == 'en';
  final selected = ref.watch(periodProvider);
  final now = DateTime.now();
  final date = !now.isBefore(selected.start) && now.isBefore(selected.end)
      ? now
      : selected.start;
  final rules = await repo.db.query('budget_rules');
  final categories = await repo.categories(TxnKind.expense);
  final result = <CategoryBudget>[];
  final history = <Map<String, int>>[];
  var historyDays = 0;
  final anchor = ref.watch(monthProvider);
  for (var i = 1; i <= 3; i++) {
    final range = calendarPeriod(
        shiftCalendarMonth(anchor, -i, gregorian: gregorian), startDay,
        gregorian: gregorian);
    history.add(await repo.categorySpend(range.start, range.end));
    historyDays += range.end.difference(range.start).inDays;
  }
  for (final category in categories) {
    final rule =
        rules.where((r) => r['category_id'] == category.id).firstOrNull;
    final cadence = rule?['cadence'] as String? ?? 'monthly';
    final rollover = rule?['rollover'] == 1;
    final period = budgetPeriod(date, cadence, startDay, gregorian: gregorian);
    final spent =
        (await repo.categorySpend(period.start, period.end))[category.id] ?? 0;
    var carried = 0;
    if (rollover && rule != null) {
      var previous = budgetPeriod(
          DateTime.fromMillisecondsSinceEpoch(rule['starts_at'] as int),
          cadence,
          startDay,
          gregorian: gregorian);
      while (previous.end.isBefore(period.end) &&
          !previous.start.isAfter(period.start)) {
        final expense = (await repo.categorySpend(
                previous.start, previous.end))[category.id] ??
            0;
        carried = max(0, carried + category.budget - expense);
        previous = budgetPeriod(
            previous.end.add(const Duration(hours: 1)), cadence, startDay,
            gregorian: gregorian);
      }
    }
    final historic =
        history.fold<int>(0, (sum, item) => sum + (item[category.id] ?? 0));
    final daysLeft = max(1, (period.end.difference(date).inHours / 24).ceil());
    final budgetDaily = max(0, category.budget + carried - spent) ~/ daysLeft;
    final historicDaily = historyDays > 0 ? historic ~/ historyDays : 0;
    final suggestion = category.budget > 0 && historicDaily > 0
        ? min(budgetDaily, historicDaily)
        : category.budget > 0
            ? budgetDaily
            : historicDaily;
    result.add(CategoryBudget(
        category, cadence, rollover, carried, spent, suggestion, period));
  }
  return result;
});

Future<void> saveBudget(Repo repo, Category category, int amount,
    String cadence, bool rollover, DateTime date, int startDay,
    {bool gregorian = false}) async {
  final period = budgetPeriod(date, cadence, startDay, gregorian: gregorian);
  await repo.db.transaction((tx) async {
    await tx.update('categories',
        {'budget': amount, 'updated_at': DateTime.now().millisecondsSinceEpoch},
        where: 'id=?', whereArgs: [category.id]);
    final old = await tx.query('budget_rules',
        where: 'category_id=?', whereArgs: [category.id]);
    final starts = old.isNotEmpty &&
            old.first['cadence'] == cadence &&
            old.first['rollover'] == (rollover ? 1 : 0) &&
            category.budget == amount
        ? old.first['starts_at']
        : period.start.millisecondsSinceEpoch;
    await tx.insert(
        'budget_rules',
        {
          'category_id': category.id,
          'cadence': cadence,
          'rollover': rollover ? 1 : 0,
          'starts_at': starts
        },
        conflictAlgorithm: ConflictAlgorithm.replace);
  });
}
