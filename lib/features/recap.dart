import '../core/localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/format.dart';
import '../core/widgets.dart';
import '../data/insights.dart';
import '../data/models.dart';
import '../state/providers.dart';

class RecapPage extends ConsumerWidget {
  const RecapPage({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final unit = ref.watch(settingsProvider).unit;
    final expected = ref.watch(expectedExpenseProvider).valueOrNull;
    final totals = ref.watch(totalsProvider).valueOrNull;
    final expenses = (ref.watch(periodTxnsProvider).valueOrNull ?? [])
        .where((t) => t.kind == TxnKind.expense && !t.ignored && !t.investment)
        .toList();
    return Scaffold(
        appBar: AppBar(title: const AppText('این ماه چطور خرج کردی؟')),
        body: ListView(padding: const EdgeInsets.all(24), children: [
          const MonthPager(),
          const SizedBox(height: 16),
          SectionCard(
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                AppText('مرور ماه',
                    style: Theme.of(context).textTheme.titleLarge),
                const SizedBox(height: 16),
                if (totals != null)
                  MoneyText(totals.expense, unit,
                      size: 32, weight: FontWeight.w800),
                AppText('${unitLabel(unit)} خرج کردی'),
                if (expected != null && expected > 0 && totals != null)
                  AppText(
                      '${money((totals.expense - expected).abs(), unit)} ${unitLabel(unit)} ${totals.expense >= expected ? 'بیشتر' : 'کمتر'} از تخمین سه ماه قبل'),
                if (expected == 0)
                  const AppText('برای تخمین، هنوز سابقهٔ کافی نداری'),
                AppText(
                    '${expenses.where((t) => t.approved).length} از ${expenses.length} خرج رو تأیید کردی'),
              ])),
          const SizedBox(height: 24),
          const AppText('خرج‌هایی که ازشون راضی هستی رو تیک بزن'),
          const SizedBox(height: 16),
          for (final t in expenses)
            CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                value: t.approved,
                title: AppText(t.title.isEmpty
                    ? 'خرج ${displayDate(t.occurredAt, ref.read(settingsProvider).gregorian)}'
                    : t.title),
                subtitle:
                    AppText('${money(t.amount, unit)} ${unitLabel(unit)}'),
                onChanged: (v) async {
                  await ref.repo.upsertTxn(t.copyWith(approved: v));
                  ref.bump();
                }),
          if (expenses.isEmpty) const EmptyState('خرجی برای مرور ثبت نشده'),
        ]));
  }
}
