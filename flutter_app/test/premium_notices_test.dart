import 'package:flutter_test/flutter_test.dart';

import 'package:dian_dian/data/premium_notices.dart';
import 'package:dian_dian/providers/language_provider.dart';

String fr(String key) => LanguageProvider.translationFor(Language.fr, key)!;
String date(DateTime d) => LanguageProvider.formatShortDate(Language.fr, d, now: DateTime(2026, 6, 1));

PremiumNoticeReply? say(Map<String, dynamic> notice, {bool invisible = true, String? offerDeadline}) =>
    premiumNoticeReply(notice, invisible: invisible, t: fr, date: date, offerDeadline: offerDeadline);

void main() {
  test('43: an invisible account loses Premium to a phone without an account: restore here, or create an account', () {
    final r = say({'kind': 'premium_moved', 'data': {'to': 'invisible', 'store': 'apple', 'canTakeBack': false}})!;
    expect(r.message,
        'Votre Premium a été restauré sur un autre appareil. Pour le reprendre ici, touchez «\u00A0Restaurer les achats\u00A0». '
        "Pour l'avoir sur vos deux appareils, créez un compte ici et connectez-vous-y sur l'autre.");
    expect([r.actions, r.chooseOpenTrackers, r.event], [[NoticeAction.create], true, 'premium.moved']);
  });

  test('43: …to an attached account: « J\'ai déjà un compte » finds it here, with its trackers', () {
    final r = say({'kind': 'premium_moved', 'data': {'to': 'attached', 'store': 'apple', 'canTakeBack': false}})!;
    expect(r.message, endsWith('Il est maintenant sur un compte Dian Dian\u00A0: touchez «\u00A0J\'ai déjà un compte\u00A0» pour le retrouver ici, avec vos trackers.'));
    expect(r.actions, [NoticeAction.signIn]);
  });

  test('44: an attached account that bought it itself may take it back; otherwise how to restore it', () {
    final own = say({'kind': 'premium_moved', 'data': {'to': 'invisible', 'store': 'apple', 'canTakeBack': true}}, invisible: false)!;
    expect([own.message, own.actions, own.chooseOpenTrackers], ['Votre Premium a été restauré sur un autre appareil.', [NoticeAction.takeBack], true]);
    final restored = say({'kind': 'premium_moved', 'data': {'to': 'attached', 'store': 'google', 'canTakeBack': false}}, invisible: false)!;
    expect(restored.message,
        'Votre Premium a été restauré sur un autre appareil. Pour le reprendre, touchez «\u00A0Restaurer les achats\u00A0» sur un appareil Android connecté à ce compte.');
    expect(restored.actions, isEmpty);
  });

  test('47: the end, dated; a refund said as such; the keep screen opens', () {
    final ended = say({'kind': 'premium_ended', 'data': {'at': '2026-03-03T10:00:00.000Z', 'refunded': false}}, invisible: false)!;
    expect([ended.message, ended.identityScreen, ended.chooseOpenTrackers, ended.event], ['Votre Premium a pris fin le 3 mars.', false, true, 'premium.ended']);
    final refunded = say({'kind': 'premium_ended', 'data': {'at': '2026-03-03T10:00:00.000Z', 'refunded': true}}, invisible: false)!;
    expect(refunded.message, 'Votre achat Premium a été annulé par le store.');
  });

  test('47 on an invisible account: what is at stake, the three identity buttons and « Plus tard », and an offer still open', () {
    final r = say({'kind': 'premium_ended', 'data': {'at': '2026-03-03T10:00:00.000Z', 'refunded': false}}, offerDeadline: '2028-03-03T00:00:00.000Z')!;
    expect(r.message,
        'Votre Premium a pris fin le 3 mars. Sans compte ni Premium, vos trackers ne pourront plus être repris sur un autre téléphone, '
        "et seront effacés après 12 mois sans ouverture de l'app. Créez votre compte pour les garder. "
        "Des trackers d'un autre téléphone restent à reprendre avant le 3 mars 2028.");
    expect(r.identityScreen, isTrue);
  });

  test('40: the origin phone is told a copy of its trackers was taken, and to create its account', () {
    final r = say({'kind': 'purchase_taken', 'data': {'store': 'apple'}})!;
    expect(r.message, 'Une copie de vos trackers a été reprise sur un autre appareil, avec votre compte Apple. Pour que vous seul puissiez les ouvrir, créez votre compte.');
    expect([r.actions, r.event], [[NoticeAction.create], 'premium.purchase_taken']);
  });

  test('other notices are not these', () {
    expect(say({'kind': 'trackers_added', 'count': 2}), isNull);
  });

  test('every text exists in the four languages', () {
    for (final key in PremiumNoticeReply.textKeys) {
      for (final lang in Language.values) {
        expect(LanguageProvider.translationFor(lang, key), isNotNull, reason: '$key in ${lang.name}');
      }
    }
  });
}
