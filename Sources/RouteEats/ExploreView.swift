import MapKit
import RouteEatsCore
import SwiftUI

enum ClusterSort: String, CaseIterable, Identifiable {
    case count, near, far
    var id: String { rawValue }
    var label: String {
        switch self {
        case .count: return L10n.Explore.sortCount
        case .near: return L10n.Explore.sortNear
        case .far: return L10n.Explore.sortFar
        }
    }
}

/// 探索：把出發點附近的收藏店家分成步行可達的聚落。
struct ExploreView: View {
    @EnvironmentObject var store: AppStore
    @EnvironmentObject var namer: AreaNamer

    @State private var start: SavedLocation?
    @State private var sort: ClusterSort = .count
    @State private var selectedCluster: UUID?
    @State private var camera: MapCameraPosition = .automatic

    private var settings: AppSettings { store.data.settings }

    private var computed: (clusters: [FoodCluster], singles: [UUID]) {
        guard let start else { return ([], []) }
        let maxMeters = settings.exploreMaxKm * 1000
        let pts = store.eligiblePlaces().compactMap { p -> (id: UUID, coordinate: Coordinate)? in
            guard let c = p.coordinate, Geo.distance(start.coordinate, c) <= maxMeters else { return nil }
            return (p.id, c)
        }
        var r = Clustering.cluster(pts, radius: settings.clusterRadius, minSize: settings.minClusterSize)
        let d = { (c: FoodCluster) in Geo.distance(start.coordinate, c.centroid) }
        switch sort {
        case .count: r.clusters.sort { $0.count != $1.count ? $0.count > $1.count : d($0) < d($1) }
        case .near: r.clusters.sort { d($0) < d($1) }
        case .far: r.clusters.sort { d($0) > d($1) }
        }
        return r
    }

    var body: some View {
        let result = computed
        HStack(alignment: .top, spacing: 24) {
            steps
                .frame(width: 290)
            clusterColumn(result)
                .frame(maxWidth: .infinity)
            sidePanel(result.clusters)
                .frame(width: 380)
        }
        .padding(28)
        .onChange(of: start) { _, s in
            selectedCluster = nil
            if let s { camera = region(around: s.coordinate, meters: settings.exploreMaxKm * 2200) }
        }
        .onChange(of: selectedCluster) { _, id in
            if let c = result.clusters.first(where: { $0.id == id }) {
                camera = region(around: c.centroid, meters: max(800, settings.clusterRadius * 5))
            }
        }
    }

    // MARK: 左欄：設定

