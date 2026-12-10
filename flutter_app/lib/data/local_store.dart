import 'dart:convert';
import 'dart:io';

import 'package:sqflite/sqflite.dart';
import 'package:uuid/uuid.dart';

import '../models/cell_model.dart';
import '../models/legend_model.dart';
import '../models/page_model.dart';
import '../models/tracker_settings.dart';
import '../models/year_cells.dart';
import 'copy_rekey.dart';
import 'mutation.dart';

/// Everything the screens read, as the phone holds it.
class LocalCopy {
  final List<PageModel> pages;
  final Map<String, List<LegendModel>> legends;

  /// pageId → year → the coloured days of that year.
  final Map<String, Map<int, YearCells>> cells;

  /// theme / language / cursor → their value (as the server stores them).
  final Map<String, Object?> settings;
  final bool premium;
  final bool vip;

  const LocalCopy({
    required this.pages,
    required this.legends,
    required this.cells,
    required this.settings,
    required this.premium,
    required this.vip,
  });
}

/// The copy of one account on the phone, and its queue of changes (offline
/// sync, chantier 10): one SQLite file per account, `dian_<userId>.db`.
///
/// Every change is written here first, with its entry in the queue, in one
/// transaction; the screens read only this copy. What the server sends
/// updates it, except an element that has a change waiting: that change
/// stays shown until the server has decided (spec, "La copie du téléphone").
class LocalStore {
  LocalStore._(this._db, this.userId, this._file);

  final Database _db;
  final String userId;

  /// The file this store holds open, null in memory. sqflite hands back
  /// the SAME database to whoever opens the same file: a helper that opens
  /// a copy to read it and closes it would close it under the session that
  /// shows it (review of lot 5, I4). So the opens of a file are counted,
  /// and the database is closed when the last one closes.
  final String? _file;
  static final _holders = <String, int>{};
  bool _closed = false;

  /// 2: the settings of a tracker and of its colours (chantier 5).
  static const _schemaVersion = 6; // 3: the rhythm's subject (chantier 5, lot 2); 4: a Cycle's consent (open points); 5: the widgets' gestures (chantier 12, lot 2); 6: the days a legend deletion emptied
  static const _uuid = Uuid();
  static const _activityDays = 90;

  /// The account's file: `dian_<userId>.db` in [dir] (default: the app's
  /// databases folder).
  static Future<String> pathFor(String userId, {DatabaseFactory? factory, String? dir}) async =>
      '${dir ?? await (factory ?? databaseFactory).getDatabasesPath()}/dian_$userId.db';

  /// The accounts that have a copy on this phone (a closed session keeps
  /// its copy for the reconnection, H25).
  static Future<List<String>> accountsOnPhone({DatabaseFactory? factory, String? dir}) async {
    final folder = Directory(dir ?? await (factory ?? databaseFactory).getDatabasesPath());
    if (!await folder.exists()) return const [];
    final name = RegExp(r'^dian_(.+)\.db$');
    return [
      await for (final entry in folder.list())
        if (entry is File) ?name.firstMatch(entry.uri.pathSegments.last)?.group(1),
    ];
  }

  static Future<LocalStore> open(String userId, {DatabaseFactory? factory, String? path, String? dir}) async {
    final f = factory ?? databaseFactory;
    final at = path ?? await pathFor(userId, factory: f, dir: dir);
    final db = await f.openDatabase(
      at,
      // In memory (tests), each open is a database of its own.
      options: OpenDatabaseOptions(
        version: _schemaVersion,
        onCreate: (db, _) => _create(db),
        onUpgrade: (db, _, _) => _upgrade(db),
        singleInstance: at != inMemoryDatabasePath,
      ),
    );
    if (at == inMemoryDatabasePath) return LocalStore._(db, userId, null);
    _holders[at] = (_holders[at] ?? 0) + 1;
    return LocalStore._(db, userId, at);
  }

  /// Forgets the account's copy and queue (sign-out, deleted account).
  static Future<void> deleteFor(String userId, {DatabaseFactory? factory, String? path, String? dir}) async {
    final f = factory ?? databaseFactory;
    final at = path ?? await pathFor(userId, factory: f, dir: dir);
    _holders.remove(at); // deleting closes it for everyone
    await f.deleteDatabase(at);
  }

  /// Closes this store; the database itself when no other store holds it.
  Future<void> close() async {
    if (_closed) return;
    _closed = true;
    final file = _file;
    if (file != null) {
      final left = (_holders[file] ?? 1) - 1;
      if (left > 0) {
        _holders[file] = left;
        return;
      }
      _holders.remove(file);
    }
    await _db.close();
  }

  static Future<void> _create(Database db) async {
    final batch = db.batch()
      ..execute('CREATE TABLE meta (key TEXT PRIMARY KEY, value TEXT NOT NULL)')
      ..execute('''CREATE TABLE pages (
          id TEXT PRIMARY KEY, title TEXT NOT NULL, position INTEGER NOT NULL, palette TEXT,
          keep_free INTEGER NOT NULL DEFAULT 0, year INTEGER NOT NULL, created_at TEXT NOT NULL,
          rev INTEGER NOT NULL DEFAULT 0, edit_rev INTEGER NOT NULL DEFAULT 0,
          content_rev INTEGER NOT NULL DEFAULT 0, legends_order_rev INTEGER NOT NULL DEFAULT 0,
          ${_pageSettingColumns.values.join(', ')})''')
      ..execute('''CREATE TABLE legends (
          id TEXT PRIMARY KEY, page_id TEXT NOT NULL, color TEXT NOT NULL, label TEXT NOT NULL,
          position INTEGER NOT NULL, created_at TEXT NOT NULL,
          rev INTEGER NOT NULL DEFAULT 0, edit_rev INTEGER NOT NULL DEFAULT 0,
          ${_legendSettingColumns.values.join(', ')})''')
      ..execute('CREATE INDEX legends_page ON legends(page_id)')
      // A cleared day keeps its row with a null colour: its number is what
      // the next change of that day is compared with.
      ..execute('''CREATE TABLE cells (
          page_id TEXT NOT NULL, year INTEGER NOT NULL, month INTEGER NOT NULL, day INTEGER NOT NULL,
          color TEXT, comment TEXT, updated_at INTEGER NOT NULL DEFAULT 0,
          rev INTEGER NOT NULL DEFAULT 0, edit_rev INTEGER NOT NULL DEFAULT 0, $_clearedByColumn,
          PRIMARY KEY (page_id, year, month, day))''')
      ..execute('CREATE TABLE settings (key TEXT PRIMARY KEY, value TEXT, rev INTEGER NOT NULL DEFAULT 0)')
      ..execute('''CREATE TABLE queue (
          seq INTEGER PRIMARY KEY AUTOINCREMENT, id TEXT NOT NULL UNIQUE, kind TEXT NOT NULL,
          element TEXT NOT NULL, page_id TEXT, base INTEGER, data TEXT NOT NULL,
          waited INTEGER NOT NULL DEFAULT 0, sent INTEGER NOT NULL DEFAULT 0,
          page_title TEXT, legend_label TEXT, $_quietColumn)''')
      ..execute('CREATE INDEX queue_element ON queue(element)')
      ..execute('CREATE TABLE pending_delete (page_id TEXT PRIMARY KEY, until_ms INTEGER NOT NULL)')
      ..execute('CREATE TABLE outcomes (seq INTEGER PRIMARY KEY AUTOINCREMENT, json TEXT NOT NULL)')
      ..execute(_gesturesTable);
    await batch.commit(noResult: true);
  }

  /// A widget's gesture taken into the queue (chantier 12, lot 2): not told
  /// in « Synchronisé · N modifications envoyées », the widget showed it.
  static const _quietColumn = 'quiet INTEGER NOT NULL DEFAULT 0';

  /// A day emptied by a legend deletion still queued: that deletion's id.
  /// Once it is applied, the day takes its number, as the server traced it
  /// (review of the simulator pass); the server's copy of the day clears it.
  static const _clearedByColumn = 'cleared_by TEXT';

  /// The widgets' gestures already taken, by their id: one taken twice (the
  /// app killed before the widget's entry was removed) is kept once.
  static const _gesturesTable = 'CREATE TABLE IF NOT EXISTS widget_gestures (id TEXT PRIMARY KEY, at INTEGER NOT NULL)';

  /// A file of an older schema made current; each step checks what it adds.
  static Future<void> _upgrade(Database db) async {
    await _addSettings(db);
    final queue = {for (final c in await db.rawQuery('PRAGMA table_info(queue)')) c['name'] as String};
    if (!queue.contains('quiet')) await db.execute('ALTER TABLE queue ADD COLUMN $_quietColumn');
    await db.execute(_gesturesTable);
    final cells = {for (final c in await db.rawQuery('PRAGMA table_info(cells)')) c['name'] as String};
    if (!cells.contains('cleared_by')) await db.execute('ALTER TABLE cells ADD COLUMN $_clearedByColumn');
  }

  /// The settings (schema 2, chantier 5): the columns and their SQL.
  static const _pageSettingColumns = {
    'cadence': 'cadence TEXT',
    'scale': 'scale INTEGER',
    'reminder': "reminder TEXT NOT NULL DEFAULT 'evening'",
    'template': 'template TEXT',
    'template_form': 'template_form TEXT',
    'estimate': 'estimate INTEGER NOT NULL DEFAULT 0',
    'fill_confirmed_at': 'fill_confirmed_at TEXT',
    'rhythm_legend_id': 'rhythm_legend_id TEXT',
    'health_consent_at': 'health_consent_at TEXT',
  };
  static const _legendSettingColumns = {
    'in_scale': 'in_scale INTEGER NOT NULL DEFAULT 1',
    // « nothing » is an SQLite keyword (DO NOTHING): the column is named apart.
    'nothing_color': 'nothing_color INTEGER NOT NULL DEFAULT 0',
    'template_slot': 'template_slot INTEGER',
  };

  /// From schema 1: each column that is not there yet. An older build that
  /// opened the file set its version back to 1 and left the columns: the
  /// next upgrade runs again and adds nothing twice.
  static Future<void> _addSettings(Database db) async {
    for (final (table, columns) in [('pages', _pageSettingColumns), ('legends', _legendSettingColumns)]) {
      final have = {for (final c in await db.rawQuery('PRAGMA table_info($table)')) c['name'] as String};
      for (final e in columns.entries) {
        if (!have.contains(e.key)) await db.execute('ALTER TABLE $table ADD COLUMN ${e.value}');
      }
    }
  }

