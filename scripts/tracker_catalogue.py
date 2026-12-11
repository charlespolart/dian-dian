# The tracker templates of chantier 5 (spec 2026-11-24-stats-design.md « Les modèles »),
# written once: backend/src/lib/trackerTemplates.json and flutter_app/lib/data/tracker_catalogue.dart.
import json, sys
L = ('en', 'fr', 'zh-CN', 'zh-TW')
def lab(en, fr, zh, tw=None): return {'en': en, 'fr': fr, 'zh-CN': zh, 'zh-TW': tw or zh}
def leg(color, labels, in_scale=True, nothing=False): return {'color': color, 'labels': labels, 'inScale': in_scale, 'nothing': nothing}

templates = [
 {'id': 'mood', 'cadence': 'daily', 'scale': True, 'reminder': 'evening', 'estimate': False,
  'title': lab('Mood', 'Humeur', '心情'), 'usage': None,
  'forms': {'new': [leg('#FFEC99', lab('Great', 'Génial', '超棒')), leg('#FFD43B', lab('Good', 'Super', '很好')),
                    leg('#8CE99A', lab('Okay', 'Bien', '还行', '還行')), leg('#74C0FC', lab('Meh', 'Bof', '一般')), leg('#E599F7', lab('Low', 'Mou', '低落'))]}},
 {'id': 'sleep', 'cadence': 'daily', 'scale': True, 'reminder': 'morning', 'estimate': False,
  'title': lab('Sleep', 'Sommeil', '睡眠'),
  'usage': lab('Rounded to the nearest hour. Color the day you wake up.', "Arrondi à l'heure la plus proche. On colorie le jour du réveil.", '按最接近的整点计。在醒来的那天涂色。', '按最接近的整點計。在醒來的那天塗色。'),
  'forms': {
   'new': [leg('#1864AB', lab('9 h or more', '9 h et +', '9 小时及以上', '9 小時及以上')), leg('#1C7ED6', lab('8 h', '8 h', '8 小时', '8 小時')),
           leg('#4DABF7', lab('7 h', '7 h', '7 小时', '7 小時')), leg('#A5D8FF', lab('6 h', '6 h', '6 小时', '6 小時')),
           leg('#D0EBFF', lab('5 h or less', '5 h et −', '5 小时及以下', '5 小時及以下'))],
   'old': [leg('#1864AB', lab('8 h+', '8 h+', '8 小时+', '8 小時+')), leg('#1C7ED6', lab('7–8 h', '7–8 h', '7–8 小时', '7–8 小時')),
           leg('#4DABF7', lab('6–7 h', '6–7 h', '6–7 小时', '6–7 小時')), leg('#A5D8FF', lab('5–6 h', '5–6 h', '5–6 小时', '5–6 小時')),
           leg('#D0EBFF', lab('< 5 h', '< 5 h', '< 5 小时', '< 5 小時'))]}},
 {'id': 'exercise', 'cadence': 'daily', 'scale': True, 'reminder': 'evening', 'estimate': False,
  'title': lab('Exercise', 'Sport', '运动', '運動'), 'usage': None,
  'forms': {
   'new': [leg('#51CF66', lab('Workout', 'Séance', '训练', '訓練')), leg('#8CE99A', lab('A little', 'Un peu', '一点点', '一點點')),
           leg('#74C0FC', lab('Rest', 'Repos', '休息'), in_scale=False, nothing=True), leg('#FFA8A8', lab('Sick', 'Malade', '生病'), in_scale=False)],
   'old': [leg('#51CF66', lab('Done', 'Fait', '完成')), leg('#8CE99A', lab('Almost', 'Presque', '差一点', '差一點')),
           leg('#FFD8A8', lab('A little', 'Un peu', '一点点', '一點點')), leg('#74C0FC', lab('Rest', 'Repos', '休息'), in_scale=False, nothing=True),
           leg('#FFA8A8', lab('Sick', 'Malade', '生病'), in_scale=False)]}},
 {'id': 'reading', 'cadence': 'daily', 'scale': True, 'reminder': 'evening', 'estimate': False,
  'title': lab('Reading', 'Lecture', '阅读', '閱讀'), 'usage': lab('Rounded to the nearest.', 'Arrondi au plus proche.', '就近取整。'),
  'forms': {
   'new': [leg('#FA5252', lab('1 h or more', '1 h et +', '1 小时及以上', '1 小時及以上')), leg('#FF8787', lab('30 min', '30 min', '30 分钟', '30 分鐘')),
           leg('#FFA8A8', lab('15 min', '15 min', '15 分钟', '15 分鐘')), leg('#FFC9C9', lab('None', 'Rien', '没读', '沒讀'), nothing=True)],
   'old': [leg('#FA5252', lab('1 h+', '1 h+', '1 小时+', '1 小時+')), leg('#FF8787', lab('30 min', '30 min', '30 分钟', '30 分鐘')),
           leg('#FFA8A8', lab('A few pages', 'Quelques pages', '几页', '幾頁')), leg('#FFC9C9', lab('None', 'Rien', '没读', '沒讀'), nothing=True)]}},
 {'id': 'habits', 'cadence': 'daily', 'scale': True, 'reminder': 'evening', 'estimate': False,
  'title': lab('Habits', 'Habitudes', '习惯', '習慣'),
  # One habit per tracker, named by the person (Charles, 2026-12-11: « il track rien en particulier »).
  'usage': lab('One habit per tracker: give it its name. “Rest” is a day off on purpose.',
               'Une habitude par tracker\u00a0: donnez-lui son nom. «\u00a0Repos\u00a0» est un jour sans, prévu.',
               '一个追踪器记录一个习惯：给它起个名字。“休息”是有意安排的休息日。', '一個追蹤器記錄一個習慣：給它取個名字。「休息」是有意安排的休息日。'),
  'forms': {
   'new': [leg('#20C997', lab('Done', 'Fait', '完成')), leg('#63E6BE', lab('Halfway', 'À moitié', '一半')),
           leg('#FFD8A8', lab('Rest', 'Repos', '休息'), in_scale=False, nothing=True), leg('#FFA94D', lab('Missed', 'Raté', '错过', '錯過'))],
   'old': [leg('#20C997', lab('Done', 'Fait', '完成')), leg('#63E6BE', lab('Almost', 'Presque', '差一点', '差一點')),
           leg('#C3FAE8', lab('A little', 'Un peu', '一点点', '一點點')), leg('#FFD8A8', lab('Rest', 'Repos', '休息'), in_scale=False, nothing=True),
           leg('#FFA94D', lab('Missed', 'Raté', '错过', '錯過'))]}},
 # The four new templates take the mockups' colours (planche « Les neuf modèles », 2026-11-24):
 # Cycle reds, Études violets, Dépenses greens, each one hue from dark to light; Émotions five kinds.
 {'id': 'cycle', 'cadence': 'occasional', 'scale': True, 'reminder': 'none', 'estimate': True,
  'title': lab('Cycle', 'Cycle', '生理期'), 'usage': lab('Not medical advice, not contraception.', 'Ni avis médical, ni contraception.', '非医疗建议，也非避孕方法。', '非醫療建議，也非避孕方法。'),
  'forms': {'new': [leg('#C92A2A', lab('Heavy', 'Abondantes', '量多')), leg('#FA5252', lab('Medium', 'Moyennes', '中等')), leg('#FFA8A8', lab('Light', 'Légères', '量少'))]}},
 {'id': 'study', 'cadence': 'daily', 'scale': True, 'reminder': 'evening', 'estimate': False,
  'title': lab('Study', 'Études', '学习', '學習'), 'usage': lab('Rounded to the nearest.', 'Arrondi au plus proche.', '就近取整。'),
  'forms': {'new': [leg('#5F3DC4', lab('3 h or more', '3 h et +', '3 小时及以上', '3 小時及以上')), leg('#7950F2', lab('2 h', '2 h', '2 小时', '2 小時')),
                    leg('#9775FA', lab('1 h', '1 h', '1 小时', '1 小時')), leg('#B197FC', lab('30 min', '30 min', '30 分钟', '30 分鐘')),
                    leg('#E5DBFF', lab('None', 'Rien', '没学', '沒學'), nothing=True)]}},
 {'id': 'spending', 'cadence': 'daily', 'scale': True, 'reminder': 'evening', 'estimate': False,
  'title': lab('Spending', 'Dépenses', '花费', '花費'), 'usage': lab('Without the cents.', 'Sans les centimes.', '不计角分。', '不計角分。'),
  'forms': {'new': [leg('#2B8A3E', lab('$100 or more', '100 € et +', '100 元及以上')), leg('#40C057', lab('$30–99', '30–99 €', '30–99 元')),
                    leg('#69DB7C', lab('$10–29', '10–29 €', '10–29 元')), leg('#B2F2BB', lab('$1–9', '1–9 €', '1–9 元')),
                    leg('#E6F7E9', lab('$0', '0 €', '0 元'), nothing=True)]}},
 {'id': 'emotions', 'cadence': 'daily', 'scale': False, 'reminder': 'evening', 'estimate': False,
  'title': lab('Emotions', 'Émotions', '情绪', '情緒'), 'usage': None,
  'forms': {'new': [leg('#FFD43B', lab('Joy', 'Joie', '喜悦', '喜悅')), leg('#8CE99A', lab('Calm', 'Calme', '平静', '平靜')),
                    leg('#A5D8FF', lab('Tired', 'Fatigue', '疲惫', '疲憊')), leg('#FFA94D', lab('Stress', 'Stress', '压力', '壓力')),
                    leg('#B197FC', lab('Sadness', 'Tristesse', '难过', '難過'))]}},
]
# « Autre… » of the first-tracker flow (1.4.0): no template, daily, a scale, the evening reminder.
other = {'cadence': 'daily', 'scale': True, 'reminder': 'evening', 'estimate': False,
         'labels': [lab('Yes', 'Oui', '是'), lab('A little', 'Un peu', '一点', '一點'), lab('No', 'Non', '否')]}
