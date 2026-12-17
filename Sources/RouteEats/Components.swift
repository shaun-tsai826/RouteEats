import AppKit
import MapKit
import RouteEatsCore
import SwiftUI
import WebKit

/// 起點／終點／住家的輸入欄：可搜尋、用目前位置、住家或最近使用。
struct LocationField: View {
    let title: String
    @Binding var location: SavedLocation?
    var allowCurrent = true
    var allowHome = true
    /// 在輸入框下方顯示「目前位置」「住家」快捷按鈕。
    var quickChips = false

    @EnvironmentObject var store: AppStore
    @EnvironmentObject var locator: LocationService
    @State private var text = ""
    @State private var results: [SearchResult] = []
    @State private var showResults = false
    @State private var busy = false
    @State private var error: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 6) {
                TextField(title, text: $text, prompt: Text(L10n.Location.placeholder))
                    .textFieldStyle(.plain)
                    .font(.system(size: 14))
                    .padding(.horizontal, 10)
                    .frame(height: 36)
                    .background(RoundedRectangle(cornerRadius: 10).fill(Theme.card))
                    .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Theme.fieldBorder))
                    .onSubmit(search)
                Button(action: search) {
                    if busy { ProgressView().controlSize(.small) } else { Image(systemName: "magnifyingglass") }
                }
                .help(L10n.search)
                .disabled(busy || text.trimmingCharacters(in: .whitespaces).isEmpty)
                Menu {
                    if allowCurrent { Button(L10n.currentLocation, systemImage: "location.fill", action: useCurrent) }
                    if allowHome {
                        Button(L10n.home, systemImage: "house.fill") { useHome() }
                            .disabled(store.data.settings.home == nil)
                    }
                    if !store.data.recentLocations.isEmpty {
                        Section(L10n.recent) {
                            ForEach(store.data.recentLocations, id: \.self) { loc in
                                Button(loc.name) { choose(loc, remember: false) }
                            }
                        }
                    }
                } label: {
                    Image(systemName: "location")
                }
                .menuStyle(.borderlessButton)
                .fixedSize()
            }
            .popover(isPresented: $showResults, arrowEdge: .bottom) {
                VStack(alignment: .leading, spacing: 0) {
                    Text(L10n.Location.pickResult).font(.headline).padding(8)
                    List(results) { r in
                        Button {
                            choose(r.saved, remember: true)
                            showResults = false
                        } label: {
                            VStack(alignment: .leading) {
                                Text(r.name)
                                if !r.address.isEmpty { Text(r.address).font(.caption).foregroundStyle(.secondary) }
                            }
                        }
                        .buttonStyle(.plain)
                    }
                    .frame(width: 340, height: 260)
                }
            }
            if quickChips {
                HStack(spacing: 6) {
                    if allowCurrent { quickChip(L10n.currentLocation, action: useCurrent) }
                    if allowHome && store.data.settings.home != nil { quickChip(L10n.home, action: useHome) }
                }
            }
            if let error {
                Text(error).font(.caption).foregroundStyle(Theme.danger)
            } else if let location {
                Label(location.name, systemImage: "checkmark.circle.fill")
                    .font(.caption).foregroundStyle(Theme.good)
            }
        }
        .onAppear { if let location, text.isEmpty { text = location.name } }
        .onChange(of: location) { _, new in
            if let new, new.name != text { text = new.name }
        }
    }

    private func quickChip(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title).font(.system(size: 12)).foregroundStyle(Theme.body)
                .padding(.horizontal, 10).frame(height: 28)
                .background(Capsule().fill(Theme.chipFill))
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
    }

    private func choose(_ loc: SavedLocation, remember: Bool) {
        error = nil
        location = loc
        text = loc.name
        if remember { store.addRecent(loc) }
    }

    private func useHome() {
        guard let home = store.data.settings.home else { error = L10n.Location.homeNotSet; return }
        choose(SavedLocation(name: L10n.home + "（\(home.name)）", coordinate: home.coordinate), remember: false)
    }

    private func useCurrent() {
        busy = true
        error = nil
        Task {
            defer { busy = false }
            do {
                let c = try await locator.current()
                choose(SavedLocation(name: L10n.currentLocation, coordinate: c), remember: false)
            } catch LocationService.Failure.denied {
                error = L10n.Location.notAuthorized
            } catch {
                self.error = L10n.Location.currentUnavailable
            }
        }
    }

    private func search() {
        let q = text.trimmingCharacters(in: .whitespaces)
        guard !q.isEmpty else { return }
        busy = true
        error = nil
        Task {
            defer { busy = false }
            do {
                let found = try await MapServices.search(q, near: store.data.settings.home?.coordinate)
                if found.isEmpty {
                    error = L10n.Location.noResults
                } else if found.count == 1 {
                    choose(found[0].saved, remember: true)
                } else {
                    results = Array(found.prefix(10))
                    showResults = true
                }
            } catch {
                self.error = (error as? MKError)?.code == .placemarkNotFound
                    ? L10n.Location.noResults : L10n.Location.searchFailed(q)
            }
        }
    }
}

