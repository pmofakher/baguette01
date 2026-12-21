import 'dart:io';

import 'sms_inbox.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:uuid/uuid.dart';

import '../core/bank_parser.dart';
import '../data/models.dart';
import '../data/repo.dart';

class SmsSyncResult {
  final bool success;
  final int importedCount;
  final String? message;
  final bool permissionDenied;
  final bool accountsChanged;

  const SmsSyncResult({
    required this.success,
    required this.importedCount,
    this.message,
    this.permissionDenied = false,
    this.accountsChanged = false,
  });
}

/// A recognized transaction establishes an account. OTPs and advertising do not.
Future<bool> discoverSmsAccounts(Repo repo, List<InboxMessage> messages) async {
  var changed = false;
  final accounts = await repo.accounts();
  final archived = await repo.db.query('accounts', where: 'deleted=1');
  final recognized = <ParsedBankSms>[];
  for (final message in messages) {
    final sms = BankSmsParser.parse(
        id: '${message.id}',
        body: message.body,
        sender: message.address,
        date: message.date);
    if (sms == null || sms.bankName == 'بانک') continue;
    recognized.add(sms);
    final bank = sms.bankName.replaceAll('بانک', '').trim();
    final suffix = sms.cardSuffix ?? '';
    final sameBank = accounts
        .where((a) =>
            a.kind != 'cash' &&
            (a.bank.replaceAll('بانک', '').trim() == bank ||
                a.name.contains(bank)))
        .toList();
    if (sameBank.any((a) => suffix.isEmpty || a.cardSuffix == suffix)) continue;
    final unspecified = sameBank.where((a) => a.cardSuffix.isEmpty).toList();
    if (unspecified.length == 1) {
      final account = unspecified.single;
      final updated = account.copyWith(bank: sms.bankName, cardSuffix: suffix);
      await repo.upsertAccount(updated);
      changed = true;
      accounts[accounts.indexOf(account)] = updated;
      continue;
    }
    if (archived.any((a) =>
        a['bank'] == sms.bankName && (a['card_suffix'] ?? '') == suffix)) {
      continue;
    }
    final account = Account(
        id: const Uuid().v4(),
        name: '${sms.bankName}${suffix.isEmpty ? '' : ' · $suffix'}',
        bank: sms.bankName,
        cardSuffix: suffix);
    await repo.upsertAccount(account);
    changed = true;
    accounts.add(account);
  }
  final counts = <String, int>{};
  for (final sms in recognized) {
    final account = SmsSyncService.matchAccount(sms, accounts);
    if (account != null) {
      counts.update(account.id, (value) => value + 1, ifAbsent: () => 1);
    }
  }
  final saved = await repo.db
      .rawQuery("SELECT key,value FROM settings WHERE key LIKE 'sms-count-%'");
  final countsChanged = saved.length != counts.length ||
      saved.any((row) =>
          '${counts[(row['key'] as String).substring(10)]}' != row['value']);
  if (countsChanged) {
    await repo.db.transaction((tx) async {
      await tx.rawDelete("DELETE FROM settings WHERE key LIKE 'sms-count-%'");
      for (final entry in counts.entries) {
        await tx.insert('settings',
            {'key': 'sms-count-${entry.key}', 'value': '${entry.value}'});
      }
    });
  }
  return changed || countsChanged;
}

class SmsSyncService {
  final Repo repo;
  final SmsInbox _inbox = SmsInbox();
  static const _uuid = Uuid();
  bool _syncing = false;

  SmsSyncService(this.repo);

