import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// The widgets' links, over the app's own channel (chantier 12): the link
/// that launched the app, taken once, and the taps while it runs. Flutter's
/// own deep linking is off, so these links reach no route.
class WidgetLinks {
  WidgetLinks({MethodChannel channel = const MethodChannel('app.mydiandian/widget_links')}) : _channel = channel {
    _channel.setMethodCallHandler(_handle);
  }

  final MethodChannel _channel;

  /// A tap heard before anyone listened, handed to the first listener.
  Uri? _unheard;

  late final StreamController<Uri> _taps = StreamController<Uri>.broadcast(onListen: () {
    final u = _unheard;
    _unheard = null;
    if (u != null) scheduleMicrotask(() => _taps.add(u));
  });

  Stream<Uri> get taps => _taps.stream;

  Future<dynamic> _handle(MethodCall call) async {
    if (call.method != 'opened' || call.arguments is! String) return null;
    final uri = Uri.tryParse(call.arguments as String);
    if (uri == null) return null;
    if (_taps.hasListener) {
      _taps.add(uri);
    } else {
      _unheard = uri;
    }
    return null;
  }

  /// The link the app was launched from, once; null without one.
  Future<Uri?> takeLaunch() async {
    try {
      final s = await _channel.invokeMethod<String>('takeLaunch');
      return s == null ? null : Uri.tryParse(s);
    } on MissingPluginException {
      return null;
    } on PlatformException catch (e) {
      debugPrint('Widget links: $e');
      return null;
    }
  }
}
