import 'dart:ui';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:shamsi_date/shamsi_date.dart';
import 'package:uuid/uuid.dart';

import '../data/models.dart';
import '../state/providers.dart';
import 'format.dart';
import 'theme.dart';

/// نوار بالای صفحه: عنوان + منوی سه‌نقطه (مثل فیگما)
class BTopBar extends StatelessWidget {
  final String title;
  final bool menu;
  final Widget? action;
  const BTopBar(
      {super.key, required this.title, this.menu = true, this.action});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 12, 24, 8),
      child: Row(children: [
        Expanded(
          child: Text(title,
              style: Theme.of(context)
                  .textTheme
                  .titleLarge
                  ?.copyWith(fontWeight: FontWeight.w700)),
        ),
        if (action != null) ...[
          action!,
          const SizedBox(width: 8),
        ],
        if (menu)
          PopupMenuButton<String>(
            onSelected: (v) => context.push('/$v'),
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'categories', child: Text('دسته‌ها')),
              PopupMenuItem(value: 'wealth', child: Text('دارایی و بدهی')),
              PopupMenuItem(
                  value: 'plans', child: Text('برنامه‌ها و پس‌انداز')),
              PopupMenuItem(value: 'settings', child: Text('تنظیمات')),
            ],
            child: Container(
              width: 40,
              height: 40,
              decoration: const BoxDecoration(
                  color: BColors.tertiary, shape: BoxShape.circle),
              child: const Icon(Icons.more_vert, size: 20),
            ),
          ),
      ]),
    );
  }
}

class MonthPager extends ConsumerWidget {
  const MonthPager({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final m = ref.watch(monthProvider);
    final cur = currentAnchor(ref.watch(settingsProvider).startDay);
    final isCurrent = m.year == cur.year && m.month == cur.month;
    final n = ref.read(monthProvider.notifier);
    return Row(mainAxisAlignment: MainAxisAlignment.center, children: [
      IconButton(
          tooltip: 'ماه قبل',
          onPressed: () => n.state = addMonths(m, -1),
          icon: const Icon(Icons.chevron_right,
              textDirection: TextDirection.ltr)),
      SizedBox(
          width: 140,
          child: Text(monthLabel(m),
              textAlign: TextAlign.center,
              style: const TextStyle(fontWeight: FontWeight.w600))),
      IconButton(
          tooltip: 'ماه بعد',
          onPressed: isCurrent ? null : () => n.state = addMonths(m, 1),
          icon:
              const Icon(Icons.chevron_left, textDirection: TextDirection.ltr)),
    ]);
  }
}

/// مبلغ با رقم‌های کم‌رنگ‌شده بعد از اولین ویرگول (مثل فیگما)
class MoneyText extends StatelessWidget {
  final int rial;
  final Unit unit;
  final double size;
  final bool sign;
  final Color? color;
  final FontWeight? weight;
  const MoneyText(this.rial, this.unit,
      {super.key, this.size = 16, this.sign = false, this.color, this.weight});

  @override
  Widget build(BuildContext context) {
    final s = money(rial, unit, sign: sign);
    final c = color ?? BColors.primaryDark;
    final style = TextStyle(fontSize: size, color: c, fontWeight: weight);
    return Directionality(
      textDirection: TextDirection.ltr,
      child: FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(s, style: style)),
    );
  }
}

