import 'localization.dart';
import 'owned_controllers.dart';
import 'dart:convert';
import 'pin_field.dart';
import 'dart:math';
import 'package:cryptography/cryptography.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

class AppSecurity {
  static const storage = FlutterSecureStorage(
      aOptions: AndroidOptions(encryptedSharedPreferences: true));
  static final _kdf =
      Pbkdf2(macAlgorithm: Hmac.sha256(), iterations: 210000, bits: 256);

  static String _digits(String value) {
    var result = value;
    for (var i = 0; i < 10; i++) {
      result = result
          .replaceAll('۰۱۲۳۴۵۶۷۸۹'[i], '$i')
          .replaceAll('٠١٢٣٤٥٦٧٨٩'[i], '$i');
    }
    return result;
  }

  static Future<bool> enabled() async =>
      await storage.read(key: 'pin_record') != null;

  static Future<void> setPin(String pin) async {
    pin = _digits(pin);
    if (!RegExp(r'^\d{4}$').hasMatch(pin)) {
      throw const FormatException('رمز باید ۴ رقم باشه');
    }
    final salt = List<int>.generate(32, (_) => Random.secure().nextInt(256));
    final key = await _kdf.deriveKey(
        secretKey: SecretKey(utf8.encode(pin)), nonce: salt);
    await storage.write(
        key: 'pin_record',
        value: jsonEncode({
          'salt': base64Encode(salt),
          'hash': base64Encode(await key.extractBytes()),
        }));
    await storage.delete(key: 'pin_failures');
    await storage.delete(key: 'pin_blocked_until');
  }

  static Future<bool> verify(String pin) async {
    pin = _digits(pin);
    final blocked =
        int.tryParse(await storage.read(key: 'pin_blocked_until') ?? '') ?? 0;
    if (DateTime.now().millisecondsSinceEpoch < blocked) return false;
    final raw = await storage.read(key: 'pin_record');
    if (raw == null) return false;
    final record = jsonDecode(raw) as Map<String, dynamic>;
    final expected = record['hash'] as String;
    final salt = record['salt'] as String;
    final key = await _kdf.deriveKey(
        secretKey: SecretKey(utf8.encode(pin)), nonce: base64Decode(salt));
    final actual = await key.extractBytes();
    final target = base64Decode(expected);
    var difference = actual.length ^ target.length;
    for (var i = 0; i < actual.length && i < target.length; i++) {
      difference |= actual[i] ^ target[i];
    }
    final valid = difference == 0;
    if (valid) {
      await storage.delete(key: 'pin_failures');
      await storage.delete(key: 'pin_blocked_until');
    } else {
      final failures =
          (int.tryParse(await storage.read(key: 'pin_failures') ?? '') ?? 0) +
              1;
      await storage.write(key: 'pin_failures', value: '$failures');
      if (failures >= 5) {
        await storage.write(
            key: 'pin_blocked_until',
            value:
                '${DateTime.now().add(const Duration(seconds: 30)).millisecondsSinceEpoch}');
      }
    }
    return valid;
  }

  static Future<void> disable() => storage.delete(key: 'pin_record');

  static Future<String> encryptBackup(String data, String password) async {
    if (password.length < 8) {
      throw const FormatException('رمز پشتیبان حداقل ۸ کاراکتر باشه');
    }
    final salt = List<int>.generate(32, (_) => Random.secure().nextInt(256));
    final key = await _kdf.deriveKey(
        secretKey: SecretKey(utf8.encode(password)), nonce: salt);
    final box =
        await AesGcm.with256bits().encrypt(utf8.encode(data), secretKey: key);
    return jsonEncode({
      'app': 'baguette-encrypted',
      'version': 1,
      'salt': base64Encode(salt),
      'nonce': base64Encode(box.nonce),
      'cipher': base64Encode(box.cipherText),
      'mac': base64Encode(box.mac.bytes)
    });
  }

  static Future<String> decryptBackup(
      Map<String, dynamic> data, String password) async {
    final key = await _kdf.deriveKey(
        secretKey: SecretKey(utf8.encode(password)),
        nonce: base64Decode(data['salt'] as String));
    final box = SecretBox(base64Decode(data['cipher'] as String),
        nonce: base64Decode(data['nonce'] as String),
        mac: Mac(base64Decode(data['mac'] as String)));
    return utf8.decode(await AesGcm.with256bits().decrypt(box, secretKey: key));
  }
}

