import Foundation
import RouteEatsCore

/// 所有畫面文字、提示與錯誤訊息集中在這裡。
enum L10n {
    static let appName = "RouteEats"

    // MARK: 側邊欄
    enum Nav {
        static let route = "順路吃"
        static let explore = "附近聚落"
        static let weekly = "本週探險"
        static let mine = "我的地圖"
        static let places = "收藏清單"
        static let lists = "地圖與匯入"
        static let closure = "歇業檢查"
        static let settings = "設定"
        static let planGroup = "規劃"
        static let dataGroup = "資料"
    }

    // MARK: 共用
    static let cancel = "取消"
    static let confirm = "確定"
    static let close = "關閉"
    static let search = "搜尋"
    static let searching = "搜尋中…"
    static let save = "儲存"
    static let delete = "刪除"
    static let currentLocation = "目前位置"
    static let home = "住家"
    static let recent = "最近使用"
    static let openInGoogle = "在 Google 地圖開啟"
    static let openInBrowser = "在瀏覽器開啟"
    static let startNavigation = "開啟 Google 地圖導航"
    static let driving = "開車"
    static let walking = "步行"
    static let motorcycle = "機車"
    static let bicycle = "自行車"
    static let estimatedNote = "自行車沒有專用路線，使用步行路線並以時速 15 公里估算時間。"
    static let motorcycleNote = "機車使用開車路線並避開高速公路。"
    static let unrated = "未評分"
    static let allCategories = "全部類別"
    static let none = "無"

    static func km(_ meters: Double) -> String { String(format: "%.1f 公里", meters / 1000) }
    static func meters(_ m: Double) -> String { m < 1000 ? "\(Int(m.rounded())) 公尺" : km(m) }
    static func minutes(_ s: TimeInterval) -> String { "\(max(0, Int((s / 60).rounded()))) 分鐘" }

    static func status(_ s: PlaceStatus) -> String {
        switch s {
        case .want: return "想去"
        case .visited: return "去過"
        case .notInterested: return "不想去了"
        case .closed: return "已歇業"
        }
    }

    static func visitFilter(_ f: VisitFilter) -> String {
        switch f {
        case .newOnly: return "只看新店"
        case .both: return "新店加舊店"
        case .visitedOnly: return "只看舊店"
        }
    }

    static func listKind(_ k: PlaceList.Kind) -> String {
        switch k {
        case .normal: return "推薦"
        case .avoid: return "避雷"
        }
    }

    static func coord(_ p: Place) -> String {
        if p.coordinate == nil { return "缺座標" }
        if !p.coordVerified { return "待確認" }
        switch p.coordSource {
        case .googleURL, .googleResolved: return "Google 已查核"
        case .manual: return "手動"
        case .appleSearch: return "Apple 搜尋"
        case .none: return "缺座標"
        }
    }

    static func effort(_ e: Effort, _ s: WeeklySettings) -> String {
        switch e {
        case .near: return "近（\(Int(s.nearKm)) 公里內）"
        case .medium: return "中（\(Int(s.nearKm))–\(Int(s.mediumKm)) 公里）"
        case .far: return "遠（\(Int(s.mediumKm))–\(Int(s.farKm)) 公里）"
        }
    }

    static let weekdays = ["週一", "週二", "週三", "週四", "週五", "週六", "週日"]

    // MARK: 起訖點
    enum Location {
        static let noResults = "找不到這個地點，請輸入更完整的地址或地點名稱。"
        static func searchFailed(_ q: String) -> String { "無法搜尋「\(q)」。請確認地點名稱與網路連線後重試。" }
        static let currentUnavailable = "目前位置無法取得，請改用搜尋。"
        static let notAuthorized = "定位未授權，請到「系統設定 › 隱私權與安全性 › 定位服務」允許 RouteEats。"
        static let homeNotSet = "住家尚未設定，請到「設定」指定住家。"
        static let placeholder = "地址、地標或店名"
        static let pickResult = "選擇搜尋結果"
    }

