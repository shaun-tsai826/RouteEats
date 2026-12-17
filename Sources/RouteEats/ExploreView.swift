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
        HSplitView {
            VStack(alignment: .leading, spacing: 10) {
                LocationField(title: L10n.Explore.start, location: $start)
                PlanningFilterBar()
                VStack(alignment: .leading, spacing: 2) {
                    Text("\(L10n.Explore.maxDistance)：\(String(format: "%.0f", settings.exploreMaxKm)) 公里").font(.caption)
                    Slider(value: $store.data.settings.exploreMaxKm, in: 1...30, step: 1)
                }
                Picker(L10n.Explore.sort, selection: $sort) {
                    ForEach(ClusterSort.allCases) { Text($0.label).tag($0) }
                }
                .fixedSize()
                Divider()
                if start == nil {
                    Text(L10n.Explore.intro).foregroundStyle(.secondary)
                    Spacer()
                } else if result.clusters.isEmpty {
                    Text(L10n.Explore.noClusters).foregroundStyle(.secondary)
                    Spacer()
                } else {
                    List(result.clusters, selection: $selectedCluster) { c in
                        clusterRow(c).tag(c.id)
                    }
                    Text(L10n.Explore.singles(result.singles.count)).font(.caption).foregroundStyle(.secondary)
                }
            }
            .padding()
            .frame(minWidth: 320, idealWidth: 360, maxWidth: 460)

            VStack(spacing: 0) {
                map(result.clusters)
                if let start, let c = result.clusters.first(where: { $0.id == selectedCluster }) {
                    Divider()
                    StopPlanner(origin: start, cluster: c, title: namer.name(for: c))
                        .id(c.id)
                        .frame(height: 280)
                }
            }
            .frame(minWidth: 420)
        }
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

    private func clusterRow(_ c: FoodCluster) -> some View {
        let members = c.memberIDs.compactMap(store.place)
        let new = members.filter { $0.status == .want }.count
        return VStack(alignment: .leading, spacing: 2) {
            Text(L10n.Explore.clusterTitle(namer.name(for: c), c)).fontWeight(.medium)
            Text(L10n.Explore.clusterDetail(c.count, new: new, old: c.count - new, start.map { Geo.distance($0.coordinate, c.centroid) } ?? 0))
                .font(.caption).foregroundStyle(.secondary)
            Text(members.map(\.name).prefix(4).joined(separator: "、") + (members.count > 4 ? "…" : ""))
                .font(.caption2).foregroundStyle(.secondary).lineLimit(1)
        }
    }

    private func map(_ clusters: [FoodCluster]) -> some View {
        Map(position: $camera, selection: $selectedCluster) {
            if let start { Marker(L10n.Explore.start, systemImage: "figure.walk", coordinate: start.coordinate.cl).tint(.green) }
            ForEach(clusters) { c in
                MapCircle(center: c.centroid.cl, radius: settings.clusterRadius)
                    .foregroundStyle((c.id == selectedCluster ? Color.orange : .red).opacity(0.18))
                    .stroke(c.id == selectedCluster ? .orange : .red, lineWidth: 1.5)
                Annotation("", coordinate: c.centroid.cl) {
                    Text("\(c.count)")
                        .font(.caption.bold()).foregroundStyle(.white)
                        .padding(6).background(Circle().fill(c.id == selectedCluster ? .orange : .red))
                }
                .tag(c.id)
            }
            if let c = clusters.first(where: { $0.id == selectedCluster }) {
                ForEach(c.memberIDs.compactMap(store.place)) { p in
                    if let coord = p.coordinate { Marker(p.name, systemImage: "fork.knife", coordinate: coord.cl).tint(.orange) }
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
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(L10n.Explore.clusterTitle(title, cluster)).font(.headline)
                Spacer()
                Text(L10n.Explore.pickStops).font(.caption).foregroundStyle(.secondary)
            }
            List {
                ForEach(members) { p in
                    HStack {
                        Toggle(isOn: Binding(
                            get: { chosen.contains(p.id) },
                            set: { on in
                                if on { if chosen.count < maxStops { chosen.append(p.id) } } else { chosen.removeAll { $0 == p.id } }
                            })) {
                            VStack(alignment: .leading) {
                                Text(p.name)
                                Text("\(p.category) · \(L10n.status(p.status))").font(.caption).foregroundStyle(.secondary)
                            }
                        }
                        .toggleStyle(.checkbox)
                        Spacer()
                        if let i = chosen.firstIndex(of: p.id) {
                            Text("\(i + 1)").font(.caption.bold()).padding(4).background(Circle().fill(.orange.opacity(0.3)))
                        }
                        Button(L10n.openInGoogle, systemImage: "safari") { Open.google(p) }
                            .labelStyle(.iconOnly).buttonStyle(.borderless)
                    }
                }
            }
            HStack {
                Toggle(L10n.Explore.returnToStart, isOn: $returnToStart)
                    .onChange(of: returnToStart) { _, on in if on && chosen.count > 3 { chosen = Array(chosen.prefix(3)) } }
                Picker("", selection: $mode) {
                    ForEach(TransportMode.allCases) { Label($0.label, systemImage: $0.icon).tag($0) }
                }
                .pickerStyle(.segmented).labelsHidden().fixedSize()
                if !chosen.isEmpty {
                    Text(L10n.Explore.preview(length)).font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                Button(L10n.Explore.optimize, action: optimize).disabled(chosen.count < 2)
                Button(L10n.startNavigation, systemImage: "map", action: navigate).disabled(chosen.isEmpty)
            }
            Text(returnToStart ? L10n.Explore.maxStopsReturn : L10n.Explore.maxStops).font(.caption2).foregroundStyle(.secondary)
        }
        .padding()
        .onAppear { if chosen.isEmpty { chosen = Array(members.prefix(1).map(\.id)) } }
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
