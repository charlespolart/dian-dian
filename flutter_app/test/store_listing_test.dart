import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// The store listings (docs/store-listing/*.md): what App Store Connect and
/// the Play Console say, in the four store languages, pasted by hand. This
/// checks what a console would refuse (a field over its limit) and what the
/// app would contradict (no ads for anyone since 2.0.0).
void main() {
  const locales = ['en-US', 'fr-FR', 'zh-Hans', 'zh-Hant'];

  /// One entry per `### Field (limit)` heading, keyed by store and field:
  /// the limit, the text to paste (fences and `>` notes left out) and whether
  /// the field carries a note.
  Map<String, ({int limit, String text, bool noted})> fields(String locale) {
    final lines = File('docs/store-listing/$locale.md').readAsLinesSync();
    final result = <String, ({int limit, String text, bool noted})>{};
    var store = '';
    String? key;
    var limit = 0;
    var body = <String>[];
    var noted = false;
    void close() {
      if (key != null) result[key] = (limit: limit, text: body.join('\n').trim(), noted: noted);
    }

    for (final line in lines) {
      final field = RegExp(r'^### (.+) \((\d+)\)$').firstMatch(line);
      if (line.startsWith('## ')) {
        close();
        key = null;
        store = line.substring(3).split(' (').first;
      } else if (field != null) {
        close();
        key = '$store / ${field.group(1)}';
        limit = int.parse(field.group(2)!);
        body = [];
        noted = false;
      } else if (line.startsWith('### ')) {
        close();
        key = null;
      } else if (key != null) {
        if (line.startsWith('>')) {
          noted = true;
        } else if (!line.startsWith('```')) {
          body.add(line);
        }
      }
    }
    close();
    return result;
  }

  test('the four languages list the same fields', () {
    final english = fields('en-US').keys.toList();
    expect(english, [
      'App Store / Name',
      'App Store / Subtitle',
      'App Store / Promotional text',
      'App Store / Keywords',
      'App Store / Description',
      'Google Play / Title',
      'Google Play / Short description',
      'Google Play / Full description',
    ]);
    for (final locale in locales) {
      expect(fields(locale).keys.toList(), english, reason: locale);
    }
  });

  test('every field fits its console limit, and an empty one says why', () {
    for (final locale in locales) {
      fields(locale).forEach((key, field) {
        expect(field.text.runes.length, lessThanOrEqualTo(field.limit), reason: '$locale, $key');
        if (field.text.isEmpty) expect(field.noted, isTrue, reason: '$locale, $key is empty without a note');
      });
    }
  });

  /// A promotional text waiting for its date (`### Promotional text, next`):
  /// not live, so not one of the fields above, but pasted as it is on its day.
  String? nextPromotionalText(String locale) {
    final lines = File('docs/store-listing/$locale.md').readAsLinesSync();
    final from = lines.indexOf('### Promotional text, next');
    if (from < 0) return null;
    final body = lines.skip(from + 1).takeWhile((l) => !l.startsWith('#')).where((l) => !l.startsWith('>') && !l.startsWith('```'));
    return body.join('\n').trim();
  }

  test('a promotional text waiting for its date is in the four languages and fits', () {
    final waiting = [for (final locale in locales) nextPromotionalText(locale)];
    if (waiting.every((text) => text == null)) return;
    for (var i = 0; i < locales.length; i++) {
      expect(waiting[i], isNotNull, reason: locales[i]);
      expect(waiting[i], isNotEmpty, reason: locales[i]);
      expect(waiting[i]!.runes.length, lessThanOrEqualTo(170), reason: locales[i]);
    }
  });

  test('no listing sells « no ads » as a Premium benefit', () {
    final premiumNoAds = RegExp(r'^[-•]\s*(No ads|Sans publicité|无广告|無廣告)\s*$', multiLine: true);
    for (final locale in locales) {
      fields(locale).forEach((key, field) {
        expect(premiumNoAds.hasMatch(field.text), isFalse, reason: '$locale, $key');
      });
    }
  });
}