    // MARK: 路線推薦
    enum Route {
        static let origin = "起點"
        static let destination = "終點"
        static let swap = "對調起訖點"
        static let query = "查詢路線"
        static let querying = "查詢中…"
        static let corridor = "路線兩側範圍"
        static let intro = "輸入起點與終點，查詢後會列出路線兩側的收藏店家。"
        static let needBoth = "請先設定起點與終點。"
        static let noRoute = "找不到起點到終點的路線。"
        static func failed(_ e: Error) -> String { "路線查詢失敗：\(e.localizedDescription)" }
        static let empty = "範圍內沒有收藏的店，可以調大範圍後再查一次。"
        static func summary(_ count: Int, _ avoided: Int) -> String {
            avoided > 0 ? "沿途收藏 \(count) 家（已避開 \(avoided) 家避雷店）" : "沿途收藏 \(count) 家"
        }
        static func routeName(_ i: Int, _ r: RouteOption) -> String {
            "路線 \(i + 1)：\(L10n.minutes(r.expectedTravelTime)) · \(L10n.km(r.distance))\(r.hasHighways ? " · 經高速公路" : "")"
        }
        static func offRoute(_ m: Double) -> String { "離路線 \(L10n.meters(m))" }
        static let detourCalculating = "繞路時間計算中…"
        static let detourUnavailable = "繞路時間暫不可用"
        static func detour(_ s: TimeInterval) -> String { "繞路約 \(L10n.minutes(s))" }
        static let maxWaypoints = "最多選 3 家順路停靠"
        static func navigate(_ n: Int) -> String { n == 0 ? L10n.startNavigation : "導航並停靠 \(n) 家" }
        static let showAvoided = "地圖顯示避雷店"

        // B＋C 混搭版
        static let hero = "今天順路\n吃點什麼？"
        static let step1 = "1 從哪裡出發"
        static let step2 = "2 要去哪裡"
        static let step3 = "3 怎麼去"
        static let find = "找沿途的店"
        static func headline(_ r: RouteOption) -> String { "\(L10n.minutes(r.expectedTravelTime)) · \(L10n.km(r.distance))" }
        static func canStop(_ n: Int) -> String { "沿途 \(n) 家可以順路" }
        static func avoidedBadge(_ n: Int) -> String { "已避開 \(n) 家避雷店" }
        static let all = "全部"
        static func hideUncategorized(_ n: Int) -> String { "隱藏未分類（\(n)）" }
        static let hideUncategorizedHelp = "未分類多半是店名看不出是餐飲的店，可能不是餐廳。"
        static func routeChip(_ i: Int, _ r: RouteOption) -> String { "路線 \(i + 1) · \(L10n.minutes(r.expectedTravelTime)) · \(L10n.km(r.distance))" }
        static let onlyWant = "只看想去"
        static func corridorChip(_ m: Double) -> String { "兩側 \(L10n.meters(m))" }
        static let listsChip = "地圖"
        static func offset(_ m: Double) -> String { "偏離 \(L10n.meters(m))" }
        static func fromLists(_ names: String) -> String { "來自「\(names)」" }
        static let added = "已加入行程 ✓"
        static let add = "加入行程"
        static let full = "行程已滿"
        static let reviews = "Google 評論"
        static func avoidedRow(_ name: String) -> String { "\(name) 在避雷清單，已略過" }
        static let itinerary = "你的行程"
        static func tripSummary(_ mode: String, _ total: TimeInterval, extra: TimeInterval) -> String {
            "\(mode)約 \(L10n.minutes(total))，比直接到終點多 \(L10n.minutes(extra))"
        }
        static func tripDirect(_ mode: String, _ total: TimeInterval) -> String { "\(mode)直達約 \(L10n.minutes(total))" }
        static let navigateGoogle = "用 Google 地圖導航"
        static let emptyTitle = "設定起點和終點"
        static let calcDetour = "算繞路時間"
        static func extra(_ s: TimeInterval) -> String { s < 60 ? "幾乎不繞路" : "多 \(L10n.minutes(s))" }
        static func kmMark(_ m: Double) -> String { String(format: "%.1f km", m / 1000) }
        static func visited(_ rating: Int?) -> String { "去過" + (rating.map { " " + String(repeating: "★", count: $0) } ?? "") }
    }

