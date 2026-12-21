import '../core/localization.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../core/format.dart';
import '../core/theme.dart';
import '../core/widgets.dart';
import '../data/models.dart';
import '../data/insights.dart';
import '../services/report_export.dart';
import '../state/providers.dart';
import 'market_panel.dart';

class ReportsPage extends ConsumerStatefulWidget {
  const ReportsPage({super.key});
  @override
  ConsumerState<ReportsPage> createState() => _ReportsPageState();
}

class _ReportsPageState extends ConsumerState<ReportsPage> {
  Necessity? _filter;
  bool _exporting = false;
  @override
  Widget build(BuildContext context) {
    final unit = ref.watch(settingsProvider).unit;
    final totals = ref.watch(totalsProvider).valueOrNull;
    final previous = ref.watch(prevTotalsProvider).valueOrNull;
    final series = ref.watch(seriesProvider);
    final spending = ref.watch(filteredCategorySpendProvider(_filter));
    final categories = ref.watch(categoryMapProvider).valueOrNull ?? {};
    final necessity = ref.watch(necessitySpendProvider).valueOrNull ?? {};
    final txns = ref.watch(periodTxnsProvider).valueOrNull ?? [];
    final optional = txns
        .where((t) =>
            t.kind == TxnKind.expense &&
            !t.ignored &&
            !t.investment &&
            t.necessity != Necessity.essential)
        .toList()
      ..sort((a, b) => b.amount.compareTo(a.amount));
    final months = ref.watch(seriesLengthProvider);
    return Column(children: [
      BTopBar(
          title: 'پولت کجا رفته؟',
          action: IconButton(
              tooltip: tr(context, 'خروجی PDF'),
              onPressed: _exporting ? null : _export,
              icon: const Icon(Icons.picture_as_pdf_outlined))),
      const MonthPager(),
      Expanded(
          child: ListView(padding: const EdgeInsets.all(24), children: [
        SectionCard(
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          AppText('ماندهٔ انتقالی ماه قبل',
              style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 12),
          ref.watch(openingBalanceProvider).when(
              data: (value) =>
                  MoneyText(value, unit, size: 28, weight: FontWeight.w700),
              loading: () => const LinearProgressIndicator(),
              error: (_, __) => const AppText('مانده دریافت نشد')),
          const SizedBox(height: 12),
          AppText(
              'دارایی خالص ${money(ref.watch(netWorthProvider).valueOrNull?.total ?? 0, unit)} ${unitLabel(unit)}'),
          if (totals != null && totals.income > 0)
            AppText(
                'نرخ پس‌انداز ماه ${(totals.balance / totals.income * 100).toStringAsFixed(1)}٪'),
          if (previous != null && previous.expense > 0 && totals != null)
            AppText(
                '${((totals.expense / previous.expense - 1) * 100).abs().round()}٪ ${totals.expense >= previous.expense ? 'بیشتر' : 'کمتر'} از ماه قبل خرج کردی'),
          TextButton.icon(
              onPressed: () => context.push('/recap'),
              icon: const Icon(Icons.fact_check_outlined),
              label: const AppText('خرج‌های این ماه رو مرور کن')),
        ])),
        const SizedBox(height: 24),
        SegmentedButton<int>(
            segments: const [
              ButtonSegment(value: 3, label: AppText('۳ ماه')),
              ButtonSegment(value: 6, label: AppText('۶ ماه')),
              ButtonSegment(value: 12, label: AppText('یک سال'))
            ],
            selected: {
              months
            },
            onSelectionChanged: (v) =>
                ref.read(seriesLengthProvider.notifier).state = v.first),
        const SizedBox(height: 20),
        series.when(
            loading: () => const LinearProgressIndicator(),
            error: (_, __) => TextButton(
                onPressed: () => ref.invalidate(seriesProvider),
                child: const AppText('روند دریافت نشد، دوباره بگیر')),
            data: (points) => Column(children: [
                  _TrendChart('روند خرج', points, (p) => p.totals.expense,
                      BColors.expenseText, unit),
                  const SizedBox(height: 16),
                  _TrendChart('روند درآمد', points, (p) => p.totals.income,
                      BColors.incomeText, unit),
                  const SizedBox(height: 16),
                  _TrendChart('پول گذاشته‌شده در سرمایه‌گذاری', points,
                      (p) => p.investment, BColors.primary, unit),
                ])),
        const SizedBox(height: 24),
        SectionCard(
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          AppText('اهمیت خرج‌ها',
              style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 16),
          for (final n in Necessity.values)
            Padding(
                padding: const EdgeInsets.only(bottom: 14),
                child: Column(children: [
                  Row(children: [
                    Expanded(child: AppText(n.label)),
                    MoneyText(necessity[n] ?? 0, unit, size: 16)
                  ]),
                  const SizedBox(height: 8),
                  LinearProgressIndicator(
                      value: totals != null && totals.expense > 0
                          ? ((necessity[n] ?? 0) / totals.expense).clamp(0, 1)
                          : 0,
                      color: necessityColor(n),
                      minHeight: 5),
                ])),
        ])),
        const SizedBox(height: 24),
        AppText('سهم هر دسته', style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 12),
        NecessityFilterBar(
            selected: _filter, onChanged: (v) => setState(() => _filter = v)),
        const SizedBox(height: 16),
        spending.when(
            loading: () => const LinearProgressIndicator(),
            error: (_, __) => const AppText('اطلاعات دسته‌ها دریافت نشد'),
            data: (spend) {
              final entries = spend.entries.where((e) => e.value > 0).toList()
                ..sort((a, b) => b.value.compareTo(a.value));
              final sum = entries.fold<int>(0, (a, e) => a + e.value);
              const palette = [
                BColors.primary,
                Color(0xFFD8AE63),
                Color(0xFF92B2A0),
                Color(0xFFC87966),
                Color(0xFF768AA3)
              ];
              if (entries.isEmpty) {
                return const EmptyState('برای این فیلتر خرجی ثبت نشده');
              }
              return SectionCard(
                  child: Column(children: [
                SizedBox(
                    height: 200,
                    child: PieChart(PieChartData(
                        centerSpaceRadius: 58,
                        sectionsSpace: 3,
                        sections: [
                          for (var i = 0; i < entries.length; i++)
                            PieChartSectionData(
                                value: entries[i].value.toDouble(),
                                color: palette[i % palette.length],
                                showTitle: false,
                                radius: 32)
                        ]))),
                for (var i = 0; i < entries.length; i++)
                  ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: Container(
                          width: 10,
                          height: 10,
                          decoration: BoxDecoration(
                              color: palette[i % palette.length],
                              shape: BoxShape.circle)),
                      title: AppText(
                          categories[entries[i].key]?.name ?? 'بدون دسته'),
                      subtitle:
                          AppText('${(entries[i].value / sum * 100).round()}٪'),
                      trailing: MoneyText(entries[i].value, unit, size: 16)),
              ]));
            }),
        const SizedBox(height: 24),
        SectionCard(
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          AppText('بزرگ‌ترین خرج‌های انتخابی و لذت',
              style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 12),
          if (optional.isEmpty) const AppText('خرجی توی این دسته‌ها ثبت نکردی'),
          for (final t in optional.take(5))
            ListTile(
                contentPadding: EdgeInsets.zero,
                title: AppText(t.title.isEmpty
                    ? categories[t.categoryId]?.name ?? 'خرج'
                    : t.title),
                subtitle: AppText(t.necessity.label),
                trailing: MoneyText(t.amount, unit),
                onTap: () => context.push('/txn/${t.id}')),
        ])),
        const SizedBox(height: 24),
        MarketPanel(income: totals?.income, expense: totals?.expense),
      ]))
    ]);
  }

  Future<void> _export() async {
    setState(() => _exporting = true);
    try {
      final period = ref.read(periodProvider);
      await exportReport(
          ref.repo,
          period.start,
          period.end,
          ref.read(settingsProvider).unit,
          calendarMonthLabel(ref.read(monthProvider),
              gregorian: ref.read(settingsProvider).language == 'en'),
          gregorian: ref.read(settingsProvider).gregorian,
          language: ref.read(settingsProvider).language);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: AppText('خروجی ساخته نشد. دوباره امتحان کن')));
      }
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }
}

