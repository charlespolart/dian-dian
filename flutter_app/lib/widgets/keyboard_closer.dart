import 'package:flutter/widgets.dart';

/// Takes the keyboard down when the screen on show changes (Charles,
/// 2026-12-10: once, after a tracker was made, the keyboard stayed up while
/// he went about the app). A window or a page closed already lets the focus
/// go (the navigator moves it; test/keyboard_closer_test.dart holds it); the
/// screens the shell swaps by hand, with no route each, did not.
class CloseKeyboardOnChange extends StatefulWidget {
  /// The screen on show: when it changes, the keyboard goes.
  final Object? value;
  final Widget child;
  const CloseKeyboardOnChange({super.key, required this.value, required this.child});

  @override
  State<CloseKeyboardOnChange> createState() => _CloseKeyboardOnChangeState();
}

class _CloseKeyboardOnChangeState extends State<CloseKeyboardOnChange> {
  @override
  void didUpdateWidget(CloseKeyboardOnChange oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.value != widget.value) FocusManager.instance.primaryFocus?.unfocus();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