  // ---------------------------------------------------------------------------
  // Reading
  // ---------------------------------------------------------------------------

  Future<LocalCopy> load() async {
    // A tracker's activity: its days filled among the last 90 (today and the
    // 89 before), by their own date — never by when they were written, so a
    // past day coloured today does not count and the number never passes 90
    // (« … jours remplis sur les 90 derniers »). The server counts the same,
    // on the same « today »: the UTC date, so both lock the same trackers
    // (`trackerLock`) whatever the phone's time zone.
    final now = DateTime.now().toUtc();
    int key(DateTime d) => d.year * 10000 + d.month * 100 + d.day;
    final activity = {
      for (final r in await _db.rawQuery(
        'SELECT page_id, SUM(CASE WHEN year * 10000 + month * 100 + day BETWEEN ? AND ? THEN 1 ELSE 0 END) AS recent, MAX(updated_at) AS last '
        'FROM cells WHERE color IS NOT NULL GROUP BY page_id',
        [key(DateTime(now.year, now.month, now.day - (_activityDays - 1))), key(now)],
      ))
        r['page_id'] as String: r,
    };
    final pages = [
      for (final r in await _db.query('pages', orderBy: 'position, created_at'))
        PageModel(
          id: r['id'] as String,
          userId: userId,
          title: r['title'] as String,
          year: r['year'] as int,
          position: r['position'] as int,
          palette: _palette(r['palette'] as String?),
          createdAt: r['created_at'] as String,
          keepFree: r['keep_free'] == 1,
          recentCells: (activity[r['id']]?['recent'] as int?) ?? 0,
          lastCellAt: _iso(activity[r['id']]?['last'] as int?),
          cadence: Cadence.parse(r['cadence']),
          scale: r['scale'] == null ? null : r['scale'] == 1,
          reminder: Reminder.parse(r['reminder']),
          template: r['template'] as String?,
          templateForm: TemplateForm.parse(r['template_form']),
          estimate: r['estimate'] == 1,
          fillConfirmedAt: r['fill_confirmed_at'] as String?,
          rhythmLegendId: r['rhythm_legend_id'] as String?,
          healthConsentAt: r['health_consent_at'] as String?,
        ),
    ];
    final legends = <String, List<LegendModel>>{};
    for (final r in await _db.query('legends', orderBy: 'page_id, position')) {
      (legends[r['page_id'] as String] ??= []).add(LegendModel(
        id: r['id'] as String,
        pageId: r['page_id'] as String,
        color: r['color'] as String,
        label: r['label'] as String,
        position: r['position'] as int,
        createdAt: r['created_at'] as String,
        inScale: r['in_scale'] != 0,
        nothing: r['nothing_color'] == 1,
        templateSlot: r['template_slot'] as int?,
      ));
    }
    final byYear = <String, Map<int, List<CellModel>>>{};
    for (final r in await _db.query('cells', where: 'color IS NOT NULL')) {
      final pageId = r['page_id'] as String;
      final year = r['year'] as int;
      ((byYear[pageId] ??= {})[year] ??= []).add(CellModel(
        pageId: pageId,
        year: year,
        month: r['month'] as int,
        day: r['day'] as int,
        color: r['color'] as String,
        comment: r['comment'] as String?,
        updatedAt: _iso(r['updated_at'] as int?) ?? '',
      ));
    }
    final cells = {
      for (final p in byYear.entries) p.key: {for (final y in p.value.entries) y.key: YearCells.fromList(p.key, y.key, y.value)},
    };
    final settings = {
      for (final r in await _db.query('settings')) r['key'] as String: r['value'] == null ? null : jsonDecode(r['value'] as String),
    };
    return LocalCopy(
      pages: pages,
      legends: legends,
      cells: cells,
      settings: settings,
      premium: await _metaOf(_db, 'premium') == '1',
      vip: await _metaOf(_db, 'vip') == '1',
    );
  }

  Future<int> lastRev() async => int.tryParse(await _metaOf(_db, 'last_rev') ?? '') ?? 0;
  Future<bool> hasFullCopy() async => await _metaOf(_db, 'full_copy') == '1';

  /// When the copy last took what the server sent, or null if it never did
  /// (« Mes données », case 79; « à jour au 12 mars », case 85).
  Future<DateTime?> lastSyncAt() async {
    final ms = int.tryParse(await _metaOf(_db, 'last_sync_at') ?? '');
    return ms == null ? null : DateTime.fromMillisecondsSinceEpoch(ms);
  }

  // ---------------------------------------------------------------------------
  // The copy sent to the server to become an account (chantier 9, lot 5)
  // ---------------------------------------------------------------------------

  /// The copy as the server receives it (`POST /api/auth/copy`, without the
  /// account's id, key and origin): the trackers in their order with their
  /// legends and coloured days, as the screens show them — what waits in
  /// the queue included. [upTo]: the last queued change the body holds.
  Future<({Map<String, dynamic> body, int upTo})> exportCopy() {
    return _db.transaction((txn) async {
      final legends = <String, List<Map<String, dynamic>>>{};
      for (final r in await txn.query('legends', orderBy: 'page_id, position')) {
        (legends[r['page_id'] as String] ??= []).add({'id': r['id'], 'color': r['color'], 'label': r['label'], ..._legendSettingsOf(r)});
      }
      final cells = <String, List<List<Object?>>>{};
      for (final r in await txn.query('cells', where: 'color IS NOT NULL', orderBy: 'page_id, year, month, day')) {
        (cells[r['page_id'] as String] ??= []).add([r['year'], r['month'], r['day'], r['color'], r['comment'], (r['updated_at'] as int?) ?? 0]);
      }
      final settings = <String, Object?>{
        for (final r in await txn.query('settings'))
          if (const {'theme', 'language', 'cursor'}.contains(r['key'])) r['key'] as String: r['value'] == null ? null : jsonDecode(r['value'] as String),
      };
      if (settings['theme'] == null) settings.remove('theme');
      if (settings['cursor'] == null) settings.remove('cursor');
      final body = <String, dynamic>{
        'pages': [
          for (final r in await txn.query('pages', orderBy: 'position, created_at'))
            {
              'id': r['id'],
              'title': r['title'],
              'palette': _palette(r['palette'] as String?),
              'keepFree': r['keep_free'] == 1,
              ..._pageSettingsOf(r),
              if (r['fill_confirmed_at'] != null) 'fillConfirmed': true,
              'legends': legends[r['id']] ?? const <Map<String, dynamic>>[],
              'cells': cells[r['id']] ?? const <List<Object?>>[],
            },
        ],
        'settings': settings,
      };
      final upTo = Sqflite.firstIntValue(await txn.rawQuery('SELECT MAX(seq) FROM queue')) ?? 0;
      return (body: body, upTo: upTo);
    });
  }

  /// Makes [newUserId]'s copy on this phone from [source]'s, once the
  /// server has made that account of the copy sent ([exportCopy], under
  /// [ids]): the same trackers, legends and days under the new ids, so that
  /// nothing leaves the screen, and the full copy asked back — there every
  /// element was born at number 1. The gestures queued after [upTo] (made
  /// while the copy was on its way) follow under the new ids, as they are.
  /// [keepOrigin]: the original still exists — its copy stays on the phone,
  /// hidden, with its queue, and the new one remembers it and what each of
  /// its trackers copies (the return to the original); otherwise the old
  /// copy is erased: it became this account. Returns when the old copy last
  /// heard the server (« à jour au 12 mars »).
  ///
  /// [opened]: [source]'s copy when a session has it open (the app is
  /// showing it). It is read as it is and left open — opening it again
  /// would hand back the same database, and closing that one closes the
  /// session's — and never erased here: whoever holds it erases it once
  /// closed.
  static Future<DateTime?> cloneAs({
    required String source,
    required String newUserId,
    required CopyIds ids,
    required int upTo,
    required bool keepOrigin,
    LocalStore? opened,
    DatabaseFactory? factory,
    String? dir,
  }) async {
    final f = factory ?? databaseFactory;
    final from = opened ?? await open(source, factory: f, dir: dir);
    await deleteFor(newUserId, factory: f, dir: dir); // a try the app was killed in
    final to = await open(newUserId, factory: f, dir: dir);
    String page(Object? id) => ids.pages[id] ?? id as String;
    String legend(Object? id) => ids.legends[id] ?? id as String;
    final DateTime? at;
    try {
      at = await from.lastSyncAt();
      final pages = await from._db.query('pages');
      final legends = await from._db.query('legends');
      final cells = await from._db.query('cells');
      final settings = await from._db.query('settings');
      final queued = await from._db.query('queue', where: 'seq > ?', whereArgs: [upTo], orderBy: 'seq');
      final held = await from._db.query('pending_delete');
      await to._db.transaction((txn) async {
        final batch = txn.batch();
        for (final r in pages) {
          batch.insert('pages', {
            ...r, 'id': page(r['id']), 'rev': 0, 'edit_rev': 0, 'content_rev': 0, 'legends_order_rev': 0,
            // The rhythm's subject names a legend: its new id (stats lot 2).
            if (r['rhythm_legend_id'] != null) 'rhythm_legend_id': legend(r['rhythm_legend_id']),
          });
        }
        for (final r in legends) {
          batch.insert('legends', {...r, 'id': legend(r['id']), 'page_id': page(r['page_id']), 'rev': 0, 'edit_rev': 0});
        }
        for (final r in cells) {
          batch.insert('cells', {...r, 'page_id': page(r['page_id']), 'rev': 0, 'edit_rev': 0});
        }
        for (final r in settings) {
          batch.insert('settings', {...r, 'rev': 0});
        }
        for (final r in held) {
          batch.insert('pending_delete', {...r, 'page_id': page(r['page_id'])});
        }
        for (final r in queued) {
          final kind = r['kind'] as String;
          final data = ids.rekey(kind, (jsonDecode(r['data'] as String) as Map).cast<String, dynamic>());
          batch.insert('queue', {
            'id': r['id'], 'kind': kind, 'element': _elementOf(kind, data), 'page_id': r['page_id'] == null ? null : page(r['page_id']),
            'base': null, 'data': jsonEncode(data), 'waited': 0, 'sent': 0, 'page_title': r['page_title'], 'legend_label': r['legend_label'],
          });
        }
        await batch.commit(noResult: true);
        await _setMeta(txn, 'full_copy', '1');
        await _setMeta(txn, 'needs_full', '1');
        await _setMeta(txn, 'last_rev', '0');
        if (at != null) await _setMeta(txn, 'last_sync_at', '${at.millisecondsSinceEpoch}');
        if (keepOrigin) {
          await _setMeta(txn, 'origin_account', source);
          await _setMeta(txn, 'origin_map', jsonEncode(ids.origins()));
        }
      });
    } finally {
      if (opened == null) await from.close();
      await to.close();
    }
    if (!keepOrigin && opened == null) await deleteFor(source, factory: f, dir: dir);
    return at;
  }

