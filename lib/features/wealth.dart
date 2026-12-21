import '../core/localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../core/format.dart';
import '../core/theme.dart';
import '../core/widgets.dart';
import '../data/models.dart';
import '../state/providers.dart';
import '../services/market_service.dart';
import 'market_panel.dart';
import '../services/reminders.dart';

class WealthPage extends ConsumerWidget {
  const WealthPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final unit = ref.watch(settingsProvider).unit;
    final nw = ref.watch(netWorthProvider).valueOrNull;
    return DefaultTabController(
      length: 3,
      child: Scaffold(
        appBar: AppBar(
          title: const AppText('دارایی و بدهی'),
          bottom: const TabBar(tabs: [
            Tab(child: AppText('سرمایه‌ها')),
            Tab(child: AppText('بدهکاری')),
            Tab(child: AppText('طلبکاری'))
          ]),
        ),
        body: Column(children: [
          Padding(
            padding: const EdgeInsets.all(20),
            child: SectionCard(
              color: BColors.balanceBg,
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const AppText('دارایی خالص',
                        style: TextStyle(fontWeight: FontWeight.w700)),
                    const SizedBox(height: 8),
                    Center(
                        child: MoneyText(nw?.total ?? 0, unit,
                            size: 26, sign: true)),
                    if (nw != null) ...[
                      const SizedBox(height: 10),
                      AppText(
                        'حساب‌ها ${money(nw.accounts, unit)} + سرمایه‌ها ${money(nw.assets, unit)} + طلب ${money(nw.credits, unit)} − بدهی ${money(nw.debts, unit)}',
                        style: const TextStyle(
                            fontSize: 12, color: BColors.primary),
                      ),
                    ],
                  ]),
            ),
          ),
          const Expanded(
            child: TabBarView(children: [
              _AssetsTab(),
              _DebtsTab(DebtDir.debt),
              _DebtsTab(DebtDir.credit),
            ]),
          ),
        ]),
      ),
    );
  }
}

class _AssetsTab extends ConsumerWidget {
  const _AssetsTab();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final unit = ref.watch(settingsProvider).unit;
    final items = ref.watch(assetsProvider).valueOrNull ?? [];
    final quotes = ref.watch(marketProvider).valueOrNull ?? {};
    return Scaffold(
      floatingActionButtonLocation: FloatingActionButtonLocation.startFloat,
      floatingActionButton: FloatingActionButton(
        heroTag: 'asset',
        onPressed: () => _assetSheet(context, ref),
        child: const Icon(Icons.add, size: 30),
      ),
      body: items.isEmpty
          ? const Center(child: EmptyState('هنوز سرمایه‌ای ثبت نشده'))
          : ListView(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 100),
              children: [
                  const MarketPanel(),
                  const SizedBox(height: 16),
                  for (final a in items)
                    Dismissible(
                      key: ValueKey(a.id),
                      background: Container(color: BColors.expenseCard),
                      confirmDismiss: (_) =>
                          confirm(context, 'حذف «${a.name}»؟'),
                      onDismissed: (_) async {
                        await ref.repo.deleteAsset(a.id);
                        ref.bump();
                      },
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        child: Material(
                          color: BColors.tertiary,
                          borderRadius: BorderRadius.circular(14),
                          child: ListTile(
                            shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(14)),
                            title: AppText(a.name),
                            subtitle: AppText(
                                a.instrument.isEmpty
                                    ? a.group.label
                                    : '${a.quantity} ${a.instrument == 'usd' ? 'دلار' : 'گرم طلای ۱۸ عیار'}${quotes[a.instrument] == null ? ' · ارزش ثبت‌شده' : quotes[a.instrument]!.stale ? ' · نرخ قدیمی' : ''}',
                                style: const TextStyle(fontSize: 12)),
                            trailing: MoneyText(assetValue(a, quotes), unit,
                                size: 16),
                            onTap: () => _assetSheet(context, ref, existing: a),
                          ),
                        ),
                      ),
                    ),
                ]),
    );
  }
}

