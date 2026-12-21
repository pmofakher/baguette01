import '../core/localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/security.dart';
import '../core/widgets.dart';
import '../services/google_backup.dart';
import '../state/providers.dart';

class CloudPage extends ConsumerStatefulWidget {
  const CloudPage({super.key});
  @override
  ConsumerState<CloudPage> createState() => _CloudPageState();
}

class _CloudPageState extends ConsumerState<CloudPage> {
  final _clientId = TextEditingController();
  final _sheetId = TextEditingController();
  String _status =
      'برای اتصال، OAuth اندروید و وب باید در Google Cloud تنظیم شده باشه';
  bool _busy = false;
  bool _automatic = false;
  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final service = ref.read(googleBackupProvider);
    _clientId.text =
        await AppSecurity.storage.read(key: 'google-web-client-id') ?? '';
    _sheetId.text =
        await AppSecurity.storage.read(key: service.key('sheet')) ?? '';
    final automatic =
        await AppSecurity.storage.read(key: service.key('auto-password')) !=
            null;
    if (mounted) setState(() => _automatic = automatic);
  }

  @override
  void dispose() {
    _clientId.dispose();
    _sheetId.dispose();
    super.dispose();
  }

  Future<void> _run(Future<String> Function() work) async {
    setState(() {
      _busy = true;
      _status = 'یه لحظه…';
    });
    try {
      final status = await work();
      if (mounted) setState(() => _status = status);
    } catch (e) {
      if (mounted) {
        setState(() => _status =
            'انجام نشد. اتصال، تنظیم OAuth و رمز پشتیبان رو بررسی کن. $e');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<String?> _password({bool confirm = false}) =>
      askSecret(context, title: 'رمز پشتیبان گوگل', confirm: confirm);
  @override
  Widget build(BuildContext context) {
    final service = ref.watch(googleBackupProvider);
    final syncError = ref.watch(cloudSyncStatusProvider);
    return Scaffold(
        appBar: AppBar(title: const AppText('گوگل و پشتیبان')),
        body: ListView(padding: const EdgeInsets.all(24), children: [
          SectionCard(
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                AppText('وصل شدن به گوگل',
                    style: Theme.of(context).textTheme.titleLarge),
                const SizedBox(height: 12),
                const AppText(
                    'Google Drive API و Google Sheets API رو فعال کن. کلاینت اندروید باید با نام com.camros.baguette و SHA-1 نسخهٔ نصب‌شده ثبت بشه.'),
                const SizedBox(height: 12),
                TextField(
                    controller: _clientId,
                    textDirection: TextDirection.ltr,
                    decoration: const InputDecoration(
                        labelText: 'Web OAuth client ID',
                        hintText: '…apps.googleusercontent.com')),
                const SizedBox(height: 16),
                FilledButton(
                    onPressed: _busy
                        ? null
                        : () => _run(() async {
                              final id = _clientId.text.trim();
                              if (!id.endsWith('.apps.googleusercontent.com')) {
                                return 'شناسهٔ کلاینت معتبر رو وارد کن';
                              }
                              await AppSecurity.storage.write(
                                  key: 'google-web-client-id', value: id);
                              final email = await service.connect();
                              return email == null
                                  ? 'ورود لغو شد'
                                  : 'وصل شدی به $email';
                            }),
                    child: const AppText('اتصال به گوگل')),
              ])),
          const SizedBox(height: 20),
          SectionCard(
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                AppText('پشتیبان رمزگذاری‌شده در Drive',
                    style: Theme.of(context).textTheme.titleMedium),
                const SizedBox(height: 12),
                const AppText(
                    'هر پروفایل پشتیبان خودش رو داره. رمز پشتیبان رو نگه دار تا روی گوشی دیگه هم بتونی بازیابیش کنی.'),
                const SizedBox(height: 16),
                FilledButton.icon(
                    icon: const Icon(Icons.cloud_upload_outlined),
                    label: const AppText('الان پشتیبان بگیر'),
                    onPressed: _busy
                        ? null
                        : () async {
                            final password = await _password(confirm: true);
                            if (password == null) return;
                            await _run(() async {
                              await service.backup(password);
                              return 'پشتیبان رمزگذاری‌شده در Drive ذخیره شد';
                            });
                          }),
                OutlinedButton.icon(
                    icon: const Icon(Icons.cloud_download_outlined),
                    label: const AppText('آخرین نسخه رو از Drive برگردون'),
                    onPressed: _busy
                        ? null
                        : () async {
                            if (!await confirm(context,
                                'داده‌های این پروفایل با آخرین پشتیبان Drive جایگزین بشه؟')) {
                              return;
                            }
                            if (!context.mounted) return;
                            final password = await _password();
                            if (password == null) return;
                            await _run(() async {
                              await service.restore(password);
                              await ref
                                  .read(settingsProvider.notifier)
                                  .update(await ref.repo.loadSettings());
                              ref.bump();
                              return 'داده‌ها بازیابی شدن';
                            });
                          }),
                SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const AppText('وقتی برنامه بازه، با Drive سینک باش'),
                    subtitle: const AppText(
                        'رمز پشتیبان در فضای امن گوشی نگه‌داری می‌شه. تغییر هم‌زمان دو نسخه، نیاز به انتخاب خودت داره.'),
                    value: _automatic,
                    onChanged: _busy
                        ? null
                        : (enabled) async {
                            if (!enabled) {
                              await AppSecurity.storage
                                  .delete(key: service.key('auto-password'));
                              setState(() => _automatic = false);
                              return;
                            }
                            final password = await _password(confirm: true);
                            if (password == null) return;
                            await _run(() async {
                              final remote = await service.latest();
                              final known = await AppSecurity.storage
                                  .read(key: service.key('remote'));
                              if (remote != null && remote.id != known) {
                                return 'یه نسخهٔ دیگه روی Drive هست. اول انتخاب کن پشتیبان محلی جدید بگیری یا نسخهٔ Drive رو برگردونی';
                              }
                              await service.backup(password);
                              await AppSecurity.storage.write(
                                  key: service.key('auto-password'),
                                  value: password);
                              if (mounted) setState(() => _automatic = true);
                              ref.bump();
                              return 'سینک خودکار فعال شد';
                            });
                          }),
              ])),
          const SizedBox(height: 20),
          SectionCard(
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                AppText('شیت قابل ویرایش',
                    style: Theme.of(context).textTheme.titleMedium),
                const SizedBox(height: 12),
                const AppText(
                    'برای ویرایش مستقیم، داده‌های شیت خوانا ذخیره می‌شن. نام ستون‌ها و شناسه‌ها رو حفظ کن. متن‌ها در خروجی داخل گیومه‌اند و تاریخ‌ها زمان یونیکس به میلی‌ثانیه‌ان.'),
                const SizedBox(height: 16),
                OutlinedButton(
                    onPressed: _busy
                        ? null
                        : () async {
                            if (!await confirm(context,
                                'اطلاعات مالی این پروفایل به‌صورت خوانا در Google Sheets ذخیره بشه؟')) {
                              return;
                            }
                            await _run(() async {
                              final id = await service.exportSheet();
                              _sheetId.text = id;
                              await Clipboard.setData(ClipboardData(
                                  text:
                                      'https://docs.google.com/spreadsheets/d/$id'));
                              return 'شیت ساخته شد و لینکش کپی شد';
                            });
                          },
                    child: const AppText('شیت جدید بساز')),
                const SizedBox(height: 12),
                TextField(
                    controller: _sheetId,
                    textDirection: TextDirection.ltr,
                    decoration:
                        InputDecoration(labelText: tr(context, 'شناسهٔ شیت'))),
                OutlinedButton(
                    onPressed: _busy
                        ? null
                        : () async {
                            if (!await confirm(context,
                                'داده‌های محلی با داده‌های شیت جایگزین بشه؟ قبلش یه پشتیبان نگه دار.')) {
                              return;
                            }
                            await _run(() async {
                              await service.importSheet(_sheetId.text.trim());
                              ref.bump();
                              return 'تغییرات شیت وارد شدن';
                            });
                          },
                    child: const AppText('تغییرات شیت رو وارد کن')),
              ])),
          const SizedBox(height: 20),
          AppText(_status, style: Theme.of(context).textTheme.bodyMedium),
          if (syncError != null) AppText(syncError),
          TextButton(
              onPressed: _busy
                  ? null
                  : () => _run(() async {
                        await service.disconnect();
                        setState(() => _automatic = false);
                        return 'از گوگل جدا شدی';
                      }),
              child: const AppText('قطع اتصال')),
        ]));
  }
}
