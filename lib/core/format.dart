import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shamsi_date/shamsi_date.dart';

import '../data/models.dart';

const monthNames = [
  'فروردین',
  'اردیبهشت',
  'خرداد',
  'تیر',
  'مرداد',
  'شهریور',
  'مهر',
  'آبان',
  'آذر',
  'دی',
  'بهمن',
  'اسفند',
];

String groupDigits(int v) {
  final s = v.abs().toString();
  final b = StringBuffer();
  for (var i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) b.write(',');
    b.write(s[i]);
  }
  return b.toString();
}

/// مبالغ در دیتابیس به ریال ذخیره می‌شوند.
int toDisplay(int rial, Unit u) => u == Unit.toman ? (rial / 10).round() : rial;
int fromDisplay(int v, Unit u) => u == Unit.toman ? v * 10 : v;
String unitLabel(Unit u) => u == Unit.toman ? 'تومان' : 'ریال';

String money(int rial, Unit u, {bool sign = false}) {
  final v = toDisplay(rial, u);
  final pre = v < 0 ? '-' : (sign && v > 0 ? '+' : '');
  return '$pre${groupDigits(v)}';
}

int parseAmount(String s) {
  const fa = '۰۱۲۳۴۵۶۷۸۹';
  const ar = '٠١٢٣٤٥٦٧٨٩';
  var out = s;
  for (var i = 0; i < 10; i++) {
    out = out.replaceAll(fa[i], '$i').replaceAll(ar[i], '$i');
  }
  return int.tryParse(out.replaceAll(RegExp(r'[^0-9]'), '')) ?? 0;
}

double parseQuantity(String value) {
  const persian = '۰۱۲۳۴۵۶۷۸۹';
  const arabic = '٠١٢٣٤٥٦٧٨٩';
  var normalized = value.replaceAll('٫', '.').replaceAll(',', '');
  for (var i = 0; i < 10; i++) {
    normalized =
        normalized.replaceAll(persian[i], '$i').replaceAll(arabic[i], '$i');
  }
  final result = double.tryParse(normalized) ?? 0;
  return result.isFinite && result >= 0 ? result : 0;
}

class ThousandsFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(TextEditingValue old, TextEditingValue n) {
    if (n.text.isEmpty) return n;
    final t = groupDigits(parseAmount(n.text));
    return TextEditingValue(
        text: t, selection: TextSelection.collapsed(offset: t.length));
  }
}

// ---------- تاریخ شمسی ----------
Jalali addMonths(Jalali j, int n) {
  final idx = j.year * 12 + (j.month - 1) + n;
  return Jalali(idx ~/ 12, idx % 12 + 1, 1);
}

String jDate(DateTime d) {
  final j = Jalali.fromDateTime(d);
  return '${j.year}/${j.month}/${j.day}';
}

String displayDate(DateTime date, bool gregorian) => gregorian
    ? '${date.year}/${date.month.toString().padLeft(2, '0')}/${date.day.toString().padLeft(2, '0')}'
    : jDate(date);

String hm(DateTime d) =>
    '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';

String dayLabel(DateTime d, {bool gregorian = false}) {
  final now = DateTime.now();
  final diff = DateTime(now.year, now.month, now.day)
      .difference(DateTime(d.year, d.month, d.day))
      .inDays;
  if (diff == 0) return 'امروز';
  if (diff == 1) return 'دیروز';
  return displayDate(d, gregorian);
}

/// ماه مالی جاری (با احتساب «روز شروع ماه مالی»)
Jalali currentAnchor(int startDay) {
  final j = Jalali.now();
  final first = Jalali(j.year, j.month, 1);
  return j.day < startDay.clamp(1, j.monthLength)
      ? addMonths(first, -1)
      : first;
}

DateTimeRange periodOf(Jalali anchor, int startDay) {
  final n = addMonths(anchor, 1);
  return DateTimeRange(
    start:
        Jalali(anchor.year, anchor.month, startDay.clamp(1, anchor.monthLength))
            .toDateTime(),
    end: Jalali(n.year, n.month, startDay.clamp(1, n.monthLength)).toDateTime(),
  );
}

String monthLabel(Jalali a) => '${monthNames[a.month - 1]} ${a.year}';

const gregorianMonths = [
  'January',
  'February',
  'March',
  'April',
  'May',
  'June',
  'July',
  'August',
  'September',
  'October',
  'November',
  'December'
];

Jalali calendarAnchor(int startDay, {bool gregorian = false, DateTime? now}) {
  if (!gregorian) return currentAnchor(startDay);
  final date = now ?? DateTime.now();
  var first = DateTime(date.year, date.month);
  if (date.day <
      startDay.clamp(1, DateTime(date.year, date.month + 1, 0).day)) {
    first = DateTime(date.year, date.month - 1);
  }
  return Jalali.fromDateTime(first);
}

Jalali shiftCalendarMonth(Jalali anchor, int count, {bool gregorian = false}) {
  if (!gregorian) return addMonths(anchor, count);
  final date = anchor.toDateTime();
  return Jalali.fromDateTime(DateTime(date.year, date.month + count));
}

DateTimeRange calendarPeriod(Jalali anchor, int startDay,
    {bool gregorian = false}) {
  if (!gregorian) return periodOf(anchor, startDay);
  final date = anchor.toDateTime();
  DateTime start(int offset) => DateTime(date.year, date.month + offset,
      startDay.clamp(1, DateTime(date.year, date.month + offset + 1, 0).day));
  return DateTimeRange(start: start(0), end: start(1));
}

String calendarMonthLabel(Jalali anchor, {bool gregorian = false}) {
  if (!gregorian) return monthLabel(anchor);
  final date = anchor.toDateTime();
  return '${gregorianMonths[date.month - 1]} ${date.year}';
}
