import Foundation

public struct FoodCluster: Identifiable, Hashable, Sendable {
    /// 以中心店家的 id 作為聚落 id，同一份資料重算時保持穩定。
    public var id: UUID
    public var memberIDs: [UUID]
    public var centroid: Coordinate

    public var count: Int { memberIDs.count }

    public init(id: UUID, memberIDs: [UUID], centroid: Coordinate) {
        self.id = id
        self.memberIDs = memberIDs
        self.centroid = centroid
    }
}

public enum Clustering {
    /// 貪婪分群：每次取半徑內鄰居最多的店當中心，把它和鄰居組成一個聚落。
    /// 聚落直徑最多 2 × radius，確保步行可達（不像 DBSCAN 會一路串成整個商圈）。
    public static func cluster(
        _ points: [(id: UUID, coordinate: Coordinate)], radius: Double, minSize: Int
    ) -> (clusters: [FoodCluster], singles: [UUID]) {
        let n = points.count
        var neighbors = Array(repeating: [Int](), count: n)
        for i in 0..<n {
            for j in (i + 1)..<max(i + 1, n)
            where Geo.distance(points[i].coordinate, points[j].coordinate) <= radius {
                neighbors[i].append(j)
                neighbors[j].append(i)
            }
        }

        var assigned = Array(repeating: false, count: n)
        var clusters: [FoodCluster] = []
        while true {
            var bestIndex = -1, bestMembers: [Int] = []
            for i in 0..<n where !assigned[i] {
                let members = [i] + neighbors[i].filter { !assigned[$0] }
                if members.count > bestMembers.count
                    || (members.count == bestMembers.count && bestIndex >= 0
                        && points[i].id.uuidString < points[bestIndex].id.uuidString) {
                    bestIndex = i
                    bestMembers = members
                }
            }
            guard bestIndex >= 0, bestMembers.count >= max(2, minSize) else { break }
            for m in bestMembers { assigned[m] = true }
            let lat = bestMembers.map { points[$0].coordinate.latitude }.reduce(0, +) / Double(bestMembers.count)
            let lng = bestMembers.map { points[$0].coordinate.longitude }.reduce(0, +) / Double(bestMembers.count)
            clusters.append(FoodCluster(
                id: points[bestIndex].id,
                memberIDs: bestMembers.map { points[$0].id },
                centroid: Coordinate(latitude: lat, longitude: lng)))
        }
        let singles = (0..<n).filter { !assigned[$0] }.map { points[$0].id }
        return (clusters, singles)
    }
}

public enum RouteOrder {
    /// 直線距離下的最短拜訪順序（窮舉，適用 6 站以內）。回傳 stops 的索引順序。
    public static func optimize(origin: Coordinate, stops: [Coordinate], returnToOrigin: Bool) -> [Int] {
        guard stops.count > 1 else { return Array(stops.indices) }
        var best = Array(stops.indices), bestLength = Double.infinity
        for perm in permutations(Array(stops.indices)) {
            let len = length(origin: origin, stops: perm.map { stops[$0] }, returnToOrigin: returnToOrigin)
            if len < bestLength {
                bestLength = len
                best = perm
            }
        }
        return best
    }

    public static func length(origin: Coordinate, stops: [Coordinate], returnToOrigin: Bool) -> Double {
        var total = 0.0, current = origin
        for s in stops {
            total += Geo.distance(current, s)
            current = s
        }
        if returnToOrigin { total += Geo.distance(current, origin) }
        return total
    }

    static func permutations(_ items: [Int]) -> [[Int]] {
        guard items.count > 1 else { return [items] }
        var result: [[Int]] = []
        for (i, x) in items.enumerated() {
            var rest = items
            rest.remove(at: i)
            for p in permutations(rest) { result.append([x] + p) }
        }
        return result
    }
}

public enum GoogleLinks {
    public enum Mode: String, Sendable {
        case driving, walking, bicycling
        case twoWheeler = "two-wheeler"
    }

    static func text(_ c: Coordinate) -> String {
        String(format: "%.6f,%.6f", c.latitude, c.longitude)
    }

    /// Google 地圖導航網址（多站以 waypoints 帶入，順序即拜訪順序）。
    public static func directions(origin: Coordinate?, destination: Coordinate, waypoints: [Coordinate] = [], mode: Mode) -> URL? {
        var items = [
            URLQueryItem(name: "api", value: "1"),
            URLQueryItem(name: "destination", value: text(destination)),
            URLQueryItem(name: "travelmode", value: mode.rawValue),
        ]
        if let origin { items.append(URLQueryItem(name: "origin", value: text(origin))) }
        if !waypoints.isEmpty {
            items.append(URLQueryItem(name: "waypoints", value: waypoints.map(text).joined(separator: "|")))
        }
        var comps = URLComponents(string: "https://www.google.com/maps/dir/")
        comps?.queryItems = items
        return comps?.url
    }

    /// 依序拜訪 stops；returnToOrigin 時終點回到起點。
    public static func multiStop(origin: Coordinate, stops: [Coordinate], returnToOrigin: Bool, mode: Mode) -> URL? {
        guard let last = stops.last else { return nil }
        if returnToOrigin {
            return directions(origin: origin, destination: origin, waypoints: stops, mode: mode)
        }
        return directions(origin: origin, destination: last, waypoints: Array(stops.dropLast()), mode: mode)
    }
}
