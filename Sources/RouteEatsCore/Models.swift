import Foundation

public struct Coordinate: Codable, Hashable, Sendable {
    public var latitude: Double
    public var longitude: Double

    public init(latitude: Double, longitude: Double) {
        self.latitude = latitude
        self.longitude = longitude
    }

    public var isValid: Bool {
        (-90...90).contains(latitude) && (-180...180).contains(longitude)
            && !(latitude == 0 && longitude == 0)
    }
}

/// 一張從 Google 地圖匯入的清單（例如「想去的地點」、「避雷」）。
public struct PlaceList: Codable, Identifiable, Hashable, Sendable {
    public enum Kind: String, Codable, CaseIterable, Sendable {
        case normal   // 推薦：會出現在規劃中
        case avoid    // 避雷：規劃時一律避開
    }

    public var id: UUID
    public var name: String
    public var kind: Kind
    public var importedAt: Date
    /// 來自別人的分享清單時，記錄清單 ID、建立者與原始連結，供重新整理。
    public var sharedListID: String?
    public var sharedOwner: String?
    public var sourceURL: String?
    /// 分享清單只保留看得出是餐飲的店（類別不是「未分類」）。
    public var foodOnly: Bool?

    public init(id: UUID = UUID(), name: String, kind: Kind, importedAt: Date = Date()) {
        self.id = id
        self.name = name
        self.kind = kind
        self.importedAt = importedAt
    }

    public var isShared: Bool { sharedListID != nil }

    /// 依清單名稱猜測是不是避雷清單。
    public static func guessKind(forName name: String) -> Kind {
        let keywords = ["避雷", "踩雷", "雷店", "地雷", "不推", "不要去", "別去", "黑名單"]
        return keywords.contains(where: { name.contains($0) }) ? .avoid : .normal
    }
}

public enum PlaceStatus: String, Codable, CaseIterable, Sendable {
    case want           // 想去
    case visited        // 去過
    case notInterested  // 不想去了
    case closed         // 已歇業
}

public enum CoordSource: String, Codable, Sendable {
    case none           // 尚無座標
    case googleURL      // Takeout 網址內含座標
    case googleResolved // 從 Google 地圖頁面轉址取得
    case appleSearch    // 以 Apple 地圖搜尋店名取得（需確認）
    case manual         // 手動輸入
}

public struct Place: Codable, Identifiable, Hashable, Sendable {
    public var id: UUID
    /// 去重用的鍵：Google 地點代碼優先，其次網址，最後店名。
    public var key: String
    public var name: String
    public var googleName: String?
    public var googleURL: String?
    public var placeCode: String?
    public var listIDs: Set<UUID>
    public var category: String
    public var address: String?
    public var latitude: Double?
    public var longitude: Double?
    public var coordSource: CoordSource
    public var coordVerified: Bool
    public var status: PlaceStatus
    public var rating: Int?
    public var originalNote: String
    public var personalNote: String
    public var tags: [String]
    public var visitedDate: Date?
    public var lastClosureCheck: Date?
    public var createdAt: Date
    public var updatedAt: Date

    public init(
        id: UUID = UUID(), key: String, name: String, googleURL: String? = nil,
        placeCode: String? = nil, listIDs: Set<UUID> = [], category: String = Category.uncategorized,
        coordinate: Coordinate? = nil, coordSource: CoordSource = .none, coordVerified: Bool = false,
        status: PlaceStatus = .want, originalNote: String = "", tags: [String] = [], now: Date = Date()
    ) {
        self.id = id
        self.key = key
        self.name = name
        self.googleURL = googleURL
        self.placeCode = placeCode
        self.listIDs = listIDs
        self.category = category
        self.latitude = coordinate?.latitude
        self.longitude = coordinate?.longitude
        self.coordSource = coordinate == nil ? .none : coordSource
        self.coordVerified = coordinate == nil ? false : coordVerified
        self.status = status
        self.rating = nil
        self.originalNote = originalNote
        self.personalNote = ""
        self.tags = tags
        self.createdAt = now
        self.updatedAt = now
    }

