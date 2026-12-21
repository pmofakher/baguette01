import '../core/localization.dart';
import '../core/owned_controllers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:uuid/uuid.dart';

import '../core/format.dart';
import '../core/theme.dart';
import '../core/widgets.dart';
import '../data/models.dart';
import '../state/providers.dart';
import '../data/plans.dart';

class TransactionsPage extends ConsumerStatefulWidget {
  const TransactionsPage({super.key});

  @override
  ConsumerState<TransactionsPage> createState() => _TransactionsPageState();
}

class _TransactionsPageState extends ConsumerState<TransactionsPage> {
  Necessity? _necFilter;
  TxnKind? _kindFilter;

  Future<void> _syncSms(BuildContext context) async {
    final messenger = ScaffoldMessenger.of(context);
    messenger.showSnackBar(
      const SnackBar(
        content: AppText('در حال بررسی و خواندن پیامک‌های بانکی...'),
        duration: Duration(seconds: 1),
      ),
    );
    final res =
        await ref.read(smsSyncServiceProvider).sync(requestPermission: true);
    if (res.importedCount > 0 || res.accountsChanged) {
      ref.bump();
    }
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(
      SnackBar(
        content: AppText(res.message ??
            (res.success ? 'همگام‌سازی انجام شد' : 'خطا در دریافت پیامک‌ها')),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final allTxns = (ref.watch(periodTxnsProvider).valueOrNull ?? [])
        .where((t) => _kindFilter == null || t.kind == _kindFilter)
        .toList();
    final txns = _necFilter == null
        ? allTxns
        : allTxns
            .where(
                (t) => t.kind == TxnKind.expense && t.necessity == _necFilter)
            .toList();
    final unit = ref.watch(settingsProvider).unit;
    final uncategorized =
        ref.watch(uncategorizedCountProvider).valueOrNull ?? 0;
    final children = <Widget>[];

    if (uncategorized > 0 && _necFilter == null) {
      children.add(
        Container(
          margin: const EdgeInsets.only(bottom: 12),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: BColors.annotation.withAlpha(60),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: BColors.annotation, width: 0.8),
          ),
          child: Row(
            children: [
              const Icon(Icons.info_outline,
                  size: 20, color: BColors.primaryDark),
              const SizedBox(width: 10),
              Expanded(
                child: AppText(
                  '$uncategorized تراکنش نیاز به انتخاب دسته دارن.',
                  style: const TextStyle(
                      fontSize: 12, fontWeight: FontWeight.w600),
                ),
              ),
            ],
          ),
        ),
      );
    }

    if (_necFilter != null && txns.isNotEmpty) {
      final sum = txns.fold<int>(0, (a, t) => a + t.amount);
      children.add(
        Container(
          margin: const EdgeInsets.only(bottom: 10),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: necessityColor(_necFilter!).withAlpha(24),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
                color: necessityColor(_necFilter!).withAlpha(90), width: 0.8),
          ),
          child: Row(
            children: [
              Expanded(
                child: AppText(
                  '${txns.length} خرج «${_necFilter!.label}»',
                  style: const TextStyle(
                      fontSize: 12, fontWeight: FontWeight.w700),
                ),
              ),
              MoneyText(sum, unit,
                  size: 13,
                  weight: FontWeight.w700,
                  color: necessityColor(_necFilter!)),
            ],
          ),
        ),
      );
    }

    String? last;
    for (final t in txns) {
      final label = dayLabel(t.occurredAt,
          gregorian: ref.read(settingsProvider).gregorian);
      if (label != last) {
        if (last != null) {
          children.add(const Padding(
              padding: EdgeInsets.symmetric(vertical: 8), child: Divider()));
        }
        children.add(Padding(
            padding: const EdgeInsets.only(bottom: 4, top: 4),
            child: AppText(label, style: const TextStyle(fontSize: 13))));
        last = label;
      }
      children.add(TxnTile(t));
    }
    return Column(children: [
      BTopBar(
        title: 'تراکنش‌ها',
        action: InkWell(
          onTap: () => _syncSms(context),
          borderRadius: BorderRadius.circular(12),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
            decoration: BoxDecoration(
              color: BColors.fabPanel,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: BColors.annotation, width: 0.8),
            ),
            child: const Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.sms_outlined, size: 16, color: BColors.primaryDark),
                SizedBox(width: 6),
                AppText(
                  'وارد کردن تراکنش از sms ها',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: BColors.primaryDark,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
      const MonthPager(),
      Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 8),
          child: SegmentedButton<TxnKind>(
            emptySelectionAllowed: true,
            showSelectedIcon: false,
            segments: [
              ButtonSegment(
                  value: TxnKind.income,
                  label: AppText(
                      'درآمد ماه ${money(ref.watch(totalsProvider).valueOrNull?.income ?? 0, unit)}')),
              ButtonSegment(
                  value: TxnKind.expense,
                  label: AppText(
                      'مخارج ماه ${money(ref.watch(totalsProvider).valueOrNull?.expense ?? 0, unit)}')),
            ],
            selected: {if (_kindFilter != null) _kindFilter!},
            onSelectionChanged: (values) => setState(() {
              _kindFilter = values.firstOrNull;
              _necFilter = null;
            }),
          )),
      NecessityFilterBar(
        selected: _necFilter,
        padding: const EdgeInsets.fromLTRB(24, 4, 24, 6),
        onChanged: (v) => setState(() => _necFilter = v),
      ),
      Expanded(
        child: txns.isEmpty
            ? Center(
                child: EmptyState(_necFilter == null
                    ? 'تراکنشی در این ماه نیست'
                    : 'خرجی با برچسب «${_necFilter!.label}» در این ماه نیست'))
            : ListView(
                padding: const EdgeInsets.fromLTRB(24, 8, 24, 110),
                children: children),
      ),
    ]);
  }
}

