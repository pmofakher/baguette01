import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../core/format.dart';
import '../core/theme.dart';
import '../core/widgets.dart';
import '../data/insights.dart';
import '../data/models.dart';
import '../data/plans.dart';
import '../data/repo.dart';
import '../state/providers.dart';
import 'market_panel.dart';

class HomePage extends ConsumerWidget {
  const HomePage({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsProvider);
    final totals = ref.watch(totalsProvider);
    final recent = ref.watch(recentTxnsProvider);
    final opening = ref.watch(openingBalanceProvider);
    final spendable = ref.watch(spendableProvider).valueOrNull;
    final netWorth = ref.watch(netWorthProvider).valueOrNull;
    final leaks = ref.watch(leaksProvider).valueOrNull ?? [];
    final suggestions =
        ref.watch(recurringSuggestionsProvider).valueOrNull ?? [];
    final plans = ref.watch(plansProvider).valueOrNull ?? [];
    final due = plans
        .where((p) =>
            !p.paid &&
            !p.isTarget &&
            p.dueAt != null &&
            p.dueAt!.isBefore(DateTime.now().add(const Duration(days: 7))))
        .take(3);
    final summary = totals.valueOrNull ?? const Totals(0, 0);
    final savingsRate =
        summary.income > 0 ? summary.balance / summary.income * 100 : null;
    return ListView(padding: const EdgeInsets.only(bottom: 120), children: [
      BTopBar(
          title: settings.name.isEmpty ? 'باگتِ تو' : 'سلام ${settings.name}'),
      const MonthPager(),
      Padding(
          padding: const EdgeInsets.all(24),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            SectionCard(
                color: BColors.balanceBg,
                padding: const EdgeInsets.all(24),
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('پول آزاد قابل خرج'),
                      const SizedBox(height: 12),
                      if (totals.isLoading)
                        const LinearProgressIndicator()
                      else if (totals.hasError)
                        const Text('اطلاعات دریافت نشد')
                      else
                        MoneyText(
                            ref.watch(isCurrentPeriodProvider)
                                ? spendable?.amount ?? summary.balance
                                : summary.balance,
                            settings.unit,
                            size: 36,
                            weight: FontWeight.w800),
                      Text(unitLabel(settings.unit)),
                      const SizedBox(height: 24),
                      if (spendable != null &&
                          ref.watch(isCurrentPeriodProvider))
                        Row(children: [
                          Expanded(
                              child: Text(
                                  '${money(spendable.perDay, settings.unit)} ${unitLabel(settings.unit)} برای امروز',
                                  style: const TextStyle(
                                      fontWeight: FontWeight.w700))),
                          Text('${spendable.daysLeft} روز مونده',
                              style: Theme.of(context).textTheme.bodySmall),
                        ]),
                      const Divider(height: 28),
                      Row(children: [
                        Expanded(
                            child: _Metric('درآمد ماه', summary.income,
                                settings.unit, BColors.incomeText)),
                        Expanded(
                            child: _Metric('خرج ماه', summary.expense,
                                settings.unit, BColors.expenseText))
                      ]),
                    ])),
            const SizedBox(height: 16),
            SectionCard(
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                  Text('از ماه قبل چی مونده؟',
                      style: Theme.of(context).textTheme.titleMedium),
                  const SizedBox(height: 8),
                  opening.when(
                      data: (value) => MoneyText(value, settings.unit,
                          size: 24, weight: FontWeight.w700),
                      loading: () => const LinearProgressIndicator(),
                      error: (_, __) => const Text('مانده دریافت نشد')),
                  const SizedBox(height: 12),
                  Text(
                      'دارایی خالص ${money(netWorth?.total ?? 0, settings.unit)} ${unitLabel(settings.unit)}'),
                  if (savingsRate != null)
                    Text('نرخ پس‌انداز ماه ${savingsRate.toStringAsFixed(1)}٪'),
                  Align(
                      alignment: AlignmentDirectional.centerEnd,
                      child: TextButton(
                          onPressed: () => context.push('/wealth'),
                          child: const Text('دارایی‌ها و بدهی‌ها'))),
                ])),
            const SizedBox(height: 16),
            Wrap(spacing: 8, runSpacing: 8, children: [
              ActionChip(
                  avatar: const Icon(Icons.event_note_outlined, size: 18),
                  label: const Text('قسط، چک و برنامه‌ها'),
                  onPressed: () => context.push('/plans')),
              ActionChip(
                  avatar: const Icon(Icons.fact_check_outlined, size: 18),
                  label: const Text('مرور ماه'),
                  onPressed: () => context.push('/recap')),
            ]),
            if (suggestions.isNotEmpty) ...[
              const SizedBox(height: 24),
              Text('باز هم همین خرج؟',
                  style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: 10),
              Wrap(spacing: 8, runSpacing: 8, children: [
                for (final t in suggestions)
                  ActionChip(
                      label: Text(
                          '${t.title.isEmpty ? 'خرج تکراری' : t.title} · ${money(t.amount, settings.unit)}'),
                      onPressed: () =>
                          context.push('/txn/new?template=${t.id}'))
              ]),
            ],
            if (due.isNotEmpty) ...[
              const SizedBox(height: 24),
              SectionCard(
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                    Text('این هفته یادت باشه',
                        style: Theme.of(context).textTheme.titleMedium),
                    for (final p in due)
                      ListTile(
                          contentPadding: EdgeInsets.zero,
                          title: Text(p.title),
                          subtitle: Text(
                              '${displayDate(p.dueAt!, settings.gregorian)} · ${hm(p.dueAt!)}'),
                          trailing: Text(p.type == 'salary'
                              ? 'منتظر واریز'
                              : money(p.amount, settings.unit)),
                          onTap: () => context.push('/plans')),
                  ])),
            ],
            const SizedBox(height: 24),
            SectionCard(
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                  Text('باگ‌های ولخرجی',
                      style: Theme.of(context).textTheme.titleMedium),
                  const SizedBox(height: 12),
                  if (leaks.isEmpty)
                    const Text(
                        'فعلاً خرجی از بودجه یا روال معمولت بالاتر نرفته'),
                  for (final leak in leaks.take(3))
                    Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Text(
                            '${leak.cat.name} · ${money(leak.excess, settings.unit)} ${unitLabel(settings.unit)} بیشتر از ${leak.overBudget ? 'بودجه' : 'روال معمول'}')),
                ])),
            const SizedBox(height: 24),
            MarketPanel(income: summary.income, expense: summary.expense),
            const SizedBox(height: 24),
            SectionCard(
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                  Row(children: [
                    Expanded(
                        child: Text('آخرین تراکنش‌ها',
                            style: Theme.of(context).textTheme.titleMedium)),
                    TextButton(
                        onPressed: () => context.go('/transactions'),
                        child: const Text('همه'))
                  ]),
                  recent.when(
                      data: (items) => items.isEmpty
                          ? const Text('با دکمهٔ + اولین تراکنشت رو ثبت کن')
                          : Column(
                              children: items.map((t) => TxnTile(t)).toList()),
                      loading: () => const LinearProgressIndicator(),
                      error: (_, __) => const Text('تراکنش‌ها دریافت نشدن')),
                ])),
            const SizedBox(height: 28),
            const Text('تبلیغات',
                textAlign: TextAlign.center, style: TextStyle(fontSize: 12)),
            const SizedBox(height: 6),
            Center(
                child: SizedBox(
                    height: 50,
                    child: OverflowBox(
                        minWidth: 320,
                        maxWidth: 320,
                        minHeight: 50,
                        maxHeight: 50,
                        child: Container(
                            width: 320,
                            height: 50,
                            decoration: BoxDecoration(
                                color: Colors.white.withAlpha(150),
                                border: Border.all(
                                    color: BColors.secondary.withAlpha(60)),
                                borderRadius: BorderRadius.circular(8)),
                            alignment: Alignment.center,
                            child: const Text('جای بنر',
                                style: TextStyle(
                                    color: BColors.secondary,
                                    fontSize: 12)))))),
          ])),
    ]);
  }
}

class _Metric extends StatelessWidget {
  final String label;
  final int value;
  final Unit unit;
  final Color color;
  const _Metric(this.label, this.value, this.unit, this.color);
  @override
  Widget build(BuildContext context) =>
      Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(label, style: Theme.of(context).textTheme.bodySmall),
        const SizedBox(height: 6),
        MoneyText(value, unit, size: 20, color: color, weight: FontWeight.w700),
      ]);
}
