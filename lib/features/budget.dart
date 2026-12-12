import '../core/owned_controllers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/format.dart';
import '../core/widgets.dart';
import '../core/theme.dart';
import '../data/budgets.dart';
import '../state/providers.dart';

class BudgetPage extends ConsumerWidget {
  const BudgetPage({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final budgets = ref.watch(budgetsProvider);
    final unit = ref.watch(settingsProvider).unit;
    return Column(children: [
      const BTopBar(title: 'برای پولت برنامه بچین'),
      const MonthPager(),
      Expanded(
          child: budgets.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (_, __) => Center(
            child: TextButton(
                onPressed: () => ref.invalidate(budgetsProvider),
                child: const Text('دوباره امتحان کن'))),
        data: (items) => ListView.separated(
            padding: const EdgeInsets.all(24),
            itemCount: items.length,
            separatorBuilder: (_, __) => const SizedBox(height: 14),
            itemBuilder: (context, index) {
              final item = items[index];
              return InkWell(
                  borderRadius: BorderRadius.circular(24),
                  onTap: () => _edit(context, ref, item),
                  child: SectionCard(
                      child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                        Row(children: [
                          Expanded(
                              child: Text(
                                  '${item.category.emoji} ${item.category.name}',
                                  style:
                                      Theme.of(context).textTheme.titleMedium)),
                          Text(budgetCadences[item.cadence] ?? 'ماهانه')
                        ]),
                        const SizedBox(height: 18),
                        if (item.limit > 0) ...[
                          MoneyText(item.remaining, unit,
                              size: 24,
                              weight: FontWeight.w800,
                              color: item.remaining < 0
                                  ? BColors.expenseText
                                  : null),
                          Text(
                              '${unitLabel(unit)} ${item.remaining < 0 ? 'بیشتر خرج کردی' : 'مونده'}'),
                          const SizedBox(height: 12),
                          LinearProgressIndicator(
                              value: item.ratio.clamp(0, 1),
                              minHeight: 6,
                              color: item.ratio >= .8
                                  ? BColors.expenseText
                                  : BColors.primary,
                              borderRadius: BorderRadius.circular(6)),
                          if (item.ratio >= .8)
                            Padding(
                                padding: const EdgeInsets.only(top: 10),
                                child: Text(
                                    item.ratio >= 1
                                        ? 'بودجه تموم شد'
                                        : 'داری به آخر بودجه می‌رسی',
                                    style: const TextStyle(
                                        color: BColors.expenseText))),
                        ] else
                          const Text('برای این دسته بودجه بذار'),
                        const SizedBox(height: 12),
                        Text(
                            'خرج این دوره ${money(item.spent, unit)} ${unitLabel(unit)}'),
                        if (item.carried > 0)
                          Text(
                              'از قبل مونده ${money(item.carried, unit)} ${unitLabel(unit)}'),
                        Text(
                            'پیشنهاد روزانه ${money(item.dailySuggestion, unit)} ${unitLabel(unit)}',
                            style:
                                const TextStyle(fontWeight: FontWeight.w600)),
                      ])));
            }),
      ))
    ]);
  }

  Future<void> _edit(
      BuildContext context, WidgetRef ref, CategoryBudget item) async {
    final settings = ref.read(settingsProvider);
    final controller = TextEditingController(
        text: '${toDisplay(item.category.budget, settings.unit)}');
    var cadence = item.cadence;
    var rollover = item.rollover;
    await showDialog<void>(
        context: context,
        builder: (context) => OwnedControllers(
            controllers: [controller],
            child: StatefulBuilder(
                builder: (context, set) => AlertDialog(
                        title: Text('بودجه ${item.category.name}'),
                        content: SingleChildScrollView(
                            child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                              TextField(
                                  controller: controller,
                                  keyboardType: TextInputType.number,
                                  inputFormatters: [ThousandsFormatter()],
                                  decoration: InputDecoration(
                                      labelText: 'مبلغ',
                                      suffixText: unitLabel(settings.unit))),
                              const SizedBox(height: 16),
                              DropdownButtonFormField<String>(
                                  initialValue: cadence,
                                  items: budgetCadences.entries
                                      .map((e) => DropdownMenuItem(
                                          value: e.key, child: Text(e.value)))
                                      .toList(),
                                  onChanged: (v) => set(() => cadence = v!)),
                              SwitchListTile(
                                  contentPadding: EdgeInsets.zero,
                                  title: const Text('باقی‌مونده بره دوره بعد'),
                                  value: rollover,
                                  onChanged: (v) => set(() => rollover = v)),
                            ])),
                        actions: [
                          TextButton(
                              onPressed: () => Navigator.pop(context),
                              child: const Text('بی‌خیال')),
                          FilledButton(
                              onPressed: () async {
                                final now = DateTime.now();
                                final selected = ref.read(periodProvider);
                                final date = !now.isBefore(selected.start) &&
                                        now.isBefore(selected.end)
                                    ? now
                                    : selected.start;
                                await saveBudget(
                                    ref.repo,
                                    item.category,
                                    fromDisplay(parseAmount(controller.text),
                                        settings.unit),
                                    cadence,
                                    rollover,
                                    date,
                                    settings.startDay);
                                ref.bump();
                                if (context.mounted) Navigator.pop(context);
                              },
                              child: const Text('ذخیره'))
                        ]))));
  }
}