class TxnDetailPage extends ConsumerWidget {
  final String id;
  const TxnDetailPage({super.key, required this.id});

  Future<void> _convertToTransfer(BuildContext context, WidgetRef ref, Txn t,
      List<Account> accounts) async {
    final otherAccounts = accounts.where((a) => a.id != t.accountId).toList();
    if (otherAccounts.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content:
              AppText('برای انتقال، حداقل به دو حساب در تنظیمات نیاز دارید.'),
        ),
      );
      return;
    }

    await showModalBottomSheet(
      context: context,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const AppText(
                'این جیب به اون جیب (انتقال بین حساب‌ها)',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 8),
              const AppText(
                'حساب دیگر را انتخاب کنید. این تراکنش از مخارج/درآمدهای ماه خارج شده و فقط موجودی را جابجا می‌کند:',
                style: TextStyle(fontSize: 12, color: BColors.primary),
              ),
              const SizedBox(height: 16),
              for (final a in otherAccounts)
                ListTile(
                  leading: const Icon(Icons.account_balance_wallet_outlined),
                  title: AppText(a.name),
                  onTap: () async {
                    Navigator.pop(ctx);
                    final updated = t.copyWith(
                      kind: TxnKind.transfer,
                      toAccountId: a.id,
                      title: 'انتقال بین حساب‌ها',
                      clearCategory: true,
                    );
                    await ref.read(repoProvider).upsertTxn(updated);
                    ref.bump();
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: AppText(
                              'به عنوان انتقال به «${a.name}» (این جیب به اون جیب) ثبت شد'),
                        ),
                      );
                    }
                  },
                ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(txnProvider(id)).valueOrNull;
    final unit = ref.watch(settingsProvider).unit;
    final cats = ref.watch(categoryMapProvider).valueOrNull ?? {};
    final accountsList = ref.watch(accountsProvider).valueOrNull ?? <Account>[];
    final accs = {for (final a in accountsList) a.id: a.name};
    if (t == null) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    Widget row(String k, String v) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 10),
          child: Row(children: [
            SizedBox(
                width: 100,
                child:
                    AppText(k, style: const TextStyle(color: BColors.primary))),
            Expanded(child: AppText(v)),
          ]),
        );

    return Scaffold(
      appBar: AppBar(title: const AppText('جزئیات تراکنش')),
      body: ListView(padding: const EdgeInsets.all(24), children: [
        if (t.kind == TxnKind.transfer)
          Container(
            padding: const EdgeInsets.all(12),
            margin: const EdgeInsets.only(bottom: 16),
            decoration: BoxDecoration(
              color: BColors.annotation.withAlpha(50),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: BColors.annotation, width: 0.8),
            ),
            child: const Row(
              children: [
                Icon(Icons.swap_horiz, color: BColors.primaryDark),
                SizedBox(width: 10),
                Expanded(
                  child: AppText(
                    'این تراکنش «این جیب به اون جیب» است و در جمع مخارج ماه تاثیری ندارد.',
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                  ),
                ),
              ],
            ),
          ),
        row(
            'نوع:',
            t.kind == TxnKind.transfer
                ? 'انتقال (این جیب به اون جیب)'
                : t.kind.label),
        if (t.title.isNotEmpty) row('عنوان:', t.title),
        if (t.kind != TxnKind.transfer)
          InkWell(
            onTap: () => showQuickCategoryPicker(context, ref, t),
            child: row('دسته:',
                cats[t.categoryId]?.name ?? 'تعیین نشده (لمس برای انتخاب) 🏷️'),
          ),
        if (t.kind == TxnKind.expense) ...[
          InkWell(
            onTap: () => showQuickNecessityPicker(context, ref, t),
            child: row('اهمیت:', '${t.necessity.label} (لمس برای تغییر)'),
          ),
          row('نوع خرج:', t.isFixed ? 'ثابت ماهانه' : 'یونیک'),
        ],
        row('مبلغ:', '${money(t.amount, unit)} ${unitLabel(unit)}'),
        for (final part
            in (ref.watch(txnSplitsProvider(t.id)).valueOrNull ?? {}).entries)
          row(cats[part.key]?.name ?? 'دسته',
              '${money(part.value, unit)} ${unitLabel(unit)}'),
        row('تاریخ:',
            displayDate(t.occurredAt, ref.watch(settingsProvider).gregorian)),
        SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const AppText('در گزارش‌ها نادیده بگیر'),
            subtitle: const AppText('موجودی حساب همچنان تغییر می‌کنه'),
            value: t.ignored,
            onChanged: (v) async {
              await ref.repo.upsertTxn(t.copyWith(ignored: v));
              ref.bump();
            }),
        if (t.kind == TxnKind.expense) ...[
          SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const AppText('این خرج سرمایه‌گذاریه'),
              value: t.investment,
              onChanged: (v) async {
                await ref.repo.upsertTxn(t.copyWith(investment: v));
                ref.bump();
              }),
          OutlinedButton.icon(
              onPressed: () => _splitExpense(context, ref, t),
              icon: const Icon(Icons.call_split),
              label: const AppText('بین چند دسته تقسیم کن')),
          const AppText(
              'تقسیم‌بندی در گزارش دسته‌ها اعمال می‌شه. تغییر مبلغ یا دستهٔ اصلی، تقسیم‌بندی رو پاک می‌کنه.',
              style: TextStyle(fontSize: 12)),
        ],
        row('ساعت:', hm(t.occurredAt)),
        row(t.kind == TxnKind.transfer ? 'از حساب:' : 'حساب:',
            accs[t.accountId] ?? '—'),
        if (t.toAccountId != null) row('به حساب:', accs[t.toAccountId] ?? '—'),
        if (t.note.isNotEmpty) row('توضیحات:', t.note),
        const SizedBox(height: 24),
        if (t.kind != TxnKind.transfer) ...[
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(
              minimumSize: const Size.fromHeight(48),
              foregroundColor: BColors.primaryDark,
            ),
            onPressed: () => _convertToTransfer(context, ref, t, accountsList),
            icon: const Icon(Icons.swap_horiz),
            label: const AppText('این جیب به اون جیب (انتقال بین حساب‌ها)'),
          ),
          const SizedBox(height: 10),
        ],
        FilledButton(
            onPressed: () => context.push('/txn/edit/${t.id}'),
            child: const AppText('ویرایش')),
        const SizedBox(height: 10),
        OutlinedButton(
          style: OutlinedButton.styleFrom(
              minimumSize: const Size.fromHeight(52),
              foregroundColor: BColors.expenseText),
          onPressed: () async {
            if (await confirm(context, 'این تراکنش حذف شود؟')) {
              await ref.repo.deleteTxn(t.id);
              ref.bump();
              if (context.mounted) context.pop();
            }
          },
          child: const AppText('حذف'),
        ),
      ]),
    );
  }
}