class _TrendChart extends StatelessWidget {
  final String title;
  final List<SeriesPoint> points;
  final int Function(SeriesPoint) value;
  final Color color;
  final Unit unit;
  const _TrendChart(this.title, this.points, this.value, this.color, this.unit);
  @override
  Widget build(BuildContext context) => SectionCard(
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        AppText(title, style: Theme.of(context).textTheme.titleMedium),
        AppText('مبالغ به ${unitLabel(unit)}',
            style: Theme.of(context).textTheme.bodySmall),
        const SizedBox(height: 20),
        SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: SizedBox(
                width: points.length * 62.0,
                height: 190,
                child: BarChart(BarChartData(
                  minY: 0,
                  borderData: FlBorderData(show: false),
                  gridData: const FlGridData(show: false),
                  titlesData: FlTitlesData(
                      leftTitles: const AxisTitles(
                          sideTitles: SideTitles(showTitles: false)),
                      rightTitles: const AxisTitles(
                          sideTitles: SideTitles(showTitles: false)),
                      topTitles: const AxisTitles(
                          sideTitles: SideTitles(showTitles: false)),
                      bottomTitles: AxisTitles(
                          sideTitles: SideTitles(
                              showTitles: true,
                              reservedSize: 32,
                              getTitlesWidget: (v, meta) {
                                final index = v.toInt();
                                if (index < 0 || index >= points.length) {
                                  return const SizedBox.shrink();
                                }
                                return Padding(
                                    padding: const EdgeInsets.only(top: 8),
                                    child: AppText(points[index].label,
                                        style: const TextStyle(fontSize: 11)));
                              }))),
                  barGroups: [
                    for (var i = 0; i < points.length; i++)
                      BarChartGroupData(x: i, barRods: [
                        BarChartRodData(
                            toY: toDisplay(value(points[i]), unit).toDouble(),
                            width: 20,
                            color: color,
                            borderRadius: BorderRadius.circular(6))
                      ])
                  ],
                )))),
      ]));
}
