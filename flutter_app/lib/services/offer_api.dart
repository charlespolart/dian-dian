import 'api_service.dart';

/// The server's offer to take trackers back by the purchase (chantier 9,
/// lot 4, cases 37 to 39): the injection seam of the tests.
abstract class OfferApi {
  /// `{available: {trackers, points, sameName, deadline, declined} | null, movedToAccount}`.
  Future<Map<String, dynamic>> offer();

  /// Copies what is proposed; [requestId] the same for every retry of one
  /// gesture (a lost answer never copies twice). How many trackers were copied.
  Future<int> takeBack(String requestId);

  /// « Non, Premium seulement »: nothing copied, the offer stays.
  Future<void> decline();

  /// The message of an origin that got an identity was said (case 39).
  Future<void> seenMoved();
}

class ApiOffers implements OfferApi {
  final ApiService _api;
  ApiOffers(this._api);

  @override
  Future<Map<String, dynamic>> offer() => _api.purchaseOffer();
  @override
  Future<int> takeBack(String requestId) => _api.takeBackTrackers(requestId);
  @override
  Future<void> decline() => _api.declineOffer();
  @override
  Future<void> seenMoved() => _api.offerMovedSeen();
}