# Chantier 5, lot 2: what a colour is worth, in minutes, for the forms whose
# labels say an amount (an average in the template's unit; « et + » counts
# its bound) — never in euros (spec « Les modèles »); old forms speak in labels.
VALUES = {('sleep', 'new'): [540, 480, 420, 360, 300], ('reading', 'new'): [60, 30, 15, 0], ('study', 'new'): [180, 120, 60, 30, 0]}
for t in templates:
    for (tid, form), values in VALUES.items():
        if t['id'] == tid:
            assert len(t['forms'][form]) == len(values), tid
            for l, v in zip(t['forms'][form], values):
                l['value'] = v

# The « Ses stats : … » line of each template's sheet (lot 2).
STATS = {
 'mood': lab("Its stats: each month's level, what changes, the days of the week.", "Ses stats\u00a0: le niveau de chaque mois, ce qui change, les jours de la semaine.",
             '它的统计：每个月的水平、变化、一周里的哪几天。', '它的統計：每個月的水平、變化、一週裡的哪幾天。'),
 'sleep': lab('Its stats: your average night in hours, the nights of 5 h or less, what changes from month to month.',
              "Ses stats\u00a0: vos nuits moyennes en heures, les nuits de 5 h ou moins, ce qui change d'un mois à l'autre.",
              '它的统计：平均每晚几小时、5 小时及以下的夜晚、每个月的变化。', '它的統計：平均每晚幾小時、5 小時及以下的夜晚、每個月的變化。'),
 'exercise': lab('Its stats: your workout days per week, the longest run without rest, the day you train most.',
                 'Ses stats\u00a0: vos jours de sport par semaine, la plus longue suite sans repos, le jour où vous en faites le plus.',
                 '它的统计：每周运动几天、最长连续不休息的天数、最常运动的日子。', '它的統計：每週運動幾天、最長連續不休息的天數、最常運動的日子。'),
 'reading': lab('Its stats: your average reading time, your reading days each month, your rhythm.',
                'Ses stats\u00a0: le temps de lecture moyen, vos jours de lecture chaque mois, votre rythme.',
                '它的统计：平均阅读时间、每个月读书的天数、你的节奏。', '它的統計：平均閱讀時間、每個月讀書的天數、你的節奏。'),
 'habits': lab('Its stats: the days done each month, the longest run without rest, what changes.',
               'Ses stats\u00a0: les jours faits chaque mois, la plus longue suite sans repos, ce qui change.',
               '它的统计：每个月完成的天数、最长连续不休息的天数、变化。', '它的統計：每個月完成的天數、最長連續不休息的天數、變化。'),
 'cycle': lab('Its stats: your periods each month, how long they last, the usual gap between them, and an estimate of the next one.',
              "Ses stats\u00a0: vos règles chaque mois, leur durée, l'écart habituel entre elles et une estimation des prochaines.",
              '它的统计：每个月的经期、持续几天、通常的间隔，以及下一次的估计。', '它的統計：每個月的經期、持續幾天、通常的間隔，以及下一次的估計。'),
 'study': lab('Its stats: your average study time, the days with study each month, what changes.',
              "Ses stats\u00a0: le temps d'études moyen, les jours d'études chaque mois, ce qui change.",
              '它的统计：平均学习时间、每个月学习的天数、变化。', '它的統計：平均學習時間、每個月學習的天數、變化。'),
 'spending': lab('Its stats: the no-spend days each month, each month\'s level, the days of the week.',
                 'Ses stats\u00a0: les jours sans dépense chaque mois, le niveau de chaque mois, les jours de la semaine.',
                 '它的统计：每个月没花钱的天数、每个月的水平、一周里的哪几天。', '它的統計：每個月沒花錢的天數、每個月的水平、一週裡的哪幾天。'),
 'emotions': lab('Its stats: how often each emotion comes, its usual day, its rhythm.',
                 'Ses stats\u00a0: combien de fois chaque émotion revient, son jour habituel, son rythme.',
                 '它的统计：每种情绪出现几次、通常在哪一天、它的节奏。', '它的統計：每種情緒出現幾次、通常在哪一天、它的節奏。'),
}
# Cycle without its estimate (the sheet's switch off): no word of it.
STATS_WITHOUT_ESTIMATE = {
 'cycle': lab('Its stats: your periods each month, how long they last, the usual gap between them.',
              "Ses stats\u00a0: vos règles chaque mois, leur durée, l'écart habituel entre elles.",
              '它的统计：每个月的经期、持续几天、通常的间隔。', '它的統計：每個月的經期、持續幾天、通常的間隔。'),
}
for t in templates:
    t['stats'] = STATS[t['id']]
    if t['id'] in STATS_WITHOUT_ESTIMATE:
        t['statsWithoutEstimate'] = STATS_WITHOUT_ESTIMATE[t['id']]

