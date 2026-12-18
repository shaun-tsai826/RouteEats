import Foundation

/// 從 Google 地圖店家頁面的文字判斷營業狀態。
public enum ClosureSignal: String, Codable, Sendable {
    case permanent   // 頁面寫著永久停業
    case temporary   // 頁面寫著暫時停業
    case open        // 頁面載入了，沒看到停業字樣
    case unknown     // 頁面沒載入成功，無法判斷
}

public enum ClosureDetector {
    static let permanentMarkers = ["永久停業", "永久歇業", "永久關閉", "Permanently closed"]
    static let temporaryMarkers = ["暫時停業", "暫停營業", "暫時關閉", "Temporarily closed"]

    /// 只看頁面前段（店家資訊區），避免「附近地點」等其他店的狀態干擾判斷。
    public static func classify(_ pageText: String, prefixLength: Int = 1500) -> ClosureSignal {
        let head = String(pageText.prefix(prefixLength))
        if permanentMarkers.contains(where: { head.localizedCaseInsensitiveContains($0) }) { return .permanent }
        if temporaryMarkers.contains(where: { head.localizedCaseInsensitiveContains($0) }) { return .temporary }
        return .open
    }
}