  /// The account this copy was made from, while it still exists (an account
  /// made from a copy, lot 5); null for any other copy.
  Future<String?> originAccount() => _metaOf(_db, 'origin_account');

  /// For such a copy: each tracker's and legend's id → the one it copies.
  Future<({Map<String, String> pages, Map<String, String> legends})?> originIds() async {
    final raw = await _metaOf(_db, 'origin_map');
    if (raw == null) return null;
    final map = (jsonDecode(raw) as Map).cast<String, dynamic>();
    return (pages: Map<String, String>.from(map['pages'] as Map? ?? const {}), legends: Map<String, String>.from(map['legends'] as Map? ?? const {}));
  }

  /// Every queued change counts as sent (and unanswered): a change written
  /// after is never merged into one of them — it gets a number of its own.
  /// For a copy that came with a backup: the phone it came from may have
  /// sent those very changes since, and the server would answer a merged
  /// one with what it kept for the first (the return to the original).
  Future<void> markAllSent() => _db.update('queue', {'sent': 1, 'waited': 1});

  /// Its original is gone, or the account has an identity now: it is no
  /// copy of anything any more.
  Future<void> forgetOrigin() async {
    await _db.delete('meta', where: "key IN ('origin_account', 'origin_map')");
  }

  /// The server made an account of the copy sent ([exportCopy]): there,
  /// every element was born again at number 1. What the body held leaves
  /// the queue (its effects are in the account), and the copy asks for the
  /// full one back. A gesture made while the copy was on its way stays,
  /// applied as it is: the numbers it knew belong to another life.
  Future<void> restart(int upTo) {
    return _db.transaction((txn) async {
      await txn.delete('queue', where: 'seq <= ?', whereArgs: [upTo]);
      await txn.update('queue', {'base': null, 'waited': 0, 'sent': 0});
      await _setMeta(txn, 'last_rev', '0');
      await _setMeta(txn, 'needs_full', '1');
    });
  }

  /// The account of this copy is on the server again, but not made of this
  /// copy: of another phone's, or of an earlier try of this one whose answer
  /// never came (review of lot 5, C2). The server took nothing of what was
  /// sent, so nothing here is known to be in the account: the queue stays
  /// whole — as plain gestures, their numbers are of the account's former
  /// life — and the full copy is asked. When it comes ([applyServer]), what
  /// this copy holds that the account lacks is queued for it instead of
  /// being dropped: the erasure costs nothing to who still has the phone.
  Future<void> rejoin() {
    return _db.transaction((txn) async {
      await txn.update('queue', {'base': null, 'waited': 0, 'sent': 0});
      await _setMeta(txn, 'last_rev', '0');
      await _setMeta(txn, 'needs_full', '1');
      await _setMeta(txn, 'rejoining', '1');
    });
  }

  /// Whether [rejoin] still waits for its full copy.
  Future<bool> isRejoining() async => await _metaOf(_db, 'rejoining') == '1';

  /// A full copy after [rejoin]: every tracker, legend and coloured day of
  /// this copy that the account does not have, and that no queued gesture
  /// already carries, is queued as a creation — a day as a change that
  /// waited without a number, which the server adds where it has nothing
  /// and never puts over what it has. Named in [waiting] and the two sets
  /// of creations, they are then spared like any element with a change
  /// waiting.
  Future<void> _queueWhatTheAccountLacks(
    Transaction txn,
    SyncDelta d, {
    required Set<String> waiting,
    required Set<String?> creatingPages,
    required Set<String> creatingLegends,
    required Set<String?> deleting,
  }) async {
    Future<void> queue(String kind, Map<String, dynamic> data, {required String pageId, String? title, String? label}) => txn.insert('queue', {
          'id': _uuid.v4(), 'kind': kind, 'element': _elementOf(kind, data), 'page_id': pageId, 'base': null,
          'data': jsonEncode(data), 'waited': 1, 'sent': 0, 'page_title': title, 'legend_label': label,
        });
    Map<String, dynamic> dayOf(Map<String, Object?> c) =>
        {'pageId': c['page_id'], 'year': c['year'], 'month': c['month'], 'day': c['day'], 'color': c['color'], 'comment': c['comment']};
    final serverPages = {for (final p in d.pages) p['id'] as String};
    final serverLegends = {for (final l in d.legends) l['id'] as String};
    final serverCells = {
      for (final e in d.cells.entries)
        for (final c in e.value) dayElement(e.key, c[0] as int, c[1] as int, c[2] as int),
    };
    final titles = <String, String>{};
    final lacking = <String>{};
    for (final p in await txn.query('pages', orderBy: 'position, created_at')) {
      final id = p['id'] as String;
      titles[id] = p['title'] as String;
      if (serverPages.contains(id) || creatingPages.contains(id) || deleting.contains(id)) continue;
      await queue('page.create', await _creationData(txn, p), pageId: id, title: p['title'] as String);
      // Its cadence confirmed, which a creation cannot carry: right after it,
      // on the same element, it leaves once the creation is answered (H28).
      if (p['fill_confirmed_at'] != null) {
        await queue('page.settings', {'id': id, 'fillConfirmed': true}, pageId: id, title: p['title'] as String);
      }
      creatingPages.add(id);
      lacking.add(id);
      for (final c in await txn.query('cells', where: 'page_id = ? AND color IS NOT NULL', whereArgs: [id], orderBy: 'year, month, day')) {
        final key = dayElement(id, c['year'] as int, c['month'] as int, c['day'] as int);
        if (waiting.contains(key)) continue;
        await queue('cell.set', dayOf(c), pageId: id, title: p['title'] as String);
        waiting.add(key);
      }
    }
    for (final l in await txn.query('legends', orderBy: 'page_id, position')) {
      final id = l['id'] as String;
      final pageId = l['page_id'] as String;
      if (!serverPages.contains(pageId) || deleting.contains(pageId)) continue; // made with its tracker above, or going
      if (serverLegends.contains(id) || creatingLegends.contains(id) || waiting.contains('legend:$id')) continue;
      await queue('legend.create', {'id': id, 'pageId': pageId, 'color': l['color'], 'label': l['label']}, pageId: pageId, title: titles[pageId], label: l['label'] as String?);
      // A creation carries no settings of a colour: put apart, it says so after.
      if (l['in_scale'] == 0) {
        await queue('legend.settings', {'id': id, 'inScale': false}, pageId: pageId, title: titles[pageId], label: l['label'] as String?);
      }
      creatingLegends.add(id);
      waiting.add('legend:$id');
    }
    for (final c in await txn.query('cells', where: 'color IS NOT NULL', orderBy: 'page_id, year, month, day')) {
      final pageId = c['page_id'] as String;
      if (!serverPages.contains(pageId) || lacking.contains(pageId) || deleting.contains(pageId)) continue;
      final key = dayElement(pageId, c['year'] as int, c['month'] as int, c['day'] as int);
      if (serverCells.contains(key) || waiting.contains(key)) continue;
      await queue('cell.set', dayOf(c), pageId: pageId, title: titles[pageId]);
      waiting.add(key);
    }
  }

  /// The copy of an account born on this phone (« Continuer sans compte »,
  /// chantier 9, case 5): the server has nothing of it, so the empty copy is
  /// already whole — it is written to offline at once, and a later launch
  /// still knows it.
  Future<void> startEmpty() => _setMeta(_db, 'full_copy', '1');

  /// A change was set aside: the server's version must come back whole.
  Future<bool> needsFullCopy() async => await _metaOf(_db, 'needs_full') == '1';

  // ---------------------------------------------------------------------------
  // Writing a change
  // ---------------------------------------------------------------------------

  /// Writes the change on the phone and queues it, in one transaction. Two
  /// changes of one element not yet sent become one: the last state, with
  /// the first one's base (H28). [offline]: made while the server could not
  /// be reached (it "waited").
  Future<Mutation> record(String kind, Map<String, dynamic> data, {required bool offline, bool quiet = false}) =>
      _db.transaction((txn) => _recordIn(txn, kind, data, offline: offline, quiet: quiet));

