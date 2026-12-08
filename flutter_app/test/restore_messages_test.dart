import 'package:flutter_test/flutter_test.dart';

import 'package:dian_dian/data/purchase_replies.dart';
import 'package:dian_dian/providers/language_provider.dart';
import 'package:dian_dian/providers/premium_provider.dart';

String fr(String key) => LanguageProvider.translationFor(Language.fr, key)!;

Map<String, dynamic> answer({List<Map<String, dynamic>> found = const [], Map<String, dynamic>? takeBack, Map<String, dynamic>? offer, Map<String, dynamic>? double}) =>
    {'checked': true, 'premium': found.isNotEmpty, 'found': found, 'ended': [], 'double': double, 'takeBack': takeBack, 'offer': offer};

Map<String, dynamic> item(String cameFrom, {bool alreadyOwned = false, String rcId = 'pur1'}) =>
    {'rcId': rcId, 'store': 'apple', 'product': 'premium_lifetime', 'cameFrom': cameFrom, 'alreadyOwned': alreadyOwned};

void main() {
  PurchaseReply restore(RestoreAttempt a, {bool invisible = true, bool apple = true}) => restoreReply(a, invisible: invisible, apple: apple, t: fr);

  test('36: the store could not restore: « Restauration impossible, réessayez. »', () {
    final r = restore(const RestoreAttempt(failed: true));
    expect([r.message, r.event], ['Restauration impossible, réessayez.', 'restore.failed']);
  });

  test('32: found: « Premium restauré. »; already on this account: « Premium est déjà actif ici. »', () {
    expect(restore(RestoreAttempt(sdkFound: true, answer: answer(found: [item('none')]))).message, 'Premium restauré.');
    expect(restore(RestoreAttempt(sdkFound: true, answer: answer(found: [item('invisible')]))).message, 'Premium restauré.');
    final here = restore(RestoreAttempt(sdkFound: true, answer: answer(found: [item('here')])));
    expect([here.message, here.event], ['Premium est déjà actif ici.', 'restore.already_here']);
  });

  test('34: it was on an attached account: said, with « J\'ai déjà un compte » on an invisible one', () {
    final r = restore(RestoreAttempt(sdkFound: true, answer: answer(found: [item('attached')])));
    expect(r.message, 'Premium restauré. Cet achat était lié à un compte Dian Dian\u00A0: connectez-vous-y pour retrouver ses trackers.');
    expect([r.actions, r.event], [[ReplyAction.signIn], 'restore.from_account']);
    expect(restore(RestoreAttempt(sdkFound: true, answer: answer(found: [item('attached')])), invisible: false).actions, isEmpty);
  });

  test('35: nothing found, in the words of the store of the phone', () {
    final apple = restore(RestoreAttempt(answer: answer()));
    expect(apple.message, startsWith('Aucun achat en cours trouvé avec ce compte Apple. Un achat fait sur Android, ou avec un autre compte Apple'));
    expect(apple.event, 'restore.none');
    expect(restore(RestoreAttempt(answer: answer()), apple: false).message, startsWith('Aucun achat en cours trouvé avec ce compte Google. Un achat fait sur iPhone'));
  });

  test('35 → 44: nothing found, and a purchase this attached account made is elsewhere: its button', () {
    final r = restore(RestoreAttempt(answer: answer(takeBack: {'store': 'apple'})), invisible: false);
    expect([r.message, r.actions, r.event], ['Votre Premium a été restauré sur un autre appareil.', [ReplyAction.takeBack], 'restore.take_back']);
  });

  test('36, the store found it but the server did not answer: « Premium restauré. » on the store\'s word', () {
    final r = restore(const RestoreAttempt(sdkFound: true, answer: {'checked': false}));
    expect([r.message, r.event], ['Premium restauré.', 'restore.unchecked']);
    expect(restore(const RestoreAttempt(sdkFound: true)).message, 'Premium restauré.');
  });

  test('the offer and the purchase too many ride along (cases 33, 26)', () {
    final r = restore(RestoreAttempt(sdkFound: true, answer: answer(found: [item('invisible')], offer: {'trackers': 2}, double: {'store': 'apple', 'product': 'premium_monthly', 'cancelUrl': 'u'})));
    expect(r.offer, {'trackers': 2});
    expect(r.double?['product'], 'premium_monthly');
  });

  test('31, first path: a purchase the store had already: restored, nothing charged — then as a restore', () {
    final r = purchaseReply(PurchaseAttempt(bought: true, answer: answer(found: [item('invisible', alreadyOwned: true)])), invisible: true, apple: true, t: fr)!;
    expect(r.message, "Vous aviez déjà Premium avec ce compte Apple\u00A0: il est restauré, rien n'a été débité.");
    expect([r.afterPurchase, r.event], [false, 'purchase.already_owned']);
    final fromAccount = purchaseReply(PurchaseAttempt(bought: true, answer: answer(found: [item('attached', alreadyOwned: true)])), invisible: true, apple: false, t: fr)!;
    expect(fromAccount.message, "Vous aviez déjà Premium avec ce compte Google\u00A0: il est restauré, rien n'a été débité. Cet achat était lié à un compte Dian Dian\u00A0: connectez-vous-y pour retrouver ses trackers.");
    expect(fromAccount.actions, [ReplyAction.signIn]);
  });

  test('28: a new purchase without an account opens the screen of case 12, once per purchase; with an account, nothing to say', () {
    final r = purchaseReply(PurchaseAttempt(bought: true, stateKey: 's1', answer: answer(found: [item('none', rcId: 'pur7')])), invisible: true, apple: true, t: fr)!;
    expect([r.message, r.afterPurchase, r.purchaseKey, r.event], [null, true, 'pur7', 'purchase.without_account']);
    final unchecked = purchaseReply(const PurchaseAttempt(bought: true, stateKey: 's1'), invisible: true, apple: true, t: fr)!;
    expect([unchecked.afterPurchase, unchecked.purchaseKey], [true, 's1'], reason: 'the server not answered: the store\'s word');
    final attached = purchaseReply(PurchaseAttempt(bought: true, answer: answer(found: [item('none')])), invisible: false, apple: true, t: fr)!;
    expect([attached.message, attached.afterPurchase, attached.event], [null, false, 'purchase.with_account']);
    expect(purchaseReply(const PurchaseAttempt(bought: false), invisible: true, apple: true, t: fr), isNull, reason: 'cancelled: nothing');
  });

  test('31, second path: Premium the store brought without a gesture', () {
    final r = arrivalReply(answer(found: [item('invisible')]), invisible: true, apple: false, t: fr)!;
    expect([r.message, r.event], ['Premium retrouvé avec votre compte Google.', 'restore.arrival']);
    expect(arrivalReply(answer(found: [item('here')]), invisible: true, apple: true, t: fr), isNull, reason: 'it was here already: nothing to say');
    expect(arrivalReply(answer(), invisible: true, apple: true, t: fr), isNull);
  });

  test('26: the purchase too many, named with its store and where to cancel it', () {
    expect(doubleMessage({'store': 'apple', 'product': 'premium_monthly', 'cancelUrl': 'u'}, fr),
        "Votre compte a maintenant deux achats Premium. Un seul suffit\u00A0: résiliez l'abonnement mensuel pris dans l'App Store.");
    expect(doubleMessage({'store': 'google', 'product': 'premium_yearly', 'cancelUrl': 'u'}, fr),
        "Votre compte a maintenant deux achats Premium. Un seul suffit\u00A0: résiliez l'abonnement annuel pris dans Google Play.");
    expect(doubleMessage({'store': 'apple', 'product': 'prod1a2b', 'cancelUrl': 'u'}, fr), contains("résiliez l'abonnement pris"));
  });

  test('every text exists in the four languages', () {
    for (final key in PurchaseReply.textKeys) {
      for (final lang in Language.values) {
        expect(LanguageProvider.translationFor(lang, key), isNotNull, reason: '$key in ${lang.name}');
      }
    }
  });
}
