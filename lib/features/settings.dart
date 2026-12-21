import '../core/localization.dart';
import '../core/owned_controllers.dart';
import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:uuid/uuid.dart';
import 'package:go_router/go_router.dart';

import '../core/format.dart';
import '../core/theme.dart';
import '../core/widgets.dart';
import '../core/security.dart';
import '../services/reminders.dart';
import '../data/models.dart';
import '../state/providers.dart';

class SettingsPage extends ConsumerWidget {
  const SettingsPage({super.key});

  void _msg(BuildContext c, String s) =>
      ScaffoldMessenger.of(c).showSnackBar(SnackBar(content: AppText(s)));

  Future<void> _export(BuildContext context, WidgetRef ref) async {
    final password =
        await askSecret(context, title: 'رمز فایل پشتیبان', confirm: true);
    if (password == null) return;
    final data = await ref.repo.exportAll();
    final dir = await getTemporaryDirectory();
    final f = File(
        '${dir.path}/baguette-backup-${DateTime.now().millisecondsSinceEpoch}.json');
    await f.writeAsString(
        await AppSecurity.encryptBackup(jsonEncode(data), password));
    await Share.shareXFiles([XFile(f.path)], text: 'پشتیبان باگت');
  }

  Future<void> _import(BuildContext context, WidgetRef ref) async {
    final res = await FilePicker.platform.pickFiles(type: FileType.any);
    final path = res?.files.single.path;
    if (path == null) return;
    if (!context.mounted) return;
    if (!await confirm(
        context, 'همه اطلاعات فعلی با فایل پشتیبان جایگزین می‌شود. مطمئنی؟')) {
      return;
    }
    try {
      var data =
          jsonDecode(await File(path).readAsString()) as Map<String, dynamic>;
      if (data['app'] == 'baguette-encrypted') {
        if (!context.mounted) return;
        final password = await askSecret(context, title: 'رمز فایل پشتیبان');
        if (password == null) return;
        data = jsonDecode(await AppSecurity.decryptBackup(data, password))
            as Map<String, dynamic>;
      }
      await ref.repo.importAll(data);
      await ref
          .read(settingsProvider.notifier)
          .update(await ref.repo.loadSettings());
      ref.bump();
      if (context.mounted) _msg(context, 'اطلاعات بازیابی شد');
    } catch (_) {
      if (context.mounted) _msg(context, 'فایل پشتیبان معتبر نیست');
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(settingsProvider);
    final n = ref.read(settingsProvider.notifier);
    final accounts = ref.watch(accountsProvider).valueOrNull ?? [];
    final bal = ref.watch(balancesProvider).valueOrNull ?? {};

    return Scaffold(
      appBar: AppBar(title: const AppText('تنظیمات')),
      body: ListView(padding: const EdgeInsets.all(24), children: [
        DropdownButtonFormField<String>(
          initialValue: s.language,
          decoration:
              InputDecoration(labelText: tr(context, 'زبان / Language')),
          items: const [
            DropdownMenuItem(value: 'fa', child: AppText('فارسی')),
            DropdownMenuItem(value: 'en', child: AppText('English'))
          ],
          onChanged: (value) async {
            if (value == null) return;
            await n.update(ref
                .read(settingsProvider)
                .copyWith(language: value, gregorian: value == 'en'));
            ref.read(monthProvider.notifier).state =
                calendarAnchor(s.startDay, gregorian: value == 'en');
          },
        ),
        ListTile(
            leading: const Icon(Icons.cloud_outlined),
            title: const AppText('گوگل، Drive و شیت'),
            subtitle: const AppText('پشتیبان رمزگذاری‌شده و شیت قابل ویرایش'),
            onTap: () => context.push('/cloud')),
        ListTile(
            leading: const Icon(Icons.switch_account_outlined),
            title: const AppText('پروفایل‌های مالی'),
            subtitle: const AppText('برای خودت، خانواده یا کارت حساب جدا بساز'),
            onTap: () => _profiles(context, ref)),
        ListTile(
            leading: const Icon(Icons.notifications_outlined),
            title: const AppText('اعلان‌ها و یادآوری دقیق'),
            subtitle: const AppText('مجوز اعلان و یادآوری در ساعت تعیین‌شده'),
            onTap: () async {
              final granted = await Reminders.permissions();
              ref.bump();
              if (context.mounted) {
                _msg(
                    context,
                    granted
                        ? 'اعلان‌ها فعالن. مجوز ساعت دقیق رو هم در تنظیمات گوشی بررسی کن'
                        : 'مجوز اعلان رو از تنظیمات گوشی بده');
              }
            }),
        TextFormField(
          initialValue: s.name,
          decoration: InputDecoration(labelText: tr(context, 'اسم')),
          onChanged: (v) => n.update(s.copyWith(name: v.trim())),
        ),
        const SizedBox(height: 20),
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.lock_outline),
          title: const AppText('قفل برنامه'),
          subtitle: const AppText('رمز ۴ رقمی رو فعال یا غیرفعال کن'),
          onTap: () async {
            if (await AppSecurity.enabled()) {
              if (!context.mounted) return;
              final current = await askSecret(context,
                  title: 'رمز فعلیت رو بزن', pin: true);
              if (current == null || !await AppSecurity.verify(current)) return;
              await AppSecurity.disable();
              if (context.mounted) _msg(context, 'قفل غیرفعال شد');
            } else {
              if (!context.mounted) return;
              final pin = await askSecret(context,
                  title: 'رمز جدید', pin: true, confirm: true);
              if (pin == null) return;
              await AppSecurity.setPin(pin);
              if (context.mounted) _msg(context, 'قفل فعال شد');
            }
          },
        ),
        SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const AppText('نمایش تاریخ میلادی'),
            subtitle: const AppText('ماه مالی همچنان بر اساس تقویم شمسیه'),
            value: s.gregorian,
            onChanged: (v) => n.update(s.copyWith(gregorian: v))),
        const AppText('واحد پول'),
        const SizedBox(height: 8),
        SegmentedButton<Unit>(
          showSelectedIcon: false,
          segments: const [
            ButtonSegment(value: Unit.toman, label: AppText('تومان')),
            ButtonSegment(value: Unit.rial, label: AppText('ریال')),
          ],
          selected: {s.unit},
          onSelectionChanged: (v) => n.update(s.copyWith(unit: v.first)),
        ),
        const SizedBox(height: 20),
        DropdownButtonFormField<int>(
          initialValue: s.startDay,
          decoration:
              InputDecoration(labelText: tr(context, 'روز شروع ماه مالی')),
          items: [
            for (var d = 1; d <= 31; d++)
              DropdownMenuItem(value: d, child: AppText('$d'))
          ],
          onChanged: (v) {
            if (v == null) return;
            n.update(s.copyWith(startDay: v));
            ref.read(monthProvider.notifier).state =
                calendarAnchor(v, gregorian: s.language == 'en');
          },
        ),
        const SizedBox(height: 20),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const AppText('همگام‌سازی خودکار پیامک‌ها'),
          subtitle: const AppText(
            'خواندن خودکار پیامک‌های بانکی و ثبت تراکنش‌ها با تاریخ دقیق',
            style: TextStyle(fontSize: 12, color: BColors.primary),
          ),
          value: s.autoSmsSync,
          onChanged: (v) async {
            if (v) {
              final result = await ref
                  .read(smsSyncServiceProvider)
                  .sync(requestPermission: true);
              if (!context.mounted) return;
              if (!result.success) {
                _msg(context, result.message ?? 'خطا در دریافت پیامک‌ها');
                return;
              }
              ref.bump();
            }
            await n.update(ref.read(settingsProvider).copyWith(autoSmsSync: v));
          },
        ),
        const SizedBox(height: 20),
        Row(children: [
          const Expanded(
              child: AppText('حساب‌ها',
                  style: TextStyle(fontWeight: FontWeight.w700))),
          TextButton.icon(
              onPressed: () => _accountSheet(context, ref),
              icon: const Icon(Icons.add),
              label: const AppText('افزودن')),
        ]),
        for (final a in accounts)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Material(
              color: BColors.tertiary,
              borderRadius: BorderRadius.circular(14),
              child: ListTile(
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14)),
                title: AppText(a.name),
                trailing: MoneyText(bal[a.id] ?? 0, s.unit, size: 14),
                onTap: () => _accountSheet(context, ref, existing: a),
              ),
            ),
          ),
        const SizedBox(height: 28),
        const AppText('پشتیبان‌گیری',
            style: TextStyle(fontWeight: FontWeight.w700)),
        const SizedBox(height: 8),
        FilledButton.icon(
          onPressed: () => _export(context, ref),
          icon: const Icon(Icons.upload),
          label: const AppText('پشتیبان رمزگذاری‌شده'),
        ),
        const SizedBox(height: 10),
        OutlinedButton.icon(
          style:
              OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(52)),
          onPressed: () => _import(context, ref),
          icon: const Icon(Icons.download),
          label: const AppText('بازیابی از فایل'),
        ),
        const SizedBox(height: 28),
        const Center(
          child: AppText('powered by camros',
              style: TextStyle(fontSize: 12, color: BColors.secondary)),
        ),
      ]),
    );
  }
}