  /// [record] inside a transaction of the caller's. [quiet]: a widget's
  /// gesture (lot 2); merged with a change made in the app, it is not quiet.
  Future<Mutation> _recordIn(Transaction txn, String kind, Map<String, dynamic> data, {required bool offline, required bool quiet}) async {
      final element = _elementOf(kind, data);
      final pageId = Mutation.pageOf(kind, data) ?? await _legendPage(txn, data['id'] as String?);
      final base = await _baseOf(txn, kind, data);
      // The names as they are now, for the message if the server does not
      // keep the change (a deleted tracker has no name left on the phone).
      final pageTitle = await _titleOf(txn, pageId) ?? (kind == 'page.create' ? data['title'] as String? : null);
      final legendLabel = kind.startsWith('legend.') ? await _labelOf(txn, data['id'] as String?) ?? data['label'] as String? : null;
      final id = _uuid.v4();
      await _applyLocal(txn, kind, data, id: id);

      if (kind == 'page.delete') {
        final unsentCreate = await txn.query('queue', columns: ['seq'], where: "kind = 'page.create' AND page_id = ? AND sent = 0", whereArgs: [pageId], limit: 1);
        if (unsentCreate.isNotEmpty) {
          // The server never knew this tracker: nothing of it leaves (C1).
          await txn.delete('queue', where: 'page_id = ? AND sent = 0', whereArgs: [pageId]);
          return Mutation(id: _uuid.v4(), kind: kind, element: element, base: base, data: data, waited: offline, sent: false, page: pageId);
        }
      }

      final last = await txn.query('queue', where: 'element = ? AND sent = 0', whereArgs: [element], orderBy: 'seq DESC', limit: 1);
      if (last.isNotEmpty && _merges(last.first['kind'] as String, kind) && !await _acrossDeletion(txn, kind, data, last.first['seq'] as int)) {
        final row = last.first;
        final previous = (jsonDecode(row['data'] as String) as Map).cast<String, dynamic>();
        final merged = kind.endsWith('.update') || kind.endsWith('.settings') ? {...previous, ...data} : data;
        final waited = offline || row['waited'] == 1;
        final stillQuiet = quiet && row['quiet'] == 1;
        // …and so does a settings change naming the rhythm's subject: never
        // before the legend it names (stats lot 2, review).
        if (const {'pages.reorder', 'pages.keep', 'legends.reorder'}.contains(kind) || (kind == 'page.settings' && merged.containsKey('rhythmLegendId'))) {
          // An order or a choice names trackers or legends that may have been
          // created since the first one: it moves to the end of the queue,
          // after them, keeping the first one's base (I5).
          await txn.delete('queue', where: 'seq = ?', whereArgs: [row['seq']]);
          await txn.insert('queue', {
            'id': row['id'], 'kind': kind, 'element': element, 'page_id': pageId, 'base': row['base'],
            'data': jsonEncode(merged), 'waited': waited ? 1 : 0, 'sent': 0, 'page_title': pageTitle, 'legend_label': legendLabel,
            'quiet': stillQuiet ? 1 : 0,
          });
          return Mutation(id: row['id'] as String, kind: kind, element: element, base: row['base'] as int?, data: merged, waited: waited, sent: false, page: pageId, quiet: stillQuiet);
        }
        await txn.update('queue', {
          'kind': kind, 'data': jsonEncode(merged), 'waited': waited ? 1 : 0, 'page_title': pageTitle, 'legend_label': legendLabel, 'quiet': stillQuiet ? 1 : 0,
        }, where: 'seq = ?', whereArgs: [row['seq']]);
        return Mutation(id: row['id'] as String, kind: kind, element: element, base: row['base'] as int?, data: merged, waited: waited, sent: false, page: pageId, quiet: stillQuiet);
      }
      await txn.insert('queue', {
        'id': id, 'kind': kind, 'element': element, 'page_id': pageId, 'base': base,
        'data': jsonEncode(data), 'waited': offline ? 1 : 0, 'sent': 0, 'page_title': pageTitle, 'legend_label': legendLabel,
        'quiet': quiet ? 1 : 0,
      });
      return Mutation(id: id, kind: kind, element: element, base: base, data: data, waited: offline, sent: false, page: pageId, quiet: quiet);
  }

  // ---------------------------------------------------------------------------
  // A widget's gesture (chantier 12, lot 2)
  // ---------------------------------------------------------------------------

  /// Takes a gesture made on a home-screen widget, in one transaction with
  /// its id: [color] null clears the day. It is judged on what the widget
  /// showed — [before] (its colour) and [noted] (a comment) — like a change
  /// made offline: a day that is no longer so here was changed elsewhere,
  /// and the gesture is set aside and told as the sync tells it; a tracker
  /// no longer here, likewise. Otherwise it is queued as a quiet change that
  /// waited, with the day's comment, in the current colour of its legend.
  Future<({GestureFate fate, SyncOutcome? outcome})> takeGesture({
    required String id,
    required String pageId,
    required int year,
    required int month,
    required int day,
    required String? color,
    required String? legendId,
    required String? before,
    required bool noted,
  }) =>
      _db.transaction((txn) async {
        if ((await txn.query('widget_gestures', columns: ['id'], where: 'id = ?', whereArgs: [id])).isNotEmpty) {
          return (fate: GestureFate.already, outcome: null);
        }
        await txn.insert('widget_gestures', {'id': id, 'at': DateTime.now().millisecondsSinceEpoch});
        final data = <String, dynamic>{'pageId': pageId, 'year': year, 'month': month, 'day': day, 'color': ?color};
        final kind = color == null ? 'cell.clear' : 'cell.set';
        Future<SyncOutcome> setAside(String status, {Object? current, String? title}) async {
          final o = SyncOutcome(kind: kind, data: data, status: status, current: current, pageTitle: title);
          await txn.insert('outcomes', {'json': jsonEncode(o.toJson())});
          return o;
        }

        final title = await _titleOf(txn, pageId);
        if (title == null) return (fate: GestureFate.gone, outcome: await setAside('deleted'));
        final rows = await txn.query('cells',
            columns: ['color', 'comment'], where: 'page_id = ? AND year = ? AND month = ? AND day = ?', whereArgs: [pageId, year, month, day]);
        final now = rows.isEmpty ? null : rows.first;
        final shown = (now?['color'] as String?)?.toUpperCase();
        final comment = now?['comment'] as String?;
        final hasComment = comment != null && comment.isNotEmpty;
        if (shown != before?.toUpperCase() || hasComment != noted) {
          final current = shown == null ? null : {'color': now!['color'], 'comment': comment};
          return (fate: GestureFate.setAside, outcome: await setAside('changed', current: current, title: title));
        }
        if (color != null) {
          final legend = legendId == null
              ? const <Map<String, Object?>>[]
              : await txn.query('legends', columns: ['color'], where: 'id = ? AND page_id = ?', whereArgs: [legendId, pageId]);
          data['color'] = legend.isEmpty ? color : legend.first['color'] as String;
          data['comment'] = comment;
        }
        await _recordIn(txn, kind, data, offline: true, quiet: true);
        return (fate: GestureFate.taken, outcome: null);
      });

  /// The ids of gestures taken before [when] are forgotten: the widgets'
  /// entries never live that long.
  Future<void> forgetGestureIdsBefore(DateTime when) =>
      _db.delete('widget_gestures', where: 'at < ?', whereArgs: [when.millisecondsSinceEpoch]);

  // ---------------------------------------------------------------------------
  // A tracker deletion still undoable (H14)
  // ---------------------------------------------------------------------------

  /// Keeps a deletion that can still be undone for [delay]: an app killed
  /// meanwhile finds it done when reopened ([commitHeldDeletes]).
  Future<void> holdDelete(String pageId, {Duration delay = const Duration(seconds: 8)}) => _db.insert(
        'pending_delete',
        {'page_id': pageId, 'until_ms': DateTime.now().add(delay).millisecondsSinceEpoch},
        conflictAlgorithm: ConflictAlgorithm.replace,
      );

  /// The deletion was undone.
  Future<void> releaseDelete(String pageId) => _db.delete('pending_delete', where: 'page_id = ?', whereArgs: [pageId]);

  Future<List<String>> heldDeletes() async =>
      [for (final r in await _db.query('pending_delete', orderBy: 'until_ms')) r['page_id'] as String];

  /// At launch: the deletions the app was killed holding are done now, each
  /// with its entry in the queue. One whose tracker is gone meanwhile is let go.
  Future<void> commitHeldDeletes({required bool offline}) async {
    for (final id in await heldDeletes()) {
      final exists = await _db.query('pages', columns: ['id'], where: 'id = ?', whereArgs: [id]);
      if (exists.isEmpty) {
        await releaseDelete(id);
      } else {
        await record('page.delete', {'id': id}, offline: offline);
      }
    }
  }

  /// A day a legend deletion still queued has emptied: a change made after
  /// it never merges into one queued before it, which would leave first and
  /// be taken by the deletion (review of the simulator pass).
  Future<bool> _acrossDeletion(Transaction txn, String kind, Map<String, dynamic> d, int earlierSeq) async {
    if (!kind.startsWith('cell.')) return false;
    final rows = await txn.rawQuery(
      'SELECT q.seq FROM cells c JOIN queue q ON q.id = c.cleared_by WHERE c.page_id = ? AND c.year = ? AND c.month = ? AND c.day = ?',
      [d['pageId'], d['year'], d['month'], d['day']],
    );
    return rows.isNotEmpty && earlierSeq < (rows.first['seq'] as int);
  }

  static bool _merges(String earlier, String later) {
    const days = {'cell.set', 'cell.clear'};
    if (days.contains(earlier) && days.contains(later)) return true;
    if (earlier != later) return false;
    return !const {'page.create', 'legend.create', 'page.delete', 'legend.delete'}.contains(later);
  }

  static String _two(int n) => n.toString().padLeft(2, '0');

  static String _elementOf(String kind, Map<String, dynamic> d) {
    switch (kind) {
      case 'cell.set':
      case 'cell.clear':
        return 'cell:${_req<String>(d, 'pageId')}:${_req<int>(d, 'year')}-${_two(_req<int>(d, 'month'))}-${_two(_req<int>(d, 'day'))}';
      case 'page.create':
      case 'page.update':
      case 'page.settings':
        return 'page:${_req<String>(d, 'id')}';
      case 'page.delete':
        return 'page-delete:${_req<String>(d, 'id')}';
      case 'pages.reorder':
        return 'pages-order';
      case 'pages.keep':
        return 'pages-keep';
      case 'legend.create':
      case 'legend.update':
      case 'legend.settings':
      case 'legend.delete':
        return 'legend:${_req<String>(d, 'id')}';
      case 'legends.reorder':
        return 'legends-order:${_req<String>(d, 'pageId')}';
      case 'setting.set':
        return 'setting:${_req<String>(d, 'key')}';
    }
    throw ArgumentError('Unknown change: $kind');
  }

  static T _req<T>(Map<String, dynamic> d, String key) {
    final v = d[key];
    if (v is! T) throw ArgumentError('Change without a valid "$key"');
    return v;
  }

  Future<String?> _legendPage(DatabaseExecutor db, String? legendId) async {
    if (legendId == null) return null;
    final rows = await db.query('legends', columns: ['page_id'], where: 'id = ?', whereArgs: [legendId]);
    return rows.isEmpty ? null : rows.first['page_id'] as String;
  }

