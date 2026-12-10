import 'dart:async';

import 'package:flutter/foundation.dart' show kIsWeb, defaultTargetPlatform;
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:purchases_flutter/purchases_flutter.dart';

import '../data/network_gate.dart';
import '../data/paywall_offer.dart';
import '../data/purchase_replies.dart';
import '../data/upsell_proposer.dart';
import '../providers/auth_provider.dart';
import '../providers/language_provider.dart';
import '../providers/premium_provider.dart';
import '../services/events_service.dart';
import '../services/purchase_service.dart';
import '../services/store_links.dart';
import '../theme/app_theme.dart';
import 'app_dialog.dart';
import 'connection_needed_dialog.dart';
import 'in_app_web_page.dart';
import 'keep_trackers_dialog.dart';
import 'message_dialog.dart';
import 'press_scale.dart';
import 'purchase_reply_dialog.dart';

/// A Premium wall: where the person met it (its event, `paywall.<event>`)
/// and the reason the paywall gives as its title.
enum Wall {
  trackerLimit('tracker_limit', 'premium.feature.trackers'),
  lockedTracker('locked_tracker', 'premium.feature.trackers'),
  themes('themes', 'premium.feature.themes'),
  cursor('cursor', 'premium.feature.cursor'),
  export('export', 'premium.feature.export'),
  stats('stats', 'premium.feature.stats'),
  globalStats('global_stats', 'premium.feature.stats'),
  noAds('no_ads', 'premium.feature.noAds'),
  listUpgrade('list_upgrade', 'premium.title'),
  settingsUpgrade('settings_upgrade', 'premium.title'),
  // Opened from the occasional Premium pop-up (chantier 6), one per reason:
  // a purchase is tied to the pop-up that led to it.
  upsellTrackers('upsell_trackers', 'premium.feature.trackers'),
  upsellStatsReady('upsell_stats_ready', 'premium.feature.stats'),
  upsellLinkFound('upsell_link_found', 'premium.feature.stats'),
  upsellYearEnd('upsell_year_end', 'premium.feature.export');

  const Wall(this.event, this.titleKey);

  /// The name the events carry (`paywall.<event>`, `purchase.<event>.…`).
  final String event;
  final String titleKey;

  /// The walls of the free tracker limit: they say it, under the title.
  bool get aboutTrackers => this == trackerLimit || this == lockedTracker || this == upsellTrackers;

  /// Opened from the Premium pop-up: not a wall met on the way — the
  /// pop-up's day is noted apart (chantier 6).
  bool get fromPopup => event.startsWith('upsell_');
}

/// The paywall, in one screen per wall (chantier 2, docs/PRICING.md « Le
/// paywall », CONFIRMATION decision 5): the reason as the title, the
/// benefits, the yearly card preselected and billed-first, the lifetime
/// card, the monthly as a link; the button, restore, terms, privacy and the
/// legal notice pinned under them. RevenueCat for the offers and the
/// purchase, the server for Premium (chantier 9, lot 4).
///
/// The purchase journey is told in events (fiche 7 of the register):
/// `paywall.<wall>` when it shows, `paywall.<wall>.pick.<plan>` when another
/// formula is chosen, `purchase.<wall>.<plan>.start`, then `.done`,
/// `.cancel`, `.pending`, `.owned` or `.error`.
class PaywallDialog extends StatefulWidget {
  const PaywallDialog({super.key, required this.wall, this.web = kIsWeb, this.header, this.examples});

  final Wall wall;

  /// Shown above the benefits: room for what a pop-up adds (chantier 6).
  final Widget? header;

  /// Example cards (the stats wall opened from the Stats page, chantier 5,
  /// lot 2): a strip swiped sideways under the title, in the benefits'
  /// place, low enough to leave the yearly card in view.
  final List<Widget>? examples;

  /// The web build: no store here — the two store buttons instead.
  final bool web;

