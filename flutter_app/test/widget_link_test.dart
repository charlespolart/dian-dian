import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:dian_dian/data/widget_link.dart';
import 'package:dian_dian/models/page_model.dart';
import 'package:dian_dian/models/tracker_settings.dart';
import 'package:dian_dian/services/widget_links.dart';

// Chantier 12, task 3: what a tap on a widget opens (spec « Le toucher »;
// plan amendments A1, A14).

PageModel _page(String id, {Cadence? cadence}) =>
    PageModel(id: id, userId: 'u', title: id, year: 2026, position: 0, createdAt: '', cadence: cadence);

WidgetOpen _open(
  String uri, {
  List<PageModel>? pages,
  Set<String> locked = const {},
  Set<String> legendless = const {},
  Set<String> coloured = const {},
}) =>
    widgetOpenFor(
      WidgetLink.parse(Uri.parse(uri))!,
      pages: pages ?? [_page('p1'), _page('p2', cadence: Cadence.occasional)],
      locked: locked,
      hasLegend: (id) => !legendless.contains(id),
      colouredToday: coloured.contains,
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('parses the four targets', () {
    final today = WidgetLink.parse(Uri.parse('mydiandian://widget/today?w=today&t=p1'))!;
    expect([today.kind, today.target, today.trackerId], [WidgetKind.today, WidgetTarget.today, 'p1']);
    final row = WidgetLink.parse(Uri.parse('mydiandian://widget/today?w=trackers&t=p2'))!;
    expect([row.kind, row.target, row.trackerId], [WidgetKind.trackers, WidgetTarget.today, 'p2']);
    final month = WidgetLink.parse(Uri.parse('mydiandian://widget/month?w=month&t=p1'))!;
    expect([month.kind, month.target], [WidgetKind.month, WidgetTarget.month]);
    final year = WidgetLink.parse(Uri.parse('mydiandian://widget/year?w=year&t=p1'))!;
    expect([year.kind, year.target], [WidgetKind.year, WidgetTarget.year]);
    final list = WidgetLink.parse(Uri.parse('mydiandian://widget/list?w=lock'))!;
    expect([list.kind, list.target, list.trackerId], [WidgetKind.lock, WidgetTarget.list, null]);
    for (final bad in [
      'https://widget/today?w=today',
      'mydiandian://other/today?w=today',
      'mydiandian://widget/week?w=today',
      'mydiandian://widget/today?w=clock',
      'mydiandian://widget/today',
      'mydiandian://widget/?w=today',
    ]) {
      expect(WidgetLink.parse(Uri.parse(bad)), isNull, reason: bad);
    }
  });

  test('today on a daily tracker without today\'s dot opens today\'s window', () {
    final empty = _open('mydiandian://widget/today?w=today&t=p1');
    expect([empty.pageId, empty.todayWindow, empty.month], ['p1', true, false]);
    final done = _open('mydiandian://widget/today?w=today&t=p1', coloured: {'p1'});
    expect([done.pageId, done.todayWindow, done.month], ['p1', false, false], reason: 'the tracker, on the year');
    final occasional = _open('mydiandian://widget/today?w=trackers&t=p2');
    expect([occasional.pageId, occasional.todayWindow], ['p2', false]);
  });

  test('month opens the Month view, year the year', () {
    final month = _open('mydiandian://widget/month?w=month&t=p1');
    expect([month.pageId, month.todayWindow, month.month], ['p1', false, true]);
    final year = _open('mydiandian://widget/year?w=year&t=p1');
    expect([year.pageId, year.todayWindow, year.month], ['p1', false, false]);
  });

  test('day opens today\'s window whatever today holds (lot 2)', () {
    final link = WidgetLink.parse(Uri.parse('mydiandian://widget/day?w=color&t=p1'))!;
    expect([link.kind, link.target, link.trackerId], [WidgetKind.color, WidgetTarget.day, 'p1']);
    final done = _open('mydiandian://widget/day?w=color&t=p1', coloured: {'p1'});
    expect([done.pageId, done.todayWindow], ['p1', true]);
    final occasional = _open('mydiandian://widget/day?w=color&t=p2');
    expect([occasional.pageId, occasional.todayWindow], ['p2', true]);
    final legendless = _open('mydiandian://widget/day?w=color&t=p1', legendless: {'p1'});
    expect([legendless.pageId, legendless.todayWindow], ['p1', false]);
    expect(_open('mydiandian://widget/day?w=color&t=p1', locked: {'p1'}).pageId, isNull);
    expect(_open('mydiandian://widget/day?w=color&t=gone').pageId, isNull);
  });

  test('a missing or locked tracker opens the list', () {
    expect(_open('mydiandian://widget/today?w=today&t=gone').pageId, isNull);
    expect(_open('mydiandian://widget/month?w=month&t=p1', locked: {'p1'}).pageId, isNull);
    expect(_open('mydiandian://widget/list?w=lock').pageId, isNull);
    expect(_open('mydiandian://widget/list?w=trackers').pageId, isNull);
  });

  test('a tracker without a legend opens the tracker, without today\'s window (A14)', () {
    final o = _open('mydiandian://widget/today?w=today&t=p1', legendless: {'p1'});
    expect([o.pageId, o.todayWindow], ['p1', false]);
  });

  test('the channel hands the launch once and streams the taps', () async {
    const channel = MethodChannel('app.mydiandian/widget_links');
    final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    String? launch = 'mydiandian://widget/year?w=year&t=p1';
    messenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method != 'takeLaunch') return null;
      final l = launch;
      launch = null;
      return l;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    final links = WidgetLinks();
    expect(await links.takeLaunch(), Uri.parse('mydiandian://widget/year?w=year&t=p1'));
    expect(await links.takeLaunch(), isNull);

    final taps = <Uri>[];
    final sub = links.taps.listen(taps.add);
    addTearDown(sub.cancel);
    await messenger.handlePlatformMessage(
      channel.name,
      channel.codec.encodeMethodCall(const MethodCall('opened', 'mydiandian://widget/list?w=lock')),
      (_) {},
    );
    await Future<void>.delayed(Duration.zero);
    expect(taps, [Uri.parse('mydiandian://widget/list?w=lock')]);
  });

  test('a tap that came before anyone listened is handed to the first listener', () async {
    const channel = MethodChannel('app.mydiandian/widget_links');
    final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    final links = WidgetLinks();
    await messenger.handlePlatformMessage(
      channel.name,
      channel.codec.encodeMethodCall(const MethodCall('opened', 'mydiandian://widget/month?w=month&t=p1')),
      (_) {},
    );
    final taps = <Uri>[];
    final sub = links.taps.listen(taps.add);
    addTearDown(sub.cancel);
    await Future<void>.delayed(Duration.zero);
    expect(taps, [Uri.parse('mydiandian://widget/month?w=month&t=p1')]);
  });

  test('without the plugin, no launch', () async {
    expect(await WidgetLinks().takeLaunch(), isNull);
  });
}
