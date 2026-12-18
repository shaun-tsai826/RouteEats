import Foundation
import Testing
@testable import RouteEatsCore

struct CSVTests {
    @Test func quotesNewlinesAndBOM() {
        let text = "\u{FEFF}Title,Note,URL\r\n\"A, B\",\"say \"\"hi\"\"\nline2\",http://x\r\n\r\nC,,http://y"
        let rows = CSV.parse(text)
        #expect(rows.count == 3)
        #expect(rows[0] == ["Title", "Note", "URL"])
        #expect(rows[1] == ["A, B", "say \"hi\"\nline2", "http://x"])
        #expect(rows[2] == ["C", "", "http://y"])
    }
}

struct TakeoutTests {
    let placeURL = "https://www.google.com/maps/place/XL+%E5%8E%9F%E5%91%B3/data=!4m2!3m1!1s0x346801fa4a314699:0x9fb997a9826d0e1"

    @Test func parsesEnglishAndChineseHeaders() throws {
        let en = try Takeout.parse("Title,Note,URL,Tags,Comment\nXL 牛排,好吃,\(placeURL),\"約會,西式\",\n")
        #expect(en.rows.count == 1)
        #expect(en.rows[0].placeCode == "0x346801fa4a314699:0x9fb997a9826d0e1")
        #expect(en.rows[0].tags == ["約會", "西式"])

        let zh = try Takeout.parse("標題,筆記,網址,留言\nXL 牛排,,\(placeURL),推\n")
        #expect(zh.rows.first?.comment == "推")
    }

    @Test func skipsDroppedPinsAndCountsInvalid() throws {
        let csv = """
        Title,Note,URL
        已放置圖釘,,"https://www.google.com/maps/search/24.97,121.54"
        我的秘密小店,,"https://www.google.com/maps/search/24.97,+121.54"
        沒網址,,
        """
        let r = try Takeout.parse(csv)
        #expect(r.skippedPins == 1)
        #expect(r.invalid == 1)
        #expect(r.rows.count == 1)
        #expect(r.rows[0].coordinate == Coordinate(latitude: 24.97, longitude: 121.54))
    }

    @Test func missingColumnsThrows() {
        #expect(throws: TakeoutError.missingColumns) { try Takeout.parse("Name,Link\nA,B") }
    }

    @Test func coordinatePrefersPlacePin() {
        let resolved = "https://www.google.com/maps/place/X/@24.9,121.5,16z/data=!3m1!4b1!8m2!3d24.9795597!4d121.5496618"
        #expect(Takeout.coordinate(from: resolved) == Coordinate(latitude: 24.9795597, longitude: 121.5496618))
        #expect(Takeout.coordinate(from: placeURL) == nil)
        #expect(Takeout.nameFromURL(placeURL) == "XL 原味")
    }
}

struct LibraryTests {
    let url = "https://www.google.com/maps/place/A/data=!4m2!3m1!1s0x1:0x2"

    @Test func mergeAcrossListsKeepsOnePlace() throws {
        let want = UUID(), avoid = UUID()
        var places: [Place] = []
        let csv = "Title,Note,URL\nA 店,想吃,\(url)\n"
        let r1 = Library.merge(try Takeout.parse(csv), listID: want, into: &places)
        #expect(r1.added == 1)
        places[0].status = .visited
        let r2 = Library.merge(try Takeout.parse("Title,Note,URL\nA 店,很難吃,\(url)\n"), listID: avoid, into: &places)
        #expect(r2.linked == 1)
        #expect(places.count == 1)
        #expect(places[0].status == .visited) // 保留使用者狀態
        #expect(places[0].originalNote == "想吃\n很難吃")
        let r3 = Library.merge(try Takeout.parse(csv), listID: want, into: &places)
        #expect(r3.duplicates == 1)

        #expect(Library.removeList(avoid, from: &places) == 0)
        #expect(places[0].listIDs == [want])
        #expect(Library.removeList(want, from: &places) == 1)
        #expect(places.isEmpty)
    }