  /// Where the events go — a test's list in the tests.
  @visibleForTesting
  static Future<void> Function(String name) track = defaultTrack;
  static Future<void> defaultTrack(String name) => EventsService().track(name);

  /// Shows the [wall]: true when the person is Premium as it closes.
  static Future<bool> show(BuildContext context, {required Wall wall, bool web = kIsWeb, Widget? header, List<Widget>? examples}) async {
    final result = await showAppDialog<bool>(
      context: context,
      builder: (_) => PaywallDialog(wall: wall, web: web, header: header, examples: examples),
    );
    return result ?? false;
  }

  /// The trial's days the store offers this person on the formula the
  /// paywall preselects, null when none or unknown: the Premium pop-up's
  /// button says them (chantier 6).
  static Future<int?> trialOffered(PremiumProvider premium) async {
    try {
      if (!await premium.ensureIdentified().timeout(const Duration(seconds: 8))) return null;
      final purchases = premium.purchaseService;
      final packages = (await purchases.loadOfferings())?.current?.availablePackages ?? const <Package>[];
      final eligible = await purchases.eligibleForTrial([for (final p in packages) p.storeProduct]);
      final chosen = PaywallOffer.from(packages, eligible: eligible, t: (key) => key).preselected;
      if (chosen == null || !eligible.contains(chosen.storeProduct.identifier)) return null;
      return trialDays(chosen.storeProduct);
    } catch (e) {
      debugPrint('PaywallDialog: trial not known: ${e.runtimeType}');
      return null;
    }
  }

  @override
  State<PaywallDialog> createState() => _PaywallDialogState();
}

/// The formula of [p], as the events name it.
String planOf(Package p) => switch (p.packageType) {
      PackageType.monthly => 'monthly',
      PackageType.annual => 'yearly',
      PackageType.lifetime => 'lifetime',
      _ => 'other',
    };

class _PaywallDialogState extends State<PaywallDialog> {
  static const _termsUrl = 'https://diandian.overridedev.com/terms';
  static const _privacyUrl = 'https://diandian.overridedev.com/privacy';

  PaywallOffer? _offer;
  Package? _selected;
  bool _loading = true;
  bool _offline = false;
  bool _purchasing = false;
  bool _failed = false;

  /// A purchase or a restore is under way, from the tap on: a second tap
  /// starts nothing (review, I-2). The spinner ([_purchasing]) comes once
  /// the store is asked.
  bool _busy = false;

  /// RevenueCat did not know the account in time: nothing was opened, nothing charged.
  bool _notReady = false;

  String get _wall => widget.wall.event;

