import '../models/tracker_settings.dart';
import 'tracker_catalogue.dart';

/// The settings a tracker is created with (chantier 5): those of a template
/// (and of each of its colours), those of one's own tracker, or those of
/// « Autre… » of the first-tracker flow.
class NewTrackerSettings {
  final Cadence? cadence;
  final bool? scale;
  final Reminder reminder;
  final String? template;
  final TemplateForm? templateForm;
  final bool estimate;

  /// A Cycle tracker: the person consented to keeping its health data (open
  /// points, 2026-12-08). A Cycle is never made without it.
  final bool healthConsent;

  /// Each colour's, in order (a template's form); empty: the defaults.
  final List<TemplateLegend> legends;

  const NewTrackerSettings({
    this.cadence,
    this.scale,
    this.reminder = Reminder.evening,
    this.template,
    this.templateForm,
    this.estimate = false,
    this.healthConsent = false,
    this.legends = const [],
  });

  /// A template's form of today, with what its sheet changed.
  factory NewTrackerSettings.template(TrackerTemplate t, {Cadence? cadence, Reminder? reminder, bool? estimate, bool healthConsent = false}) =>
      NewTrackerSettings(
        cadence: cadence ?? t.cadence,
        scale: t.scale,
        reminder: reminder ?? t.reminder,
        template: t.id,
        templateForm: TemplateForm.fresh,
        estimate: estimate ?? t.estimate,
        healthConsent: healthConsent,
        legends: t.form(TemplateForm.fresh),
      );

  /// One's own tracker: its cadence answered, its reminder following it;
  /// its order asked at its second colour.
  factory NewTrackerSettings.custom(Cadence cadence) =>
      NewTrackerSettings(cadence: cadence, reminder: cadence == Cadence.daily ? Reminder.evening : Reminder.none);

  /// « Autre… » of the first-tracker flow, its colours made on the screen
  /// (Charles, 2026-12-10): every day, reminded in the evening, without a
  /// template; its order asked by the legend window, as for one's own.
  static const other = NewTrackerSettings(cadence: Cadence.daily);

  /// What `page.create` carries of them.
  Map<String, dynamic> get wire => {
        if (cadence != null) 'cadence': cadence!.name,
        if (scale != null) 'scale': scale,
        'reminder': reminder.name,
        if (template != null && templateForm != null) ...{'template': template, 'templateForm': templateForm!.wire},
        if (estimate) 'estimate': true,
        if (healthConsent) 'healthConsent': true,
      };

  /// A Cycle without its consent: never made.
  bool get missesConsent => template == 'cycle' && !healthConsent;

  /// What the colour at [index] carries of them in `page.create`.
  Map<String, dynamic> legendWire(int index) => index >= legends.length
      ? const {}
      : {'inScale': legends[index].inScale, 'nothing': legends[index].nothing, if (template != null) 'templateSlot': index};
}
