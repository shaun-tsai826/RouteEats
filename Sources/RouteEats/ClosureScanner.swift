import AppKit
import Foundation
import RouteEatsCore
import WebKit

/// 用隱藏的網頁開啟 Google 地圖店家頁面，讀出頁面文字判斷是否寫著停業。
@MainActor
final class GooglePageReader: NSObject {
    private let window: NSWindow
    private let webView: WKWebView

    override init() {
        let frame = NSRect(x: 0, y: 0, width: 1024, height: 768)
        webView = WKWebView(frame: frame)
        window = NSWindow(contentRect: frame, styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = webView
        super.init()
    }

    func closureSignal(_ url: URL, timeout: TimeInterval = 20) async -> ClosureSignal {
        webView.load(URLRequest(url: url))
        defer { webView.stopLoading() }
        let deadline = Date().addingTimeInterval(timeout)
        var sawName = false
        while Date() < deadline {
            try? await Task.sleep(nanoseconds: 500_000_000)
            if Task.isCancelled { return .unknown }
            // 標題通常是「店名 - Google 地圖」；轉成店名代表店家頁面已載入
            guard let name = webView.title?.components(separatedBy: " - Google").first?
                    .trimmingCharacters(in: .whitespaces), !name.isEmpty, !name.hasPrefix("Google"),
                  let text = try? await webView.evaluateJavaScript("document.body ? document.body.innerText : ''") as? String,
                  text.contains(name)
            else { continue }
            let signal = ClosureDetector.classify(text)
            if signal != .open { return signal }
            // 店名出現後再等一輪，讓營業狀態那一行有時間顯示
            if sawName { return .open }
            sawName = true
        }
        return .unknown
    }
}

/// 背景逐店掃描；疑似歇業的店列成名單，由使用者確認後才標記。
@MainActor
final class ClosureScanner: ObservableObject {
    @Published private(set) var isRunning = false
    @Published private(set) var progress = ""
    @Published var lastResult: String?
    /// 疑似歇業（永久或暫時）的店，等使用者確認
    @Published private(set) var suspects: [UUID: ClosureSignal] = [:]
    /// 使用者勾選、準備標記為已歇業的店
    @Published var picked: Set<UUID> = []

    private var task: Task<Void, Never>?
    private lazy var reader = GooglePageReader()

    func start(store: AppStore, ids: [UUID]) {
        guard !isRunning, !ids.isEmpty else { return }
        isRunning = true
        lastResult = nil
        task = Task {
            var open = 0, permanent = 0, temporary = 0, failed = 0
            for (i, id) in ids.enumerated() {
                if Task.isCancelled { break }
                guard let p = store.place(id), let s = p.googleURL, let url = URL(string: s) else { continue }
                progress = L10n.Closure.scanProgress(i + 1, ids.count, p.name)
                switch await reader.closureSignal(url) {
                case .open:
                    open += 1
                    store.mutate(id) { $0.lastClosureCheck = Date() }
                case .permanent:
                    permanent += 1
                    suspects[id] = .permanent
                    picked.insert(id)
                case .temporary:
                    temporary += 1
                    suspects[id] = .temporary
                case .unknown:
                    failed += 1
                }
                // 放慢一點，避免被 Google 當成機器人擋下
                try? await Task.sleep(nanoseconds: 800_000_000)
            }
            isRunning = false
            progress = ""
            lastResult = L10n.Closure.scanDone(open, permanent, temporary, failed)
        }
    }

    func stop() { task?.cancel() }

    /// 使用者處理完一家店（不論標記與否）就從名單移除。
    func resolve(_ id: UUID) {
        suspects[id] = nil
        picked.remove(id)
    }

    /// 把勾選的店標成已歇業，其餘疑似名單視為已檢查、保持原狀。
    func applyPicked(store: AppStore) -> Int {
        let ids = Array(suspects.keys)
        for id in ids {
            let closed = picked.contains(id)
            store.mutate(id) {
                $0.lastClosureCheck = Date()
                if closed { $0.status = .closed }
            }
        }
        let count = picked.count
        suspects.removeAll()
        picked.removeAll()
        return count
    }
}