Future<String?> askSecret(BuildContext context,
    {required String title, bool pin = false, bool confirm = false}) async {
  final first = TextEditingController();
  final second = TextEditingController();
  final result = await showDialog<String>(
      context: context,
      builder: (context) => OwnedControllers(
          controllers: [first, second],
          child: StatefulBuilder(builder: (context, set) {
            return AlertDialog(
                title: AppText(title),
                content: Column(mainAxisSize: MainAxisSize.min, children: [
                  if (pin)
                    PinField(
                        controller: first,
                        onCompleted: () {
                          if (!confirm) {
                            Navigator.pop(context, first.text);
                          } else {
                            set(() {});
                            FocusScope.of(context).nextFocus();
                          }
                        })
                  else
                    TextField(
                        controller: first,
                        obscureText: true,
                        autofocus: true,
                        maxLength: pin ? 4 : null,
                        keyboardType: pin
                            ? TextInputType.number
                            : TextInputType.visiblePassword,
                        inputFormatters: pin
                            ? [
                                FilteringTextInputFormatter.allow(
                                    RegExp('[0-9۰-۹٠-٩]'))
                              ]
                            : [],
                        decoration: InputDecoration(
                            labelText: tr(context,
                                pin ? 'رمز ۴ رقمی' : 'رمز حداقل ۸ کاراکتر')),
                        onChanged: (_) => set(() {})),
                  if (confirm && pin) ...[
                    const SizedBox(height: 16),
                    const AppText('تکرار رمز'),
                    PinField(
                        controller: second,
                        autofocus: false,
                        onCompleted: () {
                          if (AppSecurity._digits(first.text) ==
                              AppSecurity._digits(second.text)) {
                            Navigator.pop(context, first.text);
                          } else {
                            set(() {});
                          }
                        }),
                  ],
                  if (confirm && !pin)
                    TextField(
                        controller: second,
                        obscureText: true,
                        maxLength: pin ? 4 : null,
                        keyboardType: pin
                            ? TextInputType.number
                            : TextInputType.visiblePassword,
                        inputFormatters: pin
                            ? [
                                FilteringTextInputFormatter.allow(
                                    RegExp('[0-9۰-۹٠-٩]'))
                              ]
                            : [],
                        decoration: InputDecoration(
                            labelText: tr(context, 'تکرار رمز')),
                        onChanged: (_) => set(() {})),
                ]),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(context),
                      child: const AppText('بی‌خیال')),
                  FilledButton(
                      onPressed: (pin
                                  ? first.text.length == 4
                                  : first.text.length >= 8) &&
                              (!confirm || first.text == second.text)
                          ? () => Navigator.pop(context, first.text)
                          : null,
                      child: const AppText('ادامه'))
                ]);
          })));

  return result;
}

class LockGate extends StatefulWidget {
  final Widget child;
  const LockGate({super.key, required this.child});
  @override
  State<LockGate> createState() => _LockGateState();
}

class _LockGateState extends State<LockGate> with WidgetsBindingObserver {
  bool _locked = true;
  bool _busy = false;
  String? _error;
  int _failures = 0;
  DateTime? _retryAfter;
  final _pin = TextEditingController();
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _check();
  }

  Future<void> _check() async {
    final enabled = await AppSecurity.enabled();
    if (mounted) setState(() => _locked = enabled);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.inactive ||
        state == AppLifecycleState.paused ||
        state == AppLifecycleState.resumed) {
      _pin.clear();
      _check();
    }
  }

  Future<void> _unlock() async {
    if (_busy) return;
    if (_retryAfter != null && DateTime.now().isBefore(_retryAfter!)) {
      setState(() => _error = 'کمی صبر کن و دوباره امتحان کن');
      return;
    }
    setState(() => _busy = true);
    final valid = await AppSecurity.verify(_pin.text);
    if (!mounted) return;
    setState(() {
      _busy = false;
      _locked = !valid;
      _error = valid ? null : 'رمز درست نیست';
      if (!valid && ++_failures >= 5) {
        _retryAfter = DateTime.now().add(const Duration(seconds: 30));
      }
      if (valid) {
        _failures = 0;
        _retryAfter = null;
      }
    });
    _pin.clear();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _pin.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Stack(fit: StackFit.expand, children: [
        ExcludeFocus(
            excluding: _locked,
            child: Offstage(offstage: _locked, child: widget.child)),
        if (_locked)
          HeroControllerScope.none(
              child: Navigator(pages: [
            MaterialPage(
                child: Scaffold(
                    body: Center(
                        child: SingleChildScrollView(
                            padding: const EdgeInsets.all(32),
                            child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Icon(Icons.lock_outline_rounded,
                                      size: 52),
                                  const SizedBox(height: 24),
                                  AppText('رمز را وارد کنید',
                                      style: Theme.of(context)
                                          .textTheme
                                          .titleLarge),
                                  const SizedBox(height: 24),
                                  PinField(
                                      controller: _pin,
                                      enabled: !_busy,
                                      onCompleted: _unlock),
                                  if (_error != null)
                                    AppText(_error!,
                                        style:
                                            const TextStyle(color: Colors.red)),
                                  const SizedBox(height: 16),
                                  if (_busy) const CircularProgressIndicator(),
                                ])))))
          ], onDidRemovePage: (_) {})),
      ]);
}