  /// بررسی و اجرای همگام‌سازی خودکار یا دستی پیامک‌ها
  Future<SmsSyncResult> sync({bool requestPermission = false}) async {
    if (_syncing) {
      return const SmsSyncResult(
          success: false,
          importedCount: 0,
          message: 'پیامک‌ها دارن بررسی می‌شن');
    }
    // خواندن پیامک فقط در سیستم‌عامل اندروید امکان‌پذیر است
    if (!Platform.isAndroid) {
      return const SmsSyncResult(
        success: false,
        importedCount: 0,
        message: 'خواندن پیامک فقط در سیستم‌عامل اندروید پشتیبانی می‌شود',
      );
    }

    // بررسی مجوز دسترسی به پیامک
    _syncing = true;
    try {
      var status = await Permission.sms.status;
      if (!status.isGranted) {
        if (requestPermission) {
          status = await Permission.sms.request();
        }
        if (!status.isGranted) {
          return const SmsSyncResult(
            success: false,
            importedCount: 0,
            permissionDenied: true,
            message: 'دسترسی خواندن پیامک داده نشده است',
          );
        }
      }

      final messages = await _inbox.read();
      final accountsChanged = await discoverSmsAccounts(repo, messages);

      final importedIds = await repo.getImportedSmsIds();
      final accounts = await repo.accounts();

      var importedCount = 0;

      // جمع‌آوری و فیلتر پیامک‌های جدید بانکی
      final parsedList =
          <({ParsedBankSms parsed, Account account, String smsId})>[];
      for (final msg in messages) {
        final smsId = '${msg.id}';

        // اگر قبلاً پردازش شده، رد شو
        if (importedIds.contains(smsId)) continue;

        final parsed = BankSmsParser.parse(
          id: smsId,
          body: msg.body,
          sender: msg.address,
          date: msg.date,
        );

        if (parsed == null) continue;

        // پیدا کردن حساب متناظر با این پیامک
        final account = matchAccount(parsed, accounts);
        if (account == null) continue;
        if (parsed.kind == TxnKind.income &&
            parsed.cardSuffix == account.cardSuffix &&
            account.cardSuffix.isNotEmpty &&
            await repo.linkIncomingTransferSms(
                smsId, account.id, parsed.amount, parsed.occurredAt)) {
          importedIds.add(smsId);
          continue;
        }

        parsedList.add((parsed: parsed, account: account, smsId: smsId));
      }

      // ۱. شناسایی هوشمند جفت‌های «این جیب به اون جیب» (برداشت از حساب A و واریز به حساب B با مبلغ یکسان)
      final pairedIndices = <int>{};
      for (var i = 0; i < parsedList.length; i++) {
        if (pairedIndices.contains(i)) continue;
        final itemA = parsedList[i];
        if (itemA.parsed.kind != TxnKind.expense) continue;

        for (var j = 0; j < parsedList.length; j++) {
          if (i == j || pairedIndices.contains(j)) continue;
          final itemB = parsedList[j];
          if (itemB.parsed.kind != TxnKind.income) continue;
          if (itemA.account.id == itemB.account.id) continue;
          if (itemA.account.cardSuffix.isEmpty ||
              itemB.account.cardSuffix.isEmpty ||
              itemA.parsed.cardSuffix != itemA.account.cardSuffix ||
              itemB.parsed.cardSuffix != itemB.account.cardSuffix) {
            continue;
          }
          if (itemA.parsed.toCardSuffix != null &&
              itemA.parsed.toCardSuffix != itemB.account.cardSuffix) {
            continue;
          }
          if (itemA.parsed.amount != itemB.parsed.amount) continue;

          // فاصله زمانی زیر ۶۰ دقیقه برای انتقال بین حساب‌های خود شخص
          final diff = itemA.parsed.occurredAt
              .difference(itemB.parsed.occurredAt)
              .abs()
              .inMinutes;
          if (diff <= 5 &&
              itemA.parsed.toCardSuffix == itemB.account.cardSuffix) {
            pairedIndices.add(i);
            pairedIndices.add(j);

            final txnId = _uuid.v4();
            final txn = Txn(
              id: txnId,
              kind: TxnKind.transfer,
              title:
                  'انتقال بین حساب‌ها (${itemA.account.name} ⬅️ ${itemB.account.name})',
              amount: itemA.parsed.amount,
              categoryId: null,
              accountId: itemA.account.id,
              toAccountId: itemB.account.id,
              necessity: Necessity.essential,
              isFixed: false,
              note: 'این جیب به اون جیب (انتقال بین حساب‌های خود شخص)',
              occurredAt: itemA.parsed.occurredAt,
            );

            final added = await repo.importSms(txn, [itemA.smsId, itemB.smsId]);
            importedIds.add(itemA.smsId);
            importedIds.add(itemB.smsId);
            if (added) importedCount++;
            break;
          }
        }
      }

      // ۲. ثبت سایر پیامک‌های تکی
      for (var i = 0; i < parsedList.length; i++) {
        if (pairedIndices.contains(i)) continue;
        final item = parsedList[i];
        final parsed = item.parsed;
        final account = item.account;

        // بررسی اینکه آیا شماره کارت مقصد پیامک مربوط به حساب دیگر خود کاربر است
        Account? targetAccount;
        if (parsed.toCardSuffix != null && parsed.toCardSuffix!.isNotEmpty) {
          for (final a in accounts) {
            if (a.id != account.id &&
                a.cardSuffix.isNotEmpty &&
                a.cardSuffix == parsed.toCardSuffix) {
              targetAccount = a;
              break;
            }
          }
        }

        final isTransfer =
            targetAccount != null && parsed.kind == TxnKind.expense;
        final txnId = _uuid.v4();
        final txn = Txn(
          id: txnId,
          kind: isTransfer ? TxnKind.transfer : parsed.kind,
          title: isTransfer
              ? 'انتقال بین حساب‌ها (${account.name} ⬅️ ${targetAccount.name})'
              : parsed.title,
          amount: parsed.amount,
          categoryId: null, // فیلد دسته طبق درخواست کاربر دقیقاً blank می‌ماند
          accountId: account.id,
          toAccountId: isTransfer ? targetAccount.id : null,
          necessity: Necessity.essential,
          isFixed: false,
          note: isTransfer
              ? 'این جیب به اون جیب: ${parsed.rawBody}'
              : parsed.rawBody,
          occurredAt: parsed.occurredAt, // تاریخ دقیق در ماه مربوط به خودش
        );

        final added = await repo.importSms(txn, [item.smsId]);
        importedIds.add(item.smsId);
        if (added) importedCount++;
      }

      return SmsSyncResult(
        success: true,
        importedCount: importedCount,
        accountsChanged: accountsChanged,
        message: importedCount > 0
            ? '$importedCount تراکنش جدید از پیامک‌ها ثبت شد'
            : 'پیامک بانکی جدیدی یافت نشد',
      );
    } catch (e) {
      return SmsSyncResult(
        success: false,
        importedCount: 0,
        message: 'خطا در خواندن پیامک‌ها: $e',
      );
    } finally {
      _syncing = false;
    }
  }

