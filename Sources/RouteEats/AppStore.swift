import AppKit
import Foundation
import RouteEatsCore

/// App 的資料中心：讀寫 JSON 檔、提供各畫面需要的操作。
@MainActor
final class AppStore: ObservableObject {
    @Published var data: AppData {
        didSet {
            if oldValue.places.map(\.id) != data.places.map(\.id) { rebuildIndex() }
            scheduleSave()
        }
    }
    /// 地點 id → 陣列位置，避免每次查詢都逐筆搜尋（地點可能有數千家）。
    private var index: [UUID: Int] = [:]
    @Published var banner: String?

    let fileURL: URL
    private var saveTask: Task<Void, Never>?

    nonisolated static var supportDirectory: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return base.appendingPathComponent("RouteEats", isDirectory: true)
    }

    init(fileURL: URL = AppStore.supportDirectory.appendingPathComponent("data.json")) {
        self.fileURL = fileURL
        var loaded = AppData()
        var message: String?
        if FileManager.default.fileExists(atPath: fileURL.path) {
            do {
                loaded = try Self.decode(Data(contentsOf: fileURL))
            } catch {
                let broken = fileURL.appendingPathExtension("broken")
                try? FileManager.default.removeItem(at: broken)
                try? FileManager.default.copyItem(at: fileURL, to: broken)
                message = L10n.loadFailed(error)
            }
        }
        data = loaded
        banner = message
        rebuildIndex()
    }

    private func rebuildIndex() {
        var m: [UUID: Int] = [:]
        m.reserveCapacity(data.places.count)
        for (i, p) in data.places.enumerated() { m[p.id] = i }
        index = m
    }

    // MARK: 存檔

    static func encoder() -> JSONEncoder {
        let e = JSONEncoder()
        e.outputFormatting = [.prettyPrinted, .sortedKeys]
        e.dateEncodingStrategy = .iso8601
        return e
    }

    static func decode(_ raw: Data) throws -> AppData {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .iso8601
        let decoded = try d.decode(AppData.self, from: raw)
        guard decoded.version <= AppData.currentVersion else {
            throw CocoaError(.fileReadCorruptFile)
        }
        return decoded
    }

    private func scheduleSave() {
        saveTask?.cancel()
        saveTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 400_000_000)
            guard !Task.isCancelled else { return }
            self?.saveNow()
        }
    }

    func saveNow() {
        do {
            try FileManager.default.createDirectory(at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
            try Self.encoder().encode(data).write(to: fileURL, options: .atomic)
        } catch {
            banner = L10n.storageFailed(error)
        }
    }

    // MARK: 查詢

    func place(_ id: UUID) -> Place? {
        guard let i = index[id], data.places.indices.contains(i), data.places[i].id == id else { return nil }
        return data.places[i]
    }

    func list(_ id: UUID) -> PlaceList? { data.lists.first { $0.id == id } }

    var eligibility: Eligibility { data.eligibility() }

    func isAvoided(_ p: Place) -> Bool { !p.listIDs.isDisjoint(with: data.avoidListIDs) }

    func eligiblePlaces(_ filter: PlanningFilter? = nil) -> [Place] {
        let e = data.eligibility(filter)
        return data.places.filter(e.accepts)
    }

    func listNames(_ p: Place) -> String {
        data.lists.filter { p.listIDs.contains($0.id) }.map(\.name).joined(separator: "、")
    }

    // MARK: 編輯

    func update(_ place: Place) {
        guard let i = index[place.id], data.places.indices.contains(i), data.places[i] != place else { return }
        var p = place
        p.updatedAt = Date()
        data.places[i] = p
    }

    func mutate(_ id: UUID, _ change: (inout Place) -> Void) {
        guard let i = index[id], data.places.indices.contains(i) else { return }
        var p = data.places[i]
        change(&p)
        p.updatedAt = Date()
        data.places[i] = p
    }

    func deletePlace(_ id: UUID) {
        data.places.removeAll { $0.id == id }
    }

    func addRecent(_ loc: SavedLocation) {
        var r = data.recentLocations.filter { $0.name != loc.name }
        r.insert(loc, at: 0)
        data.recentLocations = Array(r.prefix(8))
    }

    // MARK: 匯入

    /// 匯入一個 Takeout CSV；檔名即地圖名稱，同名地圖會合併。
    func importCSV(at url: URL) -> String {
        let name = url.deletingPathExtension().lastPathComponent
        guard let text = try? String(contentsOf: url, encoding: .utf8) else {
            return L10n.Lists.importFailed(name, L10n.Lists.errRead)
        }
        do {
            let parsed = try Takeout.parse(text)
            var lists = data.lists
            let list: PlaceList
            if let existing = lists.first(where: { $0.name == name }) {
                list = existing
            } else {
                list = PlaceList(name: name, kind: PlaceList.guessKind(forName: name))
                lists.append(list)
            }
            var places = data.places
            let report = Library.merge(parsed, listID: list.id, into: &places)
            if let i = lists.firstIndex(where: { $0.id == list.id }) { lists[i].importedAt = Date() }
            var d = data
            d.lists = lists
            d.places = places
            data = d
            return L10n.Lists.imported(name, report)
        } catch TakeoutError.missingColumns {
            return L10n.Lists.importFailed(name, L10n.Lists.errColumns)
        } catch {
            return L10n.Lists.importFailed(name, L10n.Lists.errEmpty)
        }
    }

    // MARK: 分享清單

    private static let userAgent = "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.0 Safari/605.1.15"

    private func fetch(_ url: URL) async throws -> (Data, URL?) {
        var request = URLRequest(url: url, timeoutInterval: 30)
        request.setValue(Self.userAgent, forHTTPHeaderField: "User-Agent")
        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
            throw SharedListError.badResponse
        }
        return (data, response.url)
    }

    /// 由連結取得清單 ID；短網址會先追蹤轉址。
    private func resolveListID(_ link: String) async throws -> String {
        let trimmed = link.trimmingCharacters(in: .whitespacesAndNewlines)
        if let id = SharedList.listID(from: trimmed) { return id }
        guard SharedList.isShortLink(trimmed), let url = URL(string: trimmed) else { throw SharedListError.notAListURL }
        let (_, final) = try await fetch(url)
        guard let final, let id = SharedList.listID(from: final.absoluteString) else { throw SharedListError.notAListURL }
        return id
    }

    /// 匯入或重新整理一張別人的分享清單（以清單 ID 對應，不會重複建立）。
    func importShared(link: String, kind: PlaceList.Kind, foodOnly: Bool) async -> String {
        let listID: String
        do {
            listID = try await resolveListID(link)
        } catch {
            return L10n.Lists.errNotList
        }
        let result: SharedListResult
        do {
            guard let endpoint = SharedList.endpoint(listID: listID) else { throw SharedListError.notAListURL }
            let (raw, _) = try await fetch(endpoint)
            result = try SharedList.parse(String(decoding: raw, as: UTF8.self))
        } catch {
            return L10n.Lists.errFetch
        }

        var parsed = result.parsed
        if foodOnly {
            parsed.rows = parsed.rows.filter { Category.guess(name: $0.name, note: $0.note) != Category.uncategorized }
        }

        var d = data
        let id: UUID
        if let i = d.lists.firstIndex(where: { $0.sharedListID == listID }) {
            id = d.lists[i].id
            d.lists[i].kind = kind
            d.lists[i].foodOnly = foodOnly
            d.lists[i].importedAt = Date()
            d.lists[i].sharedOwner = result.owner
        } else {
            var list = PlaceList(name: result.title.isEmpty ? listID : result.title, kind: kind)
            list.sharedListID = listID
            list.sharedOwner = result.owner
            list.sourceURL = link.trimmingCharacters(in: .whitespacesAndNewlines)
            list.foodOnly = foodOnly
            d.lists.append(list)
            id = list.id
        }
        let (report, removed) = Library.sync(parsed, listID: id, into: &d.places)
        data = d
        return L10n.Lists.sharedImported(result.title, total: result.total, kept: parsed.rows.count, report, removed: removed)
    }

    func refreshShared(_ listID: UUID) async -> String {
        guard let list = list(listID), let shared = list.sharedListID else { return L10n.Lists.errNotList }
        let link = list.sourceURL ?? "https://www.google.com/maps/placelists/list/\(shared)"
        return await importShared(link: link, kind: list.kind, foodOnly: list.foodOnly ?? false)
    }

    func setKind(_ kind: PlaceList.Kind, for listID: UUID) {
        guard let i = data.lists.firstIndex(where: { $0.id == listID }) else { return }
        data.lists[i].kind = kind
    }

    func rename(_ listID: UUID, to name: String) {
        let trimmed = name.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty, let i = data.lists.firstIndex(where: { $0.id == listID }) else { return }
        data.lists[i].name = trimmed
    }

    func deleteList(_ listID: UUID) {
        var d = data
        _ = Library.removeList(listID, from: &d.places)
        d.lists.removeAll { $0.id == listID }
        d.settings.planning.excludedListIDs.remove(listID)
        data = d
    }

    // MARK: 備份

    func writeBackup(to url: URL) throws {
        try Self.encoder().encode(data).write(to: url, options: .atomic)
    }

    /// 破壞性操作前的自動備份，回傳備份路徑。
    func autoBackup() throws -> URL {
        let dir = Self.supportDirectory.appendingPathComponent("Backups", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let f = DateFormatter()
        f.dateFormat = "yyyyMMdd-HHmmss"
        let url = dir.appendingPathComponent("backup-\(f.string(from: Date())).json")
        try writeBackup(to: url)
        return url
    }

    func restore(from url: URL) throws -> URL {
        let restored = try Self.decode(Data(contentsOf: url))
        let backup = try autoBackup()
        data = restored
        return backup
    }

    func clearAll() throws -> URL {
        let backup = try autoBackup()
        var fresh = AppData()
        fresh.settings = data.settings
        fresh.settings.planning = PlanningFilter()
        data = fresh
        return backup
    }
}
