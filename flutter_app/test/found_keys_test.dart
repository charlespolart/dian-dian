import 'package:flutter_test/flutter_test.dart';

import 'package:dian_dian/data/found_keys.dart';
import 'package:dian_dian/providers/language_provider.dart';
import 'package:dian_dian/services/keychain_keys.dart';

String fr(String key) => LanguageProvider.translationFor(Language.fr, key)!;
final now = DateTime(2026, 6, 10, 15);
String date(DateTime d) => LanguageProvider.formatShortDate(Language.fr, d, now: now);

FoundAccount found({
  bool device = true,
  bool synced = false,
  String? state = 'invisible',
  int trackers = 3,
  int points = 210,
  DateTime? last,
  String? lastDevice,
}) =>
    FoundAccount(
      entry: KeyEntry(userId: 'u1', key: 'k', device: device, synced: synced),
      state: state,
      accountId: state == 'invisible' ? 'u1' : null,
      trackers: trackers,
      points: points,
      lastSeenAt: last ?? DateTime(2026, 6, 9, 22),
      lastDevice: lastDevice,
    );

FoundLine? line(FoundAccount a) => foundLine(a, t: fr, now: now, date: date);

void main() {
  test('80: the key is in this device\'s entry (an app reinstalled, a phone handed on) — the spec\'s sentence, and its button', () {
    final l = line(found())!;
    expect(l.message, 'Des trackers ont déjà été utilisés sur cet appareil\u00A0: 3 trackers · 210 points, ouverts hier.');
    expect(l.canOpen, isTrue);
    expect(line(found(synced: true, lastDevice: 'iphone'))!.message, startsWith('Des trackers ont déjà été utilisés sur cet appareil'), reason: 'in both entries: it is this device\'s');
  });

  test('80: the key is only in the synchronized entry — found from another Apple device, and which kind', () {
    expect(line(found(device: false, synced: true, lastDevice: 'iphone'))!.message,
        "Des trackers d'un autre de vos appareils Apple ont été retrouvés\u00A0: 3 trackers · 210 points, ouverts hier sur un iPhone.");
    expect(line(found(device: false, synced: true, lastDevice: 'ipad'))!.message, endsWith('ouverts hier sur un iPad.'));
    expect(line(found(device: false, synced: true))!.message, endsWith('210 points, ouverts hier.'), reason: 'a device that named nothing is not guessed');
  });

  test('when they were opened, by the phone\'s days; one tracker and one point in the singular', () {
    expect(line(found(last: DateTime(2026, 6, 10, 0, 5)))!.message, endsWith("ouverts aujourd'hui."));
    expect(line(found(last: DateTime(2026, 6, 9, 0, 5)))!.message, endsWith('ouverts hier.'));
    expect(line(found(last: DateTime(2026, 3, 3, 10)))!.message, endsWith('ouverts le 3 mars.'));
    expect(line(found(last: DateTime(2025, 3, 3, 10)))!.message, endsWith('ouverts le 3 mars 2025.'));
    expect(line(found(trackers: 1, points: 1))!.message, contains(': 1 tracker · 1 point, '));
  });

  test('a key of an account that has an identity now: sign in — no button', () {
    final l = line(found(state: 'attached'))!;
    expect([l.message, l.canOpen], ['Des trackers utilisés sur cet appareil sont maintenant dans un compte. Connectez-vous pour les retrouver.', false]);
  });

  test('erased by the server: said for this device\'s key (case 7), nothing for a key that only came by the keychain', () {
    final l = line(found(state: 'purged'))!;
    expect([l.message, l.canOpen], ["Les trackers liés à cet appareil ont été effacés après 12 mois sans ouverture de l'app.", false]);
    expect(line(found(state: 'purged', device: false, synced: true)), isNull);
  });

  test('deleted on request, unknown, or without a single tracker: nothing is shown', () {
    expect([line(found(state: 'deleted')), line(found(state: 'unknown')), line(found(trackers: 0, points: 0))], [null, null, null]);
  });

  test('the server could not be asked: the sentence without its figures; the button stays, to say a connection is needed', () {
    final l = line(found(state: null))!;
    expect([l.message, l.canOpen], ['Des trackers ont déjà été utilisés sur cet appareil.', true]);
    expect(line(found(state: null, device: false, synced: true))!.message, "Des trackers d'un autre de vos appareils Apple ont été retrouvés.");
    expect(fr('found.offline'), 'Il faut une connexion pour les retrouver.');
    expect(fr('found.open'), 'Les retrouver ici');
  });

  test('82: a key that arrived while the app was open — « viennent d\'être retrouvés », with what it opens', () {
    expect(newKeyMessage(found(device: false, synced: true), t: fr), "Des trackers d'un autre de vos appareils Apple viennent d'être retrouvés\u00A0: 3 trackers · 210 points.");
    expect(newKeyMessage(found(trackers: 1, points: 0), t: fr), "Des trackers déjà utilisés sur cet appareil viennent d'être retrouvés\u00A0: 1 tracker · 0 points.");
    expect([fr('found.open'), fr('found.later')], ['Les retrouver ici', 'Plus tard']);
  });

  test('what the server answered, read: the account the key opens, its figures, its last opening', () {
    const entry = KeyEntry(userId: 'u1', key: 'k', device: false, synced: true);
    final a = FoundAccount.fromPeek(entry, {'state': 'invisible', 'id': 'u2', 'trackers': 3, 'points': 210, 'lastSeenAt': '2026-06-09T20:00:00.000Z', 'lastDevice': 'ipad'});
    expect([a.state, a.accountId, a.trackers, a.points, a.lastDevice, a.lastSeenAt!.toUtc().hour], ['invisible', 'u2', 3, 210, 'ipad', 20]);
    expect(FoundAccount.fromPeek(entry, null).state, isNull, reason: 'not asked');
    expect(FoundAccount.fromPeek(entry, {'state': 'attached'}).state, 'attached');
  });

  test('every text exists in the four languages', () {
    for (final key in FoundLine.textKeys) {
      for (final lang in Language.values) {
        expect(LanguageProvider.translationFor(lang, key), isNotNull, reason: '$key in ${lang.name}');
      }
    }
  });
}