Future<void> _assetSheet(BuildContext context, WidgetRef ref,
    {Asset? existing}) {
  final unit = ref.read(settingsProvider).unit;
  final name = TextEditingController(text: existing?.name ?? '');
  final amount = TextEditingController(
      text: existing == null
          ? ''
          : groupDigits(toDisplay(existing.amount, unit)));
  var group = existing?.group ?? AssetGroup.other;
  var instrument = existing?.instrument ?? '';
  final quantity = TextEditingController(
      text: existing == null || existing.quantity == 0
          ? ''
          : '${existing.quantity}');
  return showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, set) => Padding(
        padding: EdgeInsets.fromLTRB(
            24, 24, 24, MediaQuery.of(ctx).viewInsets.bottom + 24),
        child: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
          AppText(existing == null ? 'سرمایه جدید' : 'ویرایش سرمایه',
              style:
                  const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
          const SizedBox(height: 14),
          TextField(
              controller: name,
              decoration: InputDecoration(
                  hintText: tr(context, 'نام (مثلاً ۲۵ گرم طلا)'))),
          const SizedBox(height: 10),
          DropdownButtonFormField<String>(
              initialValue: instrument,
              decoration: InputDecoration(labelText: tr(context, 'قیمت‌گذاری')),
              items: const [
                DropdownMenuItem(value: '', child: AppText('ارزش دستی')),
                DropdownMenuItem(
                    value: 'usd', child: AppText('دلار با نرخ بازار')),
                DropdownMenuItem(
                    value: 'gold-18k',
                    child: AppText('طلای ۱۸ عیار با نرخ بازار'))
              ],
              onChanged: (v) => set(() {
                    instrument = v!;
                    if (instrument == 'gold-18k') group = AssetGroup.gold;
                    if (instrument == 'usd') group = AssetGroup.currency;
                  })),
          if (instrument.isNotEmpty) ...[
            const SizedBox(height: 12),
            TextField(
                controller: quantity,
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                decoration: InputDecoration(
                    labelText: tr(
                        context,
                        instrument == 'usd'
                            ? 'چند دلار داری؟'
                            : 'چند گرم طلا داری؟'))),
          ],
          const SizedBox(height: 12),
          TextField(
            controller: amount,
            keyboardType: TextInputType.number,
            textDirection: TextDirection.ltr,
            inputFormatters: [ThousandsFormatter()],
            decoration: InputDecoration(
                hintText: instrument.isEmpty
                    ? 'ارزش کل'
                    : 'ارزش ثبت‌شده برای زمان قطع اینترنت',
                suffixText: tr(context, unitLabel(unit))),
          ),
          const SizedBox(height: 12),
          Wrap(spacing: 8, children: [
            for (final g in AssetGroup.values)
              ChoiceChip(
                  label: AppText(g.label),
                  selected: group == g,
                  onSelected: (_) => set(() => group = g)),
          ]),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: () async {
              if (name.text.trim().isEmpty) return;
              if (instrument.isNotEmpty && parseQuantity(quantity.text) <= 0) {
                ScaffoldMessenger.of(ctx).showSnackBar(const SnackBar(
                    content: AppText('مقدار دلار یا وزن طلا رو وارد کن')));
                return;
              }
              final quote = ref.read(marketProvider).valueOrNull?[instrument];
              final value = instrument.isNotEmpty && quote != null
                  ? (parseQuantity(quantity.text) * quote.toman * 10).round()
                  : fromDisplay(parseAmount(amount.text), unit);
              if (value <= 0) {
                ScaffoldMessenger.of(ctx).showSnackBar(
                    const SnackBar(content: AppText('ارزش دارایی رو وارد کن')));
                return;
              }
              await ref.repo.upsertAsset(Asset(
                id: existing?.id ?? const Uuid().v4(),
                name: name.text.trim(),
                group: group,
                amount: value,
                instrument: instrument,
                quantity: instrument.isEmpty ? 0 : parseQuantity(quantity.text),
              ));
              ref.bump();
              if (ctx.mounted) Navigator.pop(ctx);
            },
            child: const AppText('ذخیره'),
          ),
        ])),
      ),
    ),
  );
}

class _DebtsTab extends ConsumerWidget {
  final DebtDir dir;
  const _DebtsTab(this.dir);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final unit = ref.watch(settingsProvider).unit;
    final items = ref.watch(debtsProvider(dir)).valueOrNull ?? [];
    return Scaffold(
      floatingActionButtonLocation: FloatingActionButtonLocation.startFloat,
      floatingActionButton: FloatingActionButton(
        heroTag: 'debt-${dir.name}',
        onPressed: () => _debtSheet(context, ref, dir),
        child: const Icon(Icons.add, size: 30),
      ),
      body: items.isEmpty
          ? Center(
              child: EmptyState(
                  dir == DebtDir.debt ? 'بدهی‌ای ثبت نشده' : 'طلبی ثبت نشده'))
          : ListView(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 100),
              children: [
                  for (final d in items)
                    Dismissible(
                      key: ValueKey(d.id),
                      background: Container(color: BColors.expenseCard),
                      confirmDismiss: (_) =>
                          confirm(context, 'حذف مورد «${d.person}»؟'),
                      onDismissed: (_) async {
                        await ref.repo.deleteDebt(d.id);
                        await Reminders.cancel(
                            '${ref.read(activeProfileProvider)}-debt-${d.id}');
                        ref.bump();
                      },
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        child: Material(
                          color: dir == DebtDir.debt
                              ? BColors.expenseRow
                              : BColors.incomeRow,
                          borderRadius: BorderRadius.circular(14),
                          child: ListTile(
                            shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(14)),
                            title: AppText(d.person),
                            subtitle: AppText(
                              [
                                if (d.reason.isNotEmpty) d.reason,
                                if (d.dueAt != null)
                                  'سررسید ${displayDate(d.dueAt!, ref.read(settingsProvider).gregorian)}، ${hm(d.dueAt!)}',
                                if (d.paid > 0)
                                  'تسویه‌شده: ${money(d.paid, unit)}',
                              ].join(' • '),
                              style: const TextStyle(fontSize: 12),
                            ),
                            trailing: MoneyText(d.remaining, unit, size: 14),
                            onTap: () =>
                                _debtSheet(context, ref, dir, existing: d),
                          ),
                        ),
                      ),
                    ),
                ]),
    );
  }
}

