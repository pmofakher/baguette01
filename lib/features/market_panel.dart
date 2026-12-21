import '../core/localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/format.dart';
import '../core/widgets.dart';
import '../data/models.dart';
import '../services/market_service.dart';

class MarketPanel extends ConsumerWidget {
  final int? income;
  final int? expense;
  const MarketPanel({super.key, this.income, this.expense});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final market = ref.watch(marketProvider);
    return SectionCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        Expanded(
            child: AppText('ارزش پولت امروز',
                style: Theme.of(context).textTheme.titleMedium)),
        IconButton(
            tooltip: tr(context, 'قیمت تازه بگیر'),
            onPressed:
                market.isLoading ? null : () => ref.invalidate(marketProvider),
            icon: const Icon(Icons.refresh))
      ]),
      market.when(
          loading: () => const LinearProgressIndicator(),
          error: (_, __) => const AppText(
              'قیمت بازار در دسترس نیست. ارزش‌های ثبت‌شده رو نشون می‌دیم.'),
          data: (quotes) {
            final usd = quotes['usd'];
            final gold = quotes['gold-18k'];
            return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (usd != null)
                    AppText(
                        'هر دلار ${money((usd.toman * 10).round(), Unit.toman)} تومان'),
                  if (gold != null)
                    AppText(
                        'هر گرم طلای ۱۸ عیار ${money((gold.toman * 10).round(), Unit.toman)} تومان${gold.stale ? ' · قیمت قدیمی' : ''} · ${hm(gold.updatedAt)}'),
                  if (usd != null && income != null && expense != null) ...[
                    const Divider(),
                    AppText(
                        'درآمد ${(income! / (usd.toman * 10)).toStringAsFixed(2)} دلار · خرج ${(expense! / (usd.toman * 10)).toStringAsFixed(2)} دلار'),
                    const AppText('معادل امروز با نرخ فعلی بازار',
                        style: TextStyle(fontSize: 12)),
                  ],
                  if (usd != null)
                    AppText(
                        '${usd.stale ? 'قیمت قدیمی' : 'آخرین نرخ منبع'} · ${jDate(usd.updatedAt)} ${hm(usd.updatedAt)}',
                        style: const TextStyle(fontSize: 12)),
                  const AppText('منبع NerkhAra · به‌روزرسانی منبع هر ۱۰ دقیقه',
                      style: TextStyle(fontSize: 12)),
                ]);
          }),
    ]));
  }
}
