import '../core/localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../core/security.dart';
import '../core/format.dart';
import '../core/widgets.dart';
import '../data/models.dart';
import '../state/providers.dart';

class OnboardingPage extends ConsumerStatefulWidget {
  const OnboardingPage({super.key});
  @override
  ConsumerState<OnboardingPage> createState() => _OnboardingPageState();
}

class _OnboardingPageState extends ConsumerState<OnboardingPage> {
  final _name = TextEditingController();
  final _selected = <String>{};
  List<Category>? _categories;
  int _step = 0;
  int _day = 1;
  bool _pinSet = false;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final pinSet = await AppSecurity.enabled();
    final categories = (await ref.repo.allCategories()).toList();
    if (mounted) {
      setState(() {
        _pinSet = pinSet;
        _categories = categories;
      });
    }
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _finish() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref.repo.selectCategories(_selected);
      await ref.read(settingsProvider.notifier).update(ref
          .read(settingsProvider)
          .copyWith(name: _name.text.trim(), startDay: _day, onboarded: true));
      ref.bump();
      if (mounted) context.go('/home');
    } catch (_) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = 'ذخیره نشد. دوباره امتحان کن';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
          body: SafeArea(
              child: ListView(padding: const EdgeInsets.all(24), children: [
        const SizedBox(height: 32),
        if (_step == 0)
          SegmentedButton<String>(
              segments: const [
                ButtonSegment(value: 'fa', label: AppText('فارسی')),
                ButtonSegment(value: 'en', label: AppText('English')),
              ],
              selected: {
                ref.watch(settingsProvider).language
              },
              onSelectionChanged: (v) {
                ref.read(settingsProvider.notifier).update(ref
                    .read(settingsProvider)
                    .copyWith(language: v.first, gregorian: v.first == 'en'));
                ref.read(monthProvider.notifier).state =
                    calendarAnchor(_day, gregorian: v.first == 'en');
              }),
        AppText(
            [
              'پولت رو بهتر بشناس',
              'دسته‌های خودت رو بچین',
              'حساب‌وکتابت، پیش خودت'
            ][_step],
            style: Theme.of(context).textTheme.headlineLarge),
        const SizedBox(height: 12),
        LinearProgressIndicator(
            value: (_step + 1) / 3,
            minHeight: 4,
            borderRadius: BorderRadius.circular(4)),
        const SizedBox(height: 32),
        if (_step == 0)
          SectionCard(
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                const AppText(
                    'دخل و خرجت رو ثبت کن، برای پولت برنامه بچین و باگ ولخرجیت رو پیدا کن.'),
                const SizedBox(height: 24),
                TextField(
                    controller: _name,
                    decoration: InputDecoration(
                        labelText: tr(context, 'چی صدات کنیم؟'))),
                const SizedBox(height: 20),
                DropdownButtonFormField<int>(
                    initialValue: _day,
                    decoration: InputDecoration(
                        labelText:
                            tr(context, 'ماه مالیت از چه روزی شروع می‌شه؟')),
                    items: List.generate(
                        31,
                        (i) => DropdownMenuItem(
                            value: i + 1,
                            child: AppText('${i + 1} هر ماه شمسی'))),
                    onChanged: (v) => setState(() => _day = v ?? 1)),
              ])),
        if (_step == 1) ...[
          const AppText(
              'دسته‌هایی که استفاده می‌کنی انتخاب کن. بعداً هم می‌تونی عوضشون کنی.'),
          const SizedBox(height: 16),
          if (_categories == null)
            const Center(child: CircularProgressIndicator())
          else
            for (final kind in [TxnKind.expense, TxnKind.income]) ...[
              AppText(kind.label,
                  style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: 8),
              Wrap(spacing: 8, runSpacing: 8, children: [
                for (final c in _categories!.where((c) => c.kind == kind))
                  FilterChip(
                      label: AppText('${c.emoji} ${c.name}'),
                      selected: _selected.contains(c.id),
                      onSelected: (yes) => setState(() {
                            yes ? _selected.add(c.id) : _selected.remove(c.id);
                          }))
              ]),
              const SizedBox(height: 24),
            ],
        ],
        if (_step == 2)
          SectionCard(
              child: Column(children: [
            const Icon(Icons.shield_outlined, size: 48),
            const SizedBox(height: 16),
            const AppText(
                'داده‌های مالی روی گوشیت رمزگذاری می‌شن. یه رمز ۴ رقمی هم برای باز شدن برنامه بذار.'),
            const SizedBox(height: 20),
            OutlinedButton.icon(
                icon: Icon(
                    _pinSet ? Icons.check_circle_outline : Icons.lock_outline),
                label: AppText(_pinSet ? 'رمز ثبت شد' : 'رمز ۴ رقمی بذار'),
                onPressed: () async {
                  final pin = await askSecret(context,
                      title: 'رمز ورودت رو بساز', pin: true, confirm: true);
                  if (pin == null) return;
                  await AppSecurity.setPin(pin);
                  if (mounted) setState(() => _pinSet = true);
                }),
          ])),
        if (_error != null) AppText(_error!),
        const SizedBox(height: 32),
        FilledButton(
            onPressed: _busy ||
                    (_step == 1 &&
                        (_categories == null || _selected.isEmpty)) ||
                    (_step == 2 && !_pinSet)
                ? null
                : () {
                    if (_step < 2) {
                      setState(() => _step++);
                    } else {
                      _finish();
                    }
                  },
            child: AppText(_busy
                ? 'دارم ذخیره می‌کنم…'
                : _step < 2
                    ? 'ادامه'
                    : 'بزن بریم')),
        if (_step > 0)
          TextButton(
              onPressed: _busy ? null : () => setState(() => _step--),
              child: const AppText('برگرد')),
      ])));
}
