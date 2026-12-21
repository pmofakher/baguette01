import 'dart:math';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shamsi_date/shamsi_date.dart';
import '../state/providers.dart';
import 'models.dart';
import 'repo.dart';

const planTypes = {
  'installment': 'قسط',
  'check': 'چک',
  'rent': 'اجاره',
  'bill': 'قبض',
  'salary': 'حقوق پیش‌بینی‌شده',
  'reminder': 'یادآوری',
  'credit_card': 'سررسید کارت اعتباری',
  'event': 'پروژه یا سفر',
  'goal': 'هدف پس‌انداز',
};
const planCadences = {
  'once': 'یک‌بار',
  'monthly': 'هر ماه شمسی',
  'weekly': 'هر هفته',
  'yearly': 'هر سال شمسی'
};

class FinancialPlan {
  final String id, type, title, cadence;
  final String calendar;
  final int amount, saved;
  final int dueDay;
  final DateTime? dueAt;
  final DateTime? paidAt;
  final String? categoryId, accountId, debtId;
  final bool paid;
  final bool reminder;
  const FinancialPlan(
      {required this.id,
      required this.type,
      required this.title,
      this.cadence = 'once',
      this.calendar = 'jalali',
      this.amount = 0,
      this.dueDay = 0,
      this.saved = 0,
      this.dueAt,
      this.paidAt,
      this.categoryId,
      this.accountId,
      this.debtId,
      this.paid = false,
      this.reminder = false});
  bool get isTarget => type == 'event' || type == 'goal';
  Map<String, dynamic> toJson() => {
        'id': id,
        'type': type,
        'title': title,
        'cadence': cadence,
        'calendar': calendar,
        'amount': amount,
        'saved': saved,
        'due_at': dueAt?.millisecondsSinceEpoch,
        'due_day': dueDay == 0 && dueAt != null
            ? calendar == 'gregorian'
                ? dueAt!.day
                : Jalali.fromDateTime(dueAt!).day
            : dueDay,
        'category_id': categoryId,
        'account_id': accountId,
        'debt_id': debtId,
        'paid': paid ? 1 : 0,
        'paid_at': paidAt?.millisecondsSinceEpoch,
        'reminder': reminder ? 1 : 0
      };
  factory FinancialPlan.fromJson(Map<String, dynamic> j) => FinancialPlan(
      id: j['id'] as String,
      type: j['type'] as String,
      title: j['title'] as String,
      cadence: j['cadence'] as String,
      calendar: j['calendar'] as String? ?? 'jalali',
      amount: (j['amount'] as num).toInt(),
      saved: (j['saved'] as num).toInt(),
      dueDay: (j['due_day'] as num?)?.toInt() ?? 0,
      dueAt: j['due_at'] == null
          ? null
          : DateTime.fromMillisecondsSinceEpoch((j['due_at'] as num).toInt()),
      categoryId: j['category_id'] as String?,
      accountId: j['account_id'] as String?,
      debtId: j['debt_id'] as String?,
      paid: j['paid'] == 1,
      paidAt: j['paid_at'] == null
          ? null
          : DateTime.fromMillisecondsSinceEpoch((j['paid_at'] as num).toInt()),
      reminder: j['reminder'] == 1);
}

final plansProvider =
    FutureProvider.autoDispose<List<FinancialPlan>>((ref) async {
  ref.watch(versionProvider);
  return (await ref.watch(repoProvider).plans())
      .map(FinancialPlan.fromJson)
      .toList();
});

DateTime nextPlanDate(DateTime date, String cadence,
    {int? anchorDay, bool gregorian = false}) {
  if (cadence == 'weekly') return date.add(const Duration(days: 7));
  if (gregorian) {
    final next = cadence == 'yearly'
        ? DateTime(date.year + 1, date.month)
        : DateTime(date.year, date.month + 1);
    return DateTime(
        next.year,
        next.month,
        min(anchorDay ?? date.day, DateTime(next.year, next.month + 1, 0).day),
        date.hour,
        date.minute);
  }
  final j = Jalali.fromDateTime(date);
  final next = cadence == 'yearly'
      ? Jalali(j.year + 1, j.month, 1)
      : Jalali(j.year, j.month, 1).addMonths(1);
  final value =
      Jalali(next.year, next.month, min(anchorDay ?? j.day, next.monthLength))
          .toDateTime();
  return DateTime(value.year, value.month, value.day, date.hour, date.minute);
}

