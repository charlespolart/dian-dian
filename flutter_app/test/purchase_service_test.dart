import 'package:flutter_test/flutter_test.dart';

import 'package:dian_dian/services/purchase_service.dart';

import 'fake_rc_sdk.dart';

void main() {
  late FakeSdk sdk;
  late PurchaseService purchases;

  setUp(() {
    sdk = FakeSdk();
    purchases = PurchaseService.custom(sdk: sdk, apiKeyAvailable: true);
  });

  test('never anonymous: nothing is configured before an account is known (principle 3)', () async {
    expect(sdk.calls, isEmpty);
    expect(purchases.identifiedAs, isNull);
    expect(await purchases.restore(), isNull, reason: 'no restore without an account');
    expect(sdk.calls, isEmpty);
  });

  test('identify configures the SDK under the account the first time, then logs in on a change of account', () async {
    await purchases.identify('u1');
    await purchases.identify('u1');
    await purchases.identify('u2');
    expect(sdk.calls, ['configure u1', 'logIn u2']);
    expect(purchases.identifiedAs, 'u2');
  });

  test('what the SDK says of another customer than the account is ignored', () async {
    final seen = <SdkInfo>[];
    purchases.onInfo = seen.add;
    await purchases.identify('u1');
    sdk.listener!(const SdkInfo(appUserId: 'u1', premium: true, stateKey: 's1'));
    sdk.listener!(const SdkInfo(appUserId: r'$RCAnonymousID:x', premium: true, stateKey: 's9'));
    sdk.listener!(const SdkInfo(appUserId: 'u2', premium: false, stateKey: null));
    expect(seen.map((i) => i.appUserId), ['u1', 'u1'], reason: 'the first from configure, then the one of the account; the others are not ours');
  });

  test('a deletion forgets the customer: the SDK goes back to anonymous, and only then', () async {
    await purchases.identify('u1');
    await purchases.forget();
    expect(sdk.calls, ['configure u1', 'logOut']);
    expect(purchases.identifiedAs, isNull);
    await purchases.forget();
    expect(sdk.calls, ['configure u1', 'logOut'], reason: 'once');
    await purchases.identify('u3');
    expect(sdk.calls.last, 'logIn u3', reason: 'configured already: the next account logs in');
  });

  test('restore asks the SDK and says what it found for the account', () async {
    await purchases.identify('u1');
    sdk.premium = true;
    final found = await purchases.restore();
    expect([found?.appUserId, found?.premium, found?.stateKey], ['u1', true, 's1']);
  });

  test('the paywall\'s wait ends once configured, even if reading the customer fails (review of lot 4, minor 2)', () async {
    sdk.failCustomerInfo = true;
    await purchases.identify('u1');
    expect(purchases.identifiedAs, 'u1');
    await purchases.whenIdentified.timeout(const Duration(milliseconds: 100));
  });

  test('two identifications at once configure once, and listen once', () async {
    await Future.wait([purchases.identify('u1'), purchases.identify('u1')]);
    expect([sdk.calls, sdk.listens], [['configure u1'], 1]);
  });

  test('a failed log-in on a change of account leaves the SDK on the previous one, said so', () async {
    await purchases.identify('u1');
    sdk.failLogIn = true;
    await purchases.identify('u2');
    expect(purchases.identifiedAs, 'u1');
    sdk.failLogIn = false;
    await purchases.identify('u2');
    expect(purchases.identifiedAs, 'u2');
  });

  test('without a key for the platform, nothing is ever configured', () async {
    final none = PurchaseService.custom(sdk: sdk, apiKeyAvailable: false);
    await none.identify('u1');
    expect(sdk.calls, isEmpty);
    expect(none.identifiedAs, isNull);
  });
}
