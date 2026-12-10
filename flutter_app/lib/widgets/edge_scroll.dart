import 'package:flutter/widgets.dart';

/// A page that scrolls runs to the screen's bottom edge, under the home
/// indicator, instead of stopping above it on a band of bare paper (Charles,
/// 2026-12-10: « pk c'est coupé en bas ? Il ne devrait pas y avoir de zone
/// morte »). Its SafeArea leaves the bottom (`bottom: false`), and its
/// scroll takes [base] with the bottom inset added, so its last item still
/// scrolls clear of the indicator. With the keyboard up the inset is 0.
EdgeInsets edgeScrollPadding(BuildContext context, EdgeInsets base) =>
    base.copyWith(bottom: base.bottom + MediaQuery.paddingOf(context).bottom);