Future<FinancialPlan?> settlePlan(Repo repo, FinancialPlan requestedPlan,
    {bool alreadyRecorded = false}) async {
  FinancialPlan? next;
  await repo.db.transaction((tx) async {
    final rows = await tx.query('plans',
        where: 'id=? AND deleted=0', whereArgs: [requestedPlan.id]);
    if (rows.isEmpty || rows.first['paid'] == 1) return;
    final plan = FinancialPlan.fromJson(rows.first);
    int? remainingDebt;
    if (plan.debtId != null) {
      final debts = await tx.query('debts',
          where: "id=? AND deleted=0 AND direction='debt'",
          whereArgs: [plan.debtId]);
      if (debts.isEmpty) throw const FormatException('بدهی مرتبط پیدا نشد');
      final paid = (debts.first['paid'] as num).toInt() + plan.amount;
      if (paid > (debts.first['amount'] as num).toInt()) {
        throw const FormatException('مبلغ قسط از ماندهٔ بدهی بیشتره');
      }
      remainingDebt = (debts.first['amount'] as num).toInt() - paid;
      await tx.update('debts',
          {'paid': paid, 'updated_at': DateTime.now().millisecondsSinceEpoch},
          where: 'id=?', whereArgs: [plan.debtId]);
    }
    if (!alreadyRecorded && plan.amount > 0) {
      final accounts = await tx.query('accounts',
          where: 'id=? AND deleted=0', whereArgs: [plan.accountId]);
      if (accounts.isEmpty) {
        throw const FormatException('اول حساب پرداخت رو مشخص کن');
      }
      final txn = Txn(
          id: 'payment-${plan.id}',
          kind: plan.type == 'salary' ? TxnKind.income : TxnKind.expense,
          title: plan.title,
          amount: plan.amount,
          categoryId: plan.categoryId,
          accountId: plan.accountId!,
          isFixed: plan.cadence != 'once',
          occurredAt: DateTime.now());
      await tx.insert('transactions', {
        ...txn.toJson(),
        'updated_at': DateTime.now().millisecondsSinceEpoch,
        'deleted': 0
      });
    }
    await tx.update(
        'plans',
        {
          'paid': 1,
          'paid_at': DateTime.now().millisecondsSinceEpoch,
          'updated_at': DateTime.now().millisecondsSinceEpoch
        },
        where: 'id=?',
        whereArgs: [plan.id]);
    if (plan.cadence != 'once' && plan.dueAt != null && remainingDebt != 0) {
      final anchorDay = plan.dueDay == 0
          ? (plan.calendar == 'gregorian'
              ? plan.dueAt!.day
              : Jalali.fromDateTime(plan.dueAt!).day)
          : plan.dueDay;
      final due = nextPlanDate(plan.dueAt!, plan.cadence,
          anchorDay: anchorDay, gregorian: plan.calendar == 'gregorian');
      next = FinancialPlan(
          id: '${plan.id.split('@').first}@${due.millisecondsSinceEpoch}',
          type: plan.type,
          title: plan.title,
          cadence: plan.cadence,
          calendar: plan.calendar,
          amount: min(plan.amount, remainingDebt ?? plan.amount),
          dueDay: anchorDay,
          dueAt: due,
          categoryId: plan.categoryId,
          accountId: plan.accountId,
          debtId: plan.debtId,
          reminder: plan.reminder);
      await tx.insert('plans', {
        ...next!.toJson(),
        'updated_at': DateTime.now().millisecondsSinceEpoch,
        'deleted': 0
      });
    }
  });
  return next;
}
