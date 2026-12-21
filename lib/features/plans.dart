import '../core/localization.dart';
import '../core/owned_controllers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';
import '../core/format.dart';
import '../core/theme.dart';
import '../core/widgets.dart';
import '../data/models.dart';
import '../data/plans.dart';
import '../data/insights.dart';
import '../services/reminders.dart';
import '../state/providers.dart';

class PlansPage extends ConsumerStatefulWidget {
  const PlansPage({super.key});
  @override
  ConsumerState<PlansPage> createState() => _PlansPageState();
}

class _PlansPageState extends ConsumerState<PlansPage> {
  String _filter = 'all';
  @override
  Widget build(BuildContext context) {
    final plans = ref.watch(plansProvider);
    final unit = ref.watch(settingsProvider).unit;
    final period = ref.watch(periodProvider);
    final eventTotals = ref.watch(eventTotalsProvider).valueOrNull ?? {};
    return Scaffold(
        appBar: AppBar(title: const AppText('برنامه‌های مالی')),
        floatingActionButton: FloatingActionButton(
            onPressed: () => showPlanEditor(context, ref),
            child: const Icon(Icons.add)),
        body: plans.when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (_, __) => Center(
                child: TextButton(
                    onPressed: () => ref.invalidate(plansProvider),
                    child: const AppText('دوباره امتحان کن'))),
            data: (all) {
              final installments = all.where((p) =>
                  p.type == 'installment' &&
                  p.dueAt != null &&
                  !p.dueAt!.isBefore(period.start) &&
                  p.dueAt!.isBefore(period.end));
              final total = installments.fold<int>(0, (a, p) => a + p.amount);
              final paidThisMonth = all
                  .where((p) =>
                      p.type == 'installment' &&
                      p.paidAt != null &&
                      !p.paidAt!.isBefore(period.start) &&
                      p.paidAt!.isBefore(period.end))
                  .fold<int>(0, (sum, p) => sum + p.amount);
              final paid = installments
                  .where((p) => p.paid)
                  .fold<int>(0, (a, p) => a + p.amount);
              final items = all
                  .where((p) => _filter == 'all' || p.type == _filter)
                  .toList();
              return ListView(
                  padding: const EdgeInsets.fromLTRB(24, 8, 24, 100),
                  children: [
                    const MonthPager(),
                    const SizedBox(height: 16),
                    SectionCard(
                        child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                          AppText('قسط‌های سررسید این ماه',
                              style: Theme.of(context).textTheme.titleMedium),
                          const SizedBox(height: 10),
                          MoneyText(paid, unit,
                              size: 28, weight: FontWeight.w800),
                          AppText(
                              'از ${money(total, unit)} ${unitLabel(unit)} پرداخت شده'),
                          const SizedBox(height: 12),
                          LinearProgressIndicator(
                              value:
                                  total > 0 ? (paid / total).clamp(0, 1) : 0),
                          const SizedBox(height: 12),
                          AppText(
                              'کل پرداخت قسط در این ماه ${money(paidThisMonth, unit)} ${unitLabel(unit)}'),
                        ])),
                    const SizedBox(height: 20),
                    Wrap(spacing: 8, children: [
                      ChoiceChip(
                          label: const AppText('همه'),
                          selected: _filter == 'all',
                          onSelected: (_) => setState(() => _filter = 'all')),
                      for (final entry in planTypes.entries)
                        ChoiceChip(
                            label: AppText(entry.value),
                            selected: _filter == entry.key,
                            onSelected: (_) =>
                                setState(() => _filter = entry.key))
                    ]),
                    const SizedBox(height: 20),
                    if (items.isEmpty)
                      const EmptyState('برای پولت یه برنامه بساز'),
                    for (final plan in items)
                      Padding(
                          padding: const EdgeInsets.only(bottom: 14),
                          child: SectionCard(
                              child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                Row(children: [
                                  Expanded(
                                      child: AppText(plan.title,
                                          style: Theme.of(context)
                                              .textTheme
                                              .titleMedium)),
                                  IconButton(
                                      tooltip: tr(context, 'ویرایش'),
                                      onPressed: plan.paid
                                          ? null
                                          : () => showPlanEditor(context, ref,
                                              existing: plan),
                                      icon: const Icon(Icons.edit_outlined)),
                                  IconButton(
                                      tooltip: tr(context, 'حذف'),
                                      onPressed: () async {
                                        if (!await confirm(
                                            context, 'این برنامه حذف بشه؟')) {
                                          return;
                                        }
                                        await ref.repo.deletePlan(plan.id);
                                        await Reminders.cancel(
                                            '${ref.read(activeProfileProvider)}-${plan.id}');
                                        ref.bump();
                                      },
                                      icon: const Icon(Icons.delete_outline))
                                ]),
                                AppText(
                                    '${planTypes[plan.type]} · ${planCadences[plan.cadence]}'),
                                const SizedBox(height: 12),
                                MoneyText(plan.amount, unit,
                                    size: 22, weight: FontWeight.w700),
                                if (plan.dueAt != null)
                                  AppText(
                                      '${displayDate(plan.dueAt!, ref.read(settingsProvider).gregorian)}، ${hm(plan.dueAt!)}'),
                                if (plan.type == 'goal') ...[
                                  const SizedBox(height: 10),
                                  AppText(
                                      '${money(plan.saved, unit)} ${unitLabel(unit)} کنار گذاشتی'),
                                  LinearProgressIndicator(
                                      value: plan.amount > 0
                                          ? (plan.saved / plan.amount)
                                              .clamp(0, 1)
                                          : 0),
                                ],
                                if (plan.type == 'event')
                                  Builder(builder: (_) {
                                    final spent = eventTotals[plan.id] ?? 0;
                                    return AppText(
                                        'کل خرج ${money(spent, unit)} ${unitLabel(unit)} · باقی‌مونده ${money(plan.amount - spent, unit)}');
                                  }),
                                if (!plan.isTarget)
                                  Align(
                                      alignment: AlignmentDirectional.centerEnd,
                                      child: TextButton.icon(
                                          icon: Icon(plan.paid
                                              ? Icons.check_circle
                                              : Icons.radio_button_unchecked),
                                          label: AppText(plan.paid
                                              ? (plan.type == 'salary'
                                                  ? 'دریافت شد'
                                                  : 'انجام شد')
                                              : (plan.type == 'salary'
                                                  ? 'دریافتش کردم'
                                                  : 'انجامش دادم')),
                                          onPressed: plan.paid
                                              ? null
                                              : () => _settle(context, plan))),
                              ]))),
                  ]);
            }));
  }

  Future<void> _settle(BuildContext context, FinancialPlan plan) async {
    final mode = plan.amount == 0
        ? true
        : await showDialog<bool>(
            context: context,
            builder: (context) => AlertDialog(
                    title: const AppText('تراکنشش رو ثبت کنیم؟'),
                    content: const AppText(
                        'اگه از پیامک یا دستی ثبتش کردی، گزینهٔ «قبلاً ثبت شده» رو بزن.'),
                    actions: [
                      TextButton(
                          onPressed: () => Navigator.pop(context, true),
                          child: const AppText('قبلاً ثبت شده')),
                      FilledButton(
                          onPressed: () => Navigator.pop(context, false),
                          child: const AppText('الان ثبت کن'))
                    ]));
    if (mode == null) return;
    try {
      final next = await settlePlan(ref.repo, plan, alreadyRecorded: mode);
      final profile = ref.read(activeProfileProvider);
      await Reminders.cancel('$profile-${plan.id}');
      if (next != null && next.reminder && next.dueAt != null) {
        await Reminders.schedule(
            '$profile-${next.id}', next.title, next.dueAt!);
      }
      ref.bump();
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: AppText('ثبت نشد. حساب برنامه رو بررسی کن. $e')));
      }
    }
  }
}

