import '../providers/language_provider.dart';

/// When a named text may be used.
enum TextMoment { morning, evening, any }

/// A reminder: [one] for a single tracker, [many] for two or more (the verb
/// agrees). `{names}` is the names line (texts with the names); `{n}`, in a
/// [positive] one, the days coloured this month. A [sleep] text speaks of the
/// night: only when every tracker of the moment comes from Sommeil.
class ReminderText {
  final String id;
  final TextMoment moment;
  final bool positive;
  final bool sleep;
  final String one;
  final String many;
  const ReminderText(this.id, this.moment, this.one, [String? many, this.positive = false]) : many = many ?? one, sleep = false;
  const ReminderText.night(this.id, this.one, this.many) : moment = TextMoment.morning, positive = false, sleep = true;
}

/// The words of the reminders in one language (chantier 4, spec « Textes »):
/// written in each language, never translated word for word; never a blame,
/// a threat of loss, a streak or a sale; French says vous, Chinese 你.
class ReminderTexts {
  final List<ReminderText> named;

  /// When « Afficher le nom des trackers dans les rappels » is off (the default): as many texts, none
  /// of them naming a tracker.
  final List<ReminderText> generic;

  /// Ten days after the last opening, once in 60 days.
  final String lastMessage;
  const ReminderTexts({required this.named, required this.generic, required this.lastMessage});
}

/// The widest names line, in [lineWidth]: a folded Android notification
/// shows about 40 to 50 characters, and the rest of the sentence follows.
const namesWidth = 24;

/// A line's width: a Chinese, Japanese or Korean character counts double.
int lineWidth(String s) => s.runes.fold(0, (w, r) => w + (r >= 0x2E80 ? 2 : 1));

/// [s] cut to [width], ending with « … » when cut.
String _cut(String s, int width) {
  if (lineWidth(s) <= width) return s;
  final out = StringBuffer();
  var w = 0;
  for (final r in s.runes) {
    final rw = r >= 0x2E80 ? 2 : 1;
    if (w + rw > width - 1) break;
    out.writeCharCode(r);
    w += rw;
  }
  return '${out.toString().trimRight()}…';
}

/// The names first (in the order of the list), two at most, then « + N »;
/// within [namesWidth]: two that do not fit give one and « + N », one that
/// does not fit is cut with « … ».
String namesLine(List<String> names, Language lang) {
  final and = switch (lang) { Language.fr => ' et ', Language.en => ' and ', Language.zhCN || Language.zhTW => '和' };
  final comma = switch (lang) { Language.zhCN || Language.zhTW => '、', _ => ', ' };
  if (names.length == 1) return _cut(names.first, namesWidth);
  final two = names.length == 2 ? '${names[0]}$and${names[1]}' : '${names[0]}$comma${names[1]} + ${names.length - 2}';
  if (lineWidth(two) <= namesWidth) return two;
  final more = ' + ${names.length - 1}';
  return '${_cut(names.first, namesWidth - lineWidth(more))}$more';
}

/// A reminder's hour as each language writes it: « 20 h 30 », « 8:30 pm », « 20:30 ».
String reminderTime(int minutes, Language lang) {
  final h = minutes ~/ 60, m = (minutes % 60).toString().padLeft(2, '0');
  return switch (lang) {
    Language.fr => '$h h $m',
    Language.en => '${h % 12 == 0 ? 12 : h % 12}:$m ${h < 12 ? 'am' : 'pm'}',
    Language.zhCN || Language.zhTW => '$h:$m',
  };
}

/// [text] for [names], with [n] days coloured this month.
String fill(ReminderText text, List<String> names, Language lang, {required int n}) =>
    (names.length == 1 ? text.one : text.many).replaceAll('{names}', namesLine(names, lang)).replaceAll('{n}', '$n');