    // MARK: 探索
    enum Explore {
        static let start = "從哪裡出發"
        static let hero = "附近有哪些\n美食聚落？"
        static let step1 = "1 從哪裡出發"
        static let step2 = "2 範圍與篩選"
        static let step3 = "3 排序"
        static func rangeKm(_ km: Double) -> String { String(format: "%.0f 公里內", km) }
        static func headline(_ n: Int) -> String { "找到 \(n) 個聚落" }
        static let emptyTitle = "先選出發點"
        static let noneTitle = "附近沒有聚落"
        static let selectHint = "點選聚落，挑幾家店排出順序"
        static let newBadge = "新"
        static let maxDistance = "搜尋範圍"
        static let sort = "排序"
        static let sortCount = "店數多到少"
        static let sortNear = "距離近到遠"
        static let sortFar = "距離遠到近"
        static let intro = "設定出發點後，會把附近的收藏店家分成步行可達的美食聚落。"
        static let noClusters = "範圍內沒有足夠密集的聚落，可以調大範圍或到「設定」調整聚落條件。"
        static func clusterTitle(_ name: String?, _ c: FoodCluster) -> String { name ?? "聚落（\(c.count) 家）" }
        static func clusterDetail(_ total: Int, new: Int, old: Int, _ d: Double) -> String {
            "\(total) 家（新 \(new)／舊 \(old)）· 直線 \(L10n.km(d))"
        }
        static func singles(_ n: Int) -> String { "另有 \(n) 家零散的單點店家" }
        static let pickStops = "選擇要去的店（最多 4 家）"
        static let returnToStart = "回到起點"
        static let maxStops = "最多選 4 家"
        static let maxStopsReturn = "回到起點時最多選 3 家"
        static let optimize = "重新最佳化順序"
        static func preview(_ m: Double) -> String { "路線預覽 · 直線約 \(L10n.km(m))" }
        static let unnamed = "未命名區域"
    }

    // MARK: 每週探險
    enum Weekly {
        static let title = "本週探險"
        static let subtitle = "每週從住家附近挑一個沒去過的聚落，去完回來回報。"
        static let needHome = "先在「設定」指定住家，才能產生每週探險。"
        static let generate = "現在產生本週探險"
        static func notYet(_ day: Int) -> String { "本週推薦日是\(L10n.weekdays[day - 1])，也可以提前產生。" }
        static let noCandidate = "這個距離等級目前沒有可推薦的聚落，請到「設定」改努力等級或聚落條件。"
        static let accept = "接受"
        static let another = "換一個"
        static let skipWeek = "這週不去"
        static let report = "回報"
        static let scheduled = "安排日期"
        static let went = "去了"
        static let didNotGo = "沒去"
        static let rating = "評分"
        static let note = "心得"
        static let markVisited = "把這些店標成「去過」"
        static let finishReport = "完成回報"
        static let pendingTitle = "待回報的探險"
        static let history = "探險紀錄"
        static func stats(_ s: WeeklyPlanner.Stats) -> String { "近 30 天：接受 \(s.accepted) 次 · 實際去了 \(s.completed) 次" }
        static func state(_ s: WeeklyPickState) -> String {
            switch s {
            case .recommended: return "推薦中"
            case .accepted: return "已接受"
            case .completed: return "已完成"
            case .skipped: return "已略過"
            }
        }
        static func distance(_ km: Double) -> String { String(format: "直線 %.1f 公里", km) }
        static let skippedNote = "這週先休息，下週再推薦。"
        static let doneNote = "這週的探險完成了！"
        static let removedNote = "部分店家已從清單移除，這筆紀錄只保留摘要。"
    }

