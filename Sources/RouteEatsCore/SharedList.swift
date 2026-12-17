import Foundation

public struct SharedListResult: Equatable, Sendable {
    public var listID: String
    public var title: String
    public var owner: String
    public var total: Int
    public var parsed: TakeoutParseResult
}

public enum SharedListError: Error, Equatable {
    case notAListURL
    case badResponse
}

/// 解析 Google 地圖「分享清單」：從連結取出清單 ID，再解析 Google 地圖載入清單用的 JSON。
public enum SharedList {
    /// 支援 `…/data=!4m3!11m2!2s<ID>!3e3`、`…/placelists/list/<ID>`。短網址（maps.app.goo.gl）要先追蹤轉址。
    public static func listID(from url: String) -> String? {
        let decoded = url.removingPercentEncoding ?? url
        let patterns = [
            #"!11m\d+!2s([A-Za-z0-9_-]{12,})"#,
            #"/placelists/list/([A-Za-z0-9_-]{12,})"#,
        ]
        for p in patterns {
            if let m = Takeout.firstMatch(p, in: decoded), !m[0].isEmpty { return m[0] }
        }
        return nil
    }

    public static func isShortLink(_ url: String) -> Bool {
        url.contains("maps.app.goo.gl") || url.contains("goo.gl/maps")
    }

    public static func endpoint(listID: String, pageSize: Int = 10_000) -> URL? {
        URL(string: "https://www.google.com/maps/preview/entitylist/getlist?authuser=0&hl=zh-TW&gl=tw&pb=!1m4!1s\(listID)!2e1!3m1!1e1!2e2!3e2!4i\(pageSize)!16b1")
    }

    /// Google 的回應以 `)]}'` 開頭，之後是巢狀陣列。
    public static func parse(_ text: String) throws -> SharedListResult {
        let body: Substring
        if text.hasPrefix(")]}'"), let nl = text.firstIndex(of: "\n") {
            body = text[text.index(after: nl)...]
        } else {
            body = Substring(text)
        }
        guard let json = try? JSONSerialization.jsonObject(with: Data(body.utf8)),
              let root = (json as? [Any])?.first as? [Any], root.count > 8 else {
            throw SharedListError.badResponse
        }
        let listID = ((root[0] as? [Any])?.first as? String) ?? ""
        let owner = ((root[3] as? [Any])?.first as? String) ?? ""
        let title = (root[4] as? String) ?? ""
        let items = (root[8] as? [Any]) ?? []
        let total = (root.count > 12 ? root[12] as? Int : nil) ?? items.count

        var result = TakeoutParseResult()
        for case let item as [Any] in items {
            guard item.count > 3, let name = item[2] as? String, !name.isEmpty,
                  let info = item[1] as? [Any] else {
                result.invalid += 1
                continue
            }
            var coordinate: Coordinate?
            if info.count > 5, let c = info[5] as? [Any], c.count > 3,
               let lat = (c[2] as? NSNumber)?.doubleValue, let lng = (c[3] as? NSNumber)?.doubleValue {
                let coord = Coordinate(latitude: lat, longitude: lng)
                if coord.isValid { coordinate = coord }
            }
            var code: String?
            if info.count > 6, let ids = info[6] as? [Any], ids.count == 2 {
                code = placeCode(ids[0], ids[1])
            }
            guard coordinate != nil || code != nil else {
                result.invalid += 1
                continue
            }
            let note = (item[3] as? String) ?? ""
            result.rows.append(TakeoutRow(
                name: name, note: note, url: placeURL(name: name, code: code, coordinate: coordinate),
                tags: [], comment: "", placeCode: code, coordinate: coordinate))
        }
        return SharedListResult(listID: listID, title: title, owner: owner, total: total, parsed: result)
    }

    /// 兩個十進位（可能是負數的 int64）轉成 Takeout 同格式的 0x…:0x…。
    static func placeCode(_ a: Any, _ b: Any) -> String? {
        func hex(_ v: Any) -> String? {
            let s = (v as? String) ?? (v as? NSNumber)?.stringValue
            guard let s else { return nil }
            if let u = UInt64(s) { return String(u, radix: 16) }
            if let i = Int64(s) { return String(UInt64(bitPattern: i), radix: 16) }
            return nil
        }
        guard let x = hex(a), let y = hex(b) else { return nil }
        return "0x\(x):0x\(y)"
    }

    static func placeURL(name: String, code: String?, coordinate: Coordinate?) -> String {
        var allowed = CharacterSet.urlPathAllowed
        allowed.remove(charactersIn: "/?#&+")
        let encoded = (name.addingPercentEncoding(withAllowedCharacters: allowed) ?? name)
            .replacingOccurrences(of: "%20", with: "+")
        if let code {
            return "https://www.google.com/maps/place/\(encoded)/data=!4m2!3m1!1s\(code)"
        }
        let c = coordinate ?? Coordinate(latitude: 0, longitude: 0)
        return String(format: "https://www.google.com/maps/search/?api=1&query=%.7f,%.7f", c.latitude, c.longitude)
    }
}

extension Library {
    /// 用遠端清單的最新內容同步：合併新資料，並移除已不在清單中的店。
    @discardableResult
    public static func sync(_ parsed: TakeoutParseResult, listID: UUID, into places: inout [Place], now: Date = Date()) -> (report: ImportReport, removed: Int) {
        let report = merge(parsed, listID: listID, into: &places, now: now)
        let keep = Set(parsed.rows.map(key(for:)))
        var removed = 0
        places = places.compactMap { p in
            guard p.listIDs.contains(listID), !keep.contains(p.key) else { return p }
            var p = p
            p.listIDs.remove(listID)
            removed += 1
            return p.listIDs.isEmpty ? nil : p
        }
        return (report, removed)
    }
}
