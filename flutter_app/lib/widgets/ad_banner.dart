import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';
import 'package:provider/provider.dart';

import '../providers/language_provider.dart';
import '../providers/premium_provider.dart';
import '../services/ad_consent.dart';
import '../services/ad_service.dart';
import '../theme/app_theme.dart';
import 'premium_gate_dialog.dart';

/// A banner ad shown only for free users on mobile. With a [width] (the
/// space it may fill, landscape tablets), the banner is the anchored
/// adaptive size for that width — wider and taller than the 320 × 50 one —
/// and reloads when the width changes (a rotation).
///
/// Before its first ad, the consent (chantier 11): only for an account
/// whose Premium state is known and free, Google's form where it is
/// required, and only then the ads SDK ([AdConsent]). Every load goes
/// through [_AdBannerWidgetState._maybeLoad]: `BannerAd.load` starts the
/// SDK by itself.
class AdBannerWidget extends StatefulWidget {
  final double? width;

  const AdBannerWidget({super.key, this.width});

  /// The room a portrait screen keeps free at its bottom, above the system
  /// bar, for the banner of a free account: the standard 320 × 50 banner and
  /// its margins. Kept whether or not an ad has loaded, so the screen does
  /// not jump when one arrives; 0 when no banner can show.
  static double reservedHeight({required bool premium}) =>
      kIsWeb || AdService().isDisabled || premium ? 0 : AdSize.banner.height + 2 * AdBannerFrame.margin;

  @override
  State<AdBannerWidget> createState() => _AdBannerWidgetState();
}

class _AdBannerWidgetState extends State<AdBannerWidget> {
  BannerAd? _bannerAd;
  bool _isLoaded = false;
  /// The consent is being asked for this banner.
  bool _asking = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _maybeLoad(); // the Premium state, or the screen's route, changed
  }

  /// The one way to an ad: a known free account, the consent asked, the
  /// ads allowed.
  void _maybeLoad() {
    if (kIsWeb || AdService().isDisabled || _bannerAd != null || _asking) return;
    final premium = context.read<PremiumProvider>();
    if (premium.isPremium || !premium.premiumKnown) return;
    final route = ModalRoute.of(context);
    _asking = true;
    AdConsent().ready(isOnTop: () {
      // Gone, Premium meanwhile (a purchase under the paywall), or another
      // account whose state is not known yet (a join under a window — final
      // review, I1): no form, no ads.
      if (!mounted || !_free()) return null;
      final state = WidgetsBinding.instance.lifecycleState;
      if (state != null && state != AppLifecycleState.resumed) return false;
      return route?.isCurrent ?? true; // a dialog or a screen over it: wait
    }).then((allowed) {
      _asking = false;
      if (!allowed || !mounted || _bannerAd != null || !_free()) return;
      _loadAd();
    });
  }

  /// The account's state is known, and free.
  bool _free() {
    final premium = context.read<PremiumProvider>();
    return premium.premiumKnown && !premium.isPremium;
  }

  @override
  void didUpdateWidget(AdBannerWidget old) {
    super.didUpdateWidget(old);
    final was = old.width, now = widget.width;
    if (was == now || (was != null && now != null && (was - now).abs() < 1)) return;
    _bannerAd?.dispose();
    _bannerAd = null;
    _isLoaded = false;
    _maybeLoad();
  }

  Future<void> _loadAd() async {
    final adUnitId = AdService.bannerAdUnitId;
    if (adUnitId.isEmpty) return;

    final width = widget.width;
    AdSize size = AdSize.banner;
    if (width != null && width >= AdSize.banner.width) {
      size = await AdSize.getLargeAnchoredAdaptiveBannerAdSizeWithOrientation(Orientation.landscape, width.truncate()) ??
          AdSize.banner;
      // A rotation meanwhile: the call for the new width makes the banner (review, m6).
      if (!mounted || _bannerAd != null || widget.width != width) return;
    }
    _bannerAd = BannerAd(
      adUnitId: adUnitId,
      size: size,
      request: const AdRequest(),
      listener: BannerAdListener(
        onAdLoaded: (_) {
          if (mounted) setState(() => _isLoaded = true);
        },
        onAdFailedToLoad: (ad, error) {
          debugPrint('BannerAd failed to load: ${error.message}');
          ad.dispose();
          _bannerAd = null;
        },
      ),
    )..load();
  }

  @override
  void dispose() {
    _bannerAd?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (kIsWeb || AdService().isDisabled) return const SizedBox.shrink();

    // Premium, or not known yet (another account just joined): no banner shown.
    final premium = context.watch<PremiumProvider>();
    if (premium.isPremium || !premium.premiumKnown) return const SizedBox.shrink();

    if (!_isLoaded || _bannerAd == null) return const SizedBox.shrink();

    final lang = context.read<LanguageProvider>();
    return AdBannerFrame(
      adSize: Size(_bannerAd!.size.width.toDouble(), _bannerAd!.size.height.toDouble()),
      ad: AdWidget(ad: _bannerAd!),
      onClose: () => PremiumGateDialog.show(context, feature: lang.t('premium.feature.noAds'), event: 'no_ads'),
    );
  }
}

/// The loaded banner and its close button, pinned to the bottom of a screen
/// above the system bar: the screens draw edge to edge (Android 15+, iPhone),
/// so without it the three-button navigation bar or the home indicator would
/// cover the ad. Only the system bar counts (`viewPadding`, which a keyboard
/// leaves alone — as long as no ancestor removes the view insets, which also
/// lowers it: the tracker keeps the banner outside its removeViewInsets).
class AdBannerFrame extends StatelessWidget {
  final Size adSize;
  final Widget ad;
  final VoidCallback onClose;

  const AdBannerFrame({super.key, required this.adSize, required this.ad, required this.onClose});

  /// Above and below the ad (AdBannerWidget.reservedHeight counts it twice).
  static const double margin = 2;

  @override
  Widget build(BuildContext context) {
    final systemBar = MediaQuery.viewPaddingOf(context).bottom;
    return Padding(
      padding: EdgeInsets.only(bottom: systemBar),
      child: Stack(
        children: [
          // Ad banner
          Padding(
            padding: const EdgeInsets.only(top: margin, bottom: margin),
            child: Center(
              child: SizedBox(width: adSize.width, height: adSize.height, child: ad),
            ),
          ),
          // Close button
          Positioned(
            top: margin,
            right: 6,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: onClose,
              child: Padding(
                padding: const EdgeInsets.all(4),
                child: Container(
                  width: 18,
                  height: 18,
                  decoration: BoxDecoration(
                    color: AppColors.bg,
                    shape: BoxShape.circle,
                    border: Border.all(color: AppColors.shellBorder),
                  ),
                  child: Center(
                    child: Icon(Icons.close_rounded, size: 10, color: AppColors.textMuted),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