    // MARK: 收藏清單
    enum Places {
        static let searchPrompt = "搜尋店名或筆記"
        static let allLists = "全部地圖"
        static let allStatus = "全部狀態"
        static let coordAll = "全部座標狀態"
        static let coordFix = "待修正（缺座標或待確認）"
        static let colName = "店名"
        static let colLists = "地圖"
        static let colCategory = "類別"
        static let colStatus = "狀態"
        static let colCoord = "座標"
        static let colRating = "評分"
        static func count(_ shown: Int, _ total: Int) -> String { "顯示 \(shown) / \(total) 個地點" }
        static let empty = "還沒有地點。到「地圖與匯入」匯入 Google Takeout 的 CSV。"
        static let selectHint = "選擇一個地點查看詳情"
        static let avoidBadge = "避雷"
    }

    enum Detail {
        static let name = "店名"
        static let googleName = "Google 目前名稱"
        static let category = "類別"
        static let status = "狀態"
        static let rating = "個人評分"
        static let tags = "標籤（以逗號分隔）"
        static let originalNote = "收藏時的筆記"
        static let personalNote = "個人心得"
        static let visitedDate = "造訪日期"
        static let lists = "所在地圖"
        static let coordinate = "座標"
        static let coordInput = "緯度,經度 或 Google 地圖網址"
        static let applyCoord = "套用"
        static let resolveGoogle = "從 Google 地圖補座標"
        static let searchApple = "用 Apple 地圖搜尋"
        static let verify = "確認座標正確"
        static let badCoordInput = "看不懂這個座標，請輸入「25.033, 121.565」或含座標的 Google 地圖網址。"
        static let resolveFailed = "找不到座標，請手動輸入。"
        static let deletePlace = "刪除這個地點"
        static let address = "地址"
    }

    // MARK: 地圖與匯入
    enum Lists {
        static let title = "地圖與匯入"
        static let myLists = "我的地圖清單"
        static let takeoutTitle = "匯入 Google Takeout"
        static let importCSV = "匯入 Takeout CSV…"
        static let importHint = "到 takeout.google.com 只勾選「已儲存」，下載後每張地圖是一個 CSV。可以一次選多個檔案或整個資料夾；同名的地圖會合併更新，保留你的狀態與編輯。"
        static let avoidHint = "標成「避雷」的地圖，裡面的店在路線推薦、探索與每週探險都會被排除；同一家店就算也在其他地圖裡，一樣會避開。"
        static let empty = "尚未匯入任何地圖。"
        static let kind = "類型"
        static let includeInPlanning = "納入規劃"
        static func count(_ n: Int, missing: Int) -> String { missing > 0 ? "\(n) 家 · \(missing) 家缺座標" : "\(n) 家" }
        static func deleteConfirm(_ name: String) -> String { "刪除地圖「\(name)」？只屬於這張地圖的地點會一起刪除。" }
        static func imported(_ name: String, _ r: ImportReport) -> String {
            "「\(name)」：新增 \(r.added)、加入既有 \(r.linked)、重複 \(r.duplicates)、略過圖釘 \(r.skippedPins)、無法解析 \(r.invalid)"
        }
        static func importFailed(_ name: String, _ reason: String) -> String { "「\(name)」匯入失敗：\(reason)" }
        static let errEmpty = "CSV 沒有資料"
        static let errColumns = "CSV 需要「Title／標題」與「URL／網址」欄位"
        static let errRead = "無法讀取檔案"
        static let noCSVInFolder = "資料夾裡找不到 CSV 檔。"

