import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Four cells share one value, including pasted and Persian digits.
class PinField extends StatefulWidget {
  final TextEditingController controller;
  final VoidCallback onCompleted;
  final bool enabled;
  final bool autofocus;
  const PinField(
      {super.key,
      required this.controller,
      required this.onCompleted,
      this.enabled = true,
      this.autofocus = true});
  @override
  State<PinField> createState() => _PinFieldState();
}

class _PinFieldState extends State<PinField> {
  final _cells = List.generate(4, (_) => TextEditingController());
  final _focus = List.generate(4, (_) => FocusNode());
  bool _updating = false;
  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_refresh);
    _refresh();
  }

  void _refresh() {
    if (_updating) return;
    final value = widget.controller.text;
    for (var i = 0; i < 4; i++) {
      _cells[i].text = i < value.length ? value[i] : '';
    }
    if (value.isEmpty && mounted && widget.autofocus) {
      _focus.first.requestFocus();
    }
  }

  void _change(int index, String value) {
    _updating = true;
    if (value.length > 1) {
      for (var offset = 0;
          offset < value.length && index + offset < 4;
          offset++) {
        _cells[index + offset].text = value[offset];
      }
    }
    widget.controller.text = _cells.map((c) => c.text).join();
    _updating = false;
    if (_cells.every((c) => c.text.isNotEmpty)) {
      widget.onCompleted();
    } else if (value.isNotEmpty && index < 3) {
      _focus[index + 1].requestFocus();
    } else if (value.isEmpty && index > 0) {
      _focus[index - 1].requestFocus();
    }
  }

  @override
  void dispose() {
    widget.controller.removeListener(_refresh);
    for (final c in _cells) {
      c.dispose();
    }
    for (final f in _focus) {
      f.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Directionality(
      textDirection: TextDirection.ltr,
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        for (var i = 0; i < 4; i++)
          Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: SizedBox(
                  width: 48,
                  child: TextField(
                    controller: _cells[i],
                    focusNode: _focus[i],
                    enabled: widget.enabled,
                    autofocus: widget.autofocus && i == 0,
                    obscureText: true,
                    textAlign: TextAlign.center,
                    keyboardType: TextInputType.number,
                    enableSuggestions: false,
                    autocorrect: false,
                    inputFormatters: [
                      FilteringTextInputFormatter.allow(RegExp('[0-9۰-۹٠-٩]')),
                      LengthLimitingTextInputFormatter(4)
                    ],
                    onChanged: (value) => _change(i, value),
                    onTap: () => _cells[i].selection = TextSelection(
                        baseOffset: 0, extentOffset: _cells[i].text.length),
                    decoration: InputDecoration(
                        counterText: '', semanticCounterText: '${i + 1}/4'),
                  ))),
      ]));
}
