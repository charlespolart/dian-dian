/// The ids a copy gets when it becomes another account (chantier 9, lot 5,
/// case 85): the account it comes from may still exist with the same
/// trackers, so each tracker and legend of the copy takes a new id — the
/// phone chooses them, as everywhere in the sync — and remembers the one it
/// copies, for the return to the original (lib/data/copy_diff.dart).
///
/// The ids are given once and kept on the phone between tries: a copy sent
/// again after a lost answer is the same copy, under the same ids.
class CopyIds {
  /// Old id → new id.
  final Map<String, String> pages;
  final Map<String, String> legends;

  CopyIds({required this.pages, required this.legends});

  factory CopyIds.empty() => CopyIds(pages: {}, legends: {});

  factory CopyIds.fromJson(Map<String, dynamic> json) => CopyIds(
        pages: Map<String, String>.from(json['pages'] as Map? ?? const {}),
        legends: Map<String, String>.from(json['legends'] as Map? ?? const {}),
      );

  Map<String, dynamic> toJson() => {'pages': pages, 'legends': legends};

  /// Gives a new id ([next]) to every tracker and legend of [body] (the
  /// copy as LocalStore.exportCopy gives it) that has none yet. Without
  /// [next] they keep their own: made after a first try, they are the same
  /// tracker under the same id in the account and in the copy it comes from.
  void cover(Map<String, dynamic> body, String Function()? next) {
    for (final page in (body['pages'] as List? ?? const [])) {
      final id = (page as Map)['id'] as String;
      pages.putIfAbsent(id, next ?? () => id);
      for (final legend in (page['legends'] as List? ?? const [])) {
        final legendId = (legend as Map)['id'] as String;
        legends.putIfAbsent(legendId, next ?? () => legendId);
      }
    }
  }

  String _page(Object? id) => pages[id] ?? id as String;
  String _legend(Object? id) => legends[id] ?? id as String;

  /// [body] under the new ids, each tracker saying the one it copies
  /// (`origin`): what `POST /api/auth/copy` receives for a new account.
  Map<String, dynamic> rekeyBody(Map<String, dynamic> body) => {
        ...body,
        'pages': [
          for (final page in (body['pages'] as List? ?? const []).cast<Map>())
            {
              ...page.cast<String, dynamic>(),
              'id': _page(page['id']),
              'origin': page['id'],
              // The rhythm's subject: its legend's new id (lot 2).
              if (page['rhythmLegendId'] != null) 'rhythmLegendId': _legend(page['rhythmLegendId']),
              'legends': [
                for (final legend in (page['legends'] as List? ?? const []).cast<Map>()) {...legend.cast<String, dynamic>(), 'id': _legend(legend['id'])},
              ],
            },
        ],
      };

  /// The data of a queued gesture of [kind] under the new ids. An id no
  /// server ever had (a tracker or a legend made since) stays as it is.
  Map<String, dynamic> rekey(String kind, Map<String, dynamic> data) {
    final d = Map<String, dynamic>.from(data);
    switch (kind) {
      case 'cell.set':
      case 'cell.clear':
        d['pageId'] = _page(d['pageId']);
      case 'page.create':
        d['id'] = _page(d['id']);
        if (d['legends'] is List) {
          d['legends'] = [for (final l in (d['legends'] as List).cast<Map>()) {...l.cast<String, dynamic>(), 'id': _legend(l['id'])}];
        }
      case 'page.update':
      case 'page.settings':
      case 'page.delete':
        d['id'] = _page(d['id']);
      case 'pages.reorder':
      case 'pages.keep':
        d['ids'] = [for (final id in d['ids'] as List) _page(id)];
      case 'legend.create':
        d['id'] = _legend(d['id']);
        d['pageId'] = _page(d['pageId']);
      case 'legend.update':
      case 'legend.settings':
      case 'legend.delete':
        d['id'] = _legend(d['id']);
      case 'legends.reorder':
        d['pageId'] = _page(d['pageId']);
        d['ids'] = [for (final id in d['ids'] as List) _legend(id)];
    }
    // The rhythm's subject names a legend (lot 2): its new id too.
    if ((kind == 'page.create' || kind == 'page.settings') && d['rhythmLegendId'] is String) d['rhythmLegendId'] = _legend(d['rhythmLegendId']);
    return d;
  }

  /// New id → the id it copies: what the new account's copy keeps.
  Map<String, Map<String, String>> origins() => {
        'pages': {for (final e in pages.entries) e.value: e.key},
        'legends': {for (final e in legends.entries) e.value: e.key},
      };
}
