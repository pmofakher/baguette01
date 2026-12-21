import 'package:flutter/services.dart';

class InboxMessage {
  final int id;
  final String address, body;
  final DateTime date;
  InboxMessage(Map<Object?, Object?> row)
      : id = (row['id'] as num).toInt(),
        address = row['address'] as String? ?? '',
        body = row['body'] as String? ?? '',
        date =
            DateTime.fromMillisecondsSinceEpoch((row['date'] as num).toInt());
}

class SmsInbox {
  static const _channel = MethodChannel('com.camros.baguette/sms');
  Future<List<InboxMessage>> read() async {
    final messages = <InboxMessage>[];
    var afterId = 0;
    while (true) {
      final rows = await _channel
          .invokeListMethod<Object?>('readInbox', {'afterId': afterId});
      if (rows == null || rows.isEmpty) break;
      final page = rows
          .map((r) => InboxMessage(Map<Object?, Object?>.from(r as Map)))
          .toList();
      messages.addAll(page);
      afterId = page.last.id;
    }
    return messages;
  }
}
