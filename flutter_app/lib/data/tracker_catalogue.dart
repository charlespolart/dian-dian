import '../models/tracker_settings.dart';
import '../providers/language_provider.dart';
import 'tracker_catalogue_data.dart';

/// One colour of a template's legend, top to bottom.
class TemplateLegend {
  TemplateLegend(this._data);
  final Map<String, dynamic> _data;

  String get color => _data['color'] as String;
  String label(Language lang) => (_data['labels'] as Map)[LanguageProvider.tagOf(lang)] as String;

  /// False: apart — never in a level (Repos, Malade).
  bool get inScale => _data['inScale'] as bool;

  /// The colour that says « nothing » (Rien, Repos, 0 €).
  bool get nothing => _data['nothing'] as bool;

  /// What it is worth in minutes (Sommeil 9 h et + = 540), for a form whose
  /// labels say an amount; null otherwise (an old form, Dépenses).
  int? get value => (_data['value'] as num?)?.toInt();
}

/// A tracker template (chantier 5, spec « Les modèles »).
class TrackerTemplate {
  TrackerTemplate(this._data);
  final Map<String, dynamic> _data;

  String get id => _data['id'] as String;
  Cadence get cadence => Cadence.parse(_data['cadence'])!;
  bool get scale => _data['scale'] as bool;
  Reminder get reminder => Reminder.parse(_data['reminder']);
  bool get estimate => _data['estimate'] as bool;
  String title(Language lang) => (_data['title'] as Map)[LanguageProvider.tagOf(lang)] as String;

  /// A line of use under the legend (Sommeil: « Arrondi à l'heure… »), or none.
  String? usage(Language lang) => (_data['usage'] as Map?)?[LanguageProvider.tagOf(lang)] as String?;

  /// The « Ses stats : … » line of its sheet (lot 2); without [estimate]
  /// (the sheet's switch off, or every day), no word of an estimate.
  String statsLine(Language lang, {bool estimate = true}) =>
      ((estimate ? null : _data['statsWithoutEstimate']) ?? _data['stats'] as Map)[LanguageProvider.tagOf(lang)] as String;

  Map<String, dynamic> get _forms => _data['forms'] as Map<String, dynamic>;

  /// Its forms: today's, and app 1.4.0's when it differs.
  List<TemplateForm> get forms => [TemplateForm.fresh, if (hasOldForm) TemplateForm.old];
  bool get hasOldForm => _forms.containsKey('old');

  /// The legend of [form], top to bottom: a colour's place in it is its slot.
  List<TemplateLegend> form(TemplateForm form) =>
      [for (final l in (_forms[form.wire] ?? _forms['new']) as List) TemplateLegend(l as Map<String, dynamic>)];
}

/// The nine templates, in the order the app offers them.
final List<TrackerTemplate> trackerTemplates = [
  for (final t in trackerCatalogueData['templates'] as List) TrackerTemplate(t as Map<String, dynamic>),
];

TrackerTemplate? templateById(String? id) {
  for (final t in trackerTemplates) {
    if (t.id == id) return t;
  }
  return null;
}

/// A name as compared: spaces trimmed and collapsed, lower case, accents off.
String foldName(String s) {
  const from = 'àâäáãåçéèêëíìîïñóòôöõúùûüýÿœæ';
  const to = 'aaaaaaceeeeiiiinooooouuuuyyoa';
  final lower = s.trim().replaceAll(RegExp(r'\s+'), ' ').toLowerCase();
  final out = StringBuffer();
  for (final ch in lower.split('')) {
    final i = from.indexOf(ch);
    out.write(i < 0 ? ch : to[i]);
  }
  return out.toString();
}

/// The template whose name, in any of the four languages, is [name] —
/// case and accents aside (« sport », « etudes »): the create dialog
/// proposes it.
TrackerTemplate? templateNamed(String name) {
  final folded = foldName(name);
  if (folded.isEmpty) return null;
  for (final t in trackerTemplates) {
    for (final lang in Language.values) {
      if (foldName(t.title(lang)) == folded) return t;
    }
  }
  return null;
}