  /// The number of the change's element as the phone knows it (null for a creation).
  Future<int?> _baseOf(DatabaseExecutor db, String kind, Map<String, dynamic> d) async {
    Future<int> col(String table, String column, String where, List<Object?> args) async {
      final rows = await db.query(table, columns: [column], where: where, whereArgs: args);
      return rows.isEmpty ? 0 : (rows.first[column] as int);
    }

    switch (kind) {
      case 'page.create':
      case 'legend.create':
        return null;
      case 'cell.set':
      case 'cell.clear':
        // A day the phone never saw (no row, not even a trace) has no number:
        // the server then sees no conflict while it is still empty (I2).
        final rows = await db.query('cells', columns: ['edit_rev'],
            where: 'page_id = ? AND year = ? AND month = ? AND day = ?', whereArgs: [d['pageId'], d['year'], d['month'], d['day']]);
        return rows.isEmpty ? null : rows.first['edit_rev'] as int;
      case 'page.update':
      case 'page.settings':
        return col('pages', 'edit_rev', 'id = ?', [d['id']]);
      case 'page.delete':
        return col('pages', 'content_rev', 'id = ?', [d['id']]);
      case 'pages.reorder':
        return int.tryParse(await _metaOf(db, 'pages_order_rev') ?? '') ?? 0;
      case 'pages.keep':
        return int.tryParse(await _metaOf(db, 'keep_free_rev') ?? '') ?? 0;
      case 'legend.update':
      case 'legend.settings':
        return col('legends', 'edit_rev', 'id = ?', [d['id']]);
      case 'legend.delete':
        // It takes the legend's days: compared with its tracker's content,
        // as a tracker's deletion is (H21) — which every change of the legend moves too.
        return col('pages', 'content_rev', 'id = ?', [await _legendPage(db, d['id'] as String?)]);
      case 'legends.reorder':
        return col('pages', 'legends_order_rev', 'id = ?', [d['pageId']]);
      case 'setting.set':
        return col('settings', 'rev', 'key = ?', [d['key']]);
    }
    throw ArgumentError('Unknown change: $kind');
  }

  /// What a change does to the copy, as the server will do it.
  Future<void> _applyLocal(Transaction txn, String kind, Map<String, dynamic> d, {String? id}) async {
    final now = DateTime.now();
    switch (kind) {
      case 'cell.set':
        await txn.rawInsert(
          'INSERT INTO cells (page_id, year, month, day, color, comment, updated_at) VALUES (?, ?, ?, ?, ?, ?, ?) '
          'ON CONFLICT (page_id, year, month, day) DO UPDATE SET color = excluded.color, comment = excluded.comment, updated_at = excluded.updated_at',
          [_req<String>(d, 'pageId'), _req<int>(d, 'year'), _req<int>(d, 'month'), _req<int>(d, 'day'), _req<String>(d, 'color'), d['comment'], now.millisecondsSinceEpoch],
        );
      case 'cell.clear':
        await txn.update('cells', {'color': null, 'comment': null, 'updated_at': now.millisecondsSinceEpoch},
            where: 'page_id = ? AND year = ? AND month = ? AND day = ?', whereArgs: [d['pageId'], d['year'], d['month'], d['day']]);
      case 'page.create':
        final position = Sqflite.firstIntValue(await txn.rawQuery('SELECT COALESCE(MAX(position), -1) + 1 FROM pages')) ?? 0;
        await txn.insert('pages', {
          'id': _req<String>(d, 'id'), 'title': _req<String>(d, 'title'), 'position': position,
          'palette': d['palette'] == null ? null : jsonEncode(d['palette']),
          'keep_free': 0, 'year': now.year, 'created_at': now.toUtc().toIso8601String(),
          ..._pageSettingsRow(d),
          // A Cycle's consent (open points): the date it holds, else this moment's.
          if (d['healthConsent'] == true) 'health_consent_at': (d['healthConsentAt'] as String?) ?? now.toUtc().toIso8601String(),
        });
        final legends = (d['legends'] as List?) ?? const [];
        for (var i = 0; i < legends.length; i++) {
          final l = (legends[i] as Map).cast<String, dynamic>();
          await txn.insert('legends', {
            'id': _req<String>(l, 'id'), 'page_id': d['id'], 'color': _req<String>(l, 'color'), 'label': _req<String>(l, 'label'),
            'position': i, 'created_at': now.toUtc().toIso8601String(),
            ..._legendSettingsRow(l),
          });
        }
      case 'page.update':
        await txn.update('pages', {
          if (d.containsKey('title')) 'title': _req<String>(d, 'title'),
          if (d.containsKey('palette')) 'palette': d['palette'] == null ? null : jsonEncode(d['palette']),
        }, where: 'id = ?', whereArgs: [_req<String>(d, 'id')]);
      case 'page.settings':
        final row = _pageSettingsRow(d);
        if (d['fillConfirmed'] == true) {
          final was = await txn.query('pages', columns: ['fill_confirmed_at'], where: 'id = ?', whereArgs: [_req<String>(d, 'id')]);
          if (was.isNotEmpty && was.first['fill_confirmed_at'] == null) row['fill_confirmed_at'] = now.toUtc().toIso8601String();
        }
        if (row.isNotEmpty) await txn.update('pages', row, where: 'id = ?', whereArgs: [_req<String>(d, 'id')]);
      case 'legend.settings':
        final row = _legendSettingsRow(d);
        if (row.isNotEmpty) await txn.update('legends', row, where: 'id = ?', whereArgs: [_req<String>(d, 'id')]);
      case 'page.delete':
        final id = _req<String>(d, 'id');
        await txn.delete('pending_delete', where: 'page_id = ?', whereArgs: [id]);
        await txn.delete('pages', where: 'id = ?', whereArgs: [id]);
        await txn.delete('legends', where: 'page_id = ?', whereArgs: [id]);
        await txn.delete('cells', where: 'page_id = ?', whereArgs: [id]);
      case 'pages.reorder':
        final existing = [for (final r in await txn.query('pages', columns: ['id'], orderBy: 'position, created_at')) r['id'] as String];
        final order = mergeOrder(_req<List>(d, 'ids').cast<String>(), existing);
        for (var i = 0; i < order.length; i++) {
          await txn.update('pages', {'position': i}, where: 'id = ?', whereArgs: [order[i]]);
        }
      case 'pages.keep':
        final ids = _req<List>(d, 'ids').cast<String>();
        await txn.update('pages', {'keep_free': 0});
        for (final id in ids) {
          await txn.update('pages', {'keep_free': 1}, where: 'id = ?', whereArgs: [id]);
        }
      case 'legend.create':
        final pageId = _req<String>(d, 'pageId');
        final position = Sqflite.firstIntValue(await txn.rawQuery('SELECT COALESCE(MAX(position), -1) + 1 FROM legends WHERE page_id = ?', [pageId])) ?? 0;
        await txn.insert('legends', {
          'id': _req<String>(d, 'id'), 'page_id': pageId, 'color': _req<String>(d, 'color'), 'label': _req<String>(d, 'label'),
          'position': position, 'created_at': now.toUtc().toIso8601String(),
        });
      case 'legend.update':
        final id = _req<String>(d, 'id');
        final rows = await txn.query('legends', where: 'id = ?', whereArgs: [id]);
        if (rows.isEmpty) return;
        final old = rows.first;
        if (d['color'] is String && d['color'] != old['color'] && !await _shared(txn, old['page_id'] as String, old['color'] as String, id)) {
          // The legend's days take the new colour (as the server does it),
          // and so do the queued days in its old colour: merged with an
          // earlier recolour, this change may leave before them (I5). A
          // colour another legend shares keeps its days: they are that one's
          // too (chantier 5).
          await _recolorWaiting(txn, old['page_id'] as String, old['color'] as String, d['color'] as String);
        }
        await txn.update('legends', {
          if (d.containsKey('label')) 'label': _req<String>(d, 'label'),
          if (d.containsKey('color')) 'color': _req<String>(d, 'color'),
        }, where: 'id = ?', whereArgs: [id]);
      case 'legend.delete':
        final legendId = _req<String>(d, 'id');
        final rows = await txn.query('legends', columns: ['page_id', 'color'], where: 'id = ?', whereArgs: [legendId]);
        await txn.delete('legends', where: 'id = ?', whereArgs: [legendId]);
        await _forgetSubject(txn, legendId);
        // Its days go with it (« … et tous les points associés ? »), as the
        // server does it; a colour another legend has keeps them, they are
        // that one's too. Marked with the deletion: they take its number
        // once it is applied.
        if (rows.isEmpty) return;
        final pageId = rows.first['page_id'] as String, color = rows.first['color'] as String;
        final shared = await txn.query('legends', columns: ['id'], where: 'page_id = ? AND upper(color) = upper(?)', whereArgs: [pageId, color], limit: 1);
        if (shared.isEmpty) {
          await txn.update('cells', {'color': null, 'comment': null, 'updated_at': now.millisecondsSinceEpoch, 'cleared_by': id},
              where: 'page_id = ? AND upper(color) = upper(?)', whereArgs: [pageId, color]);
        }
      case 'legends.reorder':
        final pageId = _req<String>(d, 'pageId');
        final existing = [
          for (final r in await txn.query('legends', columns: ['id'], where: 'page_id = ?', whereArgs: [pageId], orderBy: 'position')) r['id'] as String,
        ];
        final order = mergeOrder(_req<List>(d, 'ids').cast<String>(), existing);
        for (var i = 0; i < order.length; i++) {
          await txn.update('legends', {'position': i}, where: 'id = ?', whereArgs: [order[i]]);
        }
      case 'setting.set':
        await txn.rawInsert(
          'INSERT INTO settings (key, value) VALUES (?, ?) ON CONFLICT (key) DO UPDATE SET value = excluded.value',
          [_req<String>(d, 'key'), jsonEncode(d['value'])],
        );
      default:
        throw ArgumentError('Unknown change: $kind');
    }
  }

  // ---------------------------------------------------------------------------
  // The queue
  // ---------------------------------------------------------------------------

  Future<List<Mutation>> pending({int limit = 100}) async =>
      [for (final r in await _db.query('queue', orderBy: 'seq', limit: limit)) _mutation(r)];

  Future<int> pendingCount() async => Sqflite.firstIntValue(await _db.rawQuery('SELECT COUNT(*) FROM queue')) ?? 0;

