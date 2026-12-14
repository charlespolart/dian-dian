/**
 * The landing page's words, in the four languages.
 *
 * They say what the store listings say, in the listings' own words wherever
 * a sentence exists there (flutter_app/docs/store-listing/, and the captions
 * of the store screenshots in marketing/store_screens.py): one wording to
 * keep true, not two. What the listings do not have (the « today » game, the
 * images' descriptions) is written here.
 */
export type Lang = 'en' | 'fr' | 'zh-CN' | 'zh-TW';
export const LANGS: Lang[] = ['en', 'fr', 'zh-CN', 'zh-TW'];

export type Copy = {
  title: string;
  desc: string;
  /** May hold a `<br>`. */
  h1: string;
  sub: string;
  cta: string;
  ctaPlay: string;
  note: string;
  heroAlt: string;
  /** The app's icon above the last store buttons (the one at the top stands by the name, silent). */
  iconAlt: string;
  /** The button of the phone's recording, by what a press does. */
  heroPause: string;
  heroPlay: string;
  today: {
    h: string;
    hint: string;
    done: string;
    /** « Today », for the dot's own name. */
    now: string;
    /** Monday first, as the app's month widget. */
    weekdays: string[];
  };
  trackers: { h: string; p: string; alt: string };
  day: { h: string; p: string; alt: string };
  zoom: { h: string; p: string; year: string; month: string; week: string };
  widgets: { h: string; p: string; alt: string };
  stats: { h: string; p: string; premium: string; stats: string; links: string };
  themes: { h: string; p: string; home: string; sakura: string; dark: string };
  way: { h: string; items: string[] };
  /** `tag` is the word on the store screenshots' own Premium badge. */
  premium: { tag: string; h: string; items: string[] };
  /** The last heading, and the one of the weeks around the New Year: `{year}` is replaced. */
  final: string;
  finalNewYear: string;
  privacy: string;
  terms: string;
  legal: string;
  contact: string;
  made: string;
  audience: string;
};