Future<void> _debtSheet(BuildContext context, WidgetRef ref, DebtDir dir,
    {DebtItem? existing}) {
  final unit = ref.read(settingsProvider).unit;
  final person = TextEditingController(text: existing?.person ?? '');
  final reason = TextEditingController(text: existing?.reason ?? '');
  final amount = TextEditingController(
      text: existing == null
          ? ''
          : groupDigits(toDisplay(existing.amount, unit)));
  final paid = TextEditingController(
      text: existing == null || existing.paid == 0
          ? ''
          : groupDigits(toDisplay(existing.paid, unit)));
  DateTime? due = existing?.dueAt;
  final isDebt = dir == DebtDir.debt;
  return showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, set) => Padding(
        padding: EdgeInsets.fromLTRB(
            24, 24, 24, MediaQuery.of(ctx).viewInsets.bottom + 24),
        child: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            AppText(isDebt ? 'بدهی' : 'طلب',
                style:
                    const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
            const SizedBox(height: 14),
            TextField(
                controller: person,
                decoration: InputDecoration(
                    hintText:
                        isDebt ? 'به چه کسی بدهکاری؟' : 'از چه کسی طلب داری؟')),
            const SizedBox(height: 10),
            TextField(
              controller: amount,
              keyboardType: TextInputType.number,
              textDirection: TextDirection.ltr,
              inputFormatters: [ThousandsFormatter()],
              decoration: InputDecoration(
                  hintText: tr(context, 'مبلغ کل'),
                  suffixText: tr(context, unitLabel(unit))),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: paid,
              keyboardType: TextInputType.number,
              textDirection: TextDirection.ltr,
              inputFormatters: [ThousandsFormatter()],
              decoration: InputDecoration(
                  hintText: tr(context, 'تا الان تسویه شده'),
                  suffixText: tr(context, unitLabel(unit))),
            ),
            const SizedBox(height: 10),
            TextField(
                controller: reason,
                decoration:
                    InputDecoration(hintText: tr(context, 'بابت (اختیاری)'))),
            const SizedBox(height: 10),
            Row(children: [
              Expanded(
                child: OutlinedButton.icon(
                  icon: const Icon(Icons.event),
                  label: AppText(due == null
                      ? 'سررسید (اختیاری)'
                      : '${displayDate(due!, ref.read(settingsProvider).gregorian)} ${hm(due!)}'),
                  onPressed: () async {
                    final d = await showAppDatePicker(
                        ctx, due ?? DateTime.now(),
                        gregorian: ref.read(settingsProvider).gregorian);
                    if (d == null || !ctx.mounted) return;
                    final time = await showTimePicker(
                        context: ctx,
                        initialTime:
                            TimeOfDay.fromDateTime(due ?? DateTime.now()));
                    if (time != null) {
                      set(() => due = DateTime(
                          d.year, d.month, d.day, time.hour, time.minute));
                    }
                  },
                ),
              ),
              if (due != null)
                IconButton(
                    onPressed: () => set(() => due = null),
                    icon: const Icon(Icons.close)),
            ]),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: () async {
                final a = fromDisplay(parseAmount(amount.text), unit);
                if (person.text.trim().isEmpty || a <= 0) return;
                final debtId = existing?.id ?? const Uuid().v4();
                final paidAmount = fromDisplay(parseAmount(paid.text), unit);
                if (paidAmount > a) return;
                await ref.repo.upsertDebt(DebtItem(
                  id: debtId,
                  direction: dir,
                  person: person.text.trim(),
                  amount: a,
                  paid: paidAmount,
                  reason: reason.text.trim(),
                  dueAt: due,
                ));
                final key = '${ref.read(activeProfileProvider)}-debt-$debtId';
                await Reminders.cancel(key);
                if (due != null &&
                    paidAmount < a &&
                    await Reminders.permissions()) {
                  await Reminders.schedule(
                      key, 'بدهی ${person.text.trim()}', due!);
                }
                ref.bump();
                if (ctx.mounted) Navigator.pop(ctx);
              },
              child: const AppText('ذخیره'),
            ),
          ]),
        ),
      ),
    ),
  );
}
