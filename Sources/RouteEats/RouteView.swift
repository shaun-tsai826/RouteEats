import MapKit
import RouteEatsCore
import SwiftUI

/// 繞路時間：逐一呼叫 Apple 地圖 ETA（有頻率限制，所以只自動算前幾家，其餘按需計算）。
@MainActor
final class DetourCalculator: ObservableObject {
    @Published private(set) var values: [UUID: TimeInterval?] = [:]
    private var task: Task<Void, Never>?
    private var queue: [UUID] = []
    private var context: (origin: Coordinate, destination: Coordinate, base: TimeInterval, mode: TransportMode)?
    private var coords: [UUID: Coordinate] = [:]

    static let autoLimit = 12

    func reset(origin: Coordinate, destination: Coordinate, base: TimeInterval, mode: TransportMode, hits: [(UUID, Coordinate)]) {
        task?.cancel()
        values = [:]
        context = (origin, destination, base, mode)
        coords = Dictionary(hits, uniquingKeysWith: { a, _ in a })
        queue = hits.prefix(Self.autoLimit).map(\.0)
        run()
    }

    func request(_ id: UUID) {
        guard values[id] == nil, !queue.contains(id), inFlight != id else { return }
        queue.insert(id, at: 0)
        if task == nil { run() }
    }

    @Published private var inFlight: UUID?

    func isPending(_ id: UUID) -> Bool { inFlight == id || queue.contains(id) }

    private func run() {
        task = Task {
            while let ctx = context, !queue.isEmpty, !Task.isCancelled {
                let id = queue.removeFirst()
                guard values[id] == nil, let c = coords[id] else { continue }
                inFlight = id
                defer { inFlight = nil }
                do {
                    async let a = MapServices.eta(from: ctx.origin, to: c, mode: ctx.mode)
                    async let b = MapServices.eta(from: c, to: ctx.destination, mode: ctx.mode)
                    let total = try await a + b
                    if !Task.isCancelled { values[id] = .some(max(0, total - ctx.base)) }
                } catch {
                    if !Task.isCancelled { values[id] = .some(nil) }
                }
            }
            task = nil
        }
    }
}

/// 顯示用的筆記：拿掉網址，保留文字。
enum NoteText {
    static func clean(_ s: String) -> String {
        let noURL = s.replacingOccurrences(of: #"https?://\S+"#, with: "", options: .regularExpression)
        return noURL
            .components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: CharacterSet.whitespaces.union(CharacterSet(charactersIn: ":："))) }
            .filter { !$0.isEmpty && !($0.hasPrefix("@") && !$0.contains(" ")) }
            .joined(separator: "\n")
    }
}

/// 順路吃：左邊三步驟設定、中間沿途時間軸、右邊地圖與行程。
struct RouteView: View {
    @EnvironmentObject var store: AppStore
    @StateObject private var detours = DetourCalculator()

    @State private var origin: SavedLocation?
    @State private var destination: SavedLocation?
    @State private var mode: TransportMode = .driving
    @State private var width: Double = 500
    @State private var routes: [RouteOption] = []
    @State private var routeIndex = 0
    @State private var loading = false
    @State private var message: String?
    @State private var selected: [UUID] = []
    @State private var focused: UUID?
    @State private var category: String?
    @State private var onlyWant = false
    @State private var showAvoided = true
    @State private var hideUncategorized = true
    /// 沿途比對結果只在路線、範圍或篩選改變時重算（地點可能有數千家）。
    @State private var allHits: [CorridorHit] = []
    @State private var avoidedHits: [CorridorHit] = []
    @State private var camera: MapCameraPosition = .automatic
    /// 換路線時重建地圖：MapKit 一次加入大量標記時偶爾不重畫，重建可確保以新視角繪製。
    @State private var mapID = UUID()

    private static let maxStops = 3

    private var route: RouteOption? { routes.indices.contains(routeIndex) ? routes[routeIndex] : nil }