        static let sharedTitle = "從別人的 Google 地圖分享清單匯入"
        static let sharedHint = "在 Google 地圖打開別人分享的清單，複製網址（或 maps.app.goo.gl 短網址）貼到這裡。分享清單本身就有座標，不需要補座標。"
        static let sharedPlaceholder = "貼上分享清單連結"
        static let sharedImport = "匯入清單"
        static let sharedImporting = "讀取中…"
        static let foodOnly = "只匯入看得出是餐飲的店（店名或備註有餐飲關鍵字）"
        static let foodOnlyHint = "分享清單常混有診所、商店等非餐飲地點；推薦清單建議開啟，避雷清單建議關閉。"
        static let refresh = "重新整理"
        static func sharedBy(_ owner: String) -> String { owner.isEmpty ? "分享清單" : "\(owner) 的分享清單" }
        static let errNotList = "看不出這是 Google 地圖清單的連結。請在清單頁面按「分享」複製連結，或直接複製網址列。"
        static let errFetch = "讀不到這張清單，可能是網路問題、清單未公開，或 Google 改了格式。"
        static func sharedImported(_ title: String, total: Int, kept: Int, _ r: ImportReport, removed: Int) -> String {
            var s = "「\(title)」共 \(total) 家，匯入 \(kept) 家：新增 \(r.added)、加入既有 \(r.linked)、未變動 \(r.duplicates)"
            if removed > 0 { s += "、移除 \(removed)（已不在清單或被篩掉）" }
            if total > kept { s += "；\(total - kept) 家未匯入（非餐飲或資料不全）" }
            return s
        }
        static let bothKindsNote = "同一家店同時在推薦與避雷清單時，以避雷為準。"

        static let resolveTitle = "補齊座標"
        static func missing(_ n: Int) -> String { n == 0 ? "所有地點都有座標了。" : "\(n) 個地點缺座標。Takeout 的網址通常不含座標，需要逐一開啟 Google 地圖頁面取得。" }
        static let resolveStart = "開始補座標"
        static let resolveStop = "停止"
        static func resolveProgress(_ done: Int, _ total: Int, _ name: String) -> String { "\(done)/\(total)：\(name)" }
        static func resolveDone(_ ok: Int, _ apple: Int, _ fail: Int) -> String {
            "補座標完成：Google \(ok) 家、Apple 搜尋 \(apple) 家（待確認）、失敗 \(fail) 家。"
        }
        static let appleFallback = "Google 找不到時改用 Apple 地圖搜尋店名（結果標為待確認）"
    }

    // MARK: 歇業檢查
    enum Closure {
        static let title = "待檢查"
        static let intro = "按「自動掃描」讓 App 在背景逐店讀 Google 地圖頁面，疑似歇業的店會列在上方等你確認；也可以點清單逐店查看。標記為已歇業的店不會再出現在推薦裡。"
        static let scanStart = "自動掃描"
        static let scanStop = "停止"
        static func scanProgress(_ done: Int, _ total: Int, _ name: String) -> String { "掃描中 \(done)/\(total)：\(name)" }
        static func scanDone(_ open: Int, _ permanent: Int, _ temporary: Int, _ failed: Int) -> String {
            "掃描完成：營業中 \(open) 家、疑似永久停業 \(permanent) 家、暫時停業 \(temporary) 家、讀取失敗 \(failed) 家。"
        }
        static let suspectsTitle = "疑似歇業，請確認"
        static let suspectsHint = "勾選的店會標成已歇業；點店名可在右邊看 Google 頁面。"
        static let permanentTag = "永久停業"
        static let temporaryTag = "暫時停業"
        static func applyPicked(_ n: Int) -> String { "標記勾選的 \(n) 家" }
        static func applied(_ n: Int) -> String { "已標記 \(n) 家為已歇業。" }
        static let markClosed = "標記已歇業"
        static let next = "下一家"
        static func progress(_ checked: Int, _ total: Int, _ marked: Int) -> String {
            "這次已檢查 \(checked) 家、標記 \(marked) 家歇業 · 共 \(total) 家待檢查"
        }
        static let done = "全部都檢查過了。"
        static let noURL = "這家店沒有 Google 地圖連結。"
        static let lastChecked = "上次檢查"
        static let neverChecked = "從未檢查"
    }

