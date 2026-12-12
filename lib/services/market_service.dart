import 'dart:convert';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import '../data/models.dart';

class MarketQuote {
  final String id;
  final double toman;
  final DateTime updatedAt;
  final bool stale;
  const MarketQuote(this.id, this.toman, this.updatedAt, this.stale);
}

final marketProvider =
    FutureProvider.autoDispose<Map<String, MarketQuote>>((ref) async {
  final client = http.Client();
  ref.onDispose(client.close);
  final response = await client
      .get(Uri.parse('https://nerkhara.com/api/v1/latest.json'))
      .timeout(const Duration(seconds: 15));
  if (response.statusCode != 200) {
    throw const FormatException('قیمت بازار دریافت نشد');
  }
  final data = jsonDecode(response.body) as Map<String, dynamic>;
  final result = <String, MarketQuote>{};
  for (final item in data['items'] as List) {
    final map = item as Map<String, dynamic>;
    final raw = map['updated_utc'] as String?;
    if (map['unit'] != 'IRT' || map['price'] is! num || raw == null) continue;
    final price = (map['price'] as num).toDouble();
    final date = DateTime.tryParse(raw.endsWith('Z') ? raw : '${raw}Z');
    if (!price.isFinite || price <= 0 || date == null) continue;
    result[map['id'] as String] = MarketQuote(
        map['id'] as String,
        price,
        date.toLocal(),
        map['stale'] == true ||
            DateTime.now().toUtc().difference(date).inHours >= 1);
  }
  if (!result.containsKey('usd')) {
    throw const FormatException('نرخ دلار در دسترس نیست');
  }
  return result;
});

int assetValue(Asset asset, Map<String, MarketQuote> quotes) {
  final quote = quotes[asset.instrument];
  if (asset.quantity > 0 && quote != null) {
    return (asset.quantity * quote.toman * 10).round();
  }
  return asset.amount;
}
