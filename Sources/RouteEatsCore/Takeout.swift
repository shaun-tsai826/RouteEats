import Foundation

public struct TakeoutRow: Equatable, Sendable {
    public var name: String
    public var note: String
    public var url: String
    public var tags: [String]
    public var comment: String
    public var placeCode: String?
    public var coordinate: Coordinate?
}

public struct TakeoutParseResult: Equatable, Sendable {
    public var rows: [TakeoutRow] = []
    public var skippedPins = 0
    public var invalid = 0
}

public enum TakeoutError: Error, Equatable {
    case empty
    case missingColumns
}

/// 解析 Google Takeout「已儲存」清單匯出的 CSV。
public enum Takeout {
    static let titleKeys = ["title", "標題", "名稱"]
    static let noteKeys = ["note", "筆記", "附註"]
    static let urlKeys = ["url", "網址", "連結"]
    static let tagKeys = ["tags", "標籤"]
    static let commentKeys = ["comment", "留言", "評論", "註解"]
    static let pinTitles: Set<String> = ["已放置圖釘", "已標記的位置", "dropped pin", "已儲存的位置"]

    public static func parse(_ text: String) throws -> TakeoutParseResult {
        let table = CSV.parse(text)
        guard let header = table.first else { throw TakeoutError.empty }
        let names = header.map { $0.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() }
        func column(_ keys: [String]) -> Int? { names.firstIndex(where: keys.contains) }

        guard let titleCol = column(titleKeys), let urlCol = column(urlKeys) else {
            throw TakeoutError.missingColumns
        }
        let noteCol = column(noteKeys), tagCol = column(tagKeys), commentCol = column(commentKeys)

        var result = TakeoutParseResult()
        for raw in table.dropFirst() {
            func value(_ col: Int?) -> String {
                guard let col, col < raw.count else { return "" }
                return raw[col].trimmingCharacters(in: .whitespacesAndNewlines)
            }
            var title = value(titleCol)
            let url = value(urlCol)
            if title.isEmpty && url.isEmpty { continue }
            guard !url.isEmpty else { result.invalid += 1; continue }

            let code = placeCode(from: url)
            let coord = coordinate(from: url)
            let isPin = url.contains("/maps/search/") && code == nil
            if isPin && (title.isEmpty || pinTitles.contains(title.lowercased())) {
                result.skippedPins += 1
                continue
            }
            if title.isEmpty { title = nameFromURL(url) ?? "" }
            guard !title.isEmpty, code != nil || coord != nil || url.contains("google.") else {
                result.invalid += 1
                continue
            }
            let tags = value(tagCol)
                .split(whereSeparator: { $0 == "," || $0 == "，" })
                .map { $0.trimmingCharacters(in: .whitespaces) }
                .filter { !$0.isEmpty }
            result.rows.append(TakeoutRow(
                name: title, note: value(noteCol), url: url, tags: tags,
                comment: value(commentCol), placeCode: code, coordinate: coord))
        }
        if result.rows.isEmpty && result.skippedPins == 0 && result.invalid == 0 {
            throw TakeoutError.empty
        }
        return result
    }

    /// Google 地點代碼，例如 0x346801fa4a314699:0x9fb997a9826d0e1；或 cid。
    public static func placeCode(from url: String) -> String? {
        let decoded = url.removingPercentEncoding ?? url
        if let m = firstMatch(#"(0x[0-9a-fA-F]+:0x[0-9a-fA-F]+)"#, in: decoded) {
            return m[0].lowercased()
        }
        if let m = firstMatch(#"[?&]cid=(\d+)"#, in: decoded) {
            return "cid:" + m[0]
        }
        return nil
    }

    /// 從網址取出座標：優先使用地點本身的 !3d/!4d，再來是畫面中心 @lat,lng 或搜尋座標。
    public static func coordinate(from url: String) -> Coordinate? {
        let decoded = url.removingPercentEncoding ?? url
        let patterns = [
            #"!3d(-?\d+(?:\.\d+)?)!4d(-?\d+(?:\.\d+)?)"#,
            #"@(-?\d+\.\d+),(-?\d+\.\d+)"#,
            #"/search/(-?\d+\.\d+),\s*\+?(-?\d+\.\d+)"#,
            #"[?&](?:q|ll|query|center)=(-?\d+\.\d+),\s*\+?(-?\d+\.\d+)"#,
        ]
        for p in patterns {
            if let m = firstMatch(p, in: decoded),
               let lat = Double(m[0]), let lng = Double(m[1]) {
                let c = Coordinate(latitude: lat, longitude: lng)
                if c.isValid { return c }
            }
        }
        return nil
    }

