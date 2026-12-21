import '../providers/language_provider.dart';

/// What the "what's new" box shows after an update, per version and
/// language: three to six short bullets that matter to people (not the
/// plumbing), the store notes trimmed
/// (`docs/changelogs/<version>.md`). `release-app.sh` refuses to tag a
/// version without an entry here. A version with no entry shows nothing.
const whatsNew = <String, Map<Language, List<String>>>{
  '2.0.1': {
    Language.fr: [
      'De nouveaux sons\u00A0: plus légers et plus discrets, une petite bulle par geste.',
      "Revenir en arrière d'un geste fait le même son que le bouton retour.",
      "Stats\u00A0: le bloc «\u00A0Ce jour-là, l'an dernier\u00A0» est retiré.",
      'iPhone Duo plié\u00A0: la liste des trackers ne passe plus sous la caméra.',
    ],
    Language.en: [
      'New sounds: lighter and quieter, one small bubble per gesture.',
      'Going back with a gesture now sounds like the back button.',
      'Stats: the "This day, last year" card is removed.',
      'iPhone Duo, folded: the tracker list no longer slips under the camera.',
    ],
    Language.zhCN: [
      '全新音效：更轻、更安静，每个手势一个小泡泡。',
      '用手势返回时，会发出和返回按钮一样的声音。',
      '统计：移除了“去年的今天”卡片。',
      '折叠的 iPhone Duo：追踪器列表不再被摄像头遮住。',
    ],
    Language.zhTW: [
      '全新音效：更輕、更安靜，每個手勢一個小泡泡。',
      '用手勢返回時，會發出和返回按鈕一樣的聲音。',
      '統計：移除了「去年的今天」卡片。',
      '摺疊的 iPhone Duo：追蹤器列表不再被相機遮住。',
    ],
  },
  '2.0.0': {
    Language.fr: [
      "Des widgets sur l'écran d'accueil\u00A0: vos trackers d'un coup d'œil, et le point du jour colorié sans ouvrir l'app.",
      'Des stats qui parlent\u00A0: moyennes, tendances et liens entre vos trackers.',
      "Des trackers prêts à l'emploi\u00A0: Humeur, Sommeil, Études, Cycle et d'autres, ou les vôtres avec vos couleurs.",
      'Plus aucune publicité, pour tout le monde.',
      'Hors ligne et sans compte\u00A0: tout est enregistré sur le téléphone, et un code reçu par e-mail suffit pour se connecter.',
      "Des rappels le matin ou le soir, et un pincement pour passer de l'année au mois ou à la semaine.",
    ],
    Language.en: [
      "Home-screen widgets: your trackers at a glance, and today's dot colored without opening the app.",
      'Stats that speak: averages, trends and links between your trackers.',
      'Ready-made trackers: Mood, Sleep, Study, Cycle and more, or your own with your own colors.',
      'No more ads, for everyone.',
      'Offline and no account needed: everything is saved on the phone, and a code sent by email is enough to sign in.',
      'Reminders in the morning or the evening, and a pinch to go from the year to a month or a week.',
    ],
    Language.zhCN: [
      '主屏幕小组件：一眼看到你的追踪器，不用打开应用就能给今天的点上色。',
      '会说话的统计：平均值、趋势，以及追踪器之间的关联。',
      '现成的追踪器：心情、睡眠、学习、生理期等等，也可以用你自己的颜色创建。',
      '不再有任何广告，所有人都一样。',
      '支持离线，无需账户：一切都保存在手机上，用邮件收到的验证码就能登录。',
      '早上或晚上的提醒，以及双指捏合从全年切换到一个月或一周。',
    ],
    Language.zhTW: [
      '主畫面小工具：一眼看到你的追蹤器，不用開啟應用程式就能幫今天的點上色。',
      '會說話的統計：平均值、趨勢，以及追蹤器之間的關聯。',
      '現成的追蹤器：心情、睡眠、學習、生理期等等，也可以用你自己的顏色建立。',
      '不再有任何廣告，所有人都一樣。',
      '支援離線，無需帳戶：一切都儲存在手機上，用電子郵件收到的驗證碼就能登入。',
      '早上或晚上的提醒，以及雙指捏合從全年切換到一個月或一週。',
    ],
  },
  '1.4.0': {
    Language.fr: [
      "Premier tracker guidé\u00A0: un modèle, le point du jour, c'est parti.",
      "L'app bouge\u00A0: les trackers s'ouvrent depuis leur carte, les points bondissent.",
      'De petites bulles sonores et une légère vibration à chaque geste\u00A0; les deux se coupent dans les Réglages.',
      'Un petit anneau sur les points qui portent une note.',
      "Bouton «\u00A0Aujourd'hui\u00A0»\u00A0: un tap ouvre la journée en cours.",
      "Réglages → Contact\u00A0: une idée, un bug ou une question depuis l'app.",
    ],
    Language.en: [
      "Guided first tracker: pick a template, set today's dot, done.",
      'The app moves: trackers open out of their card, dots pop.',
      'Soft bubble sounds and a light vibration at each gesture; both switch off in Settings.',
      'A small ring on the dots that carry a note.',
      '"Today" button: one tap opens today\'s day.',
      'Settings → Contact: an idea, a bug or a question from the app.',
    ],
    Language.zhCN: [
      '引导式首个追踪器：选一个模板，填上今天的点，开始。',
      '应用会动了：追踪器从卡片中展开，点会轻轻一跳。',
      '每个手势都有轻柔的泡泡音效和轻微震动；两者都可在设置中关闭。',
      '带有备注的点会显示一个小圆环。',
      '“今天”按钮：一键打开今天。',
      '设置 → 联系我们：在应用内发送想法、bug 或问题。',
    ],
    Language.zhTW: [
      '引導式首個追蹤器：選一個模板，填上今天的點，開始。',
      '應用程式會動了：追蹤器從卡片中展開，點會輕輕一跳。',
      '每個手勢都有輕柔的泡泡音效和輕微震動；兩者都可在設定中關閉。',
      '帶有備註的點會顯示一個小圓環。',
      '「今天」按鈕：一鍵打開今天。',
      '設定 → 聯絡我們：在應用程式內傳送想法、bug 或問題。',
    ],
  },
};

List<String>? whatsNewFor(String version, Language lang) => whatsNew[version]?[lang];

/// Debug only (never in a release build): show the box at every launch,
/// with the newest entry, whatever the running version says. Flip to false
/// when done looking at it.
const bool debugAlwaysShowWhatsNew = false;

/// The newest version that has an entry (what the debug flag shows).
String whatsNewLatestVersion() {
  final versions = whatsNew.keys.toList()
    ..sort((a, b) {
      final pa = a.split('.').map(int.parse).toList();
      final pb = b.split('.').map(int.parse).toList();
      for (var i = 0; i < 3; i++) {
        final c = pa[i].compareTo(pb[i]);
        if (c != 0) return c;
      }
      return 0;
    });
  return versions.last;
}

/// Show the box once after an update: never twice for the same version,
/// never for a version without notes. With nothing recorded yet, a fresh
/// install shows nothing (the first-tracker flow has the stage) while an
/// account that already has cells is an update from a version without the
/// box (≤ 1.3.0) and sees it.
bool shouldShowWhatsNew({
  required String? seenVersion,
  required String currentVersion,
  required bool hasNotes,
  required bool existingUser,
}) {
  if (!hasNotes) return false;
  if (seenVersion == null) return existingUser;
  return seenVersion != currentVersion;
}
