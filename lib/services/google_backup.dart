import 'dart:convert';
import 'package:cryptography/cryptography.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:googleapis/drive/v3.dart' as drive;
import 'package:googleapis/sheets/v4.dart' as sheets;
import 'package:http/http.dart' as http;
import '../core/security.dart';
import '../data/repo.dart';
import '../state/providers.dart';

final googleBackupProvider = Provider<GoogleBackup>((ref) =>
    GoogleBackup(ref.watch(repoProvider), ref.watch(activeProfileProvider)));
final cloudSyncStatusProvider = StateProvider<String?>((ref) => null);

class _GoogleClient extends http.BaseClient {
  final Map<String, String> headers;
  final http.Client _client = http.Client();
  _GoogleClient(this.headers);
  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) {
    request.headers.addAll(headers);
    return _client.send(request);
  }

  @override
  void close() {
    _client.close();
    super.close();
  }
}

class GoogleBackup {
  final Repo repo;
  final String profile;
  bool _syncing = false;
  GoogleSignIn? _google;
  String? _clientId;
  GoogleBackup(this.repo, this.profile);
  String key(String name) => 'google-$profile-$name';

  Future<GoogleSignIn> _signIn() async {
    final id = await AppSecurity.storage.read(key: 'google-web-client-id');
    if (id == null || !id.endsWith('.apps.googleusercontent.com')) {
      throw const FormatException('اول OAuth گوگل رو برای باگت تنظیم کن');
    }
    if (_google != null && id == _clientId) return _google!;
    _clientId = id;
    _google = GoogleSignIn(serverClientId: id, scopes: [
      drive.DriveApi.driveAppdataScope,
      sheets.SheetsApi.spreadsheetsScope
    ]);
    return _google!;
  }

  Future<String?> connect() async => (await (await _signIn()).signIn())?.email;
  Future<void> disconnect() async {
    await AppSecurity.storage.delete(key: key('auto-password'));
    await (await _signIn()).signOut();
  }

  Future<T> _withClient<T>(Future<T> Function(_GoogleClient) action) async {
    final signIn = await _signIn();
    final account = signIn.currentUser ?? await signIn.signInSilently();
    if (account == null) throw const FormatException('اول به حساب گوگل وصل شو');
    final client = _GoogleClient(await account.authHeaders);
    try {
      return await action(client);
    } finally {
      client.close();
    }
  }

  Future<String> digest() async {
    final export = await repo.exportAll();
    // Notification markers and device settings do not belong in conflict detection.
    final tables = Map<String, dynamic>.from(export['tables'] as Map);
    const preferenceKeys = {
      'name',
      'unit',
      'start_day',
      'onboarded',
      'auto_sms_sync',
      'gregorian'
    };
    tables['settings'] = (tables['settings'] as List)
        .where((row) => preferenceKeys.contains((row as Map)['key']))
        .toList();
    final ordered = <String, dynamic>{};
    for (final name in (tables.keys.toList()..sort())) {
      final rows = (tables[name] as List).map((row) {
        final map = Map<String, dynamic>.from(row as Map);
        return {for (final k in (map.keys.toList()..sort())) k: map[k]};
      }).toList()
        ..sort((a, b) => jsonEncode(a).compareTo(jsonEncode(b)));
      ordered[name] = rows;
    }
    return base64Encode(
        (await Sha256().hash(utf8.encode(jsonEncode(ordered)))).bytes);
  }

  Future<drive.File?> latest() => _withClient((client) async {
        final files = await drive.DriveApi(client).files.list(
            spaces: 'appDataFolder',
            q: "trashed=false and appProperties has { key='profile' and value='$profile' }",
            orderBy: 'createdTime desc',
            pageSize: 1,
            $fields: 'files(id,name,createdTime)');
        return files.files?.firstOrNull;
      });

  Future<void> backup(String password) async {
    final before = await digest();
    final payload = await repo.exportAll();
    final encrypted = utf8
        .encode(await AppSecurity.encryptBackup(jsonEncode(payload), password));
    final file = await _withClient((client) => drive.DriveApi(client)
        .files
        .create(
            drive.File(
                name:
                    'baguette-${DateTime.now().toUtc().toIso8601String()}.bgt',
                parents: ['appDataFolder'],
                appProperties: {'profile': profile}),
            uploadMedia: drive.Media(Stream.value(encrypted), encrypted.length,
                contentType: 'application/json'),
            $fields: 'id'));
    await AppSecurity.storage.write(key: key('digest'), value: before);
    await AppSecurity.storage.write(key: key('remote'), value: file.id);
  }

