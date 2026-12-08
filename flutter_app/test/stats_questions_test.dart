import 'package:flutter_test/flutter_test.dart';

import 'package:dian_dian/data/stats_questions.dart';
import 'package:dian_dian/models/page_model.dart';
import 'package:dian_dian/models/tracker_settings.dart';

// Chantier 5, lot 2, task 8: the questions at the top of the Stats page —
// trackers never asked, and the safety net (spec « Le filet de sécurité »).

PageModel page(String id, {Cadence? cadence = Cadence.daily, String createdAt = '2026-01-01T09:00:00Z', String? fillConfirmedAt, int position = 0}) => PageModel(
      id: id, userId: 'u', title: id == 'p0' ? 'Lecture' : 'Humeur $id', year: 2026, position: position, createdAt: createdAt,
      cadence: cadence, fillConfirmedAt: fillConfirmedAt,
    );

void main() {
  final today = DateTime(2026, 3, 22);

  /// The 21 days ending yesterday: 1 March … 21 March.
  DateTime w(int i) => DateTime(2026, 3, i);

  /// [own] coloured days of p0; p1 coloured on [other] days, p2 on [third].
  SafetyNet? net({PageModel? of, List<int> own = const [1, 2, 3], List<int> other = const [4, 5, 6, 7, 8, 9, 10], List<int> third = const [], DateTime? on}) {
    final p0 = of ?? page('p0');
    final days = {'p0': [for (final i in own) w(i)], 'p1': [for (final i in other) w(i)], 'p2': [for (final i in third) w(i)]};
    return safetyNet(page: p0, pages: [p0, page('p1', position: 1), page('p2', position: 2)], daysOf: (id) => days[id] ?? const [], today: on ?? today);
  }

  test('never asked: a filling never set', () {
    expect(neverAsked(page('p0', cadence: null)), isTrue);
    expect(neverAsked(page('p0')), isFalse);
    expect(neverAsked(page('p0', cadence: Cadence.occasional)), isFalse);
  });

  test('the safety net: every day, 3 cells, 7 days empty while another is coloured — it names that other, with its count', () {
    final n = net()!;
    expect(n.other.id, 'p1');
    expect(n.days, 7);
  });

  test('… 21 days old at least: 20 no, 21 yes', () {
    expect(net(of: page('p0', createdAt: '2026-03-02T09:00:00Z')), isNull, reason: '20 days');
    expect(net(of: page('p0', createdAt: '2026-03-01T09:00:00Z')), isNotNull, reason: '21 days');
  });

  test('… 3 cells at least in the 21 days ending yesterday: 2 no, 3 yes; today\'s cell is not one', () {
    expect(net(own: [1, 2]), isNull);
    expect(net(own: [1, 2, 3]), isNotNull);
    expect(net(own: [1, 2, 22]), isNull, reason: 'today is not in the window');
    final p0 = page('p0');
    final days = {'p0': [DateTime(2026, 2, 28), w(1), w(2)], 'p1': [for (var i = 4; i <= 10; i++) w(i)]};
    expect(safetyNet(page: p0, pages: [p0, page('p1', position: 1)], daysOf: (id) => days[id]!, today: today), isNull, reason: '22 days ago is not in the window');
  });

  test('… 7 days at least empty here while another is coloured: 6 no, 7 yes, counted across the others', () {
    expect(net(other: [4, 5, 6, 7, 8, 9]), isNull);
    expect(net(other: [4, 5, 6, 7], third: [8, 9, 10])!.days, 4, reason: '7 days in all; the one named says its own');
    expect(net(other: [1, 2, 3, 4, 5, 6], third: []), isNull, reason: 'days coloured here are not empty');
  });

  test('… the other named: the one coloured most often on those days; a tie goes to the first in order', () {
    expect(net(other: [4, 5, 6], third: [7, 8, 9, 10])!.other.id, 'p2');
    expect(net(other: [4, 5, 6, 7], third: [8, 9, 10, 11])!.other.id, 'p1');
  });

  test('… never for a tracker only when, never asked, or whose filling was confirmed', () {
    expect(net(of: page('p0', cadence: Cadence.occasional)), isNull);
    expect(net(of: page('p0', cadence: null)), isNull, reason: 'the existing-trackers card asks it');
    expect(net(of: page('p0', fillConfirmedAt: '2026-03-01T10:00:00Z')), isNull);
  });

  test('… a creation date empty or unreadable: not due', () {
    expect(net(of: page('p0', createdAt: '')), isNull);
    expect(net(of: page('p0', createdAt: 'yesterday')), isNull);
  });

  test('… across the New Year', () {
    final p0 = page('p0', createdAt: '2025-11-01T09:00:00Z');
    final days = {
      'p0': [DateTime(2025, 12, 20), DateTime(2025, 12, 28), DateTime(2026, 1, 3)],
      'p1': [for (var i = 0; i < 7; i++) DateTime(2025, 12, 29 + i)],
    };
    final n = safetyNet(page: p0, pages: [p0, page('p1', position: 1)], daysOf: (id) => days[id] ?? const [], today: DateTime(2026, 1, 5));
    expect(n, isNull, reason: '29 December … 4 January but the 3rd: 6 days');
    days['p1'] = [...days['p1']!, DateTime(2025, 12, 16)];
    expect(safetyNet(page: p0, pages: [p0, page('p1', position: 1)], daysOf: (id) => days[id] ?? const [], today: DateTime(2026, 1, 5))!.days, 7);
  });
}