Future<void> _profiles(BuildContext context, WidgetRef ref) async {
  final raw = await AppSecurity.storage.read(key: 'profiles');
  final profiles = raw == null
      ? <String, String>{'default': 'حساب شخصی'}
      : Map<String, String>.from(jsonDecode(raw) as Map);
  final name = TextEditingController();
  if (!context.mounted) {
    name.dispose();
    return;
  }
  final selected = await showDialog<String>(
      context: context,
      builder: (context) => OwnedControllers(
          controllers: [name],
          child: AlertDialog(
              title: const AppText('کدوم حساب؟'),
              content: SizedBox(
                  width: 350,
                  child: SingleChildScrollView(
                      child: Column(mainAxisSize: MainAxisSize.min, children: [
                    for (final entry in profiles.entries)
                      ListTile(
                          title: AppText(entry.value),
                          selected:
                              entry.key == ref.read(activeProfileProvider),
                          onTap: () => Navigator.pop(context, entry.key)),
                    const Divider(),
                    TextField(
                        controller: name,
                        decoration: InputDecoration(
                            labelText: tr(context, 'اسم حساب جدید'))),
                  ]))),
              actions: [
                TextButton(
                    onPressed: () async {
                      if (name.text.trim().isEmpty) return;
                      final id = const Uuid().v4();
                      profiles[id] = name.text.trim();
                      await AppSecurity.storage
                          .write(key: 'profiles', value: jsonEncode(profiles));
                      if (context.mounted) Navigator.pop(context, id);
                    },
                    child: const AppText('حساب بساز'))
              ])));

  if (selected != null && context.mounted) {
    await ref.read(switchProfileProvider)(selected);
  }
}

