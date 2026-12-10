import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:uuid/uuid.dart';

import '../data/found_keys.dart';
import '../providers/auth_provider.dart';
import '../providers/language_provider.dart';
import '../services/api_service.dart';
import '../services/sync_service.dart';
import '../theme/app_theme.dart';
import '../providers/pages_provider.dart';
import '../providers/premium_provider.dart';
import '../widgets/edge_scroll.dart';
import '../widgets/dotted_background.dart';
import '../widgets/keep_trackers_dialog.dart';
import '../widgets/message_dialog.dart';
import '../widgets/press_scale.dart';
import '../widgets/refusal_text.dart';
import '../widgets/purchase_reply_dialog.dart';

/// « Ce compte existe déjà » (chantier 9, lot 3, cases 15 to 22): shown
/// before any join, even of an empty phone — never a silent switch. The
/// phone's queue leaves first: the server never judges it on an incomplete
/// copy, and « Connexion impossible, réessayez » when it cannot. Then what
/// each side holds and what will happen; « Continuer » joins and lands on the
/// account, « Annuler » changes nothing anywhere.
///
/// The same screen joins two invisible accounts by a key found on the phone
/// ([found], chantier 9, lot 5, cases 81 and 82): the phone's account goes
/// into the one whose key it holds. And when the phone's account is a copy
/// returning to its original (case 85), the trackers it copied are not
/// added: what was done to them since is replayed on the original first.
class AccountExistsScreen extends StatefulWidget {
  /// The identity proved (« J'ai déjà un compte », case 77) — or [found].
  final IdentityProof? proof;

  /// The key found on the phone, and the account it opens.
  final FoundAccount? found;

  /// Case 77: the address just proved belongs to another account of mine;
  /// « Réunir » brings that account's trackers into this one, which takes
  /// its address. The other account is the side whose trackers are added.
  final bool merge;

  /// Sends what the phone still has queued; true when nothing is left
  /// (by default, [SyncService.readyForAccountChange]).
  final Future<bool> Function()? ready;

  /// Whether the phone's account was made from a copy whose original still
  /// exists (by default, [SyncService.originOf]).
  final Future<bool> Function()? isCopy;

  /// Writes on the original's copy what was done since (by default,
  /// [SyncService.replayOntoOrigin]).
  final Future<int?> Function()? replay;

  const AccountExistsScreen({super.key, this.proof, this.found, this.merge = false, this.ready, this.isCopy, this.replay})
      : assert((proof == null) != (found == null), 'a proof, or a key found');

  @override
  State<AccountExistsScreen> createState() => _AccountExistsScreenState();
}

enum _State { preparing, unreachable, shown }

class _AccountExistsScreenState extends State<AccountExistsScreen> {
  _State _state = _State.preparing;
  Map<String, dynamic>? _summary;
  bool _busy = false;

  /// One number for every try of « Continuer »: a lost answer gets the same one (case 22).
  final String _requestId = const Uuid().v4();

  LanguageProvider get _lang => context.read<LanguageProvider>();
  AuthProvider get _auth => context.read<AuthProvider>();

  Future<bool> _ready() async {
    if (widget.ready != null) return widget.ready!();
    final sync = context.read<SyncService?>();
    return sync == null || await sync.readyForAccountChange();
  }

  Future<bool> _isCopy() async {
    if (widget.merge) return false;
    if (widget.isCopy != null) return widget.isCopy!();
    final sync = context.read<SyncService?>();
    final userId = _auth.userId;
    return sync != null && userId != null && await sync.originOf(userId) != null;
  }

  /// The account joined is the original of this phone's copy (the server
  /// said so: `replayed`): its trackers are replayed, not added.
  bool _replays = false;
  bool _otherDevice = false;