class TxnFormPage extends ConsumerStatefulWidget {
  final String? id;
  final String? kind;
  final String? templateId;
  const TxnFormPage({super.key, this.id, this.kind, this.templateId});
  @override
  ConsumerState<TxnFormPage> createState() => _TxnFormPageState();
}

class _TxnFormPageState extends ConsumerState<TxnFormPage> {
  final _amount = TextEditingController();
  final _title = TextEditingController();
  final _note = TextEditingController();
  bool _ready = false;
  late String _id;
  TxnKind _kind = TxnKind.expense;
  String? _cat;
  String? _acc;
  String? _to;
  Necessity _nec = Necessity.essential;
  bool _fixed = false;
  bool _ignored = false;
  bool _approved = false;
  bool _investment = false;
  String? _eventId;
  bool _saving = false;
  DateTime _dt = DateTime.now();
  List<Account> _accounts = [];

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    final repo = ref.read(repoProvider);
    final unit = ref.read(settingsProvider).unit;
    _accounts = await repo.accounts();
    _id = widget.id ?? const Uuid().v4();
    if (widget.id != null || widget.templateId != null) {
      final t = await repo.txn(widget.id ?? widget.templateId!);
      if (t != null) {
        _kind = t.kind;
        _amount.text = groupDigits(toDisplay(t.amount, unit));
        _title.text = t.title;
        _note.text = t.note;
        _cat = t.categoryId;
        _acc = t.accountId;
        _to = t.toAccountId;
        _nec = t.necessity;
        _fixed = t.isFixed;
        _dt = widget.templateId != null ? DateTime.now() : t.occurredAt;
        _ignored = t.ignored;
        _approved = widget.templateId == null && t.approved;
        _investment = t.investment;
        _eventId = t.eventId;
      }
    } else {
      _kind = enumByName(TxnKind.values, widget.kind, TxnKind.expense);
    }
    if (!_accounts.any((a) => a.id == _acc)) _acc = null;
    if (!_accounts.any((a) => a.id == _to)) _to = null;
    _acc ??= _accounts.isNotEmpty ? _accounts.first.id : null;
    if (mounted) setState(() => _ready = true);
  }

  @override
  void dispose() {
    _amount.dispose();
    _title.dispose();
    _note.dispose();
    super.dispose();
  }

  void _msg(String s) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: AppText(s)));

  Future<void> _save() async {
    if (_saving) return;
    final unit = ref.read(settingsProvider).unit;
    final amount = fromDisplay(parseAmount(_amount.text), unit);
    if (amount <= 0) return _msg('مبلغ را وارد کن');
    if (_acc == null) return _msg('یک حساب انتخاب کن');
    if (_kind != TxnKind.transfer && _cat == null) {
      return _msg('یک دسته انتخاب کن');
    }
    if (_kind == TxnKind.transfer && (_to == null || _to == _acc)) {
      return _msg('حساب مقصد باید با مبدأ فرق داشته باشد');
    }
    setState(() => _saving = true);
    try {
      await ref.repo.upsertTxn(Txn(
        id: _id,
        kind: _kind,
        title: _title.text.trim(),
        amount: amount,
        categoryId: _kind == TxnKind.transfer ? null : _cat,
        accountId: _acc!,
        toAccountId: _kind == TxnKind.transfer ? _to : null,
        necessity: _kind == TxnKind.expense ? _nec : Necessity.essential,
        isFixed: _kind == TxnKind.expense && _fixed,
        note: _note.text.trim(),
        occurredAt: _dt,
        ignored: _ignored,
        approved: _approved,
        investment: _kind == TxnKind.expense && _investment,
        eventId: _eventId,
      ));
      ref.bump();
      if (mounted) context.pop();
    } catch (_) {
      if (mounted) {
        setState(() => _saving = false);
        _msg('ذخیره نشد. دوباره امتحان کن');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!_ready) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    final unit = ref.watch(settingsProvider).unit;
    final cats = _kind == TxnKind.transfer
        ? <Category>[]
        : ref.watch(categoriesProvider(_kind)).valueOrNull ?? [];

    DropdownButtonFormField<String> accDrop(
            String label, String? v, ValueChanged<String?> on) =>
        DropdownButtonFormField<String>(
          initialValue: v,
          decoration: InputDecoration(labelText: tr(context, label)),
          items: [
            for (final a in _accounts)
              DropdownMenuItem(value: a.id, child: AppText(a.name))
          ],
          onChanged: on,
        );

    return Scaffold(
      appBar: AppBar(
          title: AppText(widget.id == null ? 'تراکنش جدید' : 'ویرایش تراکنش')),
      body: ListView(padding: const EdgeInsets.all(24), children: [
        SegmentedButton<TxnKind>(
          showSelectedIcon: false,
          segments: [
            for (final k in TxnKind.values)
              ButtonSegment(value: k, label: AppText(k.label))
          ],
          selected: {_kind},
          onSelectionChanged: (s) => setState(() {
            _kind = s.first;
            _cat = null;
          }),
        ),
        const SizedBox(height: 20),
        TextField(
          controller: _amount,
          keyboardType: TextInputType.number,
          textDirection: TextDirection.ltr,
          inputFormatters: [ThousandsFormatter()],
          style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w700),
          decoration: InputDecoration(
              labelText: tr(context, 'مبلغ'),
              suffixText: tr(context, unitLabel(unit))),
        ),
        const SizedBox(height: 14),
        TextField(
            controller: _title,
            decoration:
                InputDecoration(labelText: tr(context, 'عنوان (اختیاری)'))),
        const SizedBox(height: 14),
        DropdownButtonFormField<String>(
            initialValue: _eventId,
            decoration: InputDecoration(
                labelText: tr(context, 'برای کدوم پروژه یا سفر؟')),
            items: [
              const DropdownMenuItem<String>(
                  value: null, child: AppText('بدون پروژه')),
              if (_eventId != null &&
                  !(ref.watch(plansProvider).valueOrNull ?? <FinancialPlan>[])
                      .any((p) => p.id == _eventId && p.type == 'event'))
                DropdownMenuItem(
                    value: _eventId, child: const AppText('پروژهٔ قبلی')),
              for (final p
                  in ref.watch(plansProvider).valueOrNull ?? <FinancialPlan>[])
                if (p.type == 'event')
                  DropdownMenuItem(value: p.id, child: AppText(p.title))
            ],
            onChanged: (v) => _eventId = v),
        const SizedBox(height: 14),
        if (_kind != TxnKind.transfer) ...[
          DropdownButtonFormField<String>(
            initialValue: cats.any((c) => c.id == _cat) ? _cat : null,
            isExpanded: true,
            decoration: InputDecoration(labelText: tr(context, 'دسته‌ها')),
            items: [
              for (final c in cats)
                DropdownMenuItem(
                    value: c.id, child: AppText('${c.emoji} ${c.name}'))
            ],
            onChanged: (value) => setState(() => _cat = value),
          ),
          const SizedBox(height: 14),
        ],
        accDrop(_kind == TxnKind.transfer ? 'از حساب' : 'حساب', _acc,
            (v) => setState(() => _acc = v)),
        if (_kind == TxnKind.transfer) ...[
          const SizedBox(height: 14),
          accDrop('به حساب', _to, (v) => setState(() => _to = v)),
        ],
        if (_kind == TxnKind.expense) ...[
          const SizedBox(height: 14),
          const AppText('اهمیت این خرج'),
          const SizedBox(height: 8),
          SegmentedButton<Necessity>(
            showSelectedIcon: false,
            segments: [
              for (final n in Necessity.values)
                ButtonSegment(
                    value: n,
                    label:
                        AppText(n.label, style: const TextStyle(fontSize: 12)))
            ],
            selected: {_nec},
            onSelectionChanged: (s) => setState(() => _nec = s.first),
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const AppText('خرج ثابت ماهانه'),
            value: _fixed,
            onChanged: (v) => setState(() => _fixed = v),
          ),
          SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const AppText('سرمایه‌گذاری'),
              value: _investment,
              onChanged: (v) => setState(() => _investment = v)),
        ],
        const SizedBox(height: 8),
        Row(children: [
          Expanded(
            child: OutlinedButton.icon(
              icon: const Icon(Icons.event),
              label: AppText(
                  displayDate(_dt, ref.watch(settingsProvider).gregorian)),
              onPressed: () async {
                final d = await showAppDatePicker(context, _dt,
                    gregorian: ref.read(settingsProvider).gregorian);
                if (d != null) {
                  setState(() => _dt =
                      DateTime(d.year, d.month, d.day, _dt.hour, _dt.minute));
                }
              },
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: OutlinedButton.icon(
              icon: const Icon(Icons.schedule),
              label: AppText(hm(_dt)),
              onPressed: () async {
                final t = await showTimePicker(
                    context: context, initialTime: TimeOfDay.fromDateTime(_dt));
                if (t != null) {
                  setState(() => _dt =
                      DateTime(_dt.year, _dt.month, _dt.day, t.hour, t.minute));
                }
              },
            ),
          ),
        ]),
        const SizedBox(height: 14),
        TextField(
            controller: _note,
            maxLines: 2,
            decoration: InputDecoration(labelText: tr(context, 'توضیحات'))),
        const SizedBox(height: 24),
        FilledButton(
            onPressed: _saving ? null : _save,
            child: AppText(_saving ? 'دارم ذخیره می‌کنم…' : 'ذخیره')),
      ]),
    );
  }
}

