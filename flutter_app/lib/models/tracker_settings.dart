/// How a tracker is coloured (chantier 5): every day, even the days without
/// — an empty day is « not noted yet » —, or only the days it happens — an
/// empty day is « nothing that day ». Null on a tracker: never asked,
/// counted as [daily].
enum Cadence {
  daily,
  occasional;

  static Cadence? parse(Object? v) => switch (v) {
        'daily' => Cadence.daily,
        'occasional' => Cadence.occasional,
        _ => null,
      };
}

/// When a tracker reminds (spec 2026-11-23-reminders-design.md): never, in
/// the morning, in the evening.
enum Reminder {
  none,
  morning,
  evening;

  static Reminder parse(Object? v) => switch (v) {
        'none' => Reminder.none,
        'morning' => Reminder.morning,
        _ => Reminder.evening,
      };
}

/// Which legend of a template a tracker was made with: the one of today
/// ([fresh]), or the one app 1.4.0 made ([old]) — a form of the template
/// too, with its own places (CONFIRMATION, point 17).
enum TemplateForm {
  fresh('new'),
  old('old');

  const TemplateForm(this.wire);
  final String wire;

  static TemplateForm? parse(Object? v) => switch (v) {
        'new' => TemplateForm.fresh,
        'old' => TemplateForm.old,
        _ => null,
      };
}
