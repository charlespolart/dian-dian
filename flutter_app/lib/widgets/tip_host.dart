import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../data/tips.dart';
import '../providers/language_provider.dart';
import '../services/audio_service.dart';
import '../services/tip_journal.dart';
import 'tip_overlay.dart';

/// Where a tip points on a screen, in global coordinates.
class TipTarget {
  /// The framed targets (three at most).
  final List<Rect> rects;

  /// Touches that count as the target's (they arm the tip); by default the
  /// framed targets, each grown to 44 pt.
  final List<Rect>? zones;

  /// Touches that neither arm nor dismiss it (tip 4's colour rows).
  final List<Rect> neutral;
  final double radius;
  final AxisDirection side;
  final String sentence;
  final String? step;

  /// The success: its sentence (the brush) and where its frame goes.
  final String? successSentence;
  final List<Rect>? successRects;
  final TipFinger? finger;

  /// Where the bubble goes beside (default: the framed targets).
  final List<Rect>? placeAround;

  const TipTarget({
    required this.rects,
    this.zones,
    this.neutral = const [],
    this.radius = 4,
    required this.side,
    required this.sentence,
    this.step,
    this.successSentence,
    this.successRects,
    this.finger,
    this.placeAround,
  });

  static Rect grown(Rect r) => Rect.fromCenter(center: r.center, width: math.max(44, r.width), height: math.max(44, r.height));
}

/// The tips of one screen (chantier 8; the plan's « Après la relecture des
/// choix »): when the screen has arrived and has been still for 1.5 s (at
/// once when [immediate]), it asks the journal for a tip among [ids] and
/// draws it above [child]. It never blocks a touch: a touch elsewhere makes
/// the tip leave; a touch on the target arms it — hidden, waiting for the
/// window that touch may open — and the usage that comes ends it, its
/// success shown once the screen is in front again. A window the app opens
/// by itself interrupts it. Without a [TipJournal] above, it does nothing.
class TipHost extends StatefulWidget {
  final Set<TipId> ids;
  final TipFacts? Function() facts;

  /// Where [TipId] points now; null when out of sight.
  final TipTarget? Function(TipId id) target;

  /// The screen's arrival animations are over (null: at once).
  final ValueListenable<bool>? arrived;
  final bool immediate;

  /// Room kept at the bottom (the ad banner): the bubble stays above it.
  final double reserveBottom;
  final Widget child;

  const TipHost({
    super.key,
    required this.ids,
    required this.facts,
    required this.target,
    required this.child,
    this.arrived,
    this.immediate = false,
    this.reserveBottom = 0,
  });

  @override
  State<TipHost> createState() => _TipHostState();
}

class _TipHostState extends State<TipHost> {
  static const _still = Duration(milliseconds: 1500);
  static const _retry = Duration(milliseconds: 500);
  static const _pollEvery = Duration(milliseconds: 300);

  TipJournal? _journal;
  Timer? _idle;
  Timer? _poll;
  int _pointers = 0;
  bool _armed = false;
  bool _coveredSinceArm = false;

  /// After the target's touch is lifted: if nothing opened by then, the tip
  /// comes back (the brush's next step, or the same tip).
  Timer? _released;
  bool _successPlayed = false;
  final _bubbleKey = GlobalKey();

