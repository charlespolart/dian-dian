/// What the app says after a purchase, a restore, or Premium the store
/// brought on its own (chantier 9, lot 4, cases 12, 26, 28, 31 to 36, 44),
/// from the store's answer and the server's verify. Pure, apart from the
/// shell, so that each answer is tested; the shell shows it
/// (`lib/widgets/purchase_reply_dialog.dart`).
library;

import '../providers/premium_provider.dart';

/// A button under the message.
enum ReplyAction {
  /// « J'ai déjà un compte » (case 34, on an invisible account).
  signIn,

  /// « Reprendre mon Premium » (case 44, reached from case 35).
  takeBack,
}

class PurchaseReply {
  /// What is said; null when nothing is (a new purchase: case 12's screen).
  final String? message;
  final List<ReplyAction> actions;

  /// The product event of this answer (spec, « Mesure »).
  final String event;

  /// Case 12's screen after a new purchase without an account, once per
  /// purchase ([purchaseKey]: RevenueCat's id, else the store's state).
  final bool afterPurchase;
  final String? purchaseKey;

  /// The offer to take trackers back (cases 33, 37), and the purchase too many (case 26).
  final Map<String, dynamic>? offer;
  final Map<String, dynamic>? double;

  const PurchaseReply({
    this.message,
    this.actions = const [],
    required this.event,
    this.afterPurchase = false,
    this.purchaseKey,
    this.offer,
    this.double,
  });

  /// The texts of these answers (every language has them, see the test).
  static const textKeys = [
    'restore.failed', 'restore.found', 'restore.alreadyHere', 'restore.accountTail',
    'restore.none.apple', 'restore.none.google', 'restore.alreadyOwned.apple', 'restore.alreadyOwned.google',
    'restore.arrival.apple', 'restore.arrival.google', 'premium.moved', 'premium.takeBack', 'premium.takenBack',
    'premium.takeBack.fallback.apple', 'premium.takeBack.fallback.google',
    'double.body', 'double.plan.monthly', 'double.plan.yearly', 'double.plan.other', 'double.store.apple', 'double.store.google', 'double.manage',
    'afterPurchase.message', 'premium.noAccountLine',
  ];
}

List<Map<String, dynamic>> _found(Map<String, dynamic>? answer) =>
    [for (final f in (answer?['found'] as List? ?? const [])) if (f is Map) Map<String, dynamic>.from(f)];

bool _checked(Map<String, dynamic>? answer) => answer?['checked'] == true;

Map<String, dynamic>? _map(Object? v) => v is Map ? Map<String, dynamic>.from(v) : null;

String _store(bool apple) => apple ? 'apple' : 'google';

/// « Restaurer les achats » (cases 32 to 36, and 44 from 35).
PurchaseReply restoreReply(RestoreAttempt a, {required bool invisible, required bool apple, required String Function(String key) t}) {
  if (a.failed) return PurchaseReply(message: t('restore.failed'), event: 'restore.failed');
  final answer = a.answer;
  if (!_checked(answer)) {
    // The server could not be asked: the store's word, provisionally (case 36).
    return a.sdkFound
        ? PurchaseReply(message: t('restore.found'), event: 'restore.unchecked')
        : PurchaseReply(message: t('restore.none.${_store(apple)}'), event: 'restore.none');
  }
  final found = _found(answer);
  final offer = _map(answer!['offer']);
  final double = _map(answer['double']);
  if (found.isEmpty) {
    if (_map(answer['takeBack']) != null) {
      return PurchaseReply(message: t('premium.moved'), actions: const [ReplyAction.takeBack], event: 'restore.take_back');
    }
    return PurchaseReply(message: t('restore.none.${_store(apple)}'), event: 'restore.none', offer: offer, double: double);
  }
  if (found.any((f) => f['cameFrom'] == 'attached')) {
    return PurchaseReply(
      message: '${t('restore.found')} ${t('restore.accountTail')}',
      actions: invisible ? const [ReplyAction.signIn] : const [],
      event: 'restore.from_account',
      offer: offer,
      double: double,
    );
  }
  if (found.every((f) => f['cameFrom'] == 'here')) {
    return PurchaseReply(message: t('restore.alreadyHere'), event: 'restore.already_here', offer: offer, double: double);
  }
  return PurchaseReply(message: t('restore.found'), event: 'restore.found', offer: offer, double: double);
}

/// A purchase from the paywall (cases 28, 30, 31): null when nothing was bought.
PurchaseReply? purchaseReply(PurchaseAttempt a, {required bool invisible, required bool apple, required String Function(String key) t}) {
  if (!a.bought) return null;
  final answer = a.answer;
  final found = _found(answer);
  final offer = _map(answer?['offer']);
  // The server's word on a purchase too many; the SDK's when the server
  // could not be asked (chantier 2).
  final double = _checked(answer) ? _map(answer?['double']) : a.sdkDouble;
  if (_checked(answer) && found.any((f) => f['alreadyOwned'] == true)) {
    // Case 31, first path: the store had it already — then as a restore.
    final fromAccount = found.any((f) => f['cameFrom'] == 'attached');
    return PurchaseReply(
      message: fromAccount ? '${t('restore.alreadyOwned.${_store(apple)}')} ${t('restore.accountTail')}' : t('restore.alreadyOwned.${_store(apple)}'),
      actions: fromAccount && invisible ? const [ReplyAction.signIn] : const [],
      event: 'purchase.already_owned',
      offer: offer,
      double: double,
    );
  }
  return PurchaseReply(
    event: invisible ? 'purchase.without_account' : 'purchase.with_account',
    afterPurchase: invisible,
    purchaseKey: (found.isNotEmpty ? found.first['rcId'] as String? : null) ?? a.stateKey,
    offer: offer,
    double: double,
  );
}

/// Premium the store brought without a gesture (case 31, second path): null
/// when there is nothing to say (it was here already, or nothing found).
PurchaseReply? arrivalReply(Map<String, dynamic> answer, {required bool invisible, required bool apple, required String Function(String key) t}) {
  if (!_checked(answer)) return null;
  final found = _found(answer);
  if (found.isEmpty || found.every((f) => f['cameFrom'] == 'here')) return null;
  final fromAccount = found.any((f) => f['cameFrom'] == 'attached');
  return PurchaseReply(
    message: fromAccount ? '${t('restore.arrival.${_store(apple)}')} ${t('restore.accountTail')}' : t('restore.arrival.${_store(apple)}'),
    actions: fromAccount && invisible ? const [ReplyAction.signIn] : const [],
    event: 'restore.arrival',
    offer: _map(answer['offer']),
    double: _map(answer['double']),
  );
}

/// Case 26: « Votre compte a maintenant deux achats Premium. Un seul suffit :
/// résiliez l'abonnement mensuel pris dans l'App Store. »
String doubleMessage(Map<String, dynamic> double, String Function(String key) t) {
  final product = (double['product'] as String? ?? '').toLowerCase();
  final plan = product.contains('month') ? 'monthly' : product.contains('year') || product.contains('annual') ? 'yearly' : 'other';
  final store = double['store'] == 'google' ? 'google' : 'apple';
  return t('double.body').replaceAll('{plan}', t('double.plan.$plan')).replaceAll('{store}', t('double.store.$store'));
}