    // MARK: 設定
    enum Settings {
        static let title = "設定"
        static let subtitle = "住家、聚落條件、每週探險與備份。"
        static let appearanceSection = "外觀"
        static let appearanceHint = "白天、夜間，或跟著 macOS 的外觀自動切換。只影響這台 Mac。"
        static let appearanceSystem = "跟隨系統"
        static let appearanceLight = "白天"
        static let appearanceDark = "夜間"
        static let homeSection = "住家"
        static let homeHint = "每週探險以住家為中心推薦；規劃路線時也可以一鍵帶入。"
        static let clusterHint = "聚落是步行可達、收藏店家密集的區域。"
        static let backupHint = "換電腦時，在舊電腦匯出，到新電腦還原。"
        static let radiusTitle = "聚落半徑"
        static let minSizeTitle = "成為聚落的最少店數"
        static let corridorTitle = "路線兩側預設範圍"
        static let farTitle = "距離等級"
        static let cooldownTitle = "不重複推薦"
        static func weeks(_ n: Int) -> String { "\(n) 週" }
        static func countStores(_ n: Int) -> String { "\(n) 家" }
        static let setHome = "設為住家"
        static func homeIs(_ name: String) -> String { "目前住家：\(name)" }
        static let noHome = "尚未設定住家"
        static let clearHome = "清除住家"
        static let clusterSection = "聚落條件"
        static func radius(_ m: Double) -> String { "聚落半徑：\(Int(m)) 公尺" }
        static func minSize(_ n: Int) -> String { "至少 \(n) 家成為聚落" }
        static func corridor(_ m: Double) -> String { "路線兩側預設範圍：\(Int(m)) 公尺" }
        static let planningSection = "規劃篩選"
        static let weeklySection = "每週探險"
        static let pickDay = "推薦日"
        static let effort = "努力等級"
        static func nearKm(_ v: Double) -> String { "近：\(Int(v)) 公里內" }
        static func mediumKm(_ v: Double) -> String { "中：\(Int(v)) 公里內" }
        static func farKm(_ v: Double) -> String { "遠：\(Int(v)) 公里內" }
        static func cooldown(_ n: Int) -> String { "同一批店 \(n) 週內不重複推薦" }
        static let includeVisited = "每週探險也推薦去過的店"
        static let backupSection = "備份"
        static let export = "匯出完整備份…"
        static let restore = "從備份還原…"
        static let restoreConfirm = "還原會取代目前所有地圖、地點、設定與探險紀錄。目前資料會先自動備份。"
        static let clearAll = "清空所有資料…"
        static let clearConfirm = "清空會刪除所有地圖、地點、筆記、評分與探險紀錄。目前資料會先自動備份。"
        static let exportFileName = "RouteEats-完整備份.json"
        static func exported(_ path: String) -> String { "已匯出：\(path)" }
        static func restored(_ n: Int) -> String { "已還原 \(n) 個地點。" }
        static let cleared = "已清空所有資料。"
        static func failed(_ e: Error) -> String { "操作失敗：\(e.localizedDescription)" }
        static let badBackup = "備份檔內容無效或版本不支援。"
        static func autoBackup(_ path: String) -> String { "操作前備份在 \(path)" }
        static let dataLocation = "資料存放位置"
        static let about = "本 App 為個人專案，與 Google 或 Apple 無任何隸屬或背書關係。地圖與路線由 Apple 地圖提供；店家頁面來自 Google 地圖。"
    }

    static func storageFailed(_ e: Error) -> String { "儲存失敗：\(e.localizedDescription)" }
    static func loadFailed(_ e: Error) -> String { "資料讀取失敗，已改用空白資料（原檔已保留為 .broken）：\(e.localizedDescription)" }
}
