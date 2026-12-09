import AppIntents
import WidgetKit

/// A tracker to show (spec « Choisir le tracker »): the open trackers of
/// the summary, in the app's order, a Cycle included — the person chooses
/// it. Locked trackers are not in the summary.
struct TrackerEntity: AppEntity {
  let id: String
  let name: String

  static let typeDisplayRepresentation: TypeDisplayRepresentation = "Tracker"
  static let defaultQuery = TrackerQuery()

  var displayRepresentation: DisplayRepresentation { DisplayRepresentation(title: "\(name)") }
}

struct TrackerQuery: EntityQuery {
  private var trackers: [TrackerEntity] {
    (WidgetSummary.load()?.trackers ?? []).map { TrackerEntity(id: $0.id, name: $0.name) }
  }

  func entities(for identifiers: [TrackerEntity.ID]) async throws -> [TrackerEntity] {
    trackers.filter { identifiers.contains($0.id) }
  }

  func suggestedEntities() async throws -> [TrackerEntity] { trackers }

  /// None: the widget's own rule shows the first open tracker that is not a
  /// Cycle until one is chosen.
  func defaultResult() async -> TrackerEntity? { nil }
}

struct SelectTrackerIntent: WidgetConfigurationIntent {
  static let title: LocalizedStringResource = "Choose the tracker"

  @Parameter(title: "Tracker")
  var tracker: TrackerEntity?

  init() {}
}
