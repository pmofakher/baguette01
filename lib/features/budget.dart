import '../core/localization.dart';
import '../core/owned_controllers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/format.dart';
import '../core/widgets.dart';
import '../core/theme.dart';
import '../data/budgets.dart';
import '../state/providers.dart';

class BudgetPage extends ConsumerStatefulWidget {
  const BudgetPage({super.key});
  @override
  ConsumerState<BudgetPage> createState() => _BudgetPageState();
}

class _BudgetPageState extends ConsumerState<BudgetPage> {
  String? _cadence;
  @override
  Widget build(BuildContext context) {
    final budgets = ref.watch(budgetsProvider);
    final unit = ref.watch(settingsProvider).unit;
    return Column(children: [
      const BTopBar(title: 'برای پولت برنامه بچین'),
      const MonthPager(),
      SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 24),
          child: Row(children: [
            ChoiceChip(
                label: const AppText('همه'),
                selected: _cadence == null,
                onSelected: (_) => setState(() => _cadence = null)),
            for (final entry in budgetCadences.entries)
              Padding(
                  padding: const EdgeInsetsDirectional.only(start: 8),
                  child: ChoiceChip(
                      label: AppText(entry.value),
                      selected: _cadence == entry.key,
                      onSelected: (_) => setState(() => _cadence = entry.key))),
          ])),
      const Padding(
          padding: EdgeInsets.fromLTRB(24, 16, 24, 8),
          child: Row(textDirection: TextDirection.ltr, children: [
            Expanded(child: AppText('دسته', textAlign: TextAlign.center)),
            Expanded(
                child: AppText('بودجه تعیین‌شده', textAlign: TextAlign.center)),
            Expanded(child: AppText('هزینه‌شده', textAlign: TextAlign.center)),
          ])),
      Expanded(
          child: budgets.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (_, __) => Center(
                  child: TextButton(
                      onPressed: () => ref.invalidate(budgetsProvider),
                      child: const AppText('دوباره امتحان کن'))),
              data: (items) {
                final visible = items
                    .where((b) => _cadence == null || b.cadence == _cadence)
                    .toList();
                if (visible.isEmpty) {
                  return const EmptyState('برای این دوره دسته‌ای وجود ندارد');
                }
                return ListView.separated(
                    padding: const EdgeInsets.fromLTRB(24, 0, 24, 110),
                    itemCount: visible.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 8),
                    itemBuilder: (context, index) {
                      final item = visible[index];
                      return InkWell(
                          onTap: () => _edit(context, ref, item),
                          borderRadius: BorderRadius.circular(16),
                          child: SectionCard(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 10, vertical: 12),
                              child: Row(
                                  textDirection: TextDirection.ltr,
                                  children: [
                                    Expanded(
                                        child: AppText(
                                            '${item.category.emoji} ${item.category.name}',
                                            textAlign: TextAlign.center)),
                                    Expanded(
                                        child: Column(children: [
                                      MoneyText(item.limit, unit, size: 16),
                                      AppText(unitLabel(unit),
                                          style: const TextStyle(fontSize: 10))
                                    ])),
                                    Expanded(
                                        child: Column(children: [
                                      MoneyText(item.spent, unit,
                                          size: 16,
                                          color: item.limit > 0 &&
                                                  item.spent > item.limit
                                              ? BColors.expenseText
                                              : null),
                                      AppText(unitLabel(unit),
                                          style: const TextStyle(fontSize: 10))
                                    ])),
                                  ])));
                    });
              })),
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
                        title: AppText('بودجه ${item.category.name}'),
                        content: SingleChildScrollView(
                            child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                              TextField(
                                  controller: controller,
                                  keyboardType: TextInputType.number,
                                  inputFormatters: [ThousandsFormatter()],
                                  decoration: InputDecoration(
                                      labelText: tr(context, 'مبلغ'),
                                      suffixText: tr(
                                          context, unitLabel(settings.unit)))),
                              const SizedBox(height: 16),
                              DropdownButtonFormField<String>(
                                  initialValue: cadence,
                                  items: budgetCadences.entries
                                      .map((e) => DropdownMenuItem(
                                          value: e.key,
                                          child: AppText(e.value)))
                                      .toList(),
                                  onChanged: (v) => set(() => cadence = v!)),
                              SwitchListTile(
                                  contentPadding: EdgeInsets.zero,
                                  title:
                                      const AppText('باقی‌مونده بره دوره بعد'),
                                  value: rollover,
                                  onChanged: (v) => set(() => rollover = v)),
                            ])),
                        actions: [
                          TextButton(
                              onPressed: () => Navigator.pop(context),
                              child: const AppText('بی‌خیال')),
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
                                    settings.startDay,
                                    gregorian: settings.language == 'en');
                                ref.bump();
                                if (context.mounted) Navigator.pop(context);
                              },
                              child: const AppText('ذخیره'))
                        ]))));
  }
}