class TxnTile extends ConsumerWidget {
  final Txn t;
  const TxnTile(this.t, {super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final unit = ref.watch(settingsProvider).unit;
    final cats = ref.watch(categoryMapProvider).valueOrNull ?? {};
    final accounts = ref.watch(accountsProvider).valueOrNull ?? <Account>[];
    final names = {for (final a in accounts) a.id: a.name};
    final parts = ref.watch(txnSplitsProvider(t.id)).valueOrNull ?? {};
    final transfer = t.kind == TxnKind.transfer;
    final color = t.kind == TxnKind.income
        ? BColors.incomeText
        : t.kind == TxnKind.expense
            ? BColors.expenseText
            : BColors.primary;
    final title = t.title.isNotEmpty
        ? t.title
        : transfer
            ? 'این جیب به اون جیب'
            : cats[t.categoryId]?.name ?? 'بدون دسته';
    return Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Material(
          color: Colors.white.withAlpha(160),
          borderRadius: BorderRadius.circular(18),
          child: InkWell(
            borderRadius: BorderRadius.circular(18),
            onTap: () => context.push('/txn/${t.id}'),
            child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Icon(
                                transfer
                                    ? Icons.swap_horiz
                                    : t.kind == TxnKind.income
                                        ? Icons.south_west
                                        : Icons.north_east,
                                color: color,
                                size: 20),
                            const SizedBox(width: 8),
                            Expanded(
                                child: Text(title,
                                    style: const TextStyle(
                                        fontSize: 15,
                                        fontWeight: FontWeight.w600))),
                            const SizedBox(width: 8),
                            Flexible(
                                child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.end,
                                    children: [
                                  MoneyText(
                                      t.kind == TxnKind.expense
                                          ? -t.amount
                                          : t.amount,
                                      unit,
                                      size: 18,
                                      color: color,
                                      weight: FontWeight.w700,
                                      sign: !transfer),
                                  Text(unitLabel(unit),
                                      style: const TextStyle(fontSize: 12)),
                                ])),
                          ]),
                      const SizedBox(height: 8),
                      Text(
                          transfer
                              ? '${names[t.accountId] ?? 'مبدأ'} ← ${names[t.toAccountId] ?? 'مقصد'}'
                              : '${names[t.accountId] ?? 'حساب'} · ${hm(t.occurredAt)}',
                          style: const TextStyle(
                              fontSize: 12, color: BColors.secondary)),
                      if (!transfer)
                        Wrap(spacing: 4, children: [
                          TextButton(
                              onPressed: () =>
                                  showQuickCategoryPicker(context, ref, t),
                              child: Text(
                                  parts.isNotEmpty
                                      ? 'بین ${parts.length} دسته تقسیم شده'
                                      : cats[t.categoryId]?.name ??
                                          'دسته‌اش رو انتخاب کن',
                                  style: const TextStyle(fontSize: 12))),
                          if (t.kind == TxnKind.expense)
                            TextButton(
                                onPressed: () =>
                                    showQuickNecessityPicker(context, ref, t),
                                child: Text(t.necessity.label,
                                    style: TextStyle(
                                        fontSize: 12,
                                        color: necessityColor(t.necessity)))),
                        ]),
                      if (t.ignored)
                        const Text('در گزارش‌ها نادیده گرفته شده',
                            style: TextStyle(
                                fontSize: 12, color: BColors.secondary)),
                      if (t.investment)
                        const Text('سرمایه‌گذاری',
                            style: TextStyle(fontSize: 12)),
                    ])),
          ),
        ));
  }
}

Color necessityColor(Necessity n) => switch (n) {
      Necessity.essential => BColors.primaryDark,
      Necessity.optional => const Color(0xFF9C6500),
      Necessity.fun => BColors.incomeText,
    };

class NecessityFilterBar extends StatelessWidget {
  final Necessity? selected;
  final ValueChanged<Necessity?> onChanged;
  final EdgeInsetsGeometry padding;

  const NecessityFilterBar({
    super.key,
    required this.selected,
    required this.onChanged,
    this.padding = EdgeInsets.zero,
  });

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: padding,
      child: Row(
        children: [
          ChoiceChip(
            label: const Text('همه', style: TextStyle(fontSize: 12)),
            selected: selected == null,
            onSelected: (_) => onChanged(null),
          ),
          for (final n in Necessity.values) ...[
            const SizedBox(width: 8),
            ChoiceChip(
              label: Text(n.label, style: const TextStyle(fontSize: 12)),
              selected: selected == n,
              selectedColor: necessityColor(n).withAlpha(45),
              onSelected: (_) => onChanged(selected == n ? null : n),
            ),
          ],
        ],
      ),
    );
  }
}