    @Test func avoidListBlocksPlace() {
        let normal = UUID(), avoid = UUID()
        let c = Coordinate(latitude: 25, longitude: 121.5)
        let good = Place(key: "a", name: "好店", listIDs: [normal], coordinate: c, coordSource: .manual, coordVerified: true)
        let bad = Place(key: "b", name: "雷店", listIDs: [normal, avoid], coordinate: c, coordSource: .manual, coordVerified: true)
        var visited = good
        visited.status = .visited
        let e = Eligibility(avoidListIDs: [avoid], visitFilter: .newOnly)
        #expect(e.accepts(good))
        #expect(!e.accepts(bad))
        #expect(!e.accepts(visited))
        let excluded = Eligibility(avoidListIDs: [avoid], excludedListIDs: [normal])
        #expect(!excluded.accepts(good))
    }

    @Test func guessesListKindAndCategory() {
        #expect(PlaceList.guessKind(forName: "台北避雷") == .avoid)
        #expect(PlaceList.guessKind(forName: "想去的地點") == .normal)
        #expect(Category.guess(name: "吳記牛肉麵") == "麵食")
        #expect(Category.guess(name: "某某麵包坊") == "咖啡／甜點／烘焙")
        #expect(Category.guess(name: "老王") == Category.uncategorized)
    }
}

struct GeoTests {
    @Test func distanceIsReasonable() {
        // 台北車站 → 台北 101 約 5.0 公里
        let d = Geo.distance(Coordinate(latitude: 25.0478, longitude: 121.5170), Coordinate(latitude: 25.0340, longitude: 121.5645))
        #expect(abs(d - 5_030) < 150)
    }

    @Test func corridorFindsPlacesAlongRoute() {
        let route = [Coordinate(latitude: 25.0, longitude: 121.50), Coordinate(latitude: 25.0, longitude: 121.60)]
        let near = (UUID(), Coordinate(latitude: 25.002, longitude: 121.55))   // 約 220 m
        let far = (UUID(), Coordinate(latitude: 25.02, longitude: 121.55))     // 約 2.2 km
        let early = (UUID(), Coordinate(latitude: 24.999, longitude: 121.51))
        let hits = Corridor.match(places: [near, far, early].map { (id: $0.0, coordinate: $0.1) }, route: route, width: 500)
        #expect(hits.map(\.placeID) == [early.0, near.0])
        #expect(abs(hits[1].distance - 222) < 10)
    }
}

struct ClusteringTests {
    func point(_ lat: Double, _ lng: Double) -> (id: UUID, coordinate: Coordinate) {
        (UUID(), Coordinate(latitude: lat, longitude: lng))
    }

    @Test func groupsNearbyAndLeavesSingles() {
        let a = [point(25.0, 121.5), point(25.0005, 121.5), point(25.0, 121.5005), point(25.0003, 121.5003)]
        let b = [point(25.05, 121.55), point(25.0502, 121.55), point(25.05, 121.5503)]
        let lone = point(25.2, 121.7)
        let r = Clustering.cluster(a + b + [lone], radius: 120, minSize: 3)
        #expect(r.clusters.count == 2)
        #expect(r.clusters[0].count == 4)
        #expect(Set(r.clusters[1].memberIDs) == Set(b.map(\.id)))
        #expect(r.singles == [lone.id])
    }

    @Test func routeOrderPicksShortestLoop() {
        let origin = Coordinate(latitude: 25, longitude: 121.5)
        let stops = [
            Coordinate(latitude: 25.03, longitude: 121.5),
            Coordinate(latitude: 25.01, longitude: 121.5),
            Coordinate(latitude: 25.02, longitude: 121.5),
        ]
        #expect(RouteOrder.optimize(origin: origin, stops: stops, returnToOrigin: false) == [1, 2, 0])
    }

    @Test func googleMultiStopURL() throws {
        let o = Coordinate(latitude: 25, longitude: 121.5)
        let s = [Coordinate(latitude: 25.01, longitude: 121.5), Coordinate(latitude: 25.02, longitude: 121.5)]
        let url = try #require(GoogleLinks.multiStop(origin: o, stops: s, returnToOrigin: false, mode: .walking))
        let q = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
        #expect(q.first { $0.name == "destination" }?.value == "25.020000,121.500000")
        #expect(q.first { $0.name == "waypoints" }?.value == "25.010000,121.500000")
        #expect(q.first { $0.name == "travelmode" }?.value == "walking")
    }
}

