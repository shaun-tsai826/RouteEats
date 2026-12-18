import RouteEatsCore
import SwiftUI

/// 歇業檢查：背景自動掃描列出疑似歇業的店，或逐店開啟 Google 地圖頁面確認。
struct ClosureCheckView: View {
    @EnvironmentObject var store: AppStore
    @EnvironmentObject var scanner: ClosureScanner
    @State private var current: UUID?
    @State private var checked = 0
    @State private var marked = 0

    /// 從沒檢查過的優先，其次是最久以前檢查的。
    private var queue: [Place] {
        store.data.places
            .filter { $0.status != .closed && $0.googleURL != nil && !store.isAvoided($0) && scanner.suspects[$0.id] == nil }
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
                    scanControls(queue)
                }
                .padding([.horizontal, .top], 16)
                if !scanner.suspects.isEmpty { suspectList }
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

    private func scanControls(_ queue: [Place]) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            if scanner.isRunning {
                HStack(spacing: 8) {
                    ProgressView().controlSize(.small)
                    Text(scanner.progress).font(.system(size: 12)).foregroundStyle(Theme.body).lineLimit(1)
                    Spacer()
                    Button(L10n.Closure.scanStop) { scanner.stop() }.buttonStyle(SecondaryButtonStyle(height: 30))
                }
            } else {
                Button(L10n.Closure.scanStart) { scanner.start(store: store, ids: queue.map(\.id)) }
                    .buttonStyle(PrimaryButtonStyle(height: 34))
                    .disabled(queue.isEmpty)
            }
            if let r = scanner.lastResult {
                Text(r).font(.system(size: 12)).foregroundStyle(Theme.subtle).fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var suspectList: some View {
        let ids = scanner.suspects.keys.compactMap { store.place($0) }.sorted { $0.name < $1.name }
        return VStack(alignment: .leading, spacing: 8) {
            Text(L10n.Closure.suspectsTitle).font(.system(size: 14, weight: .bold)).foregroundStyle(Theme.danger)
            Text(L10n.Closure.suspectsHint).font(.system(size: 11)).foregroundStyle(Theme.subtle)
            ScrollView {
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(ids) { p in
                        HStack(spacing: 8) {
                            Toggle("", isOn: Binding(
                                get: { scanner.picked.contains(p.id) },
                                set: { on in if on { scanner.picked.insert(p.id) } else { scanner.picked.remove(p.id) } }
                            ))
                            .labelsHidden().toggleStyle(.checkbox)
                            Button { current = p.id } label: {
                                Text(p.name).foregroundStyle(current == p.id ? Theme.accentInk : Theme.ink).lineLimit(1)
                            }
                            .buttonStyle(.plain)
                            Spacer()
                            let permanent = scanner.suspects[p.id] == .permanent
                            Badge(text: permanent ? L10n.Closure.permanentTag : L10n.Closure.temporaryTag,
                                  fg: permanent ? Theme.danger : Theme.warn, bg: Theme.warnSoft)
                        }
                    }
                }
            }
            .frame(maxHeight: 160)
            Button(L10n.Closure.applyPicked(scanner.picked.count)) {
                let n = scanner.applyPicked(store: store)
                marked += n
                scanner.lastResult = L10n.Closure.applied(n)
                current = queue.first?.id
            }
            .buttonStyle(PrimaryButtonStyle(height: 34, fill: Theme.danger, foreground: Theme.inverse))
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 12).fill(Theme.warnSoft))
        .padding(.horizontal, 12)
    }

    private func mark(_ p: Place, closed: Bool) {
        scanner.resolve(p.id)
        store.mutate(p.id) {
            $0.lastClosureCheck = Date()
            if closed { $0.status = .closed }
        }
        checked += 1
        if closed { marked += 1 }
        current = queue.first { $0.id != p.id }?.id
    }
}