    public static func nameFromURL(_ url: String) -> String? {
        guard let m = firstMatch(#"/maps/place/([^/@?]+)"#, in: url) else { return nil }
        let name = m[0].replacingOccurrences(of: "+", with: " ").removingPercentEncoding ?? m[0]
        return name.isEmpty ? nil : name
    }

    /// 回傳各擷取群組的內容。
    static func firstMatch(_ pattern: String, in text: String) -> [String]? {
        guard let re = try? NSRegularExpression(pattern: pattern) else { return nil }
        let ns = text as NSString
        guard let m = re.firstMatch(in: text, range: NSRange(location: 0, length: ns.length)) else { return nil }
        return (1..<m.numberOfRanges).map { i in
            let r = m.range(at: i)
            return r.location == NSNotFound ? "" : ns.substring(with: r)
        }
    }
}

public struct ImportReport: Equatable, Sendable {
    public var added = 0       // 新增的地點
    public var linked = 0      // 已存在於其他清單，加入這張清單
    public var duplicates = 0  // 這張清單已有
    public var skippedPins = 0
    public var invalid = 0

    public init() {}
}

public enum Library {
    public static func key(for row: TakeoutRow) -> String {
        if let code = row.placeCode { return "code:" + code }
        return "url:" + normalizedURL(row.url)
    }

    static func normalizedURL(_ url: String) -> String {
        var s = url.trimmingCharacters(in: .whitespaces)
        if let q = s.firstIndex(of: "?") { s = String(s[..<q]) }
        return s.lowercased()
    }

    /// 把一張清單的資料合併進地點庫；已存在的地點保留使用者的狀態與編輯。
    @discardableResult
    public static func merge(_ parsed: TakeoutParseResult, listID: UUID, into places: inout [Place], now: Date = Date()) -> ImportReport {
        var report = ImportReport()
        report.skippedPins = parsed.skippedPins
        report.invalid = parsed.invalid
        var index: [String: Int] = [:]
        for (i, p) in places.enumerated() { index[p.key] = i }

        for row in parsed.rows {
            let key = key(for: row)
            let note = [row.note, row.comment].filter { !$0.isEmpty }.joined(separator: "\n")
            if let i = index[key] {
                var p = places[i]
                if p.listIDs.contains(listID) {
                    report.duplicates += 1
                } else {
                    p.listIDs.insert(listID)
                    report.linked += 1
                }
                if !note.isEmpty && !p.originalNote.contains(note) {
                    p.originalNote = p.originalNote.isEmpty ? note : p.originalNote + "\n" + note
                }
                for t in row.tags where !p.tags.contains(t) { p.tags.append(t) }
                if p.coordinate == nil, let c = row.coordinate {
                    p.setCoordinate(c, source: .googleURL, verified: true)
                }
                p.updatedAt = now
                places[i] = p
            } else {
                let p = Place(
                    key: key, name: row.name, googleURL: row.url, placeCode: row.placeCode,
                    listIDs: [listID], category: Category.guess(name: row.name, note: note),
                    coordinate: row.coordinate, coordSource: .googleURL, coordVerified: true,
                    originalNote: note, tags: row.tags, now: now)
                index[key] = places.count
                places.append(p)
                report.added += 1
            }
        }
        return report
    }

    /// 移除一張清單；只屬於這張清單的地點一併刪除。
    public static func removeList(_ listID: UUID, from places: inout [Place]) -> Int {
        var removed = 0
        places = places.compactMap { p in
            guard p.listIDs.contains(listID) else { return p }
            var p = p
            p.listIDs.remove(listID)
            if p.listIDs.isEmpty { removed += 1; return nil }
            return p
        }
        return removed
    }
}
