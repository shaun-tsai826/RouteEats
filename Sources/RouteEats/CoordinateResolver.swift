import AppKit
import Foundation
import RouteEatsCore
import WebKit

/// 用隱藏的網頁開啟 Google 地圖店家頁面，等它轉址到含 !3d/!4d 或 @緯度,經度 的網址後取出座標。
@MainActor
final class GoogleCoordinateFetcher: NSObject {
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

    struct Result {
        let coordinate: Coordinate
        let title: String?
    }

    func fetch(_ url: URL, timeout: TimeInterval = 20) async -> Result? {
        webView.load(URLRequest(url: url))
        defer { webView.stopLoading() }
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            try? await Task.sleep(nanoseconds: 400_000_000)
            if Task.isCancelled { return nil }
            if let current = webView.url?.absoluteString, current != url.absoluteString,
               let c = Takeout.coordinate(from: current) {
                // 標題通常是「店名 - Google 地圖」
                let title = webView.title?
                    .components(separatedBy: " - Google").first?
                    .trimmingCharacters(in: .whitespaces)
                return Result(coordinate: c, title: (title?.isEmpty ?? true) ? nil : title)
            }
        }
        return nil
    }
}

/// 批次補座標：Google 頁面優先，失敗時可改用 Apple 地圖搜尋店名。
@MainActor
final class CoordinateResolver: ObservableObject {
    @Published private(set) var isRunning = false
    @Published private(set) var progress = ""
    @Published var lastResult: String?

    private var task: Task<Void, Never>?
    private lazy var fetcher = GoogleCoordinateFetcher()

    enum Outcome { case google, apple, failed }

    func start(store: AppStore, ids: [UUID]) {
        guard !isRunning, !ids.isEmpty else { return }
        isRunning = true
        lastResult = nil
        task = Task {
            var google = 0, apple = 0, failed = 0
            for (i, id) in ids.enumerated() {
                if Task.isCancelled { break }
                guard let p = store.place(id) else { continue }
                progress = L10n.Lists.resolveProgress(i + 1, ids.count, p.name)
                switch await resolve(p, store: store, allowApple: store.data.settings.useAppleSearchFallback) {
                case .google: google += 1
                case .apple: apple += 1
                case .failed: failed += 1
                }
            }
            isRunning = false
            progress = ""
            lastResult = L10n.Lists.resolveDone(google, apple, failed)
        }
    }

    func stop() { task?.cancel() }

    func resolve(_ p: Place, store: AppStore, allowApple: Bool) async -> Outcome {
        if let s = p.googleURL, let url = URL(string: s), let r = await fetcher.fetch(url) {
            store.mutate(p.id) {
                $0.setCoordinate(r.coordinate, source: .googleResolved, verified: true)
                if let t = r.title { $0.googleName = t }
            }
            return .google
        }
        guard allowApple, !Task.isCancelled else { return .failed }
        if let hit = try? await MapServices.search(p.name).first {
            store.mutate(p.id) {
                $0.setCoordinate(hit.coordinate, source: .appleSearch, verified: false)
                if $0.address == nil, !hit.address.isEmpty { $0.address = hit.address }
            }
            return .apple
        }
        return .failed
    }
}