Future<void> _accountSheet(BuildContext context, WidgetRef ref,
    {Account? existing}) {
  final unit = ref.read(settingsProvider).unit;
  final name = TextEditingController(text: existing?.name ?? '');
  var kind = existing?.kind ?? 'bank';
  final bank = TextEditingController(text: existing?.bank ?? '');
  final cardSuffix = TextEditingController(text: existing?.cardSuffix ?? '');
  final init = TextEditingController(
      text: existing == null || existing.initialBalance == 0
          ? ''
          : groupDigits(toDisplay(existing.initialBalance, unit)));
  return showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) => Padding(
              padding: EdgeInsets.fromLTRB(
                  24, 24, 24, MediaQuery.of(ctx).viewInsets.bottom + 24),
              child: SingleChildScrollView(
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                AppText(existing == null ? 'حساب جدید' : 'ویرایش حساب',
                    style: const TextStyle(
                        fontSize: 18, fontWeight: FontWeight.w700)),
                const SizedBox(height: 14),
                DropdownButtonFormField<String>(
                    initialValue: kind,
                    decoration:
                        InputDecoration(labelText: tr(context, 'نوع حساب')),
                    items: const [
                      DropdownMenuItem(value: 'bank', child: AppText('بانک')),
                      DropdownMenuItem(value: 'card', child: AppText('کارت')),
                      DropdownMenuItem(value: 'cash', child: AppText('پول نقد'))
                    ],
                    onChanged: (v) => set(() => kind = v!)),
                const SizedBox(height: 12),
                TextField(
                    controller: name,
                    decoration: InputDecoration(
                        hintText: tr(context, 'نام حساب (مثلاً کارت اصلی)'))),
                const SizedBox(height: 10),
                TextField(
                  controller: init,
                  keyboardType: TextInputType.number,
                  textDirection: TextDirection.ltr,
                  inputFormatters: [ThousandsFormatter()],
                  decoration: InputDecoration(
                      hintText: tr(context, 'موجودی اولیه'),
                      suffixText: tr(context, unitLabel(unit))),
                ),
                const SizedBox(height: 10),
                Row(children: [
                  Expanded(
                    child: TextField(
                      controller: bank,
                      decoration: InputDecoration(
                          hintText: tr(context, 'نام بانک (مثلاً ملت)')),
                    ),
                  ),
                  const SizedBox(width: 10),
                  SizedBox(
                    width: 120,
                    child: TextField(
                      controller: cardSuffix,
                      keyboardType: TextInputType.number,
                      maxLength: 4,
                      decoration: InputDecoration(
                        hintText: tr(context, '۴ رقم کارت'),
                        counterText: '',
                      ),
                    ),
                  ),
                ]),
                const SizedBox(height: 16),
                Row(children: [
                  if (existing != null)
                    IconButton(
                      onPressed: () async {
                        if (await confirm(ctx, 'این حساب حذف شود؟')) {
                          await ref.repo.deleteAccount(existing.id);
                          ref.bump();
                          if (ctx.mounted) Navigator.pop(ctx);
                        }
                      },
                      icon: const Icon(Icons.delete_outline,
                          color: BColors.expenseText),
                    ),
                  Expanded(
                    child: FilledButton(
                      onPressed: () async {
                        if (name.text.trim().isEmpty) return;
                        if (cardSuffix.text.isNotEmpty &&
                            !RegExp(r'^[0-9۰-۹٠-٩]{4}$')
                                .hasMatch(cardSuffix.text)) {
                          ScaffoldMessenger.of(ctx).showSnackBar(const SnackBar(
                              content:
                                  AppText('۴ رقم آخر کارت رو درست وارد کن')));
                          return;
                        }
                        await ref.repo.upsertAccount(Account(
                          id: existing?.id ?? const Uuid().v4(),
                          name: name.text.trim(),
                          kind: kind,
                          bank: bank.text.trim(),
                          cardSuffix: cardSuffix.text.isEmpty
                              ? ''
                              : '${parseAmount(cardSuffix.text)}'
                                  .padLeft(4, '0'),
                          initialBalance:
                              fromDisplay(parseAmount(init.text), unit),
                        ));
                        ref.bump();
                        if (ctx.mounted) Navigator.pop(ctx);
                      },
                      child: const AppText('ذخیره'),
                    ),
                  ),
                ]),
              ])),
            )),
  );
}