    private var steps: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Text(L10n.Explore.hero).font(.system(size: 24, weight: .bold)).foregroundStyle(Theme.ink)
                    .padding(.bottom, 4)
                StepCard(title: L10n.Explore.step1) {
                    LocationField(title: L10n.Explore.start, location: $start, quickChips: true)
                }
                StepCard(title: L10n.Explore.step2) {
                    HStack {
                        Text(L10n.Explore.maxDistance).font(.system(size: 13)).foregroundStyle(Theme.body)
                        Spacer()
                        Text(L10n.Explore.rangeKm(settings.exploreMaxKm)).font(.system(size: 13, weight: .bold)).foregroundStyle(Theme.accentInk)
                    }
                    Slider(value: $store.data.settings.exploreMaxKm, in: 1...30, step: 1)
                    PlanningFilterBar()
                }
                StepCard(title: L10n.Explore.step3) {
                    VStack(spacing: 8) {
                        ForEach(ClusterSort.allCases) { s in
                            Button(s.label) { sort = s }.buttonStyle(ChoiceButtonStyle(selected: sort == s))
                        }
                    }
                }
            }
        }
        .scrollIndicators(.never)
    }

    // MARK: 中欄：聚落列表

    @ViewBuilder private func clusterColumn(_ result: (clusters: [FoodCluster], singles: [UUID])) -> some View {
        if start == nil {
            emptyState(icon: "mappin.and.ellipse", title: L10n.Explore.emptyTitle, text: L10n.Explore.intro)
        } else if result.clusters.isEmpty {
            emptyState(icon: "circle.dashed", title: L10n.Explore.noneTitle, text: L10n.Explore.noClusters)
        } else {
            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    Text(L10n.Explore.headline(result.clusters.count)).font(.system(size: 22, weight: .bold)).foregroundStyle(Theme.ink)
                    Text(L10n.Explore.singles(result.singles.count)).font(.system(size: 13)).foregroundStyle(Theme.subtle)
                }
                ScrollView {
                    LazyVStack(spacing: 10) {
                        ForEach(Array(result.clusters.enumerated()), id: \.element.id) { i, c in
                            clusterCard(c, rank: i + 1)
                        }
                    }
                    .padding(.bottom, 12)
                }
                .scrollIndicators(.automatic)
            }
        }
    }

    private func emptyState(icon: String, title: String, text: String) -> some View {
        VStack(spacing: 12) {
            Image(systemName: icon).font(.system(size: 40)).foregroundStyle(Theme.accent)
            Text(title).font(.system(size: 20, weight: .bold)).foregroundStyle(Theme.ink)
            Text(text).font(.system(size: 13)).foregroundStyle(Theme.subtle).multilineTextAlignment(.center)
                .frame(maxWidth: 360)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func clusterCard(_ c: FoodCluster, rank: Int) -> some View {
        let members = c.memberIDs.compactMap(store.place)
        let new = members.filter { $0.status == .want }.count
        let on = c.id == selectedCluster
        return Button { selectedCluster = on ? nil : c.id } label: {
            HStack(alignment: .top, spacing: 14) {
                Text("\(c.count)")
                    .font(.system(size: 18, weight: .bold))
                    .foregroundStyle(on ? .white : Theme.accentInk)
                    .frame(width: 48, height: 48)
                    .background(RoundedRectangle(cornerRadius: 12).fill(on ? Theme.accentFill : Theme.accentSoft))
                VStack(alignment: .leading, spacing: 4) {
                    Text(L10n.Explore.clusterTitle(namer.name(for: c), c))
                        .font(.system(size: 16, weight: .bold)).foregroundStyle(Theme.ink)
                    Text(L10n.Explore.clusterDetail(c.count, new: new, old: c.count - new, start.map { Geo.distance($0.coordinate, c.centroid) } ?? 0))
                        .font(.system(size: 12)).foregroundStyle(Theme.subtle)
                    Text(members.map(\.name).prefix(4).joined(separator: "、") + (members.count > 4 ? "…" : ""))
                        .font(.system(size: 12)).foregroundStyle(Theme.body).lineLimit(2)
                }
                Spacer(minLength: 0)
                Image(systemName: on ? "chevron.down" : "chevron.right").foregroundStyle(Theme.subtle).padding(.top, 4)
            }
            .card(highlighted: on)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    // MARK: 右欄：地圖與挑店

    private func sidePanel(_ clusters: [FoodCluster]) -> some View {
        ScrollView {
            VStack(spacing: 14) {
                map(clusters)
                    .frame(height: 300)
                    .clipShape(RoundedRectangle(cornerRadius: 16))
                    .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(Theme.border))
                if let start, let c = clusters.first(where: { $0.id == selectedCluster }) {
                    StopPlanner(origin: start, cluster: c, title: namer.name(for: c))
                        .id(c.id)
                        .card()
                } else if !clusters.isEmpty {
                    Callout(text: L10n.Explore.selectHint)
                }
            }
        }
        .scrollIndicators(.never)
    }

    private func map(_ clusters: [FoodCluster]) -> some View {
        Map(position: $camera, selection: $selectedCluster) {
            if let start { Marker(L10n.Explore.start, systemImage: "figure.walk", coordinate: start.coordinate.cl).tint(Theme.ink) }
            ForEach(clusters) { c in
                let on = c.id == selectedCluster
                MapCircle(center: c.centroid.cl, radius: settings.clusterRadius)
                    .foregroundStyle(Theme.accent.opacity(on ? 0.25 : 0.12))
                    .stroke(Theme.accent, lineWidth: on ? 2.5 : 1.5)
                Annotation("", coordinate: c.centroid.cl) {
                    Text("\(c.count)")
                        .font(.caption.bold()).foregroundStyle(.white)
                        .padding(6).background(Circle().fill(on ? Theme.accentFill : Theme.accentFill.opacity(0.75)))
                }
                .tag(c.id)
            }
            if let c = clusters.first(where: { $0.id == selectedCluster }) {
                ForEach(c.memberIDs.compactMap(store.place)) { p in
                    if let coord = p.coordinate { Marker(p.name, systemImage: "fork.knife", coordinate: coord.cl).tint(Theme.accent) }
                }
            }
        }
        .mapControls { MapZoomStepper(); MapScaleView() }
    }
}

/// 從聚落挑 1–4 家，排出拜訪順序並開啟導航。
struct StopPlanner: View {
    let origin: SavedLocation
    let cluster: FoodCluster
    let title: String?

    @EnvironmentObject var store: AppStore
    @State private var chosen: [UUID] = []
    @State private var returnToStart = false
    @State private var mode: TransportMode = .walking

    private var maxStops: Int { returnToStart ? 3 : 4 }

    var body: some View {
        let members = cluster.memberIDs.compactMap(store.place)
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(L10n.Explore.clusterTitle(title, cluster)).font(.system(size: 16, weight: .bold)).foregroundStyle(Theme.ink)
                Text(L10n.Explore.pickStops).font(.system(size: 12)).foregroundStyle(Theme.subtle)
            }
            VStack(spacing: 6) {
                ForEach(members) { p in memberRow(p) }
            }
            Toggle(L10n.Explore.returnToStart, isOn: $returnToStart)
                .font(.system(size: 13))
                .onChange(of: returnToStart) { _, on in if on && chosen.count > 3 { chosen = Array(chosen.prefix(3)) } }
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)], spacing: 8) {
                ForEach(TransportMode.allCases) { m in
                    Button { mode = m } label: { Label(m.label, systemImage: m.icon) }
                        .buttonStyle(ChoiceButtonStyle(selected: mode == m))
                }
            }
            HStack {
                Text(chosen.isEmpty ? (returnToStart ? L10n.Explore.maxStopsReturn : L10n.Explore.maxStops) : L10n.Explore.preview(length))
                    .font(.system(size: 12)).foregroundStyle(Theme.subtle)
                Spacer()
                Button(L10n.Explore.optimize, action: optimize).buttonStyle(SecondaryButtonStyle(height: 32)).disabled(chosen.count < 2)
            }
            Button(L10n.startNavigation, action: navigate)
                .buttonStyle(PrimaryButtonStyle(height: 46, fill: Theme.ink, foreground: Theme.inverse))
                .disabled(chosen.isEmpty)
        }
        .onAppear { if chosen.isEmpty { chosen = Array(members.prefix(1).map(\.id)) } }
    }

    private func memberRow(_ p: Place) -> some View {
        let index = chosen.firstIndex(of: p.id)
        return HStack(spacing: 10) {
            Button { toggle(p.id) } label: {
                HStack(spacing: 10) {
                    ZStack {
                        Circle().strokeBorder(index == nil ? Theme.fieldBorder : Theme.accent, lineWidth: 2)
                            .background(Circle().fill(index == nil ? .clear : Theme.accentFill))
                        if let index { Text("\(index + 1)").font(.system(size: 11, weight: .bold)).foregroundStyle(.white) }
                    }
                    .frame(width: 22, height: 22)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(p.name).font(.system(size: 13, weight: .medium)).foregroundStyle(Theme.ink).lineLimit(1)
                        Text("\(p.category) · \(L10n.status(p.status))").font(.system(size: 11)).foregroundStyle(Theme.subtle)
                    }
                    Spacer(minLength: 0)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            Button { Open.google(p) } label: { Image(systemName: "safari").foregroundStyle(Theme.subtle) }
                .buttonStyle(.plain).help(L10n.openInGoogle)
        }
        .padding(.horizontal, 10).padding(.vertical, 8)
        .background(RoundedRectangle(cornerRadius: 10).fill(index == nil ? Theme.noteFill : Theme.accentSoft))
    }

    private func toggle(_ id: UUID) {
        if chosen.contains(id) { chosen.removeAll { $0 == id } }
        else if chosen.count < maxStops { chosen.append(id) }
    }

    private var coords: [Coordinate] { chosen.compactMap { store.place($0)?.coordinate } }

    private var length: Double {
        RouteOrder.length(origin: origin.coordinate, stops: coords, returnToOrigin: returnToStart)
    }

    private func optimize() {
        let order = RouteOrder.optimize(origin: origin.coordinate, stops: coords, returnToOrigin: returnToStart)
        let ids = chosen.filter { store.place($0)?.coordinate != nil }
        chosen = order.map { ids[$0] }
    }

    private func navigate() {
        Open.url(GoogleLinks.multiStop(origin: origin.coordinate, stops: coords, returnToOrigin: returnToStart, mode: mode.google))
    }
}
