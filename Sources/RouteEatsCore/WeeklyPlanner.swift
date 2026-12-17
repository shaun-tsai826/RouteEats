import Foundation

public enum Effort: String, Codable, CaseIterable, Sendable {
    case near, medium, far
}

public struct WeeklySettings: Codable, Equatable, Sendable {
    /// ISO 星期：1 = 週一 … 7 = 週日。
    public var pickWeekday: Int = 5
    public var effort: Effort = .medium
    public var nearKm: Double = 3
    public var mediumKm: Double = 10
    public var farKm: Double = 30
    public var cooldownWeeks: Int = 4
    public var includeVisited: Bool = false

    public init() {}
}

public enum WeeklyPickState: String, Codable, Sendable {
    case recommended, accepted, completed, skipped
}

public struct WeeklyPick: Codable, Identifiable, Equatable, Sendable {
    public var id: UUID
    public var weekKey: String
    public var createdAt: Date
    public var clusterID: UUID
    public var memberIDs: [UUID]
    /// 產生當下的店名快照，店家被刪除後仍可顯示摘要。
    public var memberNames: [String]
    public var centroid: Coordinate
    public var distanceKm: Double
    public var effort: Effort
    public var state: WeeklyPickState
    public var scheduledDate: Date?
    public var went: Bool?
    public var rating: Int?
    public var note: String
    public var reportedAt: Date?

    public init(weekKey: String, createdAt: Date, cluster: FoodCluster, memberNames: [String], distanceKm: Double, effort: Effort) {
        id = UUID()
        self.weekKey = weekKey
        self.createdAt = createdAt
        clusterID = cluster.id
        memberIDs = cluster.memberIDs
        self.memberNames = memberNames
        centroid = cluster.centroid
        self.distanceKm = distanceKm
        self.effort = effort
        state = .recommended
        note = ""
    }
}

public enum WeeklyPlanner {
    public static var calendar: Calendar {
        var c = Calendar(identifier: .iso8601)
        c.timeZone = .current
        return c
    }

    public static func weekKey(for date: Date) -> String {
        let comps = calendar.dateComponents([.yearForWeekOfYear, .weekOfYear], from: date)
        return String(format: "%04d-W%02d", comps.yearForWeekOfYear ?? 0, comps.weekOfYear ?? 0)
    }

    /// 1 = 週一 … 7 = 週日。
    public static func isoWeekday(_ date: Date) -> Int {
        let w = calendar.component(.weekday, from: date) // 1 = 週日
        return (w + 5) % 7 + 1
    }

    public static func currentPick(_ picks: [WeeklyPick], now: Date) -> WeeklyPick? {
        let key = weekKey(for: now)
        return picks.last { $0.weekKey == key }
    }

    /// 本週還沒推薦，且已到推薦日。
    public static func isDue(now: Date, settings: WeeklySettings, picks: [WeeklyPick]) -> Bool {
        currentPick(picks, now: now) == nil && isoWeekday(now) >= settings.pickWeekday
    }

    /// 接受了但還沒回報、且不是本週的探險。
    public static func pendingReports(_ picks: [WeeklyPick], now: Date) -> [WeeklyPick] {
        let key = weekKey(for: now)
        return picks.filter { $0.state == .accepted && $0.weekKey != key }
    }

    public static func band(_ effort: Effort, _ s: WeeklySettings) -> ClosedRange<Double> {
        switch effort {
        case .near: return 0...(s.nearKm * 1000)
        case .medium: return (s.nearKm * 1000)...(s.mediumKm * 1000)
        case .far: return (s.mediumKm * 1000)...(s.farKm * 1000)
        }
    }

    /// 冷卻期內推薦過（未略過）的店家，不再重複推薦。
    public static func cooldownMembers(_ picks: [WeeklyPick], settings: WeeklySettings, now: Date) -> Set<UUID> {
        let since = now.addingTimeInterval(-Double(settings.cooldownWeeks * 7 * 86_400))
        return Set(picks.filter { $0.createdAt >= since && $0.state != .skipped }.flatMap(\.memberIDs))
    }

    public static func candidates(
        clusters: [FoodCluster], home: Coordinate, settings: WeeklySettings,
        picks: [WeeklyPick], now: Date, excluding: Set<UUID> = []
    ) -> [FoodCluster] {
        let range = band(settings.effort, settings)
        let cooled = cooldownMembers(picks, settings: settings, now: now)
        return clusters.filter { c in
            !excluding.contains(c.id)
                && range.contains(Geo.distance(home, c.centroid))
                && cooled.isDisjoint(with: c.memberIDs)
        }
    }

    public static func choose<G: RandomNumberGenerator>(
        clusters: [FoodCluster], home: Coordinate, settings: WeeklySettings,
        picks: [WeeklyPick], now: Date, excluding: Set<UUID> = [], using rng: inout G
    ) -> FoodCluster? {
        candidates(clusters: clusters, home: home, settings: settings, picks: picks, now: now, excluding: excluding)
            .randomElement(using: &rng)
    }

    public struct Stats: Equatable, Sendable {
        public var accepted = 0
        public var completed = 0
    }

    public static func stats(_ picks: [WeeklyPick], now: Date, days: Int = 30) -> Stats {
        let since = now.addingTimeInterval(-Double(days * 86_400))
        var s = Stats()
        for p in picks where p.createdAt >= since {
            if p.state == .accepted || p.state == .completed { s.accepted += 1 }
            if p.state == .completed && p.went == true { s.completed += 1 }
        }
        return s
    }
}

/// 可重現的亂數產生器（測試用）。
public struct SeededGenerator: RandomNumberGenerator {
    var state: UInt64
    public init(seed: UInt64) { state = seed &+ 0x9E37_79B9_7F4A_7C15 }
    public mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}