  @override
  void initState() {
    super.initState();
    unawaited(PaywallDialog.track('paywall.$_wall'));
    // A wall met today: no Premium pop-up today (chantier 6).
    if (!widget.wall.fromPopup) unawaited(PaywallSeen.note());
    if (widget.web) {
      _loading = false;
    } else {
      unawaited(_load());
    }
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _failed = false;
      _notReady = false;
    });
    final offline = await NetworkGate.seemsOffline();
    if (!mounted) return;
    final premium = context.read<PremiumProvider>();
    final purchases = premium.purchaseService;
    PaywallOffer? offer;
    try {
      // Identified as this session's account, never the previous one's (lot 4, I4).
      final ready = await premium.ensureIdentified().timeout(const Duration(seconds: 8));
      final packages = ready ? (await purchases.loadOfferings())?.current?.availablePackages ?? const <Package>[] : const <Package>[];
      final eligible = await purchases.eligibleForTrial([for (final p in packages) p.storeProduct]);
      if (!mounted) return;
      offer = PaywallOffer.from(packages, eligible: eligible, t: context.read<LanguageProvider>().t);
    } catch (e) {
      debugPrint('PaywallDialog: offers not loaded: ${e.runtimeType}');
    }
    if (!mounted) return;
    setState(() {
      _offline = offline;
      _offer = offer;
      _selected = offer?.preselected;
      _loading = false;
    });
  }

  void _pick(Package p) {
    if (identical(p, _selected)) return;
    unawaited(PaywallDialog.track('paywall.$_wall.pick.${planOf(p)}'));
    setState(() {
      _selected = p;
      _failed = false;
      _notReady = false;
    });
  }

  Future<void> _buy() async {
    final pkg = _selected;
    if (pkg == null || _busy) return;
    _busy = true;
    try {
      await _buying(pkg);
    } finally {
      _busy = false;
    }
  }

  Future<void> _buying(Package pkg) async {
    void idle() {
      if (mounted) setState(() => _purchasing = false);
    }

    if (await ConnectionNeededDialog.blockIfOffline(context)) return;
    if (!mounted) return;
    setState(() {
      _purchasing = true;
      _failed = false;
      _notReady = false;
    });
    final premium = context.read<PremiumProvider>();
    final lang = context.read<LanguageProvider>();
    final invisible = context.read<AuthProvider?>()?.isInvisible ?? false;
    // Held now: whatever comes back is said, even if this screen went (review, I-3).
    final navigator = Navigator.of(context);
    final plan = planOf(pkg);
    // Started once the store's sheet is about to open: the account known to RevenueCat.
    if (!await premium.ensureIdentified()) {
      if (mounted) {
        setState(() {
          _purchasing = false;
          _notReady = true;
        });
      }
      return;
    }
    unawaited(PaywallDialog.track('purchase.$_wall.$plan.start'));
    final attempt = await premium.purchasePackage(pkg);
    idle();
    if (!mounted) {
      // Gone meanwhile: a charge is never left unsaid.
      if (attempt.outcome == PurchaseOutcome.bought && navigator.mounted) {
        unawaited(PaywallDialog.track('purchase.$_wall.$plan.done'));
        final reply = purchaseReply(attempt, invisible: invisible, apple: PurchaseReplies.apple, t: lang.t);
        await (reply == null
            ? MessageDialog.show(navigator.context, message: lang.t('premium.pending.${PurchaseReplies.apple ? 'apple' : 'google'}'))
            : PurchaseReplies.say(navigator.context, reply));
      }
      return;
    }
    final store = PurchaseReplies.apple ? 'apple' : 'google';
    switch (attempt.outcome) {
      case PurchaseOutcome.cancelled:
        unawaited(PaywallDialog.track('purchase.$_wall.$plan.cancel'));
      case PurchaseOutcome.failed:
        unawaited(PaywallDialog.track('purchase.$_wall.$plan.error'));
        setState(() => _failed = true);
      case PurchaseOutcome.pending:
        unawaited(PaywallDialog.track('purchase.$_wall.$plan.pending'));
        await _closeSaying(lang.t('premium.pending.$store'));
      case PurchaseOutcome.owned:
        // Case 31: the store has it already — then as a restore.
        unawaited(PaywallDialog.track('purchase.$_wall.$plan.owned'));
        await _restoring(); // inside this purchase's lock
      case PurchaseOutcome.bought:
        unawaited(PaywallDialog.track('purchase.$_wall.$plan.done'));
        final reply = purchaseReply(attempt, invisible: invisible, apple: PurchaseReplies.apple, t: lang.t);
        if (reply == null) {
          // Bought, but not Premium on the store's word yet: never silence after a charge.
          await _closeSaying(lang.t('premium.pending.$store'));
          return;
        }
        // The answer is said once the paywall has closed (cases 12, 28, 31).
        navigator.pop(true);
        await PurchaseReplies.say(navigator.context, reply);
    }
  }

  Future<void> _closeSaying(String message) async {
    final navigator = Navigator.of(context);
    navigator.pop(false);
    if (navigator.mounted) await MessageDialog.show(navigator.context, message: message);
  }

  Future<void> _restore() async {
    if (_busy) return;
    _busy = true; // from the tap on (review, I-2)
    try {
      await _restoring();
    } finally {
      _busy = false;
    }
  }

  Future<void> _restoring() async {
    if (await ConnectionNeededDialog.blockIfOffline(context)) return;
    if (!mounted) return;
    setState(() => _purchasing = true);
    final attempt = await context.read<PremiumProvider>().restorePurchases();
    if (!mounted) return;
    setState(() => _purchasing = false);
    // Always an answer (cases 32 to 36); the paywall closes when Premium came.
    final reply = restoreReply(attempt,
        invisible: context.read<AuthProvider?>()?.isInvisible ?? false, apple: PurchaseReplies.apple, t: context.read<LanguageProvider>().t);
    final navigator = Navigator.of(context);
    if (attempt.sdkFound) navigator.pop(true);
    await PurchaseReplies.say(attempt.sdkFound ? navigator.context : context, reply);
  }

  void _openLegal(String base, String title) {
    final lang = context.read<LanguageProvider>();
    showInAppWebPage(context, uri: localizedDianDianUri(base, lang.lang), title: title);
  }

  /// The example cards, one page each, the next one peeking.
  Widget _examples(List<Widget> examples, {required bool short}) => SizedBox(
        key: const Key('paywall.examples'),
        height: short ? 92 : 120,
        child: PageView(
          controller: _examplesPage,
          padEnds: false,
          children: [
            for (final e in examples)
              Padding(
                padding: const EdgeInsets.only(right: 8),
                // A card taller than the strip is made smaller, never cut.
                child: LayoutBuilder(
                  builder: (context, box) => FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.topCenter,
                    child: SizedBox(width: box.maxWidth, child: e),
                  ),
                ),
              ),
          ],
        ),
      );

  final _examplesPage = PageController(viewportFraction: 0.9);

  @override
  void dispose() {
    _examplesPage.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final lang = context.read<LanguageProvider>();
    final offer = _offer;
    final canBuy = !widget.web && !_loading && !_offline && offer != null && !offer.isEmpty;
    // A short screen (an iPhone SE): no icon, tighter gaps — a price stays in view (review, I-4).
    final short = MediaQuery.sizeOf(context).height < 700;
    final examples = widget.examples ?? const <Widget>[];
    // Not closed while a purchase is being made and checked: its answer is always said (review, I-3).
    return PopScope(
      canPop: !_purchasing,
      child: AppDialog(
      // Restore on the close button's row, its words where the text starts: a
      // line of the footer given back to the formulas (2.0.0, device test).
      header: Row(
        children: [
          // The room the close button leaves; larger text wraps, never overflows.
          Expanded(
            child: Align(
              alignment: Alignment.centerLeft,
              child: widget.web ? null : Padding(padding: const EdgeInsets.only(left: 12), child: _link(lang.t('premium.restore'), _restore)),
            ),
          ),
          Semantics(
            button: true,
            label: lang.t('common.cancel'),
            child: PressScale(
              behavior: HitTestBehavior.opaque,
              onTap: _purchasing ? null : () => Navigator.of(context).pop(false),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(14, 12, 14, 8),
                child: Icon(Icons.close, size: 18, color: AppColors.textMuted),
              ),
            ),
          ),
        ],
      ),
      footer: widget.web ? null : _footer(lang, canBuy: canBuy),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 380),
        child: Stack(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (widget.header != null) ...[widget.header!, const SizedBox(height: 10)],
                  // The example cards are the picture: no icon over the title, the lifetime card in view (2.0.0).
                  if (!short && examples.isEmpty) ...[
                    Icon(Icons.workspace_premium, size: 30, color: AppColors.accent),
                    const SizedBox(height: 6),
                  ],
                  Text(lang.t(widget.wall.titleKey),
                      style: AppFonts.pixel(fontSize: 17, color: AppColors.title), textAlign: TextAlign.center),
                  if (widget.wall.aboutTrackers) ...[
                    const SizedBox(height: 6),
                    Text(lang.t('premium.trackerLimit'),
                        style: AppFonts.dot(fontSize: 12, color: AppColors.textMuted), textAlign: TextAlign.center),
                  ],
                  SizedBox(height: short ? 8 : 10),
                  if (examples.isNotEmpty) ...[
                    _examples(examples, short: short),
                    // The rest of Premium in one compact line, where the screen is tall enough.
                    if (!short) ...[const SizedBox(height: 6), _also(lang)],
                    SizedBox(height: short ? 8 : 10),
                  ],
                  if (examples.isEmpty) ...[
                    _benefits(lang, short: short),
                    SizedBox(height: short ? 8 : 10),
                  ],
                  ..._offers(lang),
                  if (widget.wall == Wall.lockedTracker) _keepTrackersLink(lang),
                ],
              ),
            ),
            if (_purchasing)
              Positioned.fill(
                child: IgnorePointer(
                  child: Center(
                    child: SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: AppColors.accent)),
                  ),
                ),
              ),
          ],
        ),
      ),
      ),
    );
  }

  List<Widget> _offers(LanguageProvider lang) {
    if (widget.web) {
      return [
        Text(lang.t('premium.downloadApp'), style: AppFonts.dot(fontSize: 12, color: AppColors.text), textAlign: TextAlign.center),
        const SizedBox(height: 12),
        _storeButtons(),
      ];
    }
    if (_loading) {
      return [
        Padding(
          padding: const EdgeInsets.all(20),
          child: SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2, color: AppColors.accent)),
        ),
      ];
    }
    final retry = Semantics(
      button: true,
      child: PressScale(
        onTap: _load,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 16),
          child: Text(lang.t('common.retry'), style: AppFonts.pixel(fontSize: 12, color: AppColors.accent)),
        ),
      ),
    );
    if (_offline) {
      // Back online without leaving: try again here (review, m8).
      return [
        Text(lang.t('net.purchaseLater'), style: AppFonts.dot(fontSize: 12, color: AppColors.textMuted), textAlign: TextAlign.center),
        retry,
      ];
    }
    final offer = _offer;
    if (offer == null || offer.isEmpty) {
      return [
        Text(lang.t('premium.noOffer'), style: AppFonts.dot(fontSize: 12, color: AppColors.text), textAlign: TextAlign.center),
        retry,
      ];
    }
    final monthly = offer.monthly;
    return [
      for (final card in [offer.yearly, offer.lifetime].whereType<OfferCard>())
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: _OfferTile(card: card, selected: identical(card.package, _selected), onTap: () => _pick(card.package)),
        ),
      if (monthly != null)
        identical(monthly.package, _selected)
            ? _OfferTile(card: monthly, selected: true, onTap: () {})
            : Semantics(
                button: true,
                selected: false,
                child: PressScale(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => _pick(monthly.package),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
                    child: Text(offer.monthlyLink!,
                        style: AppFonts.dot(fontSize: 12, color: AppColors.textMuted).copyWith(decoration: TextDecoration.underline)),
                  ),
                ),
              ),
      if (_failed || _notReady) ...[
        const SizedBox(height: 8),
        // Not ready: no store sheet opened, nothing was charged (review, m9).
        Text(lang.t(_notReady ? 'email.network' : 'premium.failed'),
            style: AppFonts.dot(fontSize: 12, color: AppColors.btnResetText), textAlign: TextAlign.center),
      ],
    ];
  }

  /// Under the example cards: what else Premium gives, in a line.
  Widget _also(LanguageProvider lang) => Text(
        lang.t('paywall.also').replaceAll('{list}', [for (final k in _benefitKeys) if (k != widget.wall.titleKey) lang.t(k)].join(' · ')),
        key: const Key('paywall.also'),
        style: AppFonts.dot(fontSize: 11, color: AppColors.textMuted),
        textAlign: TextAlign.center,
      );

  static const _benefitKeys = [
    'premium.feature.trackers',
    'premium.feature.themes',
    'premium.feature.cursor',
    'premium.feature.export',
    'premium.feature.stats',
    'premium.feature.noAds',
  ];

  Widget _benefits(LanguageProvider lang, {bool short = false}) {
    final items = [
      (Icons.grid_view, 'premium.feature.trackers'),
      (Icons.palette, 'premium.feature.themes'),
      (Icons.pets, 'premium.feature.cursor'),
      (Icons.image, 'premium.feature.export'),
      (Icons.bar_chart, 'premium.feature.stats'),
      (Icons.block, 'premium.feature.noAds'),
    ].where((it) => it.$2 != widget.wall.titleKey); // the title's own is not said twice
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final it in items)
          Padding(
            padding: EdgeInsets.only(bottom: short ? 2 : 4),
            child: Row(children: [
              Icon(it.$1, size: 14, color: AppColors.accent),
              const SizedBox(width: 8),
              Expanded(child: Text(lang.t(it.$2), style: AppFonts.dot(fontSize: 12, color: AppColors.text))),
            ]),
          ),
      ],
    );
  }

  Widget _keepTrackersLink(LanguageProvider lang) => Semantics(
        button: true,
        child: PressScale(
          behavior: HitTestBehavior.opaque,
          onTap: () {
            final navigator = Navigator.of(context);
            navigator.pop(false);
            KeepTrackersDialog.show(navigator.context, maxTrackers: PremiumProvider.maxFreeTrackers);
          },
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Text(lang.t('keep.change'), style: AppFonts.dot(fontSize: 13, color: AppColors.accent), textAlign: TextAlign.center),
          ),
        ),
      );

  /// Pinned under the scrolling part: the price billed, the button, terms ·
  /// privacy, the legal notice — always next to the button (Apple 3.1.2).
  /// Restore is on the close button's row.
  Widget _footer(LanguageProvider lang, {required bool canBuy}) {
    final selected = _selected;
    final offer = _offer;
    final card = [offer?.yearly, offer?.lifetime, offer?.monthly].whereType<OfferCard>().where((c) => identical(c.package, selected)).firstOrNull;
    // AppDialog pads it already, the sides too (review, I-4: the notice was squeezed).
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        // The price billed for the formula chosen, always in view next to the button (review, I-4);
        // with a trial, its line says that price: one line, not the price twice (2.0.0).
        if (canBuy && card != null) ...[
          if (card.trial case final trial?)
            Text(trial, style: AppFonts.dot(fontSize: 11, color: AppColors.accent), textAlign: TextAlign.center)
          else
            Text(card.price, style: AppFonts.pixel(fontSize: 12, color: AppColors.title), textAlign: TextAlign.center),
          const SizedBox(height: 4),
        ],
        if (canBuy)
          PressScale(
            onTap: _purchasing ? null : _buy,
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(vertical: 13),
              decoration: BoxDecoration(color: _purchasing ? AppColors.dotEmpty : AppColors.accent, borderRadius: BorderRadius.circular(8)),
              child: Center(
                child: Text(
                  selected?.packageType == PackageType.lifetime ? lang.t('premium.purchase') : lang.t('premium.subscribe'),
                  style: AppFonts.pixel(fontSize: 13, color: Colors.white),
                ),
              ),
            ),
          ),
        const SizedBox(height: 2),
        // Terms · privacy; restore on the close button's row, no dot left at a line's end (review, m7).
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Flexible(child: _link(lang.t('premium.terms'), () => _openLegal(_termsUrl, lang.t('premium.terms')))),
            _dot(),
            Flexible(child: _link(lang.t('premium.privacy'), () => _openLegal(_privacyUrl, lang.t('premium.privacy')))),
          ],
        ),
        if (canBuy) ...[
          const SizedBox(height: 4),
          Text(lang.t(PaywallOffer.disclaimerKey()),
              style: AppFonts.dot(fontSize: 9, color: AppColors.textMuted).copyWith(height: 1.35), textAlign: TextAlign.center),
        ],
      ],
    );
  }

  /// A link of the footer: a tap target of about 40 px (review, m6).
  Widget _link(String label, VoidCallback onTap) => Semantics(
        button: true,
        child: PressScale(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 11),
            child: Text(label, style: AppFonts.dot(fontSize: 11, color: AppColors.textMuted), textAlign: TextAlign.center),
          ),
        ),
      );

  Widget _dot() => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 4),
        child: Text('·', style: AppFonts.pixel(fontSize: 10, color: AppColors.textMuted)),
      );

  Widget _storeButtons() {
    final platform = defaultTargetPlatform;
    final isIOS = platform == TargetPlatform.iOS || platform == TargetPlatform.macOS;
    final isAndroid = platform == TargetPlatform.android;
    return Wrap(
      alignment: WrapAlignment.center,
      spacing: 12,
      children: [
        if (!isAndroid) _StoreButton(icon: Icons.apple, label: 'App Store', onOpen: StoreLinks.openAppStore),
        if (!isIOS) _StoreButton(icon: Icons.shop, label: 'Google Play', onOpen: StoreLinks.openPlayStore),
      ],
    );
  }
}

