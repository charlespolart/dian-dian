import '../providers/language_provider.dart';

/// When a named text may be used.
enum TextMoment { morning, evening, any }

/// A reminder naming its trackers: [one] for a single tracker, [many] for
/// two or more (the verb agrees). `{names}` is the names line; `{n}`, in a
/// positive one, the days coloured this month.
class ReminderText {
  final String id;
  final TextMoment moment;
  final bool positive;
  final String one;
  final String many;
  const ReminderText(this.id, this.moment, this.one, [String? many, this.positive = false]) : many = many ?? one;
}

/// The words of the reminders in one language (chantier 4, spec « Textes »):
/// written in each language, never translated word for word; never a blame,
/// a threat of loss, a streak or a sale; French says vous, Chinese 你.
class ReminderTexts {
  final List<ReminderText> named;

  /// When « Nommer mes trackers » is off: one tracker waits, or several.
  final String genericOne;
  final String genericMany;

  /// Ten days after the last opening, once in 60 days.
  final String lastMessage;
  const ReminderTexts({required this.named, required this.genericOne, required this.genericMany, required this.lastMessage});
}

/// The names first, two at most, then « + N »: a folded Android
/// notification shows about 40 to 50 characters.
String namesLine(List<String> names, Language lang) {
  final and = switch (lang) { Language.fr => ' et ', Language.en => ' and ', Language.zhCN || Language.zhTW => '和' };
  final comma = switch (lang) { Language.zhCN || Language.zhTW => '、', _ => ', ' };
  if (names.length == 1) return names.first;
  if (names.length == 2) return '${names[0]}$and${names[1]}';
  return '${names[0]}$comma${names[1]} + ${names.length - 2}';
}

/// [text] for [names], with [n] days coloured this month.
String fill(ReminderText text, List<String> names, Language lang, {required int n}) =>
    (names.length == 1 ? text.one : text.many).replaceAll('{names}', namesLine(names, lang)).replaceAll('{n}', '$n');

ReminderTexts reminderTexts(Language lang) => switch (lang) {
      Language.fr => const ReminderTexts(
          named: [
            ReminderText('wait', TextMoment.any, '{names} attend sa couleur du jour.', '{names} attendent leur couleur du jour.'),
            ReminderText('free', TextMoment.any, "{names} : la case d'aujourd'hui est encore libre.", "{names} : les cases d'aujourd'hui sont encore libres."),
            ReminderText('dot', TextMoment.any, "{names} : un point pour aujourd'hui ?"),
            ReminderText('bed', TextMoment.evening, 'Avant de dormir, un point pour {names} ?'),
            ReminderText('settle', TextMoment.evening, 'La journée se pose : {names} attend sa couleur.', 'La journée se pose : {names} attendent leur couleur.'),
            ReminderText('tonight', TextMoment.evening, '{names} : votre grille garde une place pour ce soir.'),
            ReminderText('howday', TextMoment.evening, "{names} : comment s'est passée la journée ?"),
            ReminderText('morning', TextMoment.morning, '{names} attend sa couleur. Bonne journée !', '{names} attendent leur couleur. Bonne journée !'),
            ReminderText('start', TextMoment.morning, '{names} : un point pour bien commencer la journée ?'),
            ReminderText('month', TextMoment.any, "{n} jours coloriés ce mois-ci. {names} attend celui d'aujourd'hui.",
                "{n} jours coloriés ce mois-ci. {names} attendent celui d'aujourd'hui.", true),
          ],
          genericOne: 'Une case attend sa couleur du jour.',
          genericMany: 'Quelques cases attendent leur couleur du jour.',
          lastMessage: 'Votre grille vous attend, sans pression. Les rappels sont en pause ; ils reprendront à votre prochain point. '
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
            ReminderText('start', TextMoment.morning, '{names}: a dot to start the day?'),
            ReminderText('month', TextMoment.any, "{n} days colored this month. {names} is waiting for today's.",
                "{n} days colored this month. {names} are waiting for today's.", true),
          ],
          genericOne: "A square is waiting for today's color.",
          genericMany: "A few squares are waiting for today's color.",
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
            ReminderText('start', TextMoment.morning, '{names}：涂个颜色，开始新的一天？'),
            ReminderText('month', TextMoment.any, '这个月已经涂了{n}天。{names}在等今天的颜色。', null, true),
          ],
          genericOne: '有一个格子在等今天的颜色。',
          genericMany: '有几个格子在等今天的颜色。',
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
            ReminderText('start', TextMoment.morning, '{names}：塗個顏色，開始新的一天？'),
            ReminderText('month', TextMoment.any, '這個月已經塗了{n}天。{names}在等今天的顏色。', null, true),
          ],
          genericOne: '有一個格子在等今天的顏色。',
          genericMany: '有幾個格子在等今天的顏色。',
          lastMessage: '你的格子一直都在，不用有壓力。提醒先暫停了，下次塗色後會重新開始。過去的日子也可以補塗。',
        ),
    };