Future<void> _splitExpense(BuildContext context, WidgetRef ref, Txn txn) async {
  final categories = await ref.repo.categories(TxnKind.expense);
  final current = await ref.repo.splits(txn.id);
  final unit = ref.read(settingsProvider).unit;
  final controllers = {
    for (final c in categories)
      c.id: TextEditingController(
          text:
              current[c.id] == null ? '' : '${toDisplay(current[c.id]!, unit)}')
  };
  String? error;
  var busy = false;
  if (!context.mounted) return;
  await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (context) => OwnedControllers(
          controllers: controllers.values.toList(),
          child: StatefulBuilder(
              builder: (context, set) => SizedBox(
                  height: MediaQuery.sizeOf(context).height * .85,
                  child: Padding(
                      padding: EdgeInsets.fromLTRB(
                          24, 24, 24, MediaQuery.viewInsetsOf(context).bottom),
                      child: Column(children: [
                        AppText(
                            'تقسیم ${money(txn.amount, unit)} ${unitLabel(unit)}',
                            style: Theme.of(context).textTheme.titleLarge),
                        const SizedBox(height: 16),
                        Expanded(
                            child: ListView(children: [
                          for (final c in categories)
                            Padding(
                                padding: const EdgeInsets.only(bottom: 12),
                                child: TextField(
                                    controller: controllers[c.id],
                                    keyboardType: TextInputType.number,
                                    inputFormatters: [ThousandsFormatter()],
                                    decoration: InputDecoration(
                                        labelText: tr(context, c.name)),
                                    onChanged: (_) => set(() {})))
                        ])),
                        AppText(
                            'باقی‌مونده ${money(txn.amount - controllers.values.fold<int>(0, (a, c) => a + fromDisplay(parseAmount(c.text), unit)), unit)} ${unitLabel(unit)}'),
                        if (error != null)
                          AppText(error!,
                              style:
                                  const TextStyle(color: BColors.expenseText)),
                        FilledButton(
                            onPressed: busy
                                ? null
                                : () async {
                                    set(() => busy = true);
                                    try {
                                      final parts = {
                                        for (final c in categories)
                                          if (parseAmount(
                                                  controllers[c.id]!.text) >
                                              0)
                                            c.id: fromDisplay(
                                                parseAmount(
                                                    controllers[c.id]!.text),
                                                unit)
                                      };
                                      await ref.repo.splitTxn(txn, parts);
                                      ref.bump();
                                      if (context.mounted) {
                                        Navigator.pop(context);
                                      }
                                    } catch (_) {
                                      set(() {
                                        busy = false;
                                        error =
                                            'حداقل دو دسته انتخاب کن. جمعش باید با مبلغ تراکنش یکی باشه';
                                      });
                                    }
                                  },
                            child: const AppText('تقسیم کن')),
                        TextButton(
                            onPressed: () async {
                              await ref.repo.db.delete('transaction_splits',
                                  where: 'txn_id=?', whereArgs: [txn.id]);
                              ref.bump();
                              if (context.mounted) Navigator.pop(context);
                            },
                            child: const AppText('تقسیم‌بندی رو بردار')),
                      ]))))));
}