Future<void> showPlanEditor(BuildContext context, WidgetRef ref,
    {FinancialPlan? existing}) async {
  final title = TextEditingController(text: existing?.title ?? '');
  final amount = TextEditingController(
      text: existing == null
          ? ''
          : '${toDisplay(existing.amount, ref.read(settingsProvider).unit)}');
  final saved = TextEditingController(
      text:
          '${toDisplay(existing?.saved ?? 0, ref.read(settingsProvider).unit)}');
  final settings = ref.read(settingsProvider);
  final accounts = await ref.repo.accounts();
  final debts = await ref.repo.debts(DebtDir.debt);
  final categories = (await ref.read(categoryCatalogProvider.future))
      .where((c) => c.enabled)
      .toList();
  var type = existing?.type ?? 'installment';
  var cadence = existing?.cadence ?? 'once';
  var due = existing?.dueAt ?? DateTime.now().add(const Duration(days: 1));
  String? accountId = existing?.accountId;
  String? debtId = existing?.debtId;
  String? categoryId = existing?.categoryId;
  var reminder = existing?.reminder ?? true;
  var busy = false;
  String? error;
  if (!context.mounted) return;
  await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (context) => OwnedControllers(
          controllers: [title, amount, saved],
          child: StatefulBuilder(
              builder: (context, set) => Padding(
                  padding: EdgeInsets.fromLTRB(
                      24, 24, 24, MediaQuery.viewInsetsOf(context).bottom + 24),
                  child: SingleChildScrollView(
                      child: Column(mainAxisSize: MainAxisSize.min, children: [
                    AppText(existing == null ? 'برنامهٔ جدید' : 'ویرایش برنامه',
                        style: Theme.of(context).textTheme.titleLarge),
                    const SizedBox(height: 20),
                    DropdownButtonFormField<String>(
                        initialValue: type,
                        decoration: InputDecoration(
                            labelText: tr(context, 'نوع برنامه')),
                        items: planTypes.entries
                            .map((e) => DropdownMenuItem(
                                value: e.key, child: AppText(e.value)))
                            .toList(),
                        onChanged: busy
                            ? null
                            : (v) => set(() {
                                  type = v!;
                                  categoryId = null;
                                })),
                    const SizedBox(height: 12),
                    TextField(
                        controller: title,
                        decoration: InputDecoration(
                            labelText: tr(
                                context, 'عنوان، مثلاً قسط ماشین بانک ملت'))),
                    const SizedBox(height: 12),
                    TextField(
                        controller: amount,
                        keyboardType: TextInputType.number,
                        inputFormatters: [ThousandsFormatter()],
                        decoration: InputDecoration(
                            labelText: type == 'goal' || type == 'event'
                                ? 'هدف یا بودجه'
                                : 'مبلغ',
                            suffixText: tr(context, unitLabel(settings.unit)))),
                    if (type == 'goal') ...[
                      const SizedBox(height: 12),
                      TextField(
                          controller: saved,
                          keyboardType: TextInputType.number,
                          inputFormatters: [ThousandsFormatter()],
                          decoration: InputDecoration(
                              labelText: tr(context, 'تا الان کنار گذاشتی')))
                    ],
                    if (type != 'goal' && type != 'event') ...[
                      if (type == 'installment' ||
                          type == 'check' ||
                          type == 'credit_card') ...[
                        const SizedBox(height: 12),
                        DropdownButtonFormField<String>(
                            initialValue: debts.any((d) => d.id == debtId)
                                ? debtId
                                : null,
                            decoration: InputDecoration(
                                labelText: tr(context, 'بابت کدوم بدهی؟')),
                            items: [
                              const DropdownMenuItem<String>(
                                  value: null, child: AppText('بدهی جداگانه')),
                              for (final d in debts)
                                DropdownMenuItem(
                                    value: d.id, child: AppText(d.person))
                            ],
                            onChanged: (v) => debtId = v),
                      ],
                      const SizedBox(height: 12),
                      DropdownButtonFormField<String>(
                          initialValue: accounts.any((a) => a.id == accountId)
                              ? accountId
                              : null,
                          decoration: InputDecoration(
                              labelText: tr(context, 'حساب پرداخت یا دریافت')),
                          items: accounts
                              .map((a) => DropdownMenuItem(
                                  value: a.id, child: AppText(a.name)))
                              .toList(),
                          onChanged: (v) => accountId = v),
                      const SizedBox(height: 12),
                      DropdownButtonFormField<String>(
                          key: ValueKey(type),
                          initialValue: categoryId,
                          decoration:
                              InputDecoration(labelText: tr(context, 'دسته')),
                          items: categories
                              .where((c) =>
                                  c.kind ==
                                  (type == 'salary'
                                      ? TxnKind.income
                                      : TxnKind.expense))
                              .map((c) => DropdownMenuItem(
                                  value: c.id, child: AppText(c.name)))
                              .toList(),
                          onChanged: (v) => categoryId = v),
                      const SizedBox(height: 12),
                      DropdownButtonFormField<String>(
                          initialValue: cadence,
                          decoration:
                              InputDecoration(labelText: tr(context, 'تکرار')),
                          items: planCadences.entries
                              .map((e) => DropdownMenuItem(
                                  value: e.key, child: AppText(e.value)))
                              .toList(),
                          onChanged: (v) => cadence = v!),
                    ],
                    const SizedBox(height: 12),
                    OutlinedButton.icon(
                        icon: const Icon(Icons.event),
                        label: AppText(
                            '${displayDate(due, settings.gregorian)} · ${hm(due)}'),
                        onPressed: () async {
                          final date = await showAppDatePicker(context, due,
                              gregorian: settings.gregorian);
                          if (date == null || !context.mounted) return;
                          final time = await showTimePicker(
                              context: context,
                              initialTime: TimeOfDay.fromDateTime(due));
                          if (time != null) {
                            set(() => due = DateTime(date.year, date.month,
                                date.day, time.hour, time.minute));
                          }
                        }),
                    SwitchListTile(
                        title: const AppText('سر موعد خبرم کن'),
                        value: reminder,
                        onChanged: (v) => set(() => reminder = v)),
                    if (error != null)
                      AppText(error!,
                          style: const TextStyle(color: BColors.expenseText)),
                    const SizedBox(height: 16),
                    FilledButton(
                        onPressed: busy
                            ? null
                            : () async {
                                final value = fromDisplay(
                                    parseAmount(amount.text), settings.unit);
                                if (title.text.trim().isEmpty ||
                                    (type != 'reminder' && value <= 0)) {
                                  set(() => error = 'عنوان و مبلغ رو وارد کن');
                                  return;
                                }
                                set(() {
                                  busy = true;
                                  error = null;
                                });
                                try {
                                  final id = existing?.id ?? const Uuid().v4();
                                  final plan = FinancialPlan(
                                      id: id,
                                      type: type,
                                      title: title.text.trim(),
                                      amount: value,
                                      saved: fromDisplay(
                                          parseAmount(saved.text),
                                          settings.unit),
                                      cadence: type == 'goal' || type == 'event'
                                          ? 'once'
                                          : cadence,
                                      dueAt: due,
                                      calendar: existing?.calendar ??
                                          (settings.language == 'en'
                                              ? 'gregorian'
                                              : 'jalali'),
                                      dueDay: due == existing?.dueAt
                                          ? existing?.dueDay ?? 0
                                          : 0,
                                      accountId: accountId,
                                      categoryId: categoryId,
                                      reminder: reminder,
                                      debtId: [
                                        'installment',
                                        'check',
                                        'credit_card'
                                      ].contains(type)
                                          ? debtId
                                          : null);
                                  await ref.repo.savePlan(plan.toJson());
                                  final key =
                                      '${ref.read(activeProfileProvider)}-$id';
                                  await Reminders.cancel(key);
                                  var allowed = true;
                                  if (reminder) {
                                    allowed = await Reminders.permissions();
                                    if (allowed) {
                                      await Reminders.schedule(
                                          key, title.text.trim(), due);
                                    }
                                  }
                                  ref.bump();
                                  if (context.mounted) {
                                    if (!allowed) {
                                      ScaffoldMessenger.of(context)
                                          .showSnackBar(const SnackBar(
                                              content: AppText(
                                                  'برنامه ذخیره شد. برای یادآوری، مجوز اعلان رو از تنظیمات گوشی فعال کن')));
                                    }
                                    Navigator.pop(context);
                                  }
                                } catch (_) {
                                  set(() {
                                    busy = false;
                                    error = 'ذخیره نشد. دوباره امتحان کن';
                                  });
                                }
                              },
                        child: AppText(busy ? 'دارم ذخیره می‌کنم…' : 'ذخیره')),
                  ]))))));
}