export const copy: Record<Lang, Copy> = {
  en: {
    title: 'Dian Dian — Year Tracker',
    desc: 'Dian Dian (点点) is a visual year tracker where every day becomes a colorful dot. Track your mood, sleep, habits or anything else. No ads, no account needed. Free on the App Store and Google Play.',
    h1: 'Color your year,<br>day by day.',
    sub: 'Track your mood, sleep, habits or anything else, and watch your year fill with color.',
    cta: 'Download on the App Store',
    ctaPlay: 'Get it on Google Play',
    note: 'Free. No ads. No account needed.',
    heroAlt: 'The app on a phone: a week of mood colored day by day, then the whole year as a grid of dots',
    iconAlt: 'The app’s icon: a cat’s face among colored dots',
    heroPause: 'Pause the recording',
    heroPlay: 'Play the recording',
    today: {
      h: 'How was today?',
      hint: 'Pick a color, then tap today’s dot.',
      done: 'One dot a day. The app keeps the year for you.',
      now: 'Today',
      weekdays: ['M', 'T', 'W', 'T', 'F', 'S', 'S'],
    },
    trackers: {
      h: 'Track anything',
      p: 'Ready-made trackers (Mood, Sleep, Exercise, Reading, Habits, Cycle, Study, Spending, Emotions), or your own with your own colors.',
      alt: 'Six trackers side by side, each one a year of colored dots',
    },
    day: {
      h: 'A color, a note',
      p: 'Select a legend, then tap to color days instantly. Add comments to remember what made each day special.',
      alt: 'The dialog of a day: five mood colors to choose from, and a note',
    },
    zoom: {
      h: 'From the year to the week',
      p: 'Zoom from the whole year to a month or a week.',
      year: 'Mood over the whole year',
      month: 'Mood over a month, one line a day',
      week: 'Mood over a week, with its notes',
    },
    widgets: {
      h: 'On your home screen',
      p: 'Widgets show your trackers at a glance. Color today’s dot without opening the app.',
      alt: 'Four home-screen widgets: today’s colors, the month, today’s dot, and the week of four trackers',
    },
    stats: {
      h: 'Stats that speak',
      p: 'Averages, streaks and trends, in plain words. Links between your trackers, found for you.',
      premium: 'Full stats come with Premium.',
      stats: 'The stats page of Mood: days noted, streak, and the month’s average in words',
      links: 'Links found between Mood and the other trackers',
    },
    themes: {
      h: 'Make it yours',
      p: '7 themes including dark mode.',
      home: 'The trackers in the default theme',
      sakura: 'The same trackers in the pink Sakura theme',
      dark: 'The same trackers in the dark Midnight theme',
    },
    way: {
      h: 'Your way',
      items: [
        'No ads, for everyone',
        'No account needed to start',
        'Works offline: everything is saved on your phone and syncs as soon as the network is back',
        'Create an account to find your trackers on all your devices',
        'Gentle reminders in the morning or the evening',
        'Available in English, French, 简体中文, and 繁體中文',
      ],
    },
    premium: {
      tag: 'Premium',
      h: 'Premium unlocks',
      items: [
        'Unlimited trackers (free: 3)',
        'Full stats: averages, trends, links between trackers, estimates',
        'All themes',
        'Animated cursors',
        'Image export',
      ],
    },
    final: 'Start with today’s dot.',
    finalNewYear: '{year} starts with one dot.',
    privacy: 'Privacy',
    terms: 'Terms',
    legal: 'Legal Notice',
    contact: 'Contact',
    made: 'Made with care by OVERRIDE — one pixel at a time.',
    audience: 'Audience measured without cookies',
  },
  fr: {
    title: 'Dian Dian — Tracker annuel',
    desc: 'Dian Dian (点点) est un tracker visuel de l’année où chaque jour devient un point coloré. Suivez votre humeur, votre sommeil, vos habitudes ou ce que vous voulez. Sans publicité, sans compte. Gratuit sur l’App Store et Google Play.',
    h1: 'Votre année<br>en couleurs.',
    sub: 'Suivez votre humeur, votre sommeil, vos habitudes ou ce que vous voulez, et regardez l’année se colorer.',
    cta: 'Télécharger sur l’App Store',
    ctaPlay: 'Disponible sur Google Play',
    note: 'Gratuit. Sans publicité. Sans compte.',
    heroAlt: 'L’app sur un téléphone : une semaine d’humeur coloriée jour après jour, puis l’année entière en grille de points',
    iconAlt: 'L’icône de l’app : une tête de chat entourée de points de couleur',
    heroPause: 'Mettre l’enregistrement en pause',
    heroPlay: 'Lire l’enregistrement',
    today: {
      h: 'Comment était votre journée ?',
      hint: 'Choisissez une couleur, puis touchez le point d’aujourd’hui.',
      done: 'Un point par jour. L’app garde l’année pour vous.',
      now: 'Aujourd’hui',
      weekdays: ['L', 'M', 'M', 'J', 'V', 'S', 'D'],
    },
    trackers: {
      h: 'Suivez ce que vous voulez',
      p: 'Des trackers prêts à l’emploi (Humeur, Sommeil, Sport, Lecture, Habitudes, Cycle, Études, Dépenses, Émotions), ou les vôtres avec vos couleurs.',
      alt: 'Six trackers côte à côte, chacun une année de points colorés',
    },
    day: {
      h: 'Une couleur, une note',
      p: 'Choisissez une légende, puis touchez les jours pour les colorier. Ajoutez un commentaire pour vous souvenir de ce qui a marqué chaque jour.',
      alt: 'La fenêtre d’un jour : cinq couleurs d’humeur au choix, et une note',
    },
    zoom: {
      h: 'De l’année à la semaine',
      p: 'Zoomez de l’année entière au mois ou à la semaine.',
      year: 'L’humeur sur l’année entière',
      month: 'L’humeur sur un mois, une ligne par jour',
      week: 'L’humeur sur une semaine, avec ses notes',
    },
    widgets: {
      h: 'Sur votre écran d’accueil',
      p: 'Des widgets pour voir vos trackers d’un coup d’œil. Le point du jour colorié sans ouvrir l’app.',
      alt: 'Quatre widgets d’écran d’accueil : les couleurs du jour, le mois, le point du jour et la semaine de quatre trackers',
    },
    stats: {
      h: 'Des stats qui parlent',
      p: 'Moyennes, séries et tendances, en toutes lettres. Les liens entre vos trackers, trouvés pour vous.',
      premium: 'Les stats complètes font partie de Premium.',
      stats: 'La page Stats de l’humeur : jours notés, série, et la moyenne du mois en toutes lettres',
      links: 'Les liens trouvés entre l’humeur et les autres trackers',
    },
    themes: {
      h: 'À votre image',
      p: '7 thèmes, dont un mode sombre.',
      home: 'Les trackers dans le thème par défaut',
      sakura: 'Les mêmes trackers dans le thème rose Sakura',
      dark: 'Les mêmes trackers dans le thème sombre Midnight',
    },
    way: {
      h: 'À votre façon',
      items: [
        'Aucune publicité, pour tout le monde',
        'Pas besoin de compte pour commencer',
        'Hors ligne, tout est enregistré sur le téléphone et se synchronise dès que le réseau revient',
        'Créez un compte pour retrouver vos trackers sur tous vos appareils',
        'Des rappels doux le matin ou le soir',
        'Disponible en anglais, français, 简体中文 et 繁體中文',
      ],
    },
    premium: {
      tag: 'Premium',
      h: 'Premium débloque',
      items: [
        'Trackers illimités (gratuit : 3)',
        'Les stats complètes : moyennes, tendances, liens entre trackers, estimations',
        'Tous les thèmes',
        'Les curseurs animés',
        'L’export en image',
      ],
    },
    final: 'Commencez par le point d’aujourd’hui.',
    finalNewYear: '{year} commence par un point.',
    privacy: 'Confidentialité',
    terms: 'CGU',
    legal: 'Mentions légales',
    contact: 'Contact',
    made: 'Fait avec soin par OVERRIDE — un pixel à la fois.',
    audience: 'Mesure d’audience sans cookie',
  },
  'zh-CN': {
    title: '点点 — 年度追踪器',
    desc: '点点 (Dian Dian) 是一款可视化的年度追踪器，每一天都会变成一个彩色的点。记录心情、睡眠、习惯或任何你想记录的事。没有广告，无需账户。App Store 与 Google Play 免费下载。',
    h1: '用颜色记录<br>每一天。',
    sub: '记录心情、睡眠、习惯或任何你想记录的事，看着一年慢慢填满色彩。',
    cta: '在 App Store 下载',
    ctaPlay: '在 Google Play 下载',
    note: '免费。没有广告。无需账户。',
    heroAlt: '手机上的应用：一整年的心情，排成一格格彩色的点',
    iconAlt: '应用的图标：彩色圆点围绕着的猫咪脸',
    heroPause: '暂停录屏',
    heroPlay: '播放录屏',
    today: {
      h: '今天过得怎么样？',
      hint: '选一个颜色，再点今天的点。',
      done: '一天一个点。这一年，应用替你记着。',
      now: '今天',
      weekdays: ['一', '二', '三', '四', '五', '六', '日'],
    },
    trackers: {
      h: '想记录什么都行',
      p: '现成的追踪器（心情、睡眠、运动、阅读、习惯、生理期、学习、花费、情绪），也可以用你自己的颜色创建。',
      alt: '六个追踪器并排，每个都是一整年的彩色点',
    },
    day: {
      h: '一个颜色，一句备注',
      p: '选择一个图例，轻点即可为日子上色。添加备注，记住每一天的特别之处。',
      alt: '某一天的对话框：五种心情颜色可选，还有一句备注',
    },
    zoom: {
      h: '从一年到一周',
      p: '从全年缩放到一个月或一周。',
      year: '全年的心情',
      month: '一个月的心情，每天一行',
      week: '一周的心情和备注',
    },
    widgets: {
      h: '就在主屏幕上',
      p: '小组件让你一眼看到你的追踪器。不用打开应用就能给今天的点上色。',
      alt: '四个主屏幕小组件：今天的颜色、本月、今天的点，以及四个追踪器的一周',
    },
    stats: {
      h: '会说话的统计',
      p: '平均值、连续天数和趋势，一目了然。自动发现追踪器之间的关联。',
      premium: '完整统计属于高级版。',
      stats: '心情的统计页面：已记录天数、连续天数，以及用文字说明的本月平均',
      links: '心情与其他追踪器之间的关联',
    },
    themes: {
      h: '随你喜欢',
      p: '7 种主题，包括深色模式。',
      home: '默认主题下的追踪器',
      sakura: '粉色樱花主题下的同一组追踪器',
      dark: '午夜深色主题下的同一组追踪器',
    },
    way: {
      h: '按你的方式',
      items: [
        '没有任何广告，所有人都一样',
        '无需账户即可开始',
        '支持离线：一切都保存在手机上，网络恢复后立即同步',
        '创建账户即可在所有设备上找到你的追踪器',
        '早上或晚上的温和提醒',
        '支持 English、Français、简体中文和繁體中文',
      ],
    },
    premium: {
      tag: '高级版',
      h: '高级版解锁',
      items: ['无限追踪器（免费版：3 个）', '完整统计：平均值、趋势、追踪器之间的关联、估计', '所有主题', '动态光标', '图片导出'],
    },
    final: '从今天的点开始。',
    finalNewYear: '{year}，从一个点开始。',
    privacy: '隐私',
    terms: '条款',
    legal: '法律声明',
    contact: '联系',
    made: '由 OVERRIDE 用心打造——一次一个像素。',
    audience: '无 Cookie 访问统计',
  },
  'zh-TW': {
    title: '點點 — 年度追蹤器',
    desc: '點點 (Dian Dian) 是一款視覺化的年度追蹤器，每一天都會變成一個彩色的點。記錄心情、睡眠、習慣或任何你想記錄的事。沒有廣告，無需帳戶。App Store 與 Google Play 免費下載。',
    h1: '用顏色記錄<br>每一天。',
    sub: '記錄心情、睡眠、習慣或任何你想記錄的事，看著一年慢慢填滿色彩。',
    cta: '在 App Store 下載',
    ctaPlay: '在 Google Play 下載',
    note: '免費。沒有廣告。無需帳戶。',
    heroAlt: '手機上的應用程式：一整年的心情，排成一格格彩色的點',
    iconAlt: '應用程式的圖示：彩色圓點圍繞著的貓咪臉',
    heroPause: '暫停錄影',
    heroPlay: '播放錄影',
    today: {
      h: '今天過得怎麼樣？',
      hint: '選一個顏色，再點今天的點。',
      done: '一天一個點。這一年，應用程式替你記著。',
      now: '今天',
      weekdays: ['一', '二', '三', '四', '五', '六', '日'],
    },
    trackers: {
      h: '想記錄什麼都行',
      p: '現成的追蹤器（心情、睡眠、運動、閱讀、習慣、生理期、學習、花費、情緒），也可以用你自己的顏色建立。',
      alt: '六個追蹤器並排，每個都是一整年的彩色點',
    },
    day: {
      h: '一個顏色，一句備註',
      p: '選擇一個圖例，輕點即可為日子上色。新增備註，記住每一天的特別之處。',
      alt: '某一天的對話框：五種心情顏色可選，還有一句備註',
    },
    zoom: {
      h: '從一年到一週',
      p: '從全年縮放到一個月或一週。',
      year: '全年的心情',
      month: '一個月的心情，每天一行',
      week: '一週的心情和備註',
    },
    widgets: {
      h: '就在主畫面上',
      p: '小工具讓你一眼看到你的追蹤器。不用開啟應用程式就能幫今天的點上色。',
      alt: '四個主畫面小工具：今天的顏色、本月、今天的點，以及四個追蹤器的一週',
    },
    stats: {
      h: '會說話的統計',
      p: '平均值、連續天數和趨勢，一目了然。自動發現追蹤器之間的關聯。',
      premium: '完整統計屬於進階版。',
      stats: '心情的統計頁面：已記錄天數、連續天數，以及用文字說明的本月平均',
      links: '心情與其他追蹤器之間的關聯',
    },
    themes: {
      h: '隨你喜歡',
      p: '7 種主題，包括深色模式。',
      home: '預設主題下的追蹤器',
      sakura: '粉色櫻花主題下的同一組追蹤器',
      dark: '午夜深色主題下的同一組追蹤器',
    },
    way: {
      h: '依你的方式',
      items: [
        '沒有任何廣告，所有人都一樣',
        '無需帳戶即可開始',
        '支援離線：一切都儲存在手機上，網路恢復後立即同步',
        '建立帳戶即可在所有裝置上找到你的追蹤器',
        '早上或晚上的溫和提醒',
        '支援 English、Français、简体中文和繁體中文',
      ],
    },
    premium: {
      tag: '進階版',
      h: '進階版解鎖',
      items: ['無限追蹤器（免費版：3 個）', '完整統計：平均值、趨勢、追蹤器之間的關聯、估計', '所有主題', '動態游標', '圖片匯出'],
    },
    final: '從今天的點開始。',
    finalNewYear: '{year}，從一個點開始。',
    privacy: '隱私',
    terms: '條款',
    legal: '法律聲明',
    contact: '聯繫',
    made: '由 OVERRIDE 用心打造——一次一個像素。',
    audience: '無 Cookie 流量統計',
  },
};