    private func corridor(_ places: [Place]) -> [CorridorHit] {
        guard let route else { return [] }
        let pts = places.compactMap { p in p.coordinate.map { (id: p.id, coordinate: $0) } }
        return Corridor.match(places: pts, route: route.coordinates, width: width)
    }

    private func recompute() {
        allHits = corridor(store.eligiblePlaces())
        avoidedHits = corridor(store.data.places.filter(store.isAvoided))
        resetDetours()
    }

    private var hits: [CorridorHit] {
        allHits.filter { hit in
            guard let p = store.place(hit.placeID) else { return false }
            return (category == nil || p.category == category)
                && (!onlyWant || p.status == .want)
                && (!hideUncategorized || category != nil || p.category != Category.uncategorized)
        }
    }

    var body: some View {
        HStack(alignment: .top, spacing: 24) {
            steps.frame(width: 290)
            timeline.frame(minWidth: 420, maxWidth: .infinity)
            sidePanel.frame(width: 320)
        }
        .padding(.horizontal, 28)
        .padding(.top, 24)
        .onAppear { width = store.data.settings.corridorMeters }
        .onChange(of: store.data.settings.planning) { _, _ in recompute() }
        .onChange(of: store.data.lists) { _, _ in recompute() }
        .onChange(of: width) { _, _ in recompute() }
        .onChange(of: routeIndex) { _, _ in
            recompute()
            if let route { fit(route) }
        }
        .onChange(of: origin) { _, o in
            message = nil
            if route == nil, let o { camera = region(around: o.coordinate, meters: 4000) }
        }
        .onChange(of: destination) { _, _ in message = nil }
    }

    // MARK: 左欄：三步驟