  /// Takes out of the queue what it holds for the trackers [pageIds]: they
  /// were sent whole another way (an absorbed account's tracker brought
  /// back, lot 3) — except the elements in [keep] (a day the server did not
  /// keep then: its change leaves as queued, and is told).
  Future<void> dropQueuedIn(Iterable<String> pageIds, {Set<String> keep = const {}}) async {
    final ids = pageIds.toList();
    if (ids.isEmpty) return;
    final rows = await _db.query('queue', columns: ['id', 'element'], where: 'page_id IN (${List.filled(ids.length, '?').join(', ')})', whereArgs: ids);
    final batch = _db.batch();
    for (final r in rows) {
      if (!keep.contains(r['element'])) batch.delete('queue', where: 'id = ?', whereArgs: [r['id']]);
    }
    await batch.commit(noResult: true);
  }

  /// How a day is named in the queue: `cell:<tracker>:yyyy-mm-dd`.
  static String dayElement(String pageId, int year, int month, int day) => 'cell:$pageId:$year-${_two(month)}-${_two(day)}';

  Future<void> markSent(Iterable<String> ids) async {
    final batch = _db.batch();
    for (final id in ids) {
      batch.update('queue', {'sent': 1}, where: 'id = ?', whereArgs: [id]);
    }
    await batch.commit(noResult: true);
  }

  /// A send failed, or the server cannot be reached: every change waiting
  /// is now judged by the offline rule.
  Future<void> markWaited() => _db.update('queue', {'waited': 1});

  static Mutation _mutation(Map<String, Object?> r) => Mutation(
        id: r['id'] as String,
        kind: r['kind'] as String,
        element: r['element'] as String,
        base: r['base'] as int?,
        data: (jsonDecode(r['data'] as String) as Map).cast<String, dynamic>(),
        waited: r['waited'] == 1,
        sent: r['sent'] == 1,
        page: r['page_id'] as String?,
        quiet: r['quiet'] == 1,
      );

  /// Takes the server's answers out of the queue. An applied change makes
  /// the next ones of its element (and a deletion of its tracker) start from
  /// the number it left: the phone's own changes never count as made
  /// elsewhere (H28). A change set aside is returned for the message, takes
  /// with it what was queued in a tracker deleted elsewhere (H20), and asks
  /// for the full copy back (the server's version of what it touched).
  Future<List<SyncOutcome>> settle(List<MutationResult> results) {
    return _db.transaction((txn) async {
      final outcomes = <SyncOutcome>[];
      for (final r in results) {
        final rows = await txn.query('queue', where: 'id = ?', whereArgs: [r.id]);
        if (rows.isEmpty) continue;
        final row = rows.first;
        final m = _mutation(row);
        final seq = row['seq'] as int;
        final pageId = row['page_id'] as String?;
        await txn.delete('queue', where: 'seq = ?', whereArgs: [seq]);

        if (r.status == 'applied') {
          final element = r.revs['element'];
          final content = r.revs['content'];
          if (element != null) {
            await txn.update('queue', {'base': element}, where: 'element = ? AND seq > ?', whereArgs: [m.element, seq]);
            await _setNumber(txn, m, element);
            // The legends a tracker was created with take its number too (C1).
            if (m.kind == 'page.create') {
              for (final l in (m.data['legends'] as List?) ?? const []) {
                final legendId = (l as Map)['id'] as String;
                await txn.update('legends', {'edit_rev': element, 'rev': element}, where: 'id = ?', whereArgs: [legendId]);
                await txn.update('queue', {'base': element}, where: 'element = ? AND seq > ?', whereArgs: ['legend:$legendId', seq]);
              }
            }
          }
          if (m.kind == 'legend.delete') {
            // The days it emptied take its number (the server traced them
            // under it), and so do the changes queued for them (H28).
            final emptied = await txn.query('cells', columns: ['page_id', 'year', 'month', 'day'], where: 'cleared_by = ?', whereArgs: [m.id]);
            for (final c in emptied) {
              final day = 'cell:${c['page_id']}:${c['year']}-${_two(c['month'] as int)}-${_two(c['day'] as int)}';
              if (element != null && element > 0) await txn.update('queue', {'base': element}, where: 'element = ? AND seq > ?', whereArgs: [day, seq]);
            }
            await txn.update('cells', {if (element != null && element > 0) ...{'edit_rev': element, 'rev': element}, 'cleared_by': null},
                where: 'cleared_by = ?', whereArgs: [m.id]);
          }
          if (content != null && pageId != null) {
            await txn.update('queue', {'base': content}, where: "kind IN ('page.delete', 'legend.delete') AND page_id = ? AND seq > ?", whereArgs: [pageId, seq]);
            await txn.update('pages', {'content_rev': content}, where: 'id = ?', whereArgs: [pageId]);
          }
          continue;
        }

        final title = row['page_title'] as String? ?? await _titleOf(txn, pageId);
        outcomes.add(SyncOutcome(
          kind: m.kind, data: m.data, status: r.status, current: r.current, reason: r.reason,
          pageTitle: title, legendLabel: row['legend_label'] as String?,
        ));
        // Set aside or refused, the phone had it and the server does not:
        // the full copy comes back and puts the phone right (H12, H17).
        await _setMeta(txn, 'needs_full', '1');
        if (m.kind == 'legend.delete') await txn.update('cells', {'cleared_by': null}, where: 'cleared_by = ?', whereArgs: [m.id]);
        if (r.status == 'rejected') {
          // A tracker refused takes its queued changes with it, under the
          // same reason: they are not "deleted elsewhere" (minor 2).
          if (m.kind == 'page.create' && pageId != null) {
            final dependents = await txn.query('queue', where: 'page_id = ? AND seq > ?', whereArgs: [pageId, seq], orderBy: 'seq');
            for (final d in dependents) {
              final dm = _mutation(d);
              outcomes.add(SyncOutcome(kind: dm.kind, data: dm.data, status: 'rejected', reason: r.reason, pageTitle: title, legendLabel: d['legend_label'] as String?));
            }
            await txn.delete('queue', where: 'page_id = ? AND seq > ?', whereArgs: [pageId, seq]);
          }
          continue;
        }
        // A tracker gone elsewhere: everything queued inside it goes too.
        final trackerGone = r.status == 'deleted' && pageId != null && !const {'legend.update', 'legend.settings', 'legend.delete'}.contains(m.kind);
        if (trackerGone) {
          final dependents = await txn.query('queue', where: 'page_id = ? AND seq > ?', whereArgs: [pageId, seq], orderBy: 'seq');
          for (final d in dependents) {
            final dm = _mutation(d);
            outcomes.add(SyncOutcome(kind: dm.kind, data: dm.data, status: 'deleted', pageTitle: title, legendLabel: d['legend_label'] as String?));
          }
          await txn.delete('queue', where: 'page_id = ? AND seq > ?', whereArgs: [pageId, seq]);
        }
      }
      // Kept to tell in the same step as they leave the queue: an app killed
      // right after loses nothing it has to say (I4).
      for (final o in outcomes) {
        await txn.insert('outcomes', {'json': jsonEncode(o.toJson())});
      }
      return outcomes;
    });
  }

  /// A legend recoloured elsewhere (H29): the days waiting on the phone take
  /// the new colour, and so do the changes queued for them, which then leave
  /// in it — a recolour is one element, never a change of each day. (The
  /// other days come recoloured from the server.)
  Future<void> _recolorWaiting(Transaction txn, String pageId, String from, String to) async {
    await txn.update('cells', {'color': to}, where: 'page_id = ? AND color = ?', whereArgs: [pageId, from]);
    // Sent ones too: an answer lost means the server may never have had it.
    for (final q in await txn.query('queue', where: "page_id = ? AND kind = 'cell.set'", whereArgs: [pageId])) {
      final data = (jsonDecode(q['data'] as String) as Map).cast<String, dynamic>();
      if (data['color'] != from) continue;
      await txn.update('queue', {'data': jsonEncode({...data, 'color': to})}, where: 'seq = ?', whereArgs: [q['seq']]);
    }
  }

  /// Whether a legend of [pageId] before [legendId] (by position, then id)
  /// has [color], case aside: two identical colours made before the editor
  /// forbade them. The days count as that first one's: recolouring a later
  /// one leaves them, recolouring the first carries them (final review, M4).
  Future<bool> _shared(Transaction txn, String pageId, String color, String legendId) async {
    final mine = await txn.query('legends', columns: ['position'], where: 'id = ?', whereArgs: [legendId]);
    if (mine.isEmpty) return false;
    final position = mine.first['position'] as int;
    return (await txn.query('legends',
            columns: ['id'],
            where: 'page_id = ? AND id != ? AND upper(color) = upper(?) AND (position < ? OR (position = ? AND id < ?))',
            whereArgs: [pageId, legendId, color, position, position, legendId],
            limit: 1))
        .isNotEmpty;
  }

  /// Whether changes that waited (made or kept offline) are still queued.
  Future<bool> hasWaited() async =>
      (await _db.query('queue', columns: ['seq'], where: 'waited = 1', limit: 1)).isNotEmpty;

  Future<String?> _titleOf(DatabaseExecutor db, String? pageId) async {
    if (pageId == null) return null;
    final rows = await db.query('pages', columns: ['title'], where: 'id = ?', whereArgs: [pageId]);
    return rows.isEmpty ? null : rows.first['title'] as String;
  }

  Future<String?> _labelOf(DatabaseExecutor db, String? legendId) async {
    if (legendId == null) return null;
    final rows = await db.query('legends', columns: ['label'], where: 'id = ?', whereArgs: [legendId]);
    return rows.isEmpty ? null : rows.first['label'] as String;
  }

