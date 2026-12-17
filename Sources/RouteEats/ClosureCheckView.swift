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
        HStack(alignment: .top, spacing: 18) {
            VStack(alignment: .leading, spacing: 12) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(L10n.Closure.title).font(.system(size: 16, weight: .bold)).foregroundStyle(Theme.ink)
                    Text(L10n.Closure.intro).font(.system(size: 12)).foregroundStyle(Theme.subtle)
                        .fixedSize(horizontal: false, vertical: true)
                    Badge(text: L10n.Closure.progress(checked, queue.count, marked), fg: Theme.accentInk, bg: Theme.accentSoft)
                }
                .padding([.horizontal, .top], 16)
                List(queue, selection: $current) { p in
                    VStack(alignment: .leading, spacing: 2) {
                        Text(p.name).foregroundStyle(Theme.ink)
                        Text(p.lastClosureCheck.map { "\(L10n.Closure.lastChecked) \($0.formatted(date: .abbreviated, time: .omitted))" } ?? L10n.Closure.neverChecked)
                            .font(.caption).foregroundStyle(Theme.subtle)
                    }
                    .padding(.vertical, 2)
                    .tag(p.id)
                }
                .scrollContentBackground(.hidden)
            }
            .frame(width: 320)
            .frame(maxHeight: .infinity)
            .background(RoundedRectangle(cornerRadius: 16).fill(Theme.card))
            .clipShape(RoundedRectangle(cornerRadius: 16))
            .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(Theme.border))

            VStack(spacing: 0) {
                if let id = current, let p = store.place(id) {
                    HStack(spacing: 8) {
                        Text(p.name).font(.system(size: 16, weight: .bold)).foregroundStyle(Theme.ink)
                        Spacer()
                        Button(L10n.openInBrowser) { Open.google(p) }.buttonStyle(SecondaryButtonStyle(height: 34))
                        Button(L10n.Closure.markClosed) { mark(p, closed: true) }
                            .buttonStyle(PrimaryButtonStyle(height: 34, fill: Theme.danger, foreground: Theme.inverse)).frame(width: 120)
                        Button(L10n.Closure.next) { mark(p, closed: false) }
                            .buttonStyle(PrimaryButtonStyle(height: 34)).frame(width: 100)
                            .keyboardShortcut(.defaultAction)
                    }
                    .padding(12)
                    Divider().overlay(Theme.border)
                    WebView(url: p.googleURL.flatMap(URL.init(string:)))
                } else {
                    Text(queue.isEmpty ? L10n.Closure.done : L10n.Places.selectHint)
                        .foregroundStyle(Theme.subtle).frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(RoundedRectangle(cornerRadius: 16).fill(Theme.card))
            .clipShape(RoundedRectangle(cornerRadius: 16))
            .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(Theme.border))
        }
        .padding(.horizontal, 28).padding(.vertical, 16)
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
