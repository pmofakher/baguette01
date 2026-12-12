import 'package:flutter/widgets.dart';

/// Keeps controllers alive until their dialog or sheet has finished closing.
class OwnedControllers extends StatefulWidget {
  final List<TextEditingController> controllers;
  final Widget child;
  const OwnedControllers(
      {super.key, required this.controllers, required this.child});
  @override
  State<OwnedControllers> createState() => _OwnedControllersState();
}

class _OwnedControllersState extends State<OwnedControllers> {
  @override
  void dispose() {
    for (final controller in widget.controllers) {
      controller.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