  /// The number an applied change left on its element, on the phone.
  Future<void> _setNumber(Transaction txn, Mutation m, int rev) async {
    final d = m.data;
    switch (m.kind) {
      case 'cell.set':
      case 'cell.clear':
        await txn.update('cells', {'edit_rev': rev, 'rev': rev},
            where: 'page_id = ? AND year = ? AND month = ? AND day = ?', whereArgs: [d['pageId'], d['year'], d['month'], d['day']]);
      case 'page.create':
      case 'page.update':
      case 'page.settings':
        await txn.update('pages', {'edit_rev': rev, 'rev': rev}, where: 'id = ?', whereArgs: [d['id']]);
      case 'legend.create':
      case 'legend.update':
      case 'legend.settings':
        await txn.update('legends', {'edit_rev': rev, 'rev': rev}, where: 'id = ?', whereArgs: [d['id']]);
      case 'pages.reorder':
        await _setMeta(txn, 'pages_order_rev', '$rev');
      case 'pages.keep':
        await _setMeta(txn, 'keep_free_rev', '$rev');
      case 'legends.reorder':
        await txn.update('pages', {'legends_order_rev': rev}, where: 'id = ?', whereArgs: [d['pageId']]);
      case 'setting.set':
        await txn.update('settings', {'rev': rev}, where: 'key = ?', whereArgs: [d['key']]);
    }
  }

  // ---------------------------------------------------------------------------
  // What the server sends
  // ---------------------------------------------------------------------------

  /// Updates the copy with what changed on the server (or with the full
  /// copy), except the elements that have a change waiting.
  ///
  /// True when it brought something: the screens reload only then. What
  /// it could not keep of the queue is then in [takePulledOutcomes].
  Future<bool> applyServer(SyncDelta d) async {
    final told = <SyncOutcome>[];
    final brought = await _db.transaction((txn) async {
      final news = d.full || d.pages.isNotEmpty || d.legends.isNotEmpty || d.cells.isNotEmpty || d.deletions.isNotEmpty ||
          d.pagesOrder != null || d.keepFree != null || d.legendsOrder.isNotEmpty || d.settings.isNotEmpty ||
          await _metaOf(txn, 'premium') != (d.premium ? '1' : '0') || await _metaOf(txn, 'vip') != (d.vip ? '1' : '0');
      final queued = await txn.query('queue', columns: ['kind', 'element', 'page_id']);
      final waiting = {for (final q in queued) q['element'] as String};
      final deleting = {for (final q in queued) if (q['kind'] == 'page.delete') q['page_id'] as String?};
      final creatingPages = {for (final q in queued) if (q['kind'] == 'page.create') q['page_id'] as String?};
      final creatingLegends = {
        for (final q in queued) if (q['kind'] == 'legend.create') (q['element'] as String).substring('legend:'.length),
      };
      // A legend deleted elsewhere first: the days waiting in its colour are
      // dropped and told, and their traces then clear them like any other day.
      for (final t in d.deletions) {
        if (t['kind'] == 'legend' && !waiting.contains('legend:${t['key']}')) await _legendGoneElsewhere(txn, t['key'] as String, waiting, told);
      }

      if (d.full && await _metaOf(txn, 'rejoining') == '1') {
        await _queueWhatTheAccountLacks(txn, d, waiting: waiting, creatingPages: creatingPages, creatingLegends: creatingLegends, deleting: deleting);
        await _setMeta(txn, 'rejoining', '0');
      }
      if (d.full) {
        // What the server does not have is gone — unless it is being created here.
        final serverPages = {for (final p in d.pages) p['id'] as String};
        for (final r in await txn.query('pages', columns: ['id'])) {
          final id = r['id'] as String;
          if (!serverPages.contains(id) && !creatingPages.contains(id)) await _dropPage(txn, id);
        }
        final serverLegends = {for (final l in d.legends) l['id'] as String};
        for (final r in await txn.query('legends', columns: ['id', 'page_id'])) {
          final id = r['id'] as String;
          // A tracker still being created keeps the legends it was created with.
          final ofCreated = creatingPages.contains(r['page_id']);
          if (!serverLegends.contains(id) && !creatingLegends.contains(id) && !ofCreated && !waiting.contains('legend:$id')) {
            await _legendGoneElsewhere(txn, id, waiting, told);
          }
        }
        final serverCells = {
          for (final e in d.cells.entries)
            for (final c in e.value) 'cell:${e.key}:${c[0]}-${_two(c[1] as int)}-${_two(c[2] as int)}',
        };
        for (final r in await txn.query('cells', columns: ['page_id', 'year', 'month', 'day'])) {
          final key = 'cell:${r['page_id']}:${r['year']}-${_two(r['month'] as int)}-${_two(r['day'] as int)}';
          if (!serverCells.contains(key) && !waiting.contains(key) && !creatingPages.contains(r['page_id'])) {
            await txn.delete('cells', where: 'page_id = ? AND year = ? AND month = ? AND day = ?', whereArgs: [r['page_id'], r['year'], r['month'], r['day']]);
          }
        }
      }

      final pagesOrderWaiting = waiting.contains('pages-order');
      for (final p in d.pages) {
        final id = p['id'] as String;
        if (deleting.contains(id)) continue;
        final mine = waiting.contains('page:$id');
        final existing = await txn.query('pages', columns: ['id'], where: 'id = ?', whereArgs: [id]);
        final row = <String, Object?>{
          if (!mine) 'title': p['title'],
          if (!mine) 'palette': p['palette'] == null ? null : jsonEncode(p['palette']),
          if (!pagesOrderWaiting || existing.isEmpty) 'position': p['position'],
          if (!waiting.contains('pages-keep')) 'keep_free': p['keepFree'] == true ? 1 : 0,
          'rev': p['rev'], 'content_rev': p['contentRev'], 'legends_order_rev': p['legendsOrderRev'],
          if (!mine) 'edit_rev': p['editRev'],
          if (!mine) ..._pageSettingsRow(p, fillConfirmedAt: true),
          // The consent's date the server keeps, a change waiting or not; never forgotten by a row that says nothing.
          if (p['healthConsentAt'] != null) 'health_consent_at': p['healthConsentAt'],
        };
        if (existing.isEmpty) {
          await txn.insert('pages', {
            ...row, 'id': id, 'title': p['title'], 'year': DateTime.now().year, 'created_at': '${p['createdAt'] ?? ''}',
            'position': p['position'], 'keep_free': p['keepFree'] == true ? 1 : 0, 'edit_rev': p['editRev'],
          });
        } else {
          await txn.update('pages', row, where: 'id = ?', whereArgs: [id]);
        }
      }

      for (final l in d.legends) {
        final id = l['id'] as String;
        final pageId = l['pageId'] as String;
        if (deleting.contains(pageId) || waiting.contains('legend:$id')) continue;
        final orderWaiting = waiting.contains('legends-order:$pageId');
        final existing = await txn.query('legends', columns: ['id', 'color'], where: 'id = ?', whereArgs: [id]);
        final before = existing.isEmpty ? null : existing.first['color'] as String?;
        final after = l['color'] as String?;
        if (before != null && after != null && before != after && !await _shared(txn, pageId, before, id)) await _recolorWaiting(txn, pageId, before, after);
        final row = <String, Object?>{
          'page_id': pageId, 'color': l['color'], 'label': l['label'], 'rev': l['rev'], 'edit_rev': l['editRev'],
          if (!orderWaiting || existing.isEmpty) 'position': l['position'],
          ..._legendSettingsRow(l),
        };
        if (existing.isEmpty) {
          await txn.insert('legends', {...row, 'id': id, 'created_at': ''});
        } else {
          await txn.update('legends', row, where: 'id = ?', whereArgs: [id]);
        }
      }

      for (final e in d.cells.entries) {
        if (deleting.contains(e.key)) continue;
        for (final c in e.value) {
          final key = 'cell:${e.key}:${c[0]}-${_two(c[1] as int)}-${_two(c[2] as int)}';
          if (waiting.contains(key)) continue;
          await txn.rawInsert(
            'INSERT INTO cells (page_id, year, month, day, color, comment, rev, edit_rev, updated_at) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?) '
            'ON CONFLICT (page_id, year, month, day) DO UPDATE SET color = excluded.color, comment = excluded.comment, '
            'rev = excluded.rev, edit_rev = excluded.edit_rev, updated_at = excluded.updated_at, cleared_by = NULL',
            [e.key, c[0], c[1], c[2], c[3], c[4], c[5], c[6], c.length > 7 ? c[7] : 0],
          );
        }
      }

      for (final t in d.deletions) {
        final key = t['key'] as String;
        final rev = (t['rev'] as num).toInt();
        switch (t['kind']) {
          case 'page':
            if (!creatingPages.contains(key)) await _dropPage(txn, key);
          case 'legend':
            if (!waiting.contains('legend:$key')) {
              await txn.delete('legends', where: 'id = ?', whereArgs: [key]);
              await _forgetSubject(txn, key);
            }
          case 'cell':
            if (waiting.contains('cell:$key')) continue;
            final pageId = t['pageId'] as String;
            final date = key.substring(pageId.length + 1).split('-').map(int.parse).toList();
            // Only a trace newer than the day the phone has clears it: a day
            // cleared then coloured again comes with both, the row newer.
            await txn.rawInsert(
              'INSERT INTO cells (page_id, year, month, day, color, comment, rev, edit_rev) VALUES (?, ?, ?, ?, NULL, NULL, ?, ?) '
              'ON CONFLICT (page_id, year, month, day) DO UPDATE SET color = NULL, comment = NULL, rev = excluded.rev, edit_rev = excluded.edit_rev, '
              'cleared_by = NULL WHERE cells.rev < excluded.rev',
              [pageId, date[0], date[1], date[2], rev, rev],
            );
        }
      }

      final order = d.pagesOrder;
      if (order != null && !pagesOrderWaiting) {
        final ids = (order['ids'] as List).cast<String>();
        for (var i = 0; i < ids.length; i++) {
          await txn.update('pages', {'position': i}, where: 'id = ?', whereArgs: [ids[i]]);
        }
        await _setMeta(txn, 'pages_order_rev', '${order['rev']}');
      }
      final keep = d.keepFree;
      if (keep != null && !waiting.contains('pages-keep')) {
        await txn.update('pages', {'keep_free': 0});
        for (final id in (keep['ids'] as List).cast<String>()) {
          await txn.update('pages', {'keep_free': 1}, where: 'id = ?', whereArgs: [id]);
        }
        await _setMeta(txn, 'keep_free_rev', '${keep['rev']}');
      }
      for (final e in d.legendsOrder.entries) {
        if (waiting.contains('legends-order:${e.key}')) continue;
        final ids = (e.value['ids'] as List).cast<String>();
        for (var i = 0; i < ids.length; i++) {
          await txn.update('legends', {'position': i}, where: 'id = ?', whereArgs: [ids[i]]);
        }
        await txn.update('pages', {'legends_order_rev': e.value['rev']}, where: 'id = ?', whereArgs: [e.key]);
      }
      for (final e in d.settings.entries) {
        if (waiting.contains('setting:${e.key}')) continue;
        await txn.rawInsert(
          'INSERT INTO settings (key, value, rev) VALUES (?, ?, ?) ON CONFLICT (key) DO UPDATE SET value = excluded.value, rev = excluded.rev',
          [e.key, jsonEncode(e.value['value']), e.value['rev']],
        );
      }

      await _setMeta(txn, 'last_rev', '${d.rev}');
      await _setMeta(txn, 'last_sync_at', '${DateTime.now().millisecondsSinceEpoch}');
      await _setMeta(txn, 'premium', d.premium ? '1' : '0');
      await _setMeta(txn, 'vip', d.vip ? '1' : '0');
      if (d.full) {
        await _setMeta(txn, 'full_copy', '1');
        await _setMeta(txn, 'needs_full', '0');
      }
      return news;
    });
    _pulled.addAll(told);
    return brought || told.isNotEmpty;
  }