/// 規劃用的共用篩選：新舊店、類別、要納入的地圖。
struct PlanningFilterBar: View {
    @EnvironmentObject var store: AppStore

    var body: some View {
        // 窄欄（例如探索頁的左欄）放不下一整排時，改成直向排列。
        ViewThatFits(in: .horizontal) {
            HStack { controls }
            VStack(alignment: .leading, spacing: 8) { controls }
        }
    }

    @ViewBuilder private var controls: some View {
            Picker("", selection: $store.data.settings.planning.visitFilter) {
                ForEach(VisitFilter.allCases, id: \.self) { Text(L10n.visitFilter($0)).tag($0) }
            }
            .labelsHidden()
            .fixedSize()
            Picker("", selection: $store.data.settings.planning.category) {
                Text(L10n.allCategories).tag(String?.none)
                ForEach(Category.all, id: \.self) { Text($0).tag(String?.some($0)) }
            }
            .labelsHidden()
            .fixedSize()
            let normal = store.data.lists.filter { $0.kind == .normal }
            if normal.count > 1 {
                Menu(L10n.Lists.includeInPlanning) {
                    ForEach(normal) { list in
                        Toggle(list.name, isOn: Binding(
                            get: { !store.data.settings.planning.excludedListIDs.contains(list.id) },
                            set: { on in
                                if on { store.data.settings.planning.excludedListIDs.remove(list.id) }
                                else { store.data.settings.planning.excludedListIDs.insert(list.id) }
                            }))
                    }
                }
                .fixedSize()
            }
    }
}

/// 內嵌的網頁（顯示 Google 地圖店家頁面）。
struct WebView: NSViewRepresentable {
    let url: URL?

    func makeNSView(context: Context) -> WKWebView { WKWebView() }

    func updateNSView(_ view: WKWebView, context: Context) {
        guard let url, context.coordinator.loaded != url else { return }
        context.coordinator.loaded = url
        view.load(URLRequest(url: url))
    }

    func makeCoordinator() -> Holder { Holder() }
    final class Holder { var loaded: URL? }
}

struct RatingPicker: View {
    @Binding var rating: Int?

    var body: some View {
        HStack(spacing: 2) {
            ForEach(1...5, id: \.self) { n in
                Image(systemName: (rating ?? 0) >= n ? "star.fill" : "star")
                    .foregroundStyle(Theme.star)
                    .onTapGesture { rating = rating == n ? nil : n }
            }
            if rating == nil { Text(L10n.unrated).font(.caption).foregroundStyle(.secondary) }
        }
    }
}

enum Open {
    static func url(_ url: URL?) {
        if let url { NSWorkspace.shared.open(url) }
    }

    static func google(_ p: Place) {
        if let s = p.googleURL, let url = URL(string: s) {
            NSWorkspace.shared.open(url)
        } else if let c = p.coordinate,
                  let url = URL(string: String(format: "https://www.google.com/maps/search/?api=1&query=%.6f,%.6f", c.latitude, c.longitude)) {
            NSWorkspace.shared.open(url)
        }
    }
}

extension MKMapRect {
    func padded(_ ratio: Double = 0.15) -> MKMapRect {
        insetBy(dx: -size.width * ratio, dy: -size.height * ratio)
    }
}

func region(around c: Coordinate, meters: Double) -> MapCameraPosition {
    .region(MKCoordinateRegion(center: c.cl, latitudinalMeters: meters, longitudinalMeters: meters))
}
