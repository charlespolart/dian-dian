import 'tracker_settings.dart';

class PageModel {
  final String id;
  final String userId;
  final String title;
  final int year;
  final int position;
  final List<List<String>>? palette;
  final String createdAt;

  /// Its days filled among the last 90, by their own date (the server's and
  /// the copy's count agree), and the last cell date: what "most active"
  /// means for the free-tier lock.
  final int recentCells;
  final String? lastCellAt;

  /// The user's choice of trackers that stay open on a free account over
  /// the limit (none chosen → the most active ones).
  final bool keepFree;

  /// Its settings (chantier 5): how it is coloured (null: never asked,
  /// counted as every day), whether its colours go from more to less (null:
  /// never asked), its reminder, the template it was made from and which of
  /// its forms, whether it estimates the next time, and when its cadence was
  /// confirmed (ISO, null: never).
  final Cadence? cadence;
  final bool? scale;
  final Reminder reminder;
  final String? template;
  final TemplateForm? templateForm;
  final bool estimate;
  final String? fillConfirmedAt;

  /// The rhythm's chosen subject (lot 2): one of its legends; null, or a
  /// legend no longer there: the default subject.
  final String? rhythmLegendId;

  /// A Cycle tracker: when the person consented to keeping its health data
  /// (ISO; open points, 2026-12-08). Null for every other.
  final String? healthConsentAt;

  const PageModel({
    required this.id,
    required this.userId,
    required this.title,
    required this.year,
    required this.position,
    this.palette,
    required this.createdAt,
    this.recentCells = 0,
    this.lastCellAt,
    this.keepFree = false,
    this.cadence,
    this.scale,
    this.reminder = Reminder.evening,
    this.template,
    this.templateForm,
    this.estimate = false,
    this.fillConfirmedAt,
    this.rhythmLegendId,
    this.healthConsentAt,
  });

  factory PageModel.fromJson(Map<String, dynamic> json) {
    return PageModel(
      id: json['id'] as String,
      userId: (json['userId'] ?? json['user_id'] ?? '') as String,
      title: (json['title'] ?? 'Tracker') as String,
      year: (json['year'] ?? DateTime.now().year) as int,
      position: (json['position'] ?? 0) as int,
      palette: json['palette'] != null
          ? (json['palette'] as List<dynamic>)
              .map((row) =>
                  (row as List<dynamic>).map((c) => c as String).toList())
              .toList()
          : null,
      createdAt: (json['createdAt'] ?? json['created_at'] ?? '') as String,
      recentCells: (json['recentCells'] ?? 0) as int,
      lastCellAt: json['lastCellAt'] as String?,
      keepFree: (json['keepFree'] ?? json['keep_free'] ?? false) as bool,
      cadence: Cadence.parse(json['cadence']),
      scale: json['scale'] as bool?,
      reminder: Reminder.parse(json['reminder']),
      template: json['template'] as String?,
      templateForm: TemplateForm.parse(json['templateForm']),
      estimate: (json['estimate'] ?? false) as bool,
      fillConfirmedAt: json['fillConfirmedAt'] as String?,
      rhythmLegendId: json['rhythmLegendId'] as String?,
      healthConsentAt: json['healthConsentAt'] as String?,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'userId': userId,
      'title': title,
      'year': year,
      'position': position,
      'palette': palette,
      'createdAt': createdAt,
      'recentCells': recentCells,
      'lastCellAt': lastCellAt,
      'keepFree': keepFree,
      'cadence': cadence?.name,
      'scale': scale,
      'reminder': reminder.name,
      'template': template,
      'templateForm': templateForm?.wire,
      'estimate': estimate,
      'fillConfirmedAt': fillConfirmedAt,
      'rhythmLegendId': rhythmLegendId,
      'healthConsentAt': healthConsentAt,
    };
  }

  PageModel copyWith({
    String? id,
    String? userId,
    String? title,
    int? year,
    int? position,
    List<List<String>>? palette,
    String? createdAt,
    int? recentCells,
    String? lastCellAt,
    bool? keepFree,
    Cadence? cadence,
    bool? scale,
    Reminder? reminder,
    bool? estimate,
    String? fillConfirmedAt,
  }) {
    return PageModel(
      id: id ?? this.id,
      userId: userId ?? this.userId,
      title: title ?? this.title,
      year: year ?? this.year,
      position: position ?? this.position,
      palette: palette ?? this.palette,
      createdAt: createdAt ?? this.createdAt,
      recentCells: recentCells ?? this.recentCells,
      lastCellAt: lastCellAt ?? this.lastCellAt,
      keepFree: keepFree ?? this.keepFree,
      cadence: cadence ?? this.cadence,
      scale: scale ?? this.scale,
      reminder: reminder ?? this.reminder,
      template: template,
      templateForm: templateForm,
      estimate: estimate ?? this.estimate,
      fillConfirmedAt: fillConfirmedAt ?? this.fillConfirmedAt,
      rhythmLegendId: rhythmLegendId,
      healthConsentAt: healthConsentAt,
    );
  }

  /// The same tracker with [legendId] as its rhythm's subject (null: the default).
  PageModel withRhythmSubject(String? legendId) => PageModel.fromJson({...toJson(), 'rhythmLegendId': legendId, 'year': year});
}