  /// The account this phone was on when the screen opened: landing on
  /// another meanwhile (this join's lost answer, asked again by the key —
  /// review of lot 3, I1) closes the screen; the app says the rest.
  late final String? _from = context.read<AuthProvider>().userId;
  bool _left = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final auth = context.watch<AuthProvider>();
    if (!_left && !widget.merge && auth.isAuthenticated && auth.userId != null && auth.userId != _from) {
      _left = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _closeDownToList();
      });
    }
  }

  @override
  void initState() {
    super.initState();
    _from;
    _prepare();
  }

  Future<void> _prepare() async {
    setState(() => _state = _State.preparing);
    try {
      if (!await _ready()) throw const ApiUnreachable();
      final copy = await _isCopy();
      final found = widget.found;
      final summary = found != null ? await _auth.keysPreview(found, copy: copy) : await _auth.joinPreview(widget.proof!.token, copy: copy);
      if (!mounted) return;
      // Case 55: joining an account takes the key away from this account's
      // other device — said before. (Joined by the key, they go on.)
      final devices = found == null && !widget.merge ? await _auth.devices() : null;
      if (!mounted) return;
      setState(() {
        _summary = summary;
        _replays = copy && ((summary['replayed'] as num?) ?? 0) > 0;
        _otherDevice = (devices?.length ?? 1) > 1;
        _state = _State.shown;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      if (e.statusCode >= 500) {
        setState(() => _state = _State.unreachable);
        return;
      }
      await MessageDialog.show(context, message: refusalText(_lang, e, proof: true));
      if (mounted) Navigator.of(context).pop();
    } catch (_) {
      if (mounted) setState(() => _state = _State.unreachable);
    }
  }

  Future<void> _continue() async {
    if (_busy) return;
    setState(() => _busy = true);
    String? problem;
    var closes = false;
    final sync = context.read<SyncService?>();
    try {
      // What was written meanwhile leaves too, before the join.
      if (!await _ready()) throw const ApiUnreachable();
      if (widget.merge) {
        await _merged(await _auth.merge(widget.proof!.token, requestId: _requestId));
        return;
      }
      // A copy returning to its original: what was done since is written
      // on the original's copy first — asked again, it writes nothing more.
      // `copy` makes the server leave those trackers out of the join: said
      // only once their difference IS written. When it cannot be (the
      // original's copy is not on the phone any more), the join is the
      // ordinary one — its trackers are added, never lost (review of lot
      // 5, I6).
      var copy = false;
      if (_replays) {
        final replay = widget.replay;
        copy = (replay != null ? await replay() : await sync?.replayOntoOrigin()) != null;
      }
      final found = widget.found;
      if (found != null) {
        await _auth.keysJoin(found, requestId: _requestId, copy: copy);
      } else {
        await _auth.join(widget.proof!.token, requestId: _requestId, copy: copy);
      }
      _closeDownToList();
      return;
    } on ApiException catch (e) {
      // A server error on the way (5xx) is no answer: the same request again.
      if (e.statusCode >= 500) {
        problem = _lang.t('email.network');
      } else {
        problem = refusalText(_lang, e, proof: true);
        closes = true; // refused: nothing was done, and the proof no longer serves
      }
    } catch (_) {
      problem = _lang.t('email.network');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
    if (!mounted) return;
    await MessageDialog.show(context, message: problem);
    if (closes && mounted) Navigator.of(context).pop();
  }

  /// « Réunir » done: the trackers arrive by the next read; « Adresse
  /// changée. », the count, then the choice of the open trackers when the
  /// free account is over the limit (rule « Limite gratuite »).
  Future<void> _merged(JoinLanding landing) async {
    final added = landing.added;
    final sync = context.read<SyncService?>();
    if (sync != null) await sync.revalidate();
    if (!mounted) return;
    await MessageDialog.show(
      context,
      message: added == 0 ? _lang.t('account.address.changed') : _count('account.address.merged', added),
    );
    if (!mounted) return;
    final premium = context.read<PremiumProvider?>();
    final pages = context.read<PagesProvider?>();
    // Only when this addition went over the limit (case 19), not for an account already over it.
    if (added > 0 && premium != null && pages != null && !premium.isPremium && pages.pages.length > PremiumProvider.maxFreeTrackers) {
      await KeepTrackersDialog.show(context, maxTrackers: PremiumProvider.maxFreeTrackers);
    }
    // What the merge did with a purchase (lot 4): the store's purchases
    // synced when RevenueCat did not follow, the one too many said (case 26).
    if (!landing.purchaseFollowed && premium != null) unawaited(premium.followPurchasesAfterJoin());
    final double = landing.double;
    if (double != null && mounted) await PurchaseReplies.sayDouble(context, double);
    _closeDownToList();
  }

  /// Back to the list: this screen and what is under it, once. The join's
  /// answer and the account changing both close it, and the second, coming
  /// while it slides away, would take what came above meanwhile — the
  /// app's « 1 tracker added » (device check-list, 2026-12-09).
  void _closeDownToList() {
    if (!mounted || !(ModalRoute.of(context)?.isActive ?? false)) return;
    Navigator.of(context).popUntil((route) => route.isFirst);
  }

  String _count(String key, int n) => n == 1 ? _lang.t('$key.one') : _lang.t('$key.other').replaceAll('{n}', '$n');

  /// « 2 trackers · 14 points · Premium »
  String _side(Map<String, dynamic> side) => [
        _count('exists.trackers', (side['trackers'] as num).toInt()),
        _count('exists.points', (side['points'] as num).toInt()),
        if (side['premium'] == true) 'Premium',
      ].join(' · ');

  List<String> _sentences(Map<String, dynamic> s) {
    final phone = (s['phone'] as Map).cast<String, dynamic>();
    final added = (s['added'] as num).toInt();
    final all = added == (phone['trackers'] as num).toInt();
    final addedKey = widget.merge ? 'exists.merge' : 'exists.added';
    final replayed = ((s['replayed'] as num?) ?? 0).toInt();
    return [
      // A copy returning to its original: never counted as « identiques ».
      if (replayed > 0) _count('exists.replayed', replayed),
      if (added > 0) _count(all && replayed == 0 ? '$addedKey.all' : '$addedKey.some', added),
      // Of this phone only: case 77's other account has data by definition.
      if (s['emptyNotKept'] == true && !widget.merge) _count('exists.empty', (phone['trackers'] as num).toInt()),
      if ((s['identical'] as num) > 0) _count('exists.identical', (s['identical'] as num).toInt()),
      if ((s['sameName'] as num) > 0) _count('exists.sameName', (s['sameName'] as num).toInt()),
      if (phone['premium'] == true) _lang.t('exists.premiumFollows'),
      if (s['overFree'] == true) _lang.t('exists.overFree'),
      // Case 77: this phone stays on its account, its settings stay.
      if (s['settingsDiffer'] == true && !widget.merge) _lang.t('exists.settings'),
      if (_otherDevice) _lang.t('identity.otherDevice'),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final lang = context.watch<LanguageProvider>();
    final summary = _summary;
    return PopScope(
      canPop: !_busy,
      child: PaperPage(
        body: SafeArea(
          bottom: false, // the scroll runs to the edge (edgeScrollPadding)
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24),
            child: switch (_state) {
              _State.preparing => Center(child: CircularProgressIndicator(strokeWidth: 2.5, color: AppColors.accent)),
              _State.unreachable => Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(lang.t('email.network'), textAlign: TextAlign.center, style: AppFonts.dot(fontSize: 14, color: AppColors.text)),
                    const SizedBox(height: 24),
                    _button(lang.t('exists.retry'), _prepare, primary: true),
                    const SizedBox(height: 12),
                    _button(lang.t('common.cancel'), () => Navigator.of(context).pop()),
                  ],
                ),
              _State.shown => ListView(
                  padding: edgeScrollPadding(context, const EdgeInsets.symmetric(vertical: 32)),
                  children: [
                    Text(lang.t('exists.title'), textAlign: TextAlign.center, style: AppFonts.pixel(fontSize: 18, color: AppColors.text)),
                    const SizedBox(height: 28),
                    _line(lang.t(widget.merge ? 'exists.other' : 'exists.phone'), _side((summary!['phone'] as Map).cast<String, dynamic>())),
                    const SizedBox(height: 14),
                    _line(lang.t('exists.account'), _side((summary['account'] as Map).cast<String, dynamic>())),
                    const SizedBox(height: 28),
                    for (final sentence in _sentences(summary)) ...[
                      Text(sentence, style: AppFonts.dot(fontSize: 13, color: AppColors.text)),
                      const SizedBox(height: 10),
                    ],
                    const SizedBox(height: 24),
                    Opacity(
                      opacity: _busy ? 0.4 : 1,
                      child: IgnorePointer(
                        ignoring: _busy,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            _button(lang.t(widget.merge ? 'exists.merge' : 'email.continue'), _continue, primary: true),
                            const SizedBox(height: 12),
                            _button(lang.t('common.cancel'), () => Navigator.of(context).pop()),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
            },
          ),
        ),
      ),
    );
  }

  Widget _line(String label, String value) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: AppFonts.dot(fontSize: 12, color: AppColors.textMuted)),
          const SizedBox(height: 4),
          Text(value, style: AppFonts.pixel(fontSize: 13, color: AppColors.text)),
        ],
      );

  Widget _button(String label, VoidCallback onTap, {bool primary = false}) => PressScale(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 12),
          decoration: BoxDecoration(
            color: primary ? AppColors.btnAdd : AppColors.inputBg,
            border: Border.all(color: primary ? AppColors.btnAddBorder : AppColors.inputBorder),
            borderRadius: BorderRadius.circular(6),
          ),
          child: Center(
            child: Text(label, textAlign: TextAlign.center, style: AppFonts.pixel(fontSize: 13, color: primary ? AppColors.btnAddText : AppColors.text)),
          ),
        ),
      );
}
