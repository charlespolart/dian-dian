import '../providers/language_provider.dart';

/// The single release's news (Charles, 2026-12-10). 2.0.0 went to TestFlight
/// only: 2.0.1 is its first version on the stores, and a phone coming from
/// 1.4.0 reads them under 2.0.1.
const _singleRelease = <Language, List<String>>{
  Language.fr: [
    "Des widgets sur l'écran d'accueil\u00A0: vos trackers d'un coup d'œil, et le point du jour colorié sans ouvrir l'app.",
    'Hors ligne, tout est enregistré sur le téléphone et part dès que le réseau revient.',
    'Plus besoin de compte\u00A0: continuez sans, ou connectez-vous avec un code reçu par e-mail.',
    'Une page Stats pour voir le rythme de vos trackers.',
    'Des rappels le matin ou le soir, pour ne pas oublier le point du jour.',
    "Le zoom\u00A0: d'un pincement, passez de l'année au mois ou à la semaine.",
  ],
  Language.en: [
    "Home-screen widgets: your trackers at a glance, and today's dot colored without opening the app.",
    'Offline, everything is saved on the phone and goes out as soon as the network is back.',
    'No account needed: carry on without one, or sign in with a code sent by email.',
    'A Stats page to see the rhythm of your trackers.',
    "Reminders in the morning or the evening, so today's dot is not forgotten.",
    'Zoom: pinch to go from the year to a month or a week.',
  ],
  Language.zhCN: [
    '主屏幕小组件：一眼看到你的追踪器，不用打开应用就能给今天的点上色。',
    '离线时，一切都保存在手机上，网络恢复后立即同步。',
    '不再需要账户：可以直接继续使用，也可以用邮件收到的验证码登录。',
    '新的统计页面，查看你的追踪器的节奏。',
    '早上或晚上的提醒，别忘了今天的点。',
    '缩放：双指捏合，从全年切换到一个月或一周。',
  ],
  Language.zhTW: [
    '主畫面小工具：一眼看到你的追蹤器，不用開啟應用程式就能幫今天的點上色。',
    '離線時，一切都儲存在手機上，網路恢復後立即同步。',
    '不再需要帳戶：可以直接繼續使用，也可以用電子郵件收到的驗證碼登入。',
    '新的統計頁面，查看你的追蹤器的節奏。',
    '早上或晚上的提醒，別忘了今天的點。',
    '縮放：雙指捏合，從全年切換到一個月或一週。',
  ],
};

/// What the "what's new" box shows after an update, per version and
/// language: three to six short bullets that matter to people (not the
/// plumbing), the store notes trimmed
/// (`docs/changelogs/<version>.md`). `release-app.sh` refuses to tag a
/// version without an entry here. A version with no entry shows nothing.
const whatsNew = <String, Map<Language, List<String>>>{
  '2.0.1': _singleRelease,
  '2.0.0': _singleRelease,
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
