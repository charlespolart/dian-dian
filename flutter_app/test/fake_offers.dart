import 'package:dian_dian/services/offer_api.dart';

/// The server's offer, scripted.
class FakeOffers implements OfferApi {
  final takes = <String>[];
  var declines = 0;
  var movedSeen = 0;
  Object takeAnswer = 2;
  Map<String, dynamic> current = {'available': null, 'movedToAccount': false};

  @override
  Future<Map<String, dynamic>> offer() async => current;
  @override
  Future<int> takeBack(String requestId) async {
    takes.add(requestId);
    final a = takeAnswer;
    if (a is Exception) throw a;
    return a as int;
  }

  @override
  Future<void> decline() async => declines++;
  @override
  Future<void> seenMoved() async => movedSeen++;
}

