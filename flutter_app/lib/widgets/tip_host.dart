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

  /// What the bubble must not cover.
  final List<Rect> avoid;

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
    this.avoid = const [],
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

  /// Notified on an action that brings [promptIds] at once (lot 2: entering
  /// a Month or Week view brings tips 6 and 7), once no finger is down and
  /// the screen is calm — never past the path's order.
  final Listenable? prompt;
  final Set<TipId> promptIds;

  /// The tip this host draws now (null: none, or hidden — armed, typing,
  /// not calm), set after the frame: what the screen lights along with the
  /// bubble (tip 5's column).
  final ValueNotifier<TipShowing?>? drawn;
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
    this.prompt,
    this.promptIds = const {},
    this.drawn,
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

  /// The last try found something in the way (a window, the gate, typing):
  /// once clear, the full 1.5 s starts again (final review, I5).
  bool _blocked = false;

  /// A prompt came: the next try is at once, for its tips only — cleared
  /// when that try runs, or by a touch (after a touch, the full wait).
  bool _prompted = false;

  TipShowing? _drawnNow;
  bool _drawnPosted = false;

  void _postDrawn(TipShowing? now) {
    _drawnNow = now;
    final drawn = widget.drawn;
    if (drawn == null || identical(drawn.value, now) || _drawnPosted) return;
    _drawnPosted = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _drawnPosted = false;
      if (mounted) widget.drawn?.value = _drawnNow;
    });
  }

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
    widget.arrived?.addListener(_arrivedChanged);
    widget.prompt?.addListener(_onPrompt);
    _journalChanged();
  }

  @override
  void didUpdateWidget(TipHost old) {
    super.didUpdateWidget(old);
    if (_journal == null) return;
    if (old.arrived != widget.arrived) {
      old.arrived?.removeListener(_arrivedChanged);
      widget.arrived?.addListener(_arrivedChanged);
    }
    if (old.prompt != widget.prompt) {
      old.prompt?.removeListener(_onPrompt);
      widget.prompt?.addListener(_onPrompt);
    }
    if (_showing == null && _pointers == 0) _restartIdle(_still);
  }

  @override
  void dispose() {
    _idle?.cancel();
    _poll?.cancel();
    _released?.cancel();
    widget.arrived?.removeListener(_arrivedChanged);
    widget.prompt?.removeListener(_onPrompt);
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
      _journal!.claim(this, widget.ids); // the notebook's tip, on this screen (quietly: we may be building)
    }
    if (_mine) _poll ??= Timer.periodic(_pollEvery, (_) => _check());
    setState(() {});
  }

  /// Calm or not: the tip on screen is drawn only when calm (no path, no
  /// fold, no arrival under way), and the wait starts again.
  void _arrivedChanged() {
    if (!mounted) return;
    setState(() {});
    _restartIdle();
  }

  void _onPrompt() {
    _prompted = true;
    _restartIdle();
  }

  void _restartIdle([Duration? after]) {
    _idle?.cancel();
    final journal = _journal;
    // A finger down: the wait starts again when it lifts (_up).
    if (journal == null || !mounted || !_arrived || journal.showing != null || _pointers > 0) return;
    // A prompt waiting: at once (a blocked try still waits its retry).
    final wait = _prompted && after != _retry ? Duration.zero : after ?? (widget.immediate ? Duration.zero : _still);
    _idle = Timer(wait, _try);
  }

  void _try() {
    final journal = _journal;
    if (journal == null || !mounted || journal.showing != null || !_arrived) return;
    if (_typing || !_routeCurrent || !journal.ready || !journal.mayShow()) {
      _blocked = true;
      _restartIdle(_retry);
      return;
    }
    if (_blocked) {
      // Clear again (a window closed, the gate opened): the wait starts over —
      // at once only where the tip belongs to an action (tips 4 and 9).
      _blocked = false;
      _restartIdle(widget.immediate ? Duration.zero : _still);
      return;
    }
    final prompted = _prompted;
    _prompted = false;
    // Nothing can come (this opening had its tip): no facts computed (M10).
    if (!journal.mayPropose) return;
    final facts = widget.facts();
    if (facts == null) return;
    final id = journal.propose(
      facts,
      owner: this,
      canShow: (id) => widget.ids.contains(id) && widget.target(id) != null,
      only: prompted ? widget.promptIds.contains : null,
    );
    // The prompt's tips did not come: the others have their 1.5 s.
    if (id == null && prompted) _restartIdle(_still);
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
    _prompted = false;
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
    // After a touch, the full wait — « at once » is for arrivals (M1).
    if (_pointers == 0 && _showing == null) _restartIdle(_still);
  }

  TipFinger? _localFinger(TipFinger f) {
    final box = context.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize) return null;
    if (f.pinch) return TipFinger.pinch(centre: box.globalToLocal(f.centre));
    return TipFinger.swipe(from: box.globalToLocal(f.from), to: box.globalToLocal(f.to));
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
    // Over moving content (a path, a fold, a page settling): not drawn.
    if (s != null && _mine && !_armed && _arrived && _routeCurrent && !_typing) {
      final target = widget.target(s.id);
      final rects = target == null ? null : (s.success ? target.successRects ?? target.rects : target.rects).map(_local).toList();
      final around = target?.placeAround?.map(_local).toList();
      // Something to place the bubble by, all of it laid out (a frameless
      // tip has only its place).
      final placed = rects != null && rects.every((r) => r != null) && (around == null ? rects.isNotEmpty : around.isNotEmpty && around.every((r) => r != null));
      if (target == null && s.success) {
        // Its success has nowhere to show (the brush's days all done — M3): it
        // ends. Asked again once the frame is laid out: this host builds before
        // its screen, and a target swapped in the same frame (the title back
        // from its field) is only there then — drawn, not ended unseen.
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted || !_mine || !_showing!.success) return;
          if (widget.target(_showing!.id) == null) {
            _journal?.finished();
          } else {
            setState(() {});
          }
        });
      }
      if (target != null && rects != null && placed) {
        WidgetsBinding.instance.addPostFrameCallback((_) => _journal?.drawn()); // tip.shown, once (M8)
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
            placeAround: around == null ? null : [for (final r in around) r!],
            targetRadius: target.radius,
            side: target.side,
            title: t('tip.title', 'TIP'),
            step: target.step,
            sentence: target.sentence,
            understood: t('tip.understood', 'GOT IT'),
            successTitle: t('tip.success', "THAT'S IT!"),
            success: s.success,
            successSentence: target.successSentence,
            // In this host's coordinates, as the frames (M9).
            finger: target.finger == null ? null : _localFinger(target.finger!),
            avoid: [for (final r in target.avoid.map(_local)) ?r],
            onUnderstood: () => _journal?.understood(),
            onFinished: () => _journal?.finished(),
          ),
        );
      }
    }
    _postDrawn(overlay == null ? null : s);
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

/// [context]'s box on screen, or null when it is not laid out or not fully
/// inside the scroll view that shows it (a legend chip scrolled away — final
/// review, M4).
Rect? visibleRectOf(BuildContext? context) {
  if (context == null || !context.mounted) return null;
  final box = context.findRenderObject() as RenderBox?;
  if (box == null || !box.hasSize || !box.attached) return null;
  final rect = box.localToGlobal(Offset.zero) & box.size;
  final scrollable = Scrollable.maybeOf(context);
  final viewport = scrollable?.context.findRenderObject() as RenderBox?;
  if (viewport != null && viewport.hasSize && viewport.attached) {
    final clip = viewport.localToGlobal(Offset.zero) & viewport.size;
    if (!clip.inflate(0.5).contains(rect.topLeft) || !clip.inflate(0.5).contains(rect.bottomRight)) return null;
  }
  return rect;
}