struct WeeklyTests {
    func date(_ s: String) -> Date {
        let f = ISO8601DateFormatter()
        f.timeZone = .current
        f.formatOptions = [.withFullDate]
        return f.date(from: s)!
    }

    @Test func weekKeyAndWeekday() {
        #expect(WeeklyPlanner.weekKey(for: date("2026-12-17")) == "2026-W51")
        #expect(WeeklyPlanner.isoWeekday(date("2026-12-17")) == 4) // 週四
        #expect(WeeklyPlanner.isoWeekday(date("2026-12-20")) == 7) // 週日
    }

    @Test func dueOnlyAfterPickDay() {
        var s = WeeklySettings()
        s.pickWeekday = 5
        #expect(!WeeklyPlanner.isDue(now: date("2026-12-17"), settings: s, picks: []))
        #expect(WeeklyPlanner.isDue(now: date("2026-12-18"), settings: s, picks: []))
    }

    @Test func chooseRespectsBandAndCooldown() {
        let home = Coordinate(latitude: 25, longitude: 121.5)
        func cluster(_ lat: Double) -> FoodCluster {
            FoodCluster(id: UUID(), memberIDs: [UUID(), UUID(), UUID()], centroid: Coordinate(latitude: lat, longitude: 121.5))
        }
        let near = cluster(25.01)    // 約 1.1 km
        let medium = cluster(25.05)  // 約 5.6 km
        let medium2 = cluster(25.06)
        var s = WeeklySettings()
        s.effort = .medium
        let now = date("2026-12-18")
        var pick = WeeklyPick(weekKey: "2026-W50", createdAt: now.addingTimeInterval(-7 * 86_400), cluster: medium, memberNames: [], distanceKm: 5.6, effort: .medium)
        pick.state = .completed
        let c = WeeklyPlanner.candidates(clusters: [near, medium, medium2], home: home, settings: s, picks: [pick], now: now)
        #expect(c == [medium2])

        var rng = SeededGenerator(seed: 1)
        let chosen = WeeklyPlanner.choose(clusters: [near, medium, medium2], home: home, settings: s, picks: [pick], now: now, excluding: [medium2.id], using: &rng)
        #expect(chosen == nil)
    }

    @Test func appDataRoundTrips() throws {
        var data = AppData()
        data.lists = [PlaceList(name: "避雷", kind: .avoid)]
        data.places = [Place(key: "k", name: "店", coordinate: Coordinate(latitude: 25, longitude: 121), coordSource: .manual, coordVerified: true)]
        let encoded = try JSONEncoder().encode(data)
        #expect(try JSONDecoder().decode(AppData.self, from: encoded) == data)
    }
}

struct ClosureDetectorTests {
    @Test func detectsPermanentAndTemporary() {
        #expect(ClosureDetector.classify("阿明麵店\n4.3 (120)\n永久停業\n麵店") == .permanent)
        #expect(ClosureDetector.classify("Ming Noodles\nPermanently closed") == .permanent)
        #expect(ClosureDetector.classify("阿明麵店\n暫時停業") == .temporary)
        #expect(ClosureDetector.classify("阿明麵店\n營業中 · 21:00 打烊") == .open)
    }

    @Test func ignoresStoreAnnouncements() {
        let page = "Bonica 甜點\n4.7 (781)\n8月19號（星期三）因故暫停營業一天。本店固定一/二店休，之前因為設備維修偶爾星期三不營業。"
        #expect(ClosureDetector.classify(page) == .open)
        #expect(ClosureDetector.classify("勵志書局\n4.4 (128)\n玩具博物館\n暫時關閉") == .temporary)
    }

    @Test func ignoresMarkersFarDownThePage() {
        let page = "阿明麵店\n營業中\n" + String(repeating: "評論 ", count: 600) + "附近\n永久停業"
        #expect(ClosureDetector.classify(page) == .open)
    }
}