catalogue = {'version': 1, 'templates': templates, 'other': other}

for t in templates:
    for form in t['forms'].values():
        assert sum(1 for l in form if l['nothing']) <= 1, t['id']
        for l in form:
            assert set(l['labels']) == set(L), (t['id'], l)
            for v in l['labels'].values():
                assert len(v.encode('utf-16-le')) // 2 <= 30, (t['id'], v)
    for v in t['title'].values():
        assert len(v.encode('utf-16-le')) // 2 <= 35

root = sys.argv[1]
json.dump(catalogue, open(f'{root}/backend/src/lib/trackerTemplates.json', 'w', encoding='utf-8'), ensure_ascii=False, indent=2)
open(f'{root}/backend/src/lib/trackerTemplates.json', 'a').write('\n')

def d(v):
    if v is None: return 'null'
    if isinstance(v, bool): return 'true' if v else 'false'
    if isinstance(v, int): return str(v)
    if isinstance(v, str): return "'" + v.replace('\\', '\\\\').replace("'", "\\'").replace('$', '\\$').replace('\u00a0', '\\u00A0') + "'"
    if isinstance(v, list): return '[' + ', '.join(d(x) for x in v) + ']'
    if isinstance(v, dict): return '{' + ', '.join(f"{d(k)}: {d(x)}" for k, x in v.items()) + '}'
    raise TypeError(v)
out = ["// GENERATED from the catalogue of chantier 5 (the same data as", "// backend/src/lib/trackerTemplates.json; test/tracker_catalogue_test.dart", "// checks they agree). Edit both through that script's data, never one alone.", "",
       "/// The tracker templates as plain data (spec « Les modèles »).", f"const Map<String, dynamic> trackerCatalogueData = {d(catalogue)};", ""]
open(f'{root}/flutter_app/lib/data/tracker_catalogue_data.dart', 'w', encoding='utf-8').write('\n'.join(out))
print('ok', len(templates), 'templates')
