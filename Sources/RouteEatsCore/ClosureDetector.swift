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
    /// Google 的停業狀態會單獨成一行；只認短行，避免店家貼文裡的「暫停營業一天」被誤判。
    public static func classify(_ pageText: String, prefixLength: Int = 1500, maxLineLength: Int = 24) -> ClosureSignal {
        let lines = String(pageText.prefix(prefixLength))
            .split(whereSeparator: \.isNewline)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty && $0.count <= maxLineLength }
        func has(_ markers: [String]) -> Bool {
            lines.contains { line in markers.contains { line.localizedCaseInsensitiveContains($0) } }
        }
        if has(permanentMarkers) { return .permanent }
        if has(temporaryMarkers) { return .temporary }
        return .open
    }
}
