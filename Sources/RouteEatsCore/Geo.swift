import Foundation

public enum Geo {
    static let earthRadius = 6_371_000.0

    /// 兩點的大圓距離（公尺）。
    public static func distance(_ a: Coordinate, _ b: Coordinate) -> Double {
        let lat1 = a.latitude * .pi / 180, lat2 = b.latitude * .pi / 180
        let dLat = lat2 - lat1
        let dLng = (b.longitude - a.longitude) * .pi / 180
        let h = sin(dLat / 2) * sin(dLat / 2) + cos(lat1) * cos(lat2) * sin(dLng / 2) * sin(dLng / 2)
        return 2 * earthRadius * asin(min(1, sqrt(h)))
    }

    public struct PolylineHit: Equatable, Sendable {
        /// 離路線的最短距離（公尺）。
        public var distance: Double
        /// 從起點沿路線到最近點的距離（公尺），用來排出沿途順序。
        public var along: Double
    }

    /// 點到折線的最短距離；在點附近以等距圓柱投影近似，城市尺度誤差可忽略。
    public static func distanceToPolyline(_ p: Coordinate, _ line: [Coordinate]) -> PolylineHit? {
        guard !line.isEmpty else { return nil }
        let k = earthRadius * .pi / 180
        let cosLat = cos(p.latitude * .pi / 180)
        func project(_ c: Coordinate) -> (Double, Double) {
            ((c.longitude - p.longitude) * k * cosLat, (c.latitude - p.latitude) * k)
        }
        if line.count == 1 {
            return PolylineHit(distance: distance(p, line[0]), along: 0)
        }
        var best = Double.infinity, bestAlong = 0.0, walked = 0.0
        var a = project(line[0])
        for c in line.dropFirst() {
            let b = project(c)
            let dx = b.0 - a.0, dy = b.1 - a.1
            let len2 = dx * dx + dy * dy
            var t = len2 > 0 ? -(a.0 * dx + a.1 * dy) / len2 : 0
            t = max(0, min(1, t))
            let x = a.0 + t * dx, y = a.1 + t * dy
            let d = sqrt(x * x + y * y)
            let segLen = sqrt(len2)
            if d < best {
                best = d
                bestAlong = walked + t * segLen
            }
            walked += segLen
            a = b
        }
        return PolylineHit(distance: best, along: bestAlong)
    }

    /// 折線的外框加上邊距，用來快速排除離路線很遠的點。
    public static func boundingBox(_ line: [Coordinate], marginMeters: Double) -> (minLat: Double, maxLat: Double, minLng: Double, maxLng: Double)? {
        guard let first = line.first else { return nil }
        var minLat = first.latitude, maxLat = first.latitude
        var minLng = first.longitude, maxLng = first.longitude
        for c in line {
            minLat = min(minLat, c.latitude); maxLat = max(maxLat, c.latitude)
            minLng = min(minLng, c.longitude); maxLng = max(maxLng, c.longitude)
        }
        let dLat = marginMeters / 111_000
        let dLng = marginMeters / (111_000 * max(0.2, cos((minLat + maxLat) / 2 * .pi / 180)))
        return (minLat - dLat, maxLat + dLat, minLng - dLng, maxLng + dLng)
    }
}

public struct CorridorHit: Identifiable, Equatable, Sendable {
    public var id: UUID { placeID }
    public var placeID: UUID
    public var distance: Double
    public var along: Double
}

public enum Corridor {
    /// 找出路線兩側 `width` 公尺內的地點，依沿途順序排列。
    public static func match(places: [(id: UUID, coordinate: Coordinate)], route: [Coordinate], width: Double) -> [CorridorHit] {
        guard let box = Geo.boundingBox(route, marginMeters: width) else { return [] }
        var hits: [CorridorHit] = []
        for p in places {
            let c = p.coordinate
            guard c.latitude >= box.minLat, c.latitude <= box.maxLat,
                  c.longitude >= box.minLng, c.longitude <= box.maxLng,
                  let hit = Geo.distanceToPolyline(c, route), hit.distance <= width else { continue }
            hits.append(CorridorHit(placeID: p.id, distance: hit.distance, along: hit.along))
        }
        return hits.sorted { $0.along < $1.along }
    }
}
