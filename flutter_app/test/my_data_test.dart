import 'package:flutter_test/flutter_test.dart';

import 'package:dian_dian/data/my_data.dart';
import 'package:dian_dian/providers/language_provider.dart';

String fr(String key) => LanguageProvider.translationFor(Language.fr, key)!;
final now = DateTime(2026, 6, 10, 15);
String date(DateTime d) => LanguageProvider.formatShortDate(Language.fr, d, now: now);

MyData data({
  String device = 'iphone',
  bool invisible = true,
  List<String> methods = const [],
  String? email,
  int pending = 0,
  bool offline = false,
  DateTime? lastSync,
  List<Map<String, dynamic>>? devices,
  bool paid = false,
  bool others = false,
}) =>
    myData(
      device: device, invisible: invisible, methods: methods, email: email, pending: pending, offline: offline,
      lastSyncAt: lastSync, devices: devices, purchaseWithoutAccount: paid, othersFound: others, now: now, t: fr, date: date,
    );

List<List<String>> said(List<MyDataLine> lines) => [for (final l in lines) [l.label, l.value]];

void main() {
  test('79, without an account on an iPhone: where the data is, and what follows a change of phone — the spec\'s words', () {
    final d = data();
    expect(said(d.where), [['Sur cet iPhone', 'oui'], ['Sur le serveur', 'à jour'], ['Compte', 'sans compte']]);
    expect(said(d.change), [
      ['Avec un compte', 'tout revient, iPhone ou Android'],
      ['Vers un autre iPhone', "vos trackers suivent si «\u00A0Mots de passe\u00A0» est activé dans Réglages › votre nom › iCloud, ou si le nouvel iPhone est installé par transfert direct depuis celui-ci. L'app ne peut pas le vérifier."],
      ['Vers un Android', 'il faut un compte'],
    ]);
    expect(d.change.first.action, MyDataAction.createAccount, reason: '[ Créer mon compte ]');
    expect(d.change.skip(1).map((l) => l.action), [null, null]);
  });

  test('79, without an account on an Android: the backup or the copy from phone to phone — never a promise', () {
    final d = data(device: 'android');
    expect(d.where.first.label, 'Sur cet appareil');
    expect(said(d.change), [
      ['Avec un compte', 'tout revient, iPhone ou Android'],
      ['Vers un autre Android', "vos trackers suivent si la sauvegarde Google est activée et que le nouveau téléphone est restauré depuis elle, ou s'il est copié directement depuis celui-ci. L'app ne peut pas le vérifier."],
      ['Vers un iPhone', 'il faut un compte'],
    ]);
  });

  test('the « Premium » line only with a purchase and no account, in the store of the phone', () {
    expect(said(data(paid: true).change).last, ['Premium', '«\u00A0Restaurer les achats\u00A0», sur iPhone']);
    expect(said(data(device: 'android', paid: true).change).last, ['Premium', '«\u00A0Restaurer les achats\u00A0», sur Android']);
    expect(data().change.map((l) => l.label), isNot(contains('Premium')));
    expect(data(invisible: false, email: 'moi@exemple.fr', methods: ['email'], paid: true).change.map((l) => l.label), isNot(contains('Premium')));
  });

  // Review of lot 5, M17: a device that is neither Apple's nor an Android
  // (the browser, one that named nothing) read the iPhone's sentences.
  test('on a device that is neither an iPhone, an iPad nor an Android: only what is true everywhere — with an account, everything comes back', () {
    for (final device in ['web', 'other']) {
      expect(said(data(device: device, paid: true).change), [
        ['Avec un compte', 'tout revient, iPhone ou Android'],
      ], reason: device);
    }
    expect(said(data(device: 'ipad').change)[1].first, 'Vers un autre iPhone', reason: 'the iPad reads the iPhone\'s');
  });

  test('with an account: one sentence; an account that only has Apple reads how to reach Android instead', () {
    final d = data(invisible: false, email: 'moi@exemple.fr', methods: ['email', 'password']);
    expect(said(d.where).last, ['Compte', 'moi@exemple.fr']);
    expect(said(d.change), [['', 'Connectez-vous sur le nouveau téléphone\u00A0: tout revient, iPhone ou Android.']]);
    final apple = data(invisible: false, methods: ['apple']);
    expect(said(apple.where).last, ['Compte', 'Apple']);
    expect(said(apple.change), [['', 'Pour vous connecter sur Android, ajoutez une adresse e-mail à votre compte.']]);
    expect(said(data(invisible: false, methods: ['google']).where).last, ['Compte', 'Google']);
    expect(said(data(invisible: false, email: 'moi@exemple.fr', methods: ['apple', 'email']).change).single.last, startsWith('Connectez-vous sur le nouveau téléphone'));
  });

  test('« Sur le serveur »: up to date, what waits, or — offline — the last synchronization', () {
    String server(MyData d) => d.where[1].value;
    expect(server(data(pending: 3)), '3 modifications à envoyer');
    expect(server(data(pending: 1)), '1 modification à envoyer');
    expect(server(data(offline: true, pending: 3, lastSync: now.subtract(const Duration(hours: 2)))), 'dernière synchronisation il y a 2 heures');
    expect(server(data(offline: true, lastSync: now.subtract(const Duration(minutes: 5)))), 'dernière synchronisation il y a 5 minutes');
    expect(server(data(offline: true, lastSync: now.subtract(const Duration(seconds: 20)))), "dernière synchronisation à l'instant");
    expect(server(data(offline: true, lastSync: now.subtract(const Duration(minutes: 1)))), 'dernière synchronisation il y a 1 minute');
    expect(server(data(offline: true, lastSync: now.subtract(const Duration(hours: 1)))), 'dernière synchronisation il y a 1 heure');
    expect(server(data(offline: true, lastSync: now.subtract(const Duration(days: 3)))), 'dernière synchronisation il y a 3 jours');
    expect(server(data(offline: true)), 'pas encore synchronisé');
  });

  test('« Mes appareils »: those that opened the account, as the server says — this one first, no conclusion drawn', () {
    final d = data(devices: [
      {'current': false, 'device': 'ipad', 'lastSeenAt': DateTime(2026, 6, 9, 21).toIso8601String()},
      {'current': true, 'device': 'iphone', 'lastSeenAt': now.toIso8601String()},
      {'current': false, 'device': null, 'lastSeenAt': DateTime(2026, 3, 3, 9).toIso8601String()},
      {'current': false, 'device': 'android', 'lastSeenAt': DateTime(2026, 6, 10, 8).toIso8601String()},
      {'current': false, 'device': 'web', 'lastSeenAt': DateTime(2025, 12, 1).toIso8601String()},
    ]);
    expect(said(d.devices), [
      ['Cet iPhone', ''],
      ['iPad', 'ouvert hier'],
      ['Autre appareil', 'ouvert le 3 mars'],
      ['Android', "ouvert aujourd'hui"],
      ['Navigateur', 'ouvert le 1 décembre 2025'],
    ]);
    expect(data().devices, isEmpty, reason: 'the server could not say (offline): the part is not shown');
    expect(said(data(device: 'ipad', devices: [{'current': true, 'device': 'ipad', 'lastSeenAt': now.toIso8601String()}]).devices), [['Cet iPad', '']]);
  });

  test('case 81: other trackers found on the phone stay offered here', () {
    expect([data(others: true).others, data().others], [true, false]);
    expect([fr('mydata.others'), fr('mydata.others.see'), fr('mydata.title')], ["D'autres trackers ont été retrouvés", 'Les voir', 'Mes données']);
  });

  // Review of lot 5, M20 to M22: the wording of the lot's translations.
  test('simplified Chinese quotes a button\'s name as everywhere else in the app (“ ”), English says « phones » and « merged »', () {
    for (final key in ['session.notFound.body', 'copy.restored.next']) {
      final text = LanguageProvider.translationFor(Language.zhCN, key)!;
      expect([text.contains('“恢复购买”'), text.contains('"')], [true, false], reason: key);
    }
    expect(LanguageProvider.translationFor(Language.en, 'mydata.change'), 'If I change phones');
    expect(LanguageProvider.translationFor(Language.en, 'identity.otherDevice'), 'Your other device will have to sign in to this account, or will continue separately with its own trackers.');
    expect(LanguageProvider.translationFor(Language.en, 'session.keysMerged'), 'Your trackers were merged with those from another of your devices.');
  });

  test('every text exists in the four languages', () {
    for (final key in MyData.textKeys) {
      for (final lang in Language.values) {
        expect(LanguageProvider.translationFor(lang, key), isNotNull, reason: '$key in ${lang.name}');
      }
    }
  });
}