/// A formula: its name, its billed price (the largest text), and under it,
/// smaller, what it comes to, what it saves, and the trial when the person
/// may have it.
class _OfferTile extends StatelessWidget {
  const _OfferTile({required this.card, required this.selected, required this.onTap});

  final OfferCard card;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      label: [card.label, card.price, card.detail, card.badge, card.trial].whereType<String>().join(', '),
      excludeSemantics: true,
      child: PressScale(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: selected ? AppColors.accent.withValues(alpha: 0.12) : AppColors.shell,
          border: Border.all(color: selected ? AppColors.accent : AppColors.shellBorder, width: selected ? 1.5 : 1),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Container(
                width: 14,
                height: 14,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(color: selected ? AppColors.accent : AppColors.dotBorder, width: 1.5),
                  color: selected ? AppColors.accent : Colors.transparent,
                ),
                child: selected ? const Icon(Icons.check, size: 9, color: Colors.white) : null,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(children: [
                    Expanded(child: Text(card.label, style: AppFonts.pixel(fontSize: 11, color: AppColors.text))),
                    if (card.badge != null) Text(card.badge!, style: AppFonts.dot(fontSize: 10, color: AppColors.accent)),
                  ]),
                  const SizedBox(height: 3),
                  Text(card.price, style: AppFonts.pixel(fontSize: 14, color: AppColors.title)),
                  if (card.detail != null) ...[
                    const SizedBox(height: 2),
                    Text(card.detail!, style: AppFonts.dot(fontSize: 11, color: AppColors.textMuted)),
                  ],
                  if (card.trial != null) ...[
                    const SizedBox(height: 4),
                    Text(card.trial!, style: AppFonts.dot(fontSize: 11, color: AppColors.accent)),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
      ),
    );
  }
}

class _StoreButton extends StatelessWidget {
  const _StoreButton({required this.icon, required this.label, required this.onOpen});

  final IconData icon;
  final String label;
  final Future<void> Function() onOpen;

  @override
  Widget build(BuildContext context) {
    return PressScale(
      onTap: onOpen,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: AppColors.inputBg,
          border: Border.all(color: AppColors.inputBorder),
          borderRadius: BorderRadius.circular(6),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(icon, size: 16, color: AppColors.accent),
          const SizedBox(width: 6),
          Text(label, style: AppFonts.dot(fontSize: 12, color: AppColors.accent)),
        ]),
      ),
    );
  }
}
