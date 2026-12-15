import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../services/audio_service.dart';

// Going back sounds the same whichever way it is asked (Charles, 2026-12-15:
// « faire sonner geste comme btn » — the back button had its tic, the swipe
// had nothing). The button plays `press` under the finger (PressScale); a
// back asked by a gesture plays it here and in BackSwipe. A return with a
// sound of its own (a tracker closing, a pop-up) keeps that one alone:
// `press` yields to it (AudioService.play).

/// Android's back on one of the app's own screens: they are swapped by hand,
/// there is no route to pop. With an [onBack] the back is taken, sounds as
/// the back button does and is sent there; without one it is left to the
/// system (the app may close).
class SystemBack extends StatelessWidget {
  final VoidCallback? onBack;
  final Widget child;

  const SystemBack({super.key, required this.onBack, required this.child});

  @override
  Widget build(BuildContext context) {
    final onBack = this.onBack;
    return PopScope(
      canPop: onBack == null,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop || onBack == null) return;
        context.read<AudioService?>()?.play(SoundCue.press);
        onBack();
      },
      child: child,
    );
  }
}

/// The pages pushed over the app (the stats, the tips notebook, an account's
/// screens): one left by iOS's edge swipe or by Android's back sounds as its
/// back button does. Goes above the MaterialApp, which is given the observer
/// of [builder]. A page that closes by itself (after a purchase, a merge)
/// stays silent, and so does a pop-up: it has its own close, or none.
class BackSounds extends StatefulWidget {
  final Widget Function(NavigatorObserver pages) builder;

  const BackSounds({super.key, required this.builder});

  @override
  State<BackSounds> createState() => _BackSoundsState();
}

class _BackSoundsState extends State<BackSounds> with WidgetsBindingObserver {
  late final _pages = _Pages(this);
  bool _systemBack = false;
  Timer? _forget;

  @override
  void initState() {
    super.initState();
    // Before the app's own observer: MaterialApp is below, its state starts
    // after this one, and the binding asks in the order they were added.
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    _forget?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  /// Android's back, before the navigator answers it. Never taken here: it
  /// marks the pop that follows, in this turn's microtasks, as the system's.
  @override
  Future<bool> didPopRoute() async {
    _systemBack = true;
    _forget?.cancel();
    _forget = Timer(Duration.zero, () => _systemBack = false);
    return false;
  }

  void _popped(Route<dynamic> route, NavigatorState navigator) {
    if (!mounted || route is! PageRoute) return;
    // iOS's edge swipe pops while its gesture is still in progress.
    if (_systemBack || navigator.userGestureInProgress) context.read<AudioService?>()?.play(SoundCue.press);
  }

  @override
  Widget build(BuildContext context) => widget.builder(_pages);
}

class _Pages extends NavigatorObserver {
  final _BackSoundsState _state;

  _Pages(this._state);

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) {
    final navigator = this.navigator;
    if (navigator != null) _state._popped(route, navigator);
  }
}