ReminderTexts reminderTexts(Language lang) => switch (lang) {
      Language.fr => const ReminderTexts(
          named: [
            ReminderText('wait', TextMoment.any, '{names} attend sa couleur du jour.', '{names} attendent leur couleur du jour.'),
            ReminderText('free', TextMoment.any, "{names}\u00A0: la case d'aujourd'hui est encore libre.", "{names}\u00A0: les cases d'aujourd'hui sont encore libres."),
            ReminderText('dot', TextMoment.any, "{names}\u00A0: un point pour aujourd'hui\u00A0?"),
            ReminderText('bed', TextMoment.evening, 'Avant de dormir, un point pour {names}\u00A0?'),
            ReminderText('settle', TextMoment.evening, 'La journée se pose\u00A0: {names} attend sa couleur.', 'La journée se pose\u00A0: {names} attendent leur couleur.'),
            ReminderText('tonight', TextMoment.evening, '{names}\u00A0: votre grille garde une place pour ce soir.'),
            ReminderText('howday', TextMoment.evening, "{names}\u00A0: comment s'est passée la journée\u00A0?"),
            ReminderText('morning', TextMoment.morning, '{names} attend sa couleur. Bonne journée\u00A0!', '{names} attendent leur couleur. Bonne journée\u00A0!'),
            ReminderText.night('night', '{names} attend la couleur de votre nuit.', '{names} attendent la couleur de votre nuit.'),
            ReminderText('month', TextMoment.any, "{n} jours coloriés ce mois-ci. {names} attend celui d'aujourd'hui.",
                "{n} jours coloriés ce mois-ci. {names} attendent celui d'aujourd'hui.", true),
          ],
          generic: [
            ReminderText('wait', TextMoment.any, 'Une case attend sa couleur du jour.', 'Quelques cases attendent leur couleur du jour.'),
            ReminderText('free', TextMoment.any, "La case d'aujourd'hui est encore libre.", "Les cases d'aujourd'hui sont encore libres."),
            ReminderText('dot', TextMoment.any, "Un point pour aujourd'hui\u00A0?"),
            ReminderText('bed', TextMoment.evening, "Avant de dormir, un point pour aujourd'hui\u00A0?"),
            ReminderText('settle', TextMoment.evening, 'La journée se pose\u00A0: une case attend sa couleur.', 'La journée se pose\u00A0: quelques cases attendent leur couleur.'),
            ReminderText('tonight', TextMoment.evening, 'Votre grille garde une place pour ce soir.'),
            ReminderText('howday', TextMoment.evening, "Comment s'est passée la journée\u00A0? Une case attend sa couleur.",
                "Comment s'est passée la journée\u00A0? Quelques cases attendent leur couleur."),
            ReminderText('morning', TextMoment.morning, 'Une case attend sa couleur. Bonne journée\u00A0!', 'Quelques cases attendent leur couleur. Bonne journée\u00A0!'),
            ReminderText('month', TextMoment.any, "{n} jours coloriés ce mois-ci\u00A0; aujourd'hui attend sa couleur.", null, true),
          ],
          lastMessage: 'Votre grille vous attend, sans pression. Les rappels sont en pause\u00A0; ils reprendront à votre prochain point. '
              'Les jours passés se colorient aussi.',
        ),
      Language.en => const ReminderTexts(
          named: [
            ReminderText('wait', TextMoment.any, "{names} is waiting for today's color.", "{names} are waiting for today's color."),
            ReminderText('free', TextMoment.any, "{names}: today's square is still free.", "{names}: today's squares are still free."),
            ReminderText('dot', TextMoment.any, '{names}: a dot for today?'),
            ReminderText('bed', TextMoment.evening, 'Before bed, a dot for {names}?'),
            ReminderText('settle', TextMoment.evening, 'The day is winding down: {names} is waiting for its color.',
                'The day is winding down: {names} are waiting for their color.'),
            ReminderText('tonight', TextMoment.evening, '{names}: your grid is keeping a spot for tonight.'),
            ReminderText('howday', TextMoment.evening, '{names}: how did the day go?'),
            ReminderText('morning', TextMoment.morning, '{names} is waiting for its color. Have a good day!', '{names} are waiting for their color. Have a good day!'),
            ReminderText.night('night', "{names} is waiting for your night's color.", "{names} are waiting for your night's color."),
            ReminderText('month', TextMoment.any, "{n} days colored this month. {names} is waiting for today's.",
                "{n} days colored this month. {names} are waiting for today's.", true),
          ],
          generic: [
            ReminderText('wait', TextMoment.any, "A square is waiting for today's color.", "A few squares are waiting for today's color."),
            ReminderText('free', TextMoment.any, "Today's square is still free.", "Today's squares are still free."),
            ReminderText('dot', TextMoment.any, 'A dot for today?'),
            ReminderText('bed', TextMoment.evening, 'Before bed, a dot for today?'),
            ReminderText('settle', TextMoment.evening, 'The day is winding down: a square is waiting for its color.',
                'The day is winding down: a few squares are waiting for their color.'),
            ReminderText('tonight', TextMoment.evening, 'Your grid is keeping a spot for tonight.'),
            ReminderText('howday', TextMoment.evening, 'How did the day go? A square is waiting for its color.', 'How did the day go? A few squares are waiting for their color.'),
            ReminderText('morning', TextMoment.morning, 'A square is waiting for its color. Have a good day!', 'A few squares are waiting for their color. Have a good day!'),
            ReminderText('month', TextMoment.any, '{n} days colored this month; today is waiting for its color.', null, true),
          ],
          lastMessage: "Your grid is here whenever you are, no pressure. Reminders are paused; they'll start again at your next dot. "
              'Past days can be colored too.',
        ),
      Language.zhCN => const ReminderTexts(
          named: [
            ReminderText('wait', TextMoment.any, '{names}在等今天的颜色。'),
            ReminderText('free', TextMoment.any, '{names}：今天的格子还空着。'),
            ReminderText('dot', TextMoment.any, '{names}：今天涂个颜色吗？'),
            ReminderText('bed', TextMoment.evening, '睡前给{names}涂个颜色吧？'),
            ReminderText('settle', TextMoment.evening, '一天快结束了，{names}在等它的颜色。', '一天快结束了，{names}在等它们的颜色。'),
            ReminderText('tonight', TextMoment.evening, '{names}：你的格子为今晚留了位置。'),
            ReminderText('howday', TextMoment.evening, '{names}：今天过得怎么样？'),
            ReminderText('morning', TextMoment.morning, '{names}在等它的颜色。祝你今天顺利！', '{names}在等它们的颜色。祝你今天顺利！'),
            ReminderText.night('night', '{names}在等你昨晚的颜色。', '{names}在等你昨晚的颜色。'),
            ReminderText('month', TextMoment.any, '这个月已经涂了{n}天。{names}在等今天的颜色。', null, true),
          ],
          generic: [
            ReminderText('wait', TextMoment.any, '有一个格子在等今天的颜色。', '有几个格子在等今天的颜色。'),
            ReminderText('free', TextMoment.any, '今天的格子还空着。'),
            ReminderText('dot', TextMoment.any, '今天涂个颜色吗？'),
            ReminderText('bed', TextMoment.evening, '睡前涂个颜色吧？'),
            ReminderText('settle', TextMoment.evening, '一天快结束了，有一个格子在等它的颜色。', '一天快结束了，有几个格子在等它们的颜色。'),
            ReminderText('tonight', TextMoment.evening, '你的格子为今晚留了位置。'),
            ReminderText('howday', TextMoment.evening, '今天过得怎么样？有一个格子在等它的颜色。', '今天过得怎么样？有几个格子在等它们的颜色。'),
            ReminderText('morning', TextMoment.morning, '有一个格子在等它的颜色。祝你今天顺利！', '有几个格子在等它们的颜色。祝你今天顺利！'),
            ReminderText('month', TextMoment.any, '这个月已经涂了{n}天，今天也在等它的颜色。', null, true),
          ],
          lastMessage: '你的格子一直都在，不用有压力。提醒先暂停了，下次涂色后会重新开始。过去的日子也可以补涂。',
        ),
      Language.zhTW => const ReminderTexts(
          named: [
            ReminderText('wait', TextMoment.any, '{names}在等今天的顏色。'),
            ReminderText('free', TextMoment.any, '{names}：今天的格子還空著。'),
            ReminderText('dot', TextMoment.any, '{names}：今天塗個顏色嗎？'),
            ReminderText('bed', TextMoment.evening, '睡前幫{names}塗個顏色吧？'),
            ReminderText('settle', TextMoment.evening, '一天快結束了，{names}在等它的顏色。', '一天快結束了，{names}在等它們的顏色。'),
            ReminderText('tonight', TextMoment.evening, '{names}：你的格子為今晚留了位置。'),
            ReminderText('howday', TextMoment.evening, '{names}：今天過得怎麼樣？'),
            ReminderText('morning', TextMoment.morning, '{names}在等它的顏色。祝你今天順利！', '{names}在等它們的顏色。祝你今天順利！'),
            ReminderText.night('night', '{names}在等你昨晚的顏色。', '{names}在等你昨晚的顏色。'),
            ReminderText('month', TextMoment.any, '這個月已經塗了{n}天。{names}在等今天的顏色。', null, true),
          ],
          generic: [
            ReminderText('wait', TextMoment.any, '有一個格子在等今天的顏色。', '有幾個格子在等今天的顏色。'),
            ReminderText('free', TextMoment.any, '今天的格子還空著。'),
            ReminderText('dot', TextMoment.any, '今天塗個顏色嗎？'),
            ReminderText('bed', TextMoment.evening, '睡前塗個顏色吧？'),
            ReminderText('settle', TextMoment.evening, '一天快結束了，有一個格子在等它的顏色。', '一天快結束了，有幾個格子在等它們的顏色。'),
            ReminderText('tonight', TextMoment.evening, '你的格子為今晚留了位置。'),
            ReminderText('howday', TextMoment.evening, '今天過得怎麼樣？有一個格子在等它的顏色。', '今天過得怎麼樣？有幾個格子在等它們的顏色。'),
            ReminderText('morning', TextMoment.morning, '有一個格子在等它的顏色。祝你今天順利！', '有幾個格子在等它們的顏色。祝你今天順利！'),
            ReminderText('month', TextMoment.any, '這個月已經塗了{n}天，今天也在等它的顏色。', null, true),
          ],
          lastMessage: '你的格子一直都在，不用有壓力。提醒先暫停了，下次塗色後會重新開始。過去的日子也可以補塗。',
        ),
    };
