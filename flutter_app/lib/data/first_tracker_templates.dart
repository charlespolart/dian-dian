import '../models/tracker_settings.dart';
import '../providers/language_provider.dart';
import 'new_tracker.dart';
import 'tracker_catalogue.dart';

/// The tiles of the first-tracker flow: five templates of the catalogue, as
/// they are today (labels and settings, chantier 5), and « Autre… ». The
/// spec keeps six tiles on the welcome screen; the other templates are
/// offered by « + ». Charles, 2026-12-10, from the first trackers made in
/// prod since 1.4.0 (157 accounts: Mood 28, Study 21 typed by hand in
/// « Autre… », Sleep 20, Reading 17, Exercise 8, Habits 5, Cycle 0): Study
/// replaces Habits, the tiles in that order. Cycle stays in « + »: its
/// consent window would be the first gesture's.
class FirstTrackerTemplate {
  final String id;

  /// « Autre… »: the user types the title; legends are Yes / A little / No.
  final bool customTitle;

  const FirstTrackerTemplate({required this.id, this.customTitle = false});

  /// « Autre… »'s colours, as in app 1.4.0.
  static const _otherColors = ['#8CE99A', '#FFEC99', '#FFA8A8'];

  /// Its template; null for « Autre… ».
  TrackerTemplate? get template => customTitle ? null : templateById(id);

  List<String> get colors => [for (final l in template?.form(TemplateForm.fresh) ?? const <TemplateLegend>[]) l.color, if (customTitle) ..._otherColors];

  int get legendCount => colors.length;

  /// « Autre… »'s title and labels (≤ 35 and 30 characters in every language).
  String get titleKey => 'firstTracker.tpl.$id.title';
  String labelKey(int index) => 'firstTracker.tpl.$id.$index';

  /// The tracker's title, also the tile label.
  String title(LanguageProvider lang) => template?.title(lang.lang) ?? lang.t(titleKey);

  /// The legends to create, in the current language.
  List<({String color, String label})> legends(LanguageProvider lang) {
    final t = template;
    if (t == null) return [for (var i = 0; i < _otherColors.length; i++) (color: _otherColors[i], label: lang.t(labelKey(i)))];
    return [for (final l in t.form(TemplateForm.fresh)) (color: l.color, label: l.label(lang.lang))];
  }

  /// The settings it is created with.
  NewTrackerSettings get settings => template == null ? NewTrackerSettings.other : NewTrackerSettings.template(template!);
}

const firstTrackerTemplates = <FirstTrackerTemplate>[
  FirstTrackerTemplate(id: 'mood'),
  FirstTrackerTemplate(id: 'study'),
  FirstTrackerTemplate(id: 'sleep'),
  FirstTrackerTemplate(id: 'reading'),
  FirstTrackerTemplate(id: 'exercise'),
  FirstTrackerTemplate(id: 'other', customTitle: true),
];
