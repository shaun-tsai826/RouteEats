import RouteEatsCore
import SwiftUI

/// 歇業檢查：逐店開啟 Google 地圖頁面，確認永久歇業就標記。
struct ClosureCheckView: View {
    @EnvironmentObject var store: AppStore
    @State private var current: UUID?
    @State private var checked = 0
    @State private var marked = 0

    /// 從沒檢查過的優先，其次是最久以前檢查的。
    private var queue: [Place] {
        store.data.places
            .filter { $0.status != .closed && $0.googleURL != nil && !store.isAvoided($0) }
            .sorted { ($0.lastClosureCheck ?? .distantPast) < ($1.lastClosureCheck ?? .distantPast) }
    }

    var body: some View {
        let queue = self.queue
        HSplitView {
            VStack(alignment: .leading, spacing: 8) {
                Text(L10n.Closure.intro).font(.callout).foregroundStyle(.secondary)
                Text(L10n.Closure.progress(checked, queue.count, marked)).font(.caption)
                List(queue, selection: $current) { p in
                    VStack(alignment: .leading) {
                        Text(p.name)
                        Text(p.lastClosureCheck.map { "\(L10n.Closure.lastChecked) \($0.formatted(date: .abbreviated, time: .omitted))" } ?? L10n.Closure.neverChecked)
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    .tag(p.id)
                }
            }
            .padding()
            .frame(minWidth: 260, idealWidth: 300, maxWidth: 380)

            VStack(spacing: 0) {
                if let id = current, let p = store.place(id) {
                    HStack {
                        Text(p.name).font(.headline)
                        Spacer()
                        Button(L10n.Closure.markClosed, role: .destructive) { mark(p, closed: true) }
                        Button(L10n.Closure.next) { mark(p, closed: false) }.keyboardShortcut(.defaultAction)
                        Button(L10n.openInBrowser) { Open.google(p) }
                    }
                    .padding(8)
                    Divider()
                    WebView(url: p.googleURL.flatMap(URL.init(string:)))
                } else {
                    Text(queue.isEmpty ? L10n.Closure.done : L10n.Places.selectHint)
                        .foregroundStyle(.secondary).frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
            .frame(minWidth: 500)
        }
        .onAppear { if current == nil { current = queue.first?.id } }
    }

    private func mark(_ p: Place, closed: Bool) {
        store.mutate(p.id) {
            $0.lastClosureCheck = Date()
            if closed { $0.status = .closed }
        }
        checked += 1
        if closed { marked += 1 }
        current = queue.first { $0.id != p.id }?.id
    }
}