  final _pulled = <SyncOutcome>[];

  /// The changes a read of the server took off the queue (a colour deleted
  /// elsewhere), to tell like the server's answers: taken, they are
  /// forgotten here; stored already, they survive the app closing (I4).
  List<SyncOutcome> takePulledOutcomes() {
    final taken = List<SyncOutcome>.of(_pulled);
    _pulled.clear();
    return taken;
  }

  /// A legend deleted elsewhere (its trace, or missing from the full copy):
  /// gone here too. The days coloured in it while offline are not sent — a
  /// dot no legend explains — but told (« color_gone ») and emptied, unless
  /// another legend of the tracker has its colour; their keys leave
  /// [waiting], so that the server's traces of them apply (review of the
  /// simulator pass).
  Future<void> _legendGoneElsewhere(Transaction txn, String id, Set<String> waiting, List<SyncOutcome> told) async {
    final rows = await txn.query('legends', columns: ['page_id', 'color', 'label'], where: 'id = ?', whereArgs: [id]);
    await txn.delete('legends', where: 'id = ?', whereArgs: [id]);
    await _forgetSubject(txn, id);
    if (rows.isEmpty) return;
    final pageId = rows.first['page_id'] as String, color = rows.first['color'] as String;
    final shared = await txn.query('legends', columns: ['id'], where: 'page_id = ? AND upper(color) = upper(?)', whereArgs: [pageId, color], limit: 1);
    if (shared.isNotEmpty) return;
    final title = await _titleOf(txn, pageId);
    for (final q in await txn.query('queue', where: "kind = 'cell.set' AND sent = 0 AND page_id = ?", whereArgs: [pageId], orderBy: 'seq')) {
      final m = _mutation(q);
      if ((m.data['color'] as String?)?.toUpperCase() != color.toUpperCase()) continue;
      await txn.delete('queue', where: 'seq = ?', whereArgs: [q['seq']]);
      final o = SyncOutcome(
        kind: m.kind, data: m.data, status: 'rejected', reason: 'color_gone',
        pageTitle: q['page_title'] as String? ?? title, legendLabel: rows.first['label'] as String?,
      );
      told.add(o);
      await txn.insert('outcomes', {'json': jsonEncode(o.toJson())});
      final still = await txn.query('queue', columns: ['seq'], where: 'element = ?', whereArgs: [m.element], limit: 1);
      if (still.isEmpty) waiting.remove(m.element);
    }
    await txn.update('cells', {'color': null, 'comment': null}, where: 'page_id = ? AND upper(color) = upper(?)', whereArgs: [pageId, color]);
  }

  Future<void> _dropPage(Transaction txn, String id) async {
    await txn.delete('pages', where: 'id = ?', whereArgs: [id]);
    await txn.delete('legends', where: 'page_id = ?', whereArgs: [id]);
    await txn.delete('cells', where: 'page_id = ?', whereArgs: [id]);
  }

  // ---------------------------------------------------------------------------
  // The message of what was not kept (shown once, even after a restart)
  // ---------------------------------------------------------------------------


  /// What was not kept and not told yet (kept across a restart).
  Future<List<SyncOutcome>> storedOutcomes() async => [
        for (final r in await _db.query('outcomes', orderBy: 'seq'))
          SyncOutcome.fromJson((jsonDecode(r['json'] as String) as Map).cast<String, dynamic>()),
      ];

  /// Told: forget it.
  Future<void> clearOutcomes() => _db.delete('outcomes');

  // ---------------------------------------------------------------------------

  static Future<String?> _metaOf(DatabaseExecutor db, String key) async {
    final rows = await db.query('meta', columns: ['value'], where: 'key = ?', whereArgs: [key]);
    return rows.isEmpty ? null : rows.first['value'] as String;
  }

  /// The creation of tracker row [p] as this copy holds it: its colours, its
  /// settings and a Cycle's consent (a tracker sent again, one brought back).
  static Future<Map<String, dynamic>> _creationData(DatabaseExecutor db, Map<String, Object?> p) async {
    final legends = await db.query('legends', where: 'page_id = ?', whereArgs: [p['id']], orderBy: 'position');
    return {
      'id': p['id'],
      'title': p['title'],
      if (p['palette'] != null) 'palette': jsonDecode(p['palette'] as String),
      'legends': [for (final l in legends) {'id': l['id'], 'color': l['color'], 'label': l['label'], ..._legendSettingsOf(l)}],
      ..._pageSettingsOf(p),
    };
  }

  /// The creation of tracker [pageId] as this copy holds it, and whether its
  /// filling was confirmed — which a creation cannot carry: an absorbed
  /// account's tracker brought back keeps what it was made with (H25; open
  /// points, choices review I2). Null when the copy has no such tracker.
  Future<({Map<String, dynamic> data, bool fillConfirmed})?> creationOf(String pageId) async {
    final rows = await _db.query('pages', where: 'id = ?', whereArgs: [pageId]);
    if (rows.isEmpty) return null;
    return (data: await _creationData(_db, rows.single), fillConfirmed: rows.single['fill_confirmed_at'] != null);
  }

  static Future<void> _setMeta(DatabaseExecutor db, String key, String value) =>
      db.rawInsert('INSERT INTO meta (key, value) VALUES (?, ?) ON CONFLICT (key) DO UPDATE SET value = excluded.value', [key, value]);

  /// A tracker's settings as sent (a copy, a creation queued again): only
  /// those set — never asked, nothing is said, and the server keeps its
  /// defaults.
  static Map<String, dynamic> _pageSettingsOf(Map<String, Object?> r) => {
        if (r['cadence'] != null) 'cadence': r['cadence'],
        if (r['scale'] != null) 'scale': r['scale'] == 1,
        if (r['reminder'] != null && r['reminder'] != 'evening') 'reminder': r['reminder'],
        if (r['template'] != null && r['template_form'] != null) ...{'template': r['template'], 'templateForm': r['template_form']},
        if (r['estimate'] == 1) 'estimate': true,
        if (r['rhythm_legend_id'] != null) 'rhythmLegendId': r['rhythm_legend_id'],
        // A Cycle's consent goes wherever the tracker goes, with its date (open points).
        if (r['health_consent_at'] != null) ...{'healthConsent': true, 'healthConsentAt': r['health_consent_at']},
      };

  /// A colour's settings as sent: only those that are not the defaults.
  static Map<String, dynamic> _legendSettingsOf(Map<String, Object?> r) => {
        if (r['in_scale'] == 0) 'inScale': false,
        if (r['nothing_color'] == 1) 'nothing': true,
        if (r['template_slot'] != null) 'templateSlot': r['template_slot'],
      };

  /// The columns of a tracker's settings named in [d] (a change, or the
  /// server's row): a key absent leaves its column as it is. The date of the
  /// confirmation only from the server ([fillConfirmedAt]); a change says
  /// `fillConfirmed` instead.
  static Map<String, Object?> _pageSettingsRow(Map<String, dynamic> d, {bool fillConfirmedAt = false}) => {
        if (d.containsKey('cadence')) 'cadence': d['cadence'],
        if (d.containsKey('scale')) 'scale': d['scale'] == null ? null : (d['scale'] == true ? 1 : 0),
        if (d['reminder'] is String) 'reminder': d['reminder'],
        if (d.containsKey('template')) 'template': d['template'],
        if (d.containsKey('templateForm')) 'template_form': d['templateForm'],
        if (d['estimate'] is bool) 'estimate': d['estimate'] == true ? 1 : 0,
        if (fillConfirmedAt && d.containsKey('fillConfirmedAt')) 'fill_confirmed_at': d['fillConfirmedAt'],
        if (d.containsKey('rhythmLegendId')) 'rhythm_legend_id': d['rhythmLegendId'],
      };

  /// A legend gone: the rhythm whose subject it was goes back to its default
  /// (the server does the same).
  static Future<void> _forgetSubject(Transaction txn, String legendId) =>
      txn.update('pages', {'rhythm_legend_id': null}, where: 'rhythm_legend_id = ?', whereArgs: [legendId]);

  /// The columns of a colour's settings named in [d].
  static Map<String, Object?> _legendSettingsRow(Map<String, dynamic> d) => {
        if (d['inScale'] is bool) 'in_scale': d['inScale'] == true ? 1 : 0,
        if (d['nothing'] is bool) 'nothing_color': d['nothing'] == true ? 1 : 0,
        if (d.containsKey('templateSlot')) 'template_slot': d['templateSlot'],
      };

  static List<List<String>>? _palette(String? json) =>
      json == null ? null : [for (final row in jsonDecode(json) as List) (row as List).cast<String>()];

  static String? _iso(int? ms) => ms == null || ms == 0 ? null : DateTime.fromMillisecondsSinceEpoch(ms, isUtc: true).toIso8601String();
}

/// An order sent for some ids against the ids there are (in their order):
/// the listed ones first, then the others — as the server merges it.
List<String> mergeOrder(List<String> listed, List<String> existing) {
  final known = existing.toSet();
  final first = <String>[];
  for (final id in listed) {
    if (known.contains(id) && !first.contains(id)) first.add(id);
  }
  final placed = first.toSet();
  return [...first, ...existing.where((id) => !placed.contains(id))];
}