Future<void> showQuickNecessityPicker(
    BuildContext context, WidgetRef ref, Txn t) async {
  await showModalBottomSheet(
    context: context,
    builder: (ctx) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'برچسب هزینه برای «${t.title.isNotEmpty ? t.title : t.kind.label}»',
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 14),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final n in Necessity.values)
                  ChoiceChip(
                    label: Text(n.label),
                    selected: t.necessity == n,
                    selectedColor: necessityColor(n).withAlpha(45),
                    onSelected: (_) async {
                      await ref
                          .read(repoProvider)
                          .upsertTxn(t.copyWith(necessity: n));
                      ref.bump();
                      if (ctx.mounted) Navigator.pop(ctx);
                    },
                  ),
              ],
            ),
          ],
        ),
      ),
    ),
  );
}

Future<void> showQuickCategoryPicker(
    BuildContext context, WidgetRef ref, Txn t) async {
  final cats = await ref.read(repoProvider).categories(t.kind);
  if (!context.mounted) return;
  await showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    builder: (ctx) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 30),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'انتخاب دسته برای «${t.title.isNotEmpty ? t.title : t.kind.label}»',
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 16),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final c in cats)
                  ActionChip(
                    avatar: Text(c.emoji),
                    label: Text(c.name),
                    onPressed: () async {
                      await ref
                          .read(repoProvider)
                          .upsertTxn(t.copyWith(categoryId: c.id));
                      ref.bump();
                      if (ctx.mounted) Navigator.pop(ctx);
                    },
                  ),
                ActionChip(
                  avatar: const Icon(Icons.add,
                      size: 18, color: BColors.primaryDark),
                  label: const Text('دسته جدید +',
                      style: TextStyle(fontWeight: FontWeight.w700)),
                  backgroundColor: BColors.annotation.withAlpha(80),
                  onPressed: () async {
                    Navigator.pop(ctx);
                    await showCreateCategoryAndAssign(context, ref, t);
                  },
                ),
              ],
            ),
          ],
        ),
      ),
    ),
  );
}

Future<void> showCreateCategoryAndAssign(
    BuildContext context, WidgetRef ref, Txn t) async {
  final nameCtrl = TextEditingController();
  final emojiCtrl = TextEditingController(text: '🏷️');

  await showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    builder: (ctx) => Padding(
      padding: EdgeInsets.fromLTRB(
          24, 24, 24, MediaQuery.of(ctx).viewInsets.bottom + 24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'ساخت دسته جدید برای ${t.kind == TxnKind.expense ? "خرج" : "درآمد"}',
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              SizedBox(
                width: 70,
                child: TextField(
                  controller: emojiCtrl,
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 24),
                  maxLength: 4,
                  decoration: const InputDecoration(
                    counterText: '',
                    hintText: '🏷️',
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: TextField(
                  controller: nameCtrl,
                  autofocus: true,
                  decoration: const InputDecoration(
                      hintText: 'نام دسته (مثلاً کافه، اینترنت)'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          FilledButton(
            onPressed: () async {
              final name = nameCtrl.text.trim();
              if (name.isEmpty) return;
              final emoji =
                  emojiCtrl.text.trim().isEmpty ? '🏷️' : emojiCtrl.text.trim();
              final newCat = Category(
                id: const Uuid().v4(),
                name: name,
                kind: t.kind,
                emoji: emoji,
                budget: 0,
                leak: t.kind == TxnKind.expense,
              );
              await ref.read(repoProvider).upsertCategory(newCat);
              await ref
                  .read(repoProvider)
                  .upsertTxn(t.copyWith(categoryId: newCat.id));
              ref.bump();
              if (ctx.mounted) Navigator.pop(ctx);
            },
            child: const Text('ذخیره و اختصاص به این تراکنش'),
          ),
        ],
      ),
    ),
  );
}

class SectionCard extends StatelessWidget {
  final Color color;
  final Widget child;
  final EdgeInsets padding;
  const SectionCard(
      {super.key,
      required this.child,
      this.color = BColors.tertiary,
      this.padding = const EdgeInsets.all(16)});

  @override
  Widget build(BuildContext context) => Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(24),
          boxShadow: [
            BoxShadow(
                color: BColors.primaryDark.withAlpha(12),
                blurRadius: 28,
                offset: const Offset(0, 10))
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(24),
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
            child: Container(
              width: double.infinity,
              padding: padding,
              decoration: BoxDecoration(
                gradient: LinearGradient(
                    begin: Alignment.topRight,
                    end: Alignment.bottomLeft,
                    colors: [
                      Colors.white.withAlpha(215),
                      color.withAlpha(130)
                    ]),
                borderRadius: BorderRadius.circular(24),
                border: Border.all(color: Colors.white.withAlpha(230)),
              ),
              child: child,
            ),
          ),
        ),
      );
}

