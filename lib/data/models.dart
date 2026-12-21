enum Unit { toman, rial }

enum TxnKind { income, expense, transfer }

enum Necessity { essential, optional, fun }

enum DebtDir { debt, credit }

enum AssetGroup { bank, gold, crypto, stock, cash, other, currency }

extension TxnKindX on TxnKind {
  String get label => switch (this) {
        TxnKind.income => 'دخل',
        TxnKind.expense => 'خرج',
        TxnKind.transfer => 'انتقال',
      };
}

extension NecessityX on Necessity {
  String get label => switch (this) {
        Necessity.essential => 'واجب',
        Necessity.optional => 'انتخابی',
        Necessity.fun => 'لذت از زندگی',
      };
}

extension AssetGroupX on AssetGroup {
  String get label => switch (this) {
        AssetGroup.bank => 'بانک',
        AssetGroup.gold => 'طلا و سکه',
        AssetGroup.crypto => 'ارز دیجیتال',
        AssetGroup.stock => 'سهام',
        AssetGroup.cash => 'نقد',
        AssetGroup.other => 'سایر',
        AssetGroup.currency => 'ارز',
      };
}

T enumByName<T extends Enum>(List<T> values, Object? name, T fallback) {
  for (final v in values) {
    if (v.name == name) return v;
  }
  return fallback;
}

int _i(Object? v) => (v as num?)?.toInt() ?? 0;

class Settings {
  final String name;
  final Unit unit;
  final int startDay;
  final bool onboarded;
  final bool autoSmsSync;
  final bool gregorian;
  final String language;
  const Settings({
    this.name = '',
    this.unit = Unit.toman,
    this.startDay = 1,
    this.onboarded = false,
    this.autoSmsSync = true,
    this.gregorian = false,
    this.language = 'fa',
  });

  Settings copyWith({
    String? name,
    Unit? unit,
    int? startDay,
    bool? onboarded,
    bool? autoSmsSync,
    bool? gregorian,
    String? language,
  }) =>
      Settings(
        name: name ?? this.name,
        unit: unit ?? this.unit,
        startDay: startDay ?? this.startDay,
        onboarded: onboarded ?? this.onboarded,
        autoSmsSync: autoSmsSync ?? this.autoSmsSync,
        gregorian: gregorian ?? this.gregorian,
        language: language ?? this.language,
      );
}

class Account {
  final String id;
  final String name;
  final String kind;
  final String bank;
  final String cardSuffix;
  final int initialBalance;
  const Account({
    required this.id,
    required this.name,
    this.kind = 'bank',
    this.bank = '',
    this.cardSuffix = '',
    this.initialBalance = 0,
  });

  Account copyWith({
    String? name,
    String? kind,
    String? bank,
    String? cardSuffix,
    int? initialBalance,
  }) =>
      Account(
        id: id,
        name: name ?? this.name,
        kind: kind ?? this.kind,
        bank: bank ?? this.bank,
        cardSuffix: cardSuffix ?? this.cardSuffix,
        initialBalance: initialBalance ?? this.initialBalance,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'kind': kind,
        'bank': bank,
        'card_suffix': cardSuffix,
        'initial_balance': initialBalance,
      };

  factory Account.fromJson(Map<String, dynamic> j) => Account(
        id: j['id'] as String,
        name: j['name'] as String,
        kind: (j['kind'] as String?) ?? 'bank',
        bank: (j['bank'] as String?) ?? '',
        cardSuffix: (j['card_suffix'] as String?) ?? '',
        initialBalance: _i(j['initial_balance']),
      );
}

class Category {
  final String id;
  final String name;
  final TxnKind kind;
  final String emoji;
  final int budget; // ریال، ماهانه؛ 0 یعنی بدون بودجه
  final bool leak; // در تشخیص نشتی حساب شود
  final bool enabled;
  const Category({
    required this.id,
    required this.name,
    required this.kind,
    this.emoji = '🏷️',
    this.budget = 0,
    this.leak = true,
    this.enabled = true,
  });

  Category copyWith(
          {String? name,
          String? emoji,
          int? budget,
          bool? leak,
          bool? enabled}) =>
      Category(
        id: id,
        name: name ?? this.name,
        kind: kind,
        emoji: emoji ?? this.emoji,
        budget: budget ?? this.budget,
        leak: leak ?? this.leak,
        enabled: enabled ?? this.enabled,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'kind': kind.name,
        'emoji': emoji,
        'budget': budget,
        'leak': leak ? 1 : 0,
        'enabled': enabled ? 1 : 0,
      };

  factory Category.fromJson(Map<String, dynamic> j) => Category(
        id: j['id'] as String,
        name: j['name'] as String,
        kind: enumByName(TxnKind.values, j['kind'], TxnKind.expense),
        emoji: (j['emoji'] as String?) ?? '🏷️',
        budget: _i(j['budget']),
        leak: _i(j['leak']) == 1,
        enabled: j['enabled'] != 0,
      );
}