    private var steps: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Text(L10n.Route.hero)
                    .font(.system(size: 24, weight: .bold))
                    .foregroundStyle(Theme.ink)
                    .lineSpacing(2)
                    .padding(.bottom, 4)
                StepCard(title: L10n.Route.step1) {
                    LocationField(title: L10n.Route.origin, location: $origin, quickChips: true)
                }
                StepCard(title: L10n.Route.step2) {
                    LocationField(title: L10n.Route.destination, location: $destination, quickChips: true)
                }
                StepCard(title: L10n.Route.step3) {
                    LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)], spacing: 8) {
                        ForEach(TransportMode.allCases) { m in
                            Button { mode = m } label: { Label(m.label, systemImage: m.icon) }
                                .buttonStyle(ChoiceButtonStyle(selected: mode == m))
                        }
                    }
                    if mode == .bicycle || mode == .motorcycle {
                        Text(mode == .bicycle ? L10n.estimatedNote : L10n.motorcycleNote)
                            .font(.system(size: 12)).foregroundStyle(Theme.subtle)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                HStack(spacing: 8) {
                    Button(loading ? L10n.Route.querying : L10n.Route.find, action: query)
                        .buttonStyle(PrimaryButtonStyle(height: 50))
                        .disabled(loading)
                    Button { swap(&origin, &destination); if route != nil { query() } } label: {
                        Image(systemName: "arrow.up.arrow.down")
                    }
                    .buttonStyle(SecondaryButtonStyle(height: 50))
                    .help(L10n.Route.swap)
                    .accessibilityLabel(L10n.Route.swap)
                }
                if let message {
                    Text(message).font(.system(size: 13)).foregroundStyle(Theme.danger)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(.bottom, 24)
        }
        .scrollIndicators(.never)
        .onChange(of: mode) { _, _ in if route != nil { query() } }
    }

    // MARK: 中欄：沿途時間軸

    @ViewBuilder private var timeline: some View {
        if let route {
            let hits = self.hits
            let avoided = avoidedHits
            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .firstTextBaseline, spacing: 12) {
                    Text(L10n.Route.headline(route)).font(.system(size: 22, weight: .bold)).foregroundStyle(Theme.ink)
                    Text(L10n.Route.canStop(hits.count)).font(.system(size: 14)).foregroundStyle(Theme.tabText)
                    if !avoided.isEmpty {
                        Button { showAvoided.toggle() } label: {
                            Badge(text: L10n.Route.avoidedBadge(avoided.count) + (showAvoided ? "" : "（已隱藏）"))
                        }
                        .buttonStyle(.plain)
                        .help(L10n.Route.showAvoided)
                    }
                }
                filters
                if routes.count > 1 {
                    ScrollView(.horizontal) {
                        HStack(spacing: 8) {
                            ForEach(routes.indices, id: \.self) { i in
                                Button(L10n.Route.routeChip(i, routes[i])) { routeIndex = i }
                                    .buttonStyle(ChipButtonStyle(selected: i == routeIndex))
                                    .fixedSize()
                            }
                        }
                    }
                    .scrollIndicators(.never)
                }
                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: 0) {
                            endpointRow(L10n.Route.kmMark(0), origin?.name ?? "", square: false)
                            ForEach(entries(hits, avoided), id: \.id) { entry in
                                if entry.avoided {
                                    avoidedRow(entry.hit)
                                } else {
                                    stopRow(entry.hit).id(entry.hit.placeID)
                                }
                            }
                            endpointRow(L10n.Route.kmMark(route.distance), destination?.name ?? "", square: true)
                        }
                        .padding(.bottom, 24)
                    }
                    .onChange(of: focused) { _, id in
                        if let id { withAnimation { proxy.scrollTo(id, anchor: .center) } }
                    }
                }
            }
        } else {
            VStack(spacing: 12) {
                Image(systemName: "point.topleft.down.to.point.bottomright.curvepath")
                    .font(.system(size: 44)).foregroundStyle(Theme.accent)
                Text(L10n.Route.emptyTitle).font(.system(size: 20, weight: .bold)).foregroundStyle(Theme.ink)
                Text(L10n.Route.intro).font(.system(size: 14)).foregroundStyle(Theme.subtle)
            }
            .frame(maxWidth: .infinity, minHeight: 400)
        }
    }

    private var filters: some View {
        let counts = Dictionary(grouping: allHits.compactMap { store.place($0.placeID)?.category }, by: { $0 })
        let top = counts.filter { $0.key != Category.uncategorized }
            .sorted { $0.value.count > $1.value.count }.prefix(5).map(\.key)
        let uncategorized = counts[Category.uncategorized]?.count ?? 0
        return ScrollView(.horizontal) {
            HStack(spacing: 8) {
                Button(L10n.Route.all) { category = nil }.buttonStyle(ChipButtonStyle(selected: category == nil))
                ForEach(top, id: \.self) { c in
                    Button(c) { category = category == c ? nil : c }.buttonStyle(ChipButtonStyle(selected: category == c))
                }
                Button(L10n.Route.onlyWant) { onlyWant.toggle() }.buttonStyle(ChipButtonStyle(selected: onlyWant))
                if uncategorized > 0 && category == nil {
                    Button(L10n.Route.hideUncategorized(uncategorized)) { hideUncategorized.toggle() }
                        .buttonStyle(ChipButtonStyle(selected: hideUncategorized))
                        .help(L10n.Route.hideUncategorizedHelp)
                }
                Menu {
                    ForEach([200.0, 300, 500, 800, 1000, 1500, 2000, 3000], id: \.self) { m in
                        Button(L10n.meters(m)) { width = m }
                    }
                } label: {
                    Text(L10n.Route.corridorChip(width) + " ▾")
                }
                .menuStyle(.button).buttonStyle(ChipButtonStyle(selected: false)).fixedSize()
                listsMenu
            }
        }
        .scrollIndicators(.never)
    }

    @ViewBuilder private var listsMenu: some View {
        let normal = store.data.lists.filter { $0.kind == .normal }
        if normal.count > 1 {
            Menu {
                ForEach(normal) { list in
                    Toggle(list.name, isOn: Binding(
                        get: { !store.data.settings.planning.excludedListIDs.contains(list.id) },
                        set: { on in
                            if on { store.data.settings.planning.excludedListIDs.remove(list.id) }
                            else { store.data.settings.planning.excludedListIDs.insert(list.id) }
                        }))
                }
            } label: {
                Text(L10n.Route.listsChip + " ▾")
            }
            .menuStyle(.button).buttonStyle(ChipButtonStyle(selected: false)).fixedSize()
        }
    }

    private struct Entry { let hit: CorridorHit; let avoided: Bool; var id: String { (avoided ? "a" : "s") + hit.placeID.uuidString } }

    private func entries(_ hits: [CorridorHit], _ avoided: [CorridorHit]) -> [Entry] {
        let a = showAvoided ? avoided.map { Entry(hit: $0, avoided: true) } : []
        return (hits.map { Entry(hit: $0, avoided: false) } + a).sorted { $0.hit.along < $1.hit.along }
    }

    /// 時間軸的一列：左邊公里數、中間線與節點、右邊內容。
    private func timelineRow<Marker: View, Content: View>(
        _ km: String, markerTop: CGFloat, line: Bool = true,
        @ViewBuilder marker: () -> Marker, @ViewBuilder content: () -> Content
    ) -> some View {
        HStack(alignment: .top, spacing: 0) {
            Text(km).font(.system(size: 12)).foregroundStyle(Theme.subtle)
                .frame(width: 60, alignment: .trailing).padding(.trailing, 0)
                .padding(.top, markerTop)
            marker().frame(width: 24).padding(.top, markerTop)
            content().padding(.leading, 8).padding(.vertical, 6)
        }
        .background(alignment: .topLeading) {
            if line { Rectangle().fill(Theme.accent).frame(width: 4).padding(.leading, 70) }
        }
    }

    private func endpointRow(_ km: String, _ name: String, square: Bool) -> some View {
        timelineRow(km, markerTop: 14, line: false) {
            RoundedRectangle(cornerRadius: square ? 3 : 6).fill(Theme.ink).frame(width: 12, height: 12)
        } content: {
            Text(name).font(.system(size: 14, weight: .bold)).foregroundStyle(Theme.ink).padding(.vertical, 8)
        }
    }

    private func avoidedRow(_ hit: CorridorHit) -> some View {
        timelineRow(L10n.Route.kmMark(hit.along), markerTop: 16) {
            RoundedRectangle(cornerRadius: 3).fill(Theme.avoidMarker).frame(width: 14, height: 14)
                .overlay(RoundedRectangle(cornerRadius: 3).strokeBorder(Theme.background, lineWidth: 2))
        } content: {
            HStack(spacing: 8) {
                Image(systemName: "exclamationmark.triangle.fill")
                Text(L10n.Route.avoidedRow(store.place(hit.placeID)?.name ?? ""))
            }
            .font(.system(size: 13)).foregroundStyle(Theme.avoid)
            .padding(.horizontal, 14).padding(.vertical, 10)
            .background(RoundedRectangle(cornerRadius: 12).fill(Theme.avoidSoft))
        }
    }

    @ViewBuilder private func stopRow(_ hit: CorridorHit) -> some View {
        if let p = store.place(hit.placeID) {
            let isSelected = selected.contains(p.id)
            timelineRow(L10n.Route.kmMark(hit.along), markerTop: 24) {
                Circle()
                    .fill(isSelected ? Theme.accent : Theme.background)
                    .overlay(Circle().strokeBorder(Theme.accent, lineWidth: isSelected ? 0 : 3))
                    .frame(width: isSelected ? 20 : 16, height: isSelected ? 20 : 16)
            } content: {
                stopCard(p, hit, isSelected)
            }
        }
    }

    private func stopCard(_ p: Place, _ hit: CorridorHit, _ isSelected: Bool) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                Text(p.name).font(.system(size: 16, weight: .bold)).foregroundStyle(Theme.ink)
                Spacer(minLength: 8)
                detourLabel(p.id)
            }
            Text(meta(p, hit)).font(.system(size: 13)).foregroundStyle(Theme.subtle)
                .fixedSize(horizontal: false, vertical: true)
            let note = [p.personalNote, p.originalNote].map(NoteText.clean).first { !$0.isEmpty }
            if let note {
                Text(note).font(.system(size: 13)).foregroundStyle(Theme.body).lineLimit(2)
                    .padding(.horizontal, 10).padding(.vertical, 8)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(RoundedRectangle(cornerRadius: 10).fill(Theme.noteFill))
            }
            HStack(spacing: 8) {
                if isSelected {
                    Button(L10n.Route.added) { selected.removeAll { $0 == p.id } }
                        .buttonStyle(SoftButtonStyle())
                } else {
                    Button(selected.count >= Self.maxStops ? L10n.Route.full : L10n.Route.add) {
                        selected.append(p.id)
                        detours.request(p.id)
                    }
                    .buttonStyle(PrimaryButtonStyle(height: 40))
                    .disabled(selected.count >= Self.maxStops)
                    .help(L10n.Route.maxWaypoints)
                }
                Button(L10n.Route.reviews) { Open.google(p) }.buttonStyle(SecondaryButtonStyle())
            }
        }
        .card(highlighted: isSelected || focused == p.id, padding: 14)
        .contentShape(Rectangle())
        .onTapGesture { focused = p.id }
    }

    @ViewBuilder private func detourLabel(_ id: UUID) -> some View {
        if let value = detours.values[id] {
            if let s = value {
                Text(L10n.Route.extra(s)).font(.system(size: 13, weight: .bold))
                    .foregroundStyle(s <= 600 ? Theme.good : Theme.warn)
            } else {
                Text(L10n.Route.detourUnavailable).font(.system(size: 12)).foregroundStyle(Theme.subtle)
            }
        } else if detours.isPending(id) {
            ProgressView().controlSize(.small)
        } else {
            Button(L10n.Route.calcDetour) { detours.request(id) }
                .buttonStyle(.link).font(.system(size: 12))
        }
    }

    private func meta(_ p: Place, _ hit: CorridorHit) -> String {
        var parts = [p.category, L10n.Route.offset(hit.distance)]
        if p.status == .visited { parts.append(L10n.Route.visited(p.rating)) }
        let lists = store.listNames(p)
        if !lists.isEmpty { parts.append(L10n.Route.fromLists(lists)) }
        return parts.joined(separator: " · ")
    }

    // MARK: 右欄：地圖與行程

    private var sidePanel: some View {
        VStack(alignment: .leading, spacing: 12) {
            map
                .frame(height: 320)
                .clipShape(RoundedRectangle(cornerRadius: 16))
                .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(Theme.border))
            VStack(alignment: .leading, spacing: 10) {
                Text(L10n.Route.itinerary).font(.system(size: 16, weight: .bold)).foregroundStyle(Theme.ink)
                let stops = orderedStops
                VStack(alignment: .leading, spacing: 6) {
                    itineraryLine(1, origin?.name ?? L10n.Route.origin, bold: false)
                    ForEach(Array(stops.enumerated()), id: \.offset) { i, p in
                        itineraryLine(i + 2, p.name, bold: true)
                    }
                    itineraryLine(stops.count + 2, destination?.name ?? L10n.Route.destination, bold: false)
                }
                if let summary { Text(summary).font(.system(size: 13)).foregroundStyle(Theme.subtle) }
                Button(L10n.Route.navigateGoogle, action: navigate)
                    .buttonStyle(PrimaryButtonStyle(height: 48, fill: Theme.ink, foreground: Theme.inverse))
                    .disabled(origin == nil || destination == nil)
            }
            .card()
            Spacer()
        }
    }

    private func itineraryLine(_ n: Int, _ text: String, bold: Bool) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text("\(n).").font(.system(size: 13)).foregroundStyle(Theme.subtle).frame(width: 20, alignment: .trailing)
            Text(text).font(.system(size: 14, weight: bold ? .bold : .regular))
                .foregroundStyle(bold ? Theme.ink : Theme.body).lineLimit(1)
        }
    }

    private var orderedStops: [Place] {
        allHits.filter { selected.contains($0.placeID) }.compactMap { store.place($0.placeID) }
    }

    private var summary: String? {
        guard let route else { return nil }
        if selected.isEmpty { return L10n.Route.tripDirect(mode.label, route.expectedTravelTime) }
        let extras = selected.compactMap { detours.values[$0] ?? nil }
        guard extras.count == selected.count else { return nil }
        let extra = extras.reduce(0, +)
        return L10n.Route.tripSummary(mode.label, route.expectedTravelTime + extra, extra: extra)
    }

    private var map: some View {
        mapContent.id(mapID)
    }

    private var mapContent: some View {
        Map(position: $camera, selection: $focused) {
            if let route {
                ForEach(Array(routes.enumerated()), id: \.offset) { i, r in
                    if i != routeIndex { MapPolyline(r.polyline).stroke(.gray.opacity(0.5), lineWidth: 3) }
                }
                MapPolyline(route.polyline).stroke(Theme.accent, lineWidth: 6)
            }
            if let origin { Marker(L10n.Route.origin, systemImage: "flag", coordinate: origin.coordinate.cl).tint(Theme.ink) }
            if let destination { Marker(L10n.Route.destination, systemImage: "flag.checkered", coordinate: destination.coordinate.cl).tint(Theme.ink) }
            // 店家多時用小圓點，只有加入行程或點選的店用大圖釘，避免蓋住路線。
            ForEach(hits) { hit in
                if let p = store.place(hit.placeID), let c = p.coordinate {
                    if selected.contains(p.id) || focused == p.id {
                        Marker(p.name, systemImage: "fork.knife", coordinate: c.cl)
                            .tint(selected.contains(p.id) ? Theme.accent : Theme.ink)
                            .tag(p.id)
                    } else {
                        Annotation("", coordinate: c.cl) {
                            Circle().fill(Theme.card).frame(width: 10, height: 10)
                                .overlay(Circle().strokeBorder(Theme.accent, lineWidth: 2.5))
                        }
                        .tag(p.id)
                    }
                }
            }
            if showAvoided {
                ForEach(avoidedHits) { hit in
                    if let c = store.place(hit.placeID)?.coordinate {
                        Annotation("", coordinate: c.cl) {
                            RoundedRectangle(cornerRadius: 2).fill(Theme.avoidMarker).frame(width: 8, height: 8)
                        }
                    }
                }
            }
        }
        .mapControls { MapZoomStepper(); MapCompass() }
    }

    // MARK: 動作

    private func query() {
        guard let o = origin, let d = destination else { message = L10n.Route.needBoth; return }
        loading = true
        message = nil
        Task {
            defer { loading = false }
            do {
                let found = try await MapServices.routes(from: o.coordinate, to: d.coordinate, mode: mode)
                routes = found
                routeIndex = 0
                selected = []
                focused = nil
                recompute()
                if let r = found.first {
                    fit(r)
                } else {
                    message = L10n.Route.noRoute
                }
            } catch {
                routes = []
                allHits = []
                avoidedHits = []
                message = (error as? MKError)?.code == .directionsNotFound ? L10n.Route.noRoute : L10n.Route.failed(error)
            }
        }
    }

    /// 讓地圖縮放到整條路線。
    private func fit(_ r: RouteOption) {
        camera = .region(MKCoordinateRegion(r.polyline.boundingMapRect.padded(0.3)))
        mapID = UUID()
    }

    private func resetDetours() {
        guard let route, let o = origin, let d = destination else { return }
        let pts = allHits.compactMap { hit in store.place(hit.placeID)?.coordinate.map { (hit.placeID, $0) } }
        detours.reset(origin: o.coordinate, destination: d.coordinate, base: route.expectedTravelTime, mode: mode, hits: pts)
    }

    private func navigate() {
        guard let o = origin, let d = destination else { return }
        let waypoints = orderedStops.compactMap(\.coordinate)
        Open.url(GoogleLinks.directions(origin: o.coordinate, destination: d.coordinate, waypoints: waypoints, mode: mode.google))
    }
}