    public var coordinate: Coordinate? {
        get {
            guard let latitude, let longitude else { return nil }
            return Coordinate(latitude: latitude, longitude: longitude)
        }
        set {
            latitude = newValue?.latitude
            longitude = newValue?.longitude
        }
    }

    public mutating func setCoordinate(_ c: Coordinate?, source: CoordSource, verified: Bool) {
        coordinate = c
        coordSource = c == nil ? .none : source
        coordVerified = c == nil ? false : verified
    }

    /// 缺座標或座標待確認，需要使用者處理。
    public var needsFix: Bool { coordinate == nil || !coordVerified }
}

public struct SavedLocation: Codable, Hashable, Sendable {
    public var name: String
    public var coordinate: Coordinate

    public init(name: String, coordinate: Coordinate) {
        self.name = name
        self.coordinate = coordinate
    }
}

public enum VisitFilter: String, Codable, CaseIterable, Sendable {
    case newOnly      // 只看新店（想去）
    case both         // 新店加舊店
    case visitedOnly  // 只看舊店（去過）
}

public struct PlanningFilter: Codable, Equatable, Sendable {
    public var visitFilter: VisitFilter = .both
    /// 不納入規劃的一般清單。
    public var excludedListIDs: Set<UUID> = []
    /// nil 表示全部類別。
    public var category: String? = nil

    public init() {}
}

public struct AppSettings: Codable, Equatable, Sendable {
    public var home: SavedLocation?
    public var clusterRadius: Double = 300
    public var minClusterSize: Int = 3
    public var corridorMeters: Double = 500
    public var exploreMaxKm: Double = 5
    public var useAppleSearchFallback: Bool = true
    public var planning = PlanningFilter()
    public var weekly = WeeklySettings()

    public init() {}
}

public struct AppData: Codable, Equatable, Sendable {
    public static let currentVersion = 1

    public var version: Int = AppData.currentVersion
    public var lists: [PlaceList] = []
    public var places: [Place] = []
    public var settings = AppSettings()
    public var weeklyPicks: [WeeklyPick] = []
    public var recentLocations: [SavedLocation] = []

    public init() {}

    public var avoidListIDs: Set<UUID> {
        Set(lists.filter { $0.kind == .avoid }.map(\.id))
    }

    public func eligibility(_ filter: PlanningFilter? = nil) -> Eligibility {
        let f = filter ?? settings.planning
        return Eligibility(
            avoidListIDs: avoidListIDs, excludedListIDs: f.excludedListIDs,
            visitFilter: f.visitFilter, category: f.category)
    }
}

/// 判斷一家店能不能出現在推薦與規劃中。
public struct Eligibility: Sendable {
    public let avoidListIDs: Set<UUID>
    public let excludedListIDs: Set<UUID>
    public let visitFilter: VisitFilter
    public let category: String?

    public init(avoidListIDs: Set<UUID>, excludedListIDs: Set<UUID> = [], visitFilter: VisitFilter = .both, category: String? = nil) {
        self.avoidListIDs = avoidListIDs
        self.excludedListIDs = excludedListIDs
        self.visitFilter = visitFilter
        self.category = category
    }

    /// 只要出現在任何一張避雷清單，就算避雷店。
    public func isAvoided(_ p: Place) -> Bool {
        !p.listIDs.isDisjoint(with: avoidListIDs)
    }

    public func accepts(_ p: Place) -> Bool {
        guard p.coordinate != nil, !isAvoided(p) else { return false }
        if !p.listIDs.isEmpty && p.listIDs.subtracting(excludedListIDs).isEmpty { return false }
        if let category, p.category != category { return false }
        switch p.status {
        case .closed, .notInterested: return false
        case .want: return visitFilter != .visitedOnly
        case .visited: return visitFilter != .newOnly
        }
    }
}