class Txn {
  final String id;
  final TxnKind kind;
  final String title;
  final int amount; // همیشه مثبت، به ریال
  final String? categoryId;
  final String accountId;
  final String? toAccountId;
  final Necessity necessity;
  final bool isFixed;
  final String note;
  final DateTime occurredAt;
  final bool ignored;
  final bool approved;
  final bool investment;
  final String? eventId;
  const Txn({
    required this.id,
    required this.kind,
    this.title = '',
    required this.amount,
    this.categoryId,
    required this.accountId,
    this.toAccountId,
    this.necessity = Necessity.essential,
    this.isFixed = false,
    this.note = '',
    required this.occurredAt,
    this.ignored = false,
    this.approved = false,
    this.investment = false,
    this.eventId,
  });

  Txn copyWith({
    String? id,
    TxnKind? kind,
    String? title,
    int? amount,
    String? categoryId,
    bool clearCategory = false,
    String? accountId,
    String? toAccountId,
    Necessity? necessity,
    bool? isFixed,
    String? note,
    DateTime? occurredAt,
    bool? ignored,
    bool? approved,
    bool? investment,
    String? eventId,
  }) =>
      Txn(
        id: id ?? this.id,
        kind: kind ?? this.kind,
        title: title ?? this.title,
        amount: amount ?? this.amount,
        categoryId: clearCategory ? null : (categoryId ?? this.categoryId),
        accountId: accountId ?? this.accountId,
        toAccountId: toAccountId ?? this.toAccountId,
        necessity: necessity ?? this.necessity,
        isFixed: isFixed ?? this.isFixed,
        note: note ?? this.note,
        occurredAt: occurredAt ?? this.occurredAt,
        ignored: ignored ?? this.ignored,
        approved: approved ?? this.approved,
        investment: investment ?? this.investment,
        eventId: eventId ?? this.eventId,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'kind': kind.name,
        'title': title,
        'amount': amount,
        'category_id': categoryId,
        'account_id': accountId,
        'to_account_id': toAccountId,
        'necessity': necessity.name,
        'is_fixed': isFixed ? 1 : 0,
        'note': note,
        'occurred_at': occurredAt.millisecondsSinceEpoch,
        'ignored': ignored ? 1 : 0,
        'approved': approved ? 1 : 0,
        'investment': investment ? 1 : 0,
        'event_id': eventId,
      };

  factory Txn.fromJson(Map<String, dynamic> j) => Txn(
        id: j['id'] as String,
        kind: enumByName(TxnKind.values, j['kind'], TxnKind.expense),
        title: (j['title'] as String?) ?? '',
        amount: _i(j['amount']),
        categoryId: j['category_id'] as String?,
        accountId: j['account_id'] as String,
        toAccountId: j['to_account_id'] as String?,
        necessity:
            enumByName(Necessity.values, j['necessity'], Necessity.essential),
        isFixed: _i(j['is_fixed']) == 1,
        note: (j['note'] as String?) ?? '',
        occurredAt: DateTime.fromMillisecondsSinceEpoch(_i(j['occurred_at'])),
        ignored: _i(j['ignored']) == 1,
        approved: _i(j['approved']) == 1,
        investment: _i(j['investment']) == 1,
        eventId: j['event_id'] as String?,
      );
}

class Asset {
  final String id;
  final String name;
  final AssetGroup group;
  final int amount; // ارزش به ریال
  final String note;
  final String instrument;
  final double quantity;
  const Asset({
    required this.id,
    required this.name,
    required this.group,
    required this.amount,
    this.note = '',
    this.instrument = '',
    this.quantity = 0,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'grp': group.name,
        'amount': amount,
        'note': note,
        'instrument': instrument,
        'quantity': quantity,
      };

  factory Asset.fromJson(Map<String, dynamic> j) => Asset(
        id: j['id'] as String,
        name: j['name'] as String,
        group: enumByName(AssetGroup.values, j['grp'], AssetGroup.other),
        amount: _i(j['amount']),
        note: (j['note'] as String?) ?? '',
        instrument: j['instrument'] as String? ?? '',
        quantity: (j['quantity'] as num?)?.toDouble() ?? 0,
      );
}

class DebtItem {
  final String id;
  final DebtDir direction;
  final String person;
  final int amount;
  final int paid;
  final String reason;
  final DateTime? dueAt;
  const DebtItem({
    required this.id,
    required this.direction,
    required this.person,
    required this.amount,
    this.paid = 0,
    this.reason = '',
    this.dueAt,
  });

  int get remaining => amount - paid;

  Map<String, dynamic> toJson() => {
        'id': id,
        'direction': direction.name,
        'person': person,
        'amount': amount,
        'paid': paid,
        'reason': reason,
        'due_at': dueAt?.millisecondsSinceEpoch,
      };

  factory DebtItem.fromJson(Map<String, dynamic> j) => DebtItem(
        id: j['id'] as String,
        direction: enumByName(DebtDir.values, j['direction'], DebtDir.debt),
        person: j['person'] as String,
        amount: _i(j['amount']),
        paid: _i(j['paid']),
        reason: (j['reason'] as String?) ?? '',
        dueAt: j['due_at'] == null
            ? null
            : DateTime.fromMillisecondsSinceEpoch(_i(j['due_at'])),
      );
}