  Future<void> restore(String password,
      {String? id, String? expectedLocalDigest}) async {
    final fileId = id ?? (await latest())?.id;
    if (fileId == null) {
      throw const FormatException('برای این پروفایل پشتیبانی پیدا نشد');
    }
    final encrypted = await _withClient((client) async {
      final media = await drive.DriveApi(client).files.get(fileId,
          downloadOptions: drive.DownloadOptions.fullMedia) as drive.Media;
      return utf8.decode(await media.stream
          .fold<List<int>>([], (bytes, part) => bytes..addAll(part)));
    });
    final data = jsonDecode(await AppSecurity.decryptBackup(
            Map<String, dynamic>.from(jsonDecode(encrypted) as Map), password))
        as Map<String, dynamic>;
    if (expectedLocalDigest != null && await digest() != expectedLocalDigest) {
      throw const FormatException(
          'داده‌های محلی حین دریافت تغییر کردن. دوباره سینک کن');
    }
    await repo.importAll(data);
    await AppSecurity.storage.write(key: key('digest'), value: await digest());
    await AppSecurity.storage.write(key: key('remote'), value: fileId);
  }

  Future<bool> sync() async {
    if (_syncing) return false;
    final password = await AppSecurity.storage.read(key: key('auto-password'));
    if (password == null) return false;
    _syncing = true;
    try {
      final local = await digest();
      final previous = await AppSecurity.storage.read(key: key('digest'));
      final remoteId = await AppSecurity.storage.read(key: key('remote'));
      final remote = await latest();
      final remoteChanged = remote != null && remote.id != remoteId;
      final localChanged = local != previous;
      if (remoteChanged && localChanged) {
        throw const FormatException(
            'هر دو نسخه تغییر کردن. از بخش گوگل، نسخه‌ای که می‌خوای رو انتخاب کن');
      }
      if (remoteChanged) {
        await restore(password, id: remote.id, expectedLocalDigest: local);
        return true;
      }
      if (localChanged) await backup(password);
      return false;
    } finally {
      _syncing = false;
    }
  }

  Future<String> exportSheet() => _withClient((client) async {
        final api = sheets.SheetsApi(client);
        final data = await repo.exportAll();
        final tables = Map<String, dynamic>.from(data['tables'] as Map);
        tables.remove('settings');
        final book = await api.spreadsheets.create(sheets.Spreadsheet(
            properties:
                sheets.SpreadsheetProperties(title: 'باگت · اطلاعات مالی'),
            sheets: [
              for (final name in tables.keys)
                sheets.Sheet(properties: sheets.SheetProperties(title: name))
            ]));
        final ranges = <sheets.ValueRange>[];
        for (final entry in tables.entries) {
          final columns =
              (await repo.db.rawQuery('PRAGMA table_info(${entry.key})'))
                  .map((r) => r['name'] as String)
                  .toList();
          ranges.add(sheets.ValueRange(range: "'${entry.key}'!A1", values: [
            columns,
            for (final row in entry.value as List)
              [for (final column in columns) jsonEncode((row as Map)[column])]
          ]));
        }
        await api.spreadsheets.values.batchUpdate(
            sheets.BatchUpdateValuesRequest(
                valueInputOption: 'RAW', data: ranges),
            book.spreadsheetId!);
        await AppSecurity.storage
            .write(key: key('sheet'), value: book.spreadsheetId);
        return book.spreadsheetId!;
      });

  Future<void> importSheet(String id) => _withClient((client) async {
        if (!RegExp(r'^[a-zA-Z0-9_-]+$').hasMatch(id)) {
          throw const FormatException('شناسهٔ شیت معتبر نیست');
        }
        final api = sheets.SheetsApi(client);
        final current = await repo.exportAll();
        final names = Map<String, dynamic>.from(current['tables'] as Map)
            .keys
            .where((n) => n != 'settings');
        final tables = <String, dynamic>{};
        for (final name in names) {
          final range = await api.spreadsheets.values.get(id, "'$name'!A:AZ");
          final values = range.values ?? [];
          if (values.isEmpty) throw FormatException('جدول $name در شیت نیست');
          final headers = values.first.map((c) => c.toString()).toList();
          if (headers.toSet().length != headers.length) {
            throw const FormatException('ستون تکراری در شیت');
          }
          tables[name] = [
            for (final row in values.skip(1))
              if (row.any((c) => c.toString().isNotEmpty))
                {
                  for (var i = 0; i < headers.length; i++)
                    headers[i]: i >= row.length || row[i].toString().isEmpty
                        ? null
                        : _cell(row[i]),
                }
          ];
        }
        await repo
            .importAll({'app': 'baguette', 'version': 2, 'tables': tables});
      });
  Object? _cell(Object? value) {
    if (value is! String) return value;
    try {
      return jsonDecode(value);
    } catch (_) {
      return value;
    }
  }
}