  TipShowing? get _showing => _journal?.showing;
  bool get _mine => _showing != null && identical(_showing!.owner, this);
  bool get _arrived => widget.arrived?.value ?? true;
  bool get _routeCurrent => ModalRoute.of(context)?.isCurrent ?? true;
  bool get _typing {
    if (MediaQuery.viewInsetsOf(context).bottom > 0) return true;
    final focused = FocusManager.instance.primaryFocus?.context;
    return focused != null && (focused.widget is EditableText || focused.findAncestorWidgetOfExactType<EditableText>() != null);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_journal != null) return;
    _journal = Provider.of<TipJournal?>(context, listen: false);
    if (_journal == null) return;
    _journal!.addListener(_journalChanged);
    widget.arrived?.addListener(_restartIdle);
    _journalChanged();
  }

  @override
  void didUpdateWidget(TipHost old) {
    super.didUpdateWidget(old);
    if (_journal == null) return;
    if (old.arrived != widget.arrived) {
      old.arrived?.removeListener(_restartIdle);
      widget.arrived?.addListener(_restartIdle);
    }
    if (_showing == null && _pointers == 0) _restartIdle();
  }

  @override
  void dispose() {
    _idle?.cancel();
    _poll?.cancel();
    _released?.cancel();
    widget.arrived?.removeListener(_restartIdle);
    final journal = _journal;
    if (journal != null) {
      journal.removeListener(_journalChanged);
      // The screen left: its success is skipped, its tip ignored — once the
      // tree, locked while it unmounts, can hear the journal again.
      if (_mine) {
        final success = _showing!.success;
        final me = this;
        scheduleMicrotask(() {
          if (!identical(journal.showing?.owner, me)) return;
          if (success) {
            journal.finished();
          } else {
            journal.ignored();
          }
        });
      }
    }
    super.dispose();
  }

  void _journalChanged() {
    if (!mounted) return;
    final s = _showing;
    if (s == null) {
      _poll?.cancel();
      _poll = null;
      _armed = false;
      _successPlayed = false;
      _restartIdle();
    } else if (s.owner == null && widget.ids.contains(s.id) && _routeCurrent) {
      _journal!.claim(this, widget.ids); // the notebook's tip, on this screen
      return;
    }
    if (_mine) _poll ??= Timer.periodic(_pollEvery, (_) => _check());
    setState(() {});
  }

  void _restartIdle([Duration? after]) {
    _idle?.cancel();
    final journal = _journal;
    // A finger down: the wait starts again when it lifts (_up).
    if (journal == null || !mounted || !_arrived || journal.showing != null || _pointers > 0) return;
    _idle = Timer(after ?? (widget.immediate ? Duration.zero : _still), _try);
  }

  void _try() {
    final journal = _journal;
    if (journal == null || !mounted || journal.showing != null) return;
    if (_typing || !_routeCurrent || !journal.ready || !journal.mayShow()) {
      _restartIdle(widget.immediate ? _retry : _still);
      return;
    }
    final facts = widget.facts();
    if (facts == null) return;
    journal.propose(facts, owner: this, canShow: (id) => widget.ids.contains(id) && widget.target(id) != null);
  }

  /// Every 300 ms while the tip is this screen's: re-measured, and the
  /// windows above it judged.
  void _check() {
    final journal = _journal;
    if (!mounted || journal == null || !_mine) return;
    final s = _showing!;
    if (!_routeCurrent) {
      if (_armed) {
        _coveredSinceArm = true;
      } else if (!s.success) {
        journal.interrupted(); // a window the app opened by itself
        return;
      }
    } else if (_armed && _pointers == 0) {
      if (s.success) {
        _armed = false;
      } else if (_coveredSinceArm) {
        journal.ignored(); // its window closed without the gesture
        return;
      }
    }
    setState(() {});
  }

  void _down(PointerDownEvent e) {
    _pointers++;
    _idle?.cancel();
    final journal = _journal;
    if (journal == null || !_mine || _showing!.success || _armed) return;
    final at = e.position;
    final bubble = _bubbleKey.currentContext?.findRenderObject() as RenderBox?;
    if (bubble != null && bubble.hasSize && (bubble.localToGlobal(Offset.zero) & bubble.size).contains(at)) return;
    final target = widget.target(_showing!.id);
    if (target == null) {
      journal.ignored();
      return;
    }
    if (target.neutral.any((r) => r.contains(at))) return;
    if ((target.zones ?? target.rects.map(TipTarget.grown)).any((r) => r.contains(at))) {
      _released?.cancel();
      setState(() {
        _armed = true;
        _coveredSinceArm = false;
      });
      return;
    }
    journal.ignored(); // and the touch acts as usual
  }

  void _up(PointerEvent e) {
    _pointers = math.max(0, _pointers - 1);
    if (_armed && _pointers == 0) {
      _released?.cancel();
      _released = Timer(_pollEvery, () {
        if (!mounted || !_armed || _coveredSinceArm || !_routeCurrent || _showing?.success == true) return;
        setState(() => _armed = false); // nothing opened: back
      });
    }
    if (_pointers == 0 && _showing == null) _restartIdle();
  }

  Rect? _local(Rect r) {
    final box = context.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize) return null;
    final topLeft = box.globalToLocal(r.topLeft);
    return topLeft & r.size;
  }

  @override
  Widget build(BuildContext context) {
    if (_journal == null) return widget.child;
    final s = _showing;
    Widget? overlay;
    // Hidden, not gone, while the person types (tip 4's comment).
    if (s != null && _mine && !_armed && _routeCurrent && !_typing) {
      final target = widget.target(s.id);
      final rects = target == null ? null : (s.success ? target.successRects ?? target.rects : target.rects).map(_local).toList();
      if (target != null && rects != null && rects.every((r) => r != null)) {
        if (s.success && !_successPlayed) {
          _successPlayed = true;
          Provider.of<AudioService?>(context, listen: false)?.play(SoundCue.select);
        }
        final lang = Provider.of<LanguageProvider?>(context, listen: false);
        String t(String key, String fallback) => lang?.t(key) ?? fallback;
        final media = MediaQuery.of(context);
        overlay = MediaQuery(
          data: media.copyWith(padding: media.padding.copyWith(bottom: media.padding.bottom + widget.reserveBottom)),
          child: TipOverlay(
            key: ValueKey('tip.${s.id.wire}.${target.step}'),
            bubbleKey: _bubbleKey,
            targets: [for (final r in rects) r!],
            placeAround: target.placeAround == null ? null : [for (final r in target.placeAround!.map(_local)) ?r],
            targetRadius: target.radius,
            side: target.side,
            title: t('tip.title', 'TIP'),
            step: target.step,
            sentence: target.sentence,
            understood: t('tip.understood', 'GOT IT'),
            successTitle: t('tip.success', "THAT'S IT!"),
            success: s.success,
            successSentence: target.successSentence,
            finger: target.finger,
            onUnderstood: () => _journal?.understood(),
            onFinished: () => _journal?.finished(),
          ),
        );
      }
    }
    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: _down,
      onPointerUp: _up,
      onPointerCancel: _up,
      child: Stack(
        children: [
          widget.child,
          if (overlay != null) Positioned.fill(child: overlay),
        ],
      ),
    );
  }
}