class EmptyState extends StatelessWidget {
  final String text;
  const EmptyState(this.text, {super.key});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.all(32),
        child: Column(children: [
          Opacity(
              opacity: .9,
              child: Image.asset('assets/images/logo.png', width: 120)),
          const SizedBox(height: 12),
          Text(text,
              textAlign: TextAlign.center,
              style: const TextStyle(color: BColors.secondary)),
        ]),
      );
}

/// دیالوگ ساده برای گرفتن مبلغ (به واحد نمایشی کاربر). null = انصراف
Future<int?> showAmountPrompt(BuildContext context,
    {required String title, required Unit unit, int initial = 0}) {
  final c =
      TextEditingController(text: initial > 0 ? groupDigits(initial) : '');
  return showDialog<int>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: TextField(
        controller: c,
        autofocus: true,
        keyboardType: TextInputType.number,
        textDirection: TextDirection.ltr,
        inputFormatters: [ThousandsFormatter()],
        decoration: InputDecoration(suffixText: unitLabel(unit)),
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(ctx), child: const Text('انصراف')),
        FilledButton(
          style: FilledButton.styleFrom(minimumSize: const Size(90, 44)),
          onPressed: () => Navigator.pop(ctx, parseAmount(c.text)),
          child: const Text('ذخیره'),
        ),
      ],
    ),
  );
}

Future<bool> confirm(BuildContext context, String text) async =>
    (await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        content: Text(text),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('خیر')),
          TextButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('بله')),
        ],
      ),
    )) ??
    false;

/// انتخابگر تاریخ شمسی (سال / ماه / روز)
Future<DateTime?> showJalaliPicker(BuildContext context, DateTime initial) {
  final j0 = Jalali.fromDateTime(initial);
  final nowY = Jalali.now().year;
  final start = j0.year < nowY - 8 ? j0.year : nowY - 8;
  final years = List<int>.generate(nowY + 3 - start, (i) => start + i);
  var y = j0.year, m = j0.month, d = j0.day;
  final yc = FixedExtentScrollController(initialItem: y - start);
  final mc = FixedExtentScrollController(initialItem: m - 1);
  final dc = FixedExtentScrollController(initialItem: d - 1);

  Widget wheel(FixedExtentScrollController c, List<String> items,
          ValueChanged<int> on) =>
      Expanded(
        child: CupertinoPicker(
          scrollController: c,
          itemExtent: 40,
          onSelectedItemChanged: on,
          children: [for (final s in items) Center(child: Text(s))],
        ),
      );

  return showModalBottomSheet<DateTime>(
    context: context,
    builder: (ctx) => StatefulBuilder(builder: (ctx, set) {
      final maxD = Jalali(y, m, 1).monthLength;
      if (d > maxD) d = maxD;
      return SizedBox(
        height: 320,
        child: Column(children: [
          Expanded(
            child: Row(children: [
              wheel(yc, [for (final v in years) '$v'],
                  (i) => set(() => y = years[i])),
              wheel(mc, monthNames, (i) => set(() => m = i + 1)),
              wheel(dc, [for (var i = 1; i <= maxD; i++) '$i'],
                  (i) => set(() => d = i + 1)),
            ]),
          ),
          Padding(
            padding: const EdgeInsets.all(16),
            child: FilledButton(
              onPressed: () => Navigator.pop(ctx, Jalali(y, m, d).toDateTime()),
              child: const Text('تأیید'),
            ),
          ),
        ]),
      );
    }),
  );
}

Future<DateTime?> showAppDatePicker(BuildContext context, DateTime initial,
        {required bool gregorian}) =>
    gregorian
        ? showDatePicker(
            context: context,
            initialDate: initial,
            firstDate: DateTime(1950),
            lastDate: DateTime(2100),
            locale: const Locale('en'))
        : showJalaliPicker(context, initial);
