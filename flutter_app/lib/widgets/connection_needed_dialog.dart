import 'package:flutter/widgets.dart';
import 'package:provider/provider.dart';

import '../data/network_gate.dart';
import '../providers/auth_provider.dart';
import '../providers/language_provider.dart';
import 'message_dialog.dart';

/// What the app says when the network is missing for what was asked.
class ConnectionNeededDialog {
  ConnectionNeededDialog._();

  /// A change refused on the first launch after the update from 1.4.0
  /// while offline: the phone does not have the full copy yet (H15).
  static Future<void> show(BuildContext context) =>
      MessageDialog.show(context, message: context.read<LanguageProvider>().t('sync.needsConnection'));

  /// A gesture that needs the server, asked offline (H6): « Il faut une
  /// connexion. … Vos trackers restent utilisables. »
  static Future<void> showForGesture(BuildContext context) {
    final lang = context.read<LanguageProvider>();
    return MessageDialog.show(context, title: lang.t('net.required.title'), message: lang.t('net.required.body'));
  }

  /// True, after telling the user, when the gesture must not start (H6):
  /// nothing is begun halfway. [message] replaces the general one (the
  /// welcome screen's, chantier 9 case 5).
  static Future<bool> blockIfOffline(BuildContext context, {String? message}) async {
    // Open on a copy restored without its key (case 85): the gesture needs
    // an account on the server — the copy becomes one now if the server
    // answers; else the gesture waits, as without a network.
    final auth = Provider.of<AuthProvider?>(context, listen: false);
    if (auth != null && auth.copyOnly) {
      await auth.settleCopy(now: true);
      if (auth.copyOnly) {
        if (context.mounted) await (message == null ? showForGesture(context) : MessageDialog.show(context, message: message));
        return true;
      }
      // The copy's session ended there (its account has an identity, or was
      // deleted on request): nothing to buy, restore or attach in — its end
      // says why, on its own (review of lot 5, I10).
      if (!auth.isAuthenticated) return true;
    }
    if (!await NetworkGate.isOffline()) return false;
    if (context.mounted) await (message == null ? showForGesture(context) : MessageDialog.show(context, message: message));
    return true;
  }
}