  /// شماره کارت صریح اولویت دارد. بانک مشترک بین چند حساب قابل حدس زدن نیست.
  static Account? matchAccount(ParsedBankSms sms, List<Account> accounts) {
    final bankName = sms.bankName.replaceAll('بانک', '').trim();
    bool sameBank(Account account) =>
        bankName.isNotEmpty &&
        (account.bank.replaceAll('بانک', '').trim() == bankName ||
            account.name.contains(bankName));
    final suffix = sms.cardSuffix;
    if (suffix != null && suffix.isNotEmpty) {
      final matches = accounts
          .where((a) => a.cardSuffix == suffix || a.name.contains(suffix))
          .toList();
      final bankMatches = matches.where(sameBank).toList();
      if (bankMatches.length == 1) return bankMatches.single;
      if (matches.length == 1 &&
          (bankName.isEmpty || matches.single.bank.isEmpty)) {
        return matches.single;
      }
      if (matches.isNotEmpty) return null;
    }
    if (bankName.isEmpty) return null;
    final matches = accounts
        .where((a) =>
            a.kind != 'cash' &&
            ((a.bank.isNotEmpty &&
                    (a.bank.contains(bankName) || bankName.contains(a.bank))) ||
                a.name.contains(bankName)))
        .toList();
    if (matches.length != 1) return null;
    if (suffix != null &&
        matches.first.cardSuffix.isNotEmpty &&
        matches.first.cardSuffix != suffix) {
      return null;
    }
    return matches.first;
  }
}
