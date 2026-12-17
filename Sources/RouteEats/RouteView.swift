import MapKit
import RouteEatsCore
import SwiftUI

/// 路線推薦：起點到終點的路上，有哪些收藏的店可以順路去。
struct RouteView: View {
    @EnvironmentObject var store: AppStore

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
    @State private var detours: [UUID: TimeInterval?] = [:]
    @State private var showAvoided = false
    @State private var camera: MapCameraPosition = .automatic

    private var route: RouteOption? { routes.indices.contains(routeIndex) ? routes[routeIndex] : nil }

    private var hits: [CorridorHit] {
        guard let route else { return [] }
        let pts = store.eligiblePlaces().compactMap { p in p.coordinate.map { (id: p.id, coordinate: $0) } }
        return Corridor.match(places: pts, route: route.coordinates, width: width)
    }

    private var avoidedHits: [CorridorHit] {
        guard let route else { return [] }
        let pts = store.data.places.filter(store.isAvoided).compactMap { p in p.coordinate.map { (id: p.id, coordinate: $0) } }
        return Corridor.match(places: pts, route: route.coordinates, width: width)
    }

    var body: some View {
        HSplitView {
            panel.frame(minWidth: 360, idealWidth: 400, maxWidth: 520)
            map.frame(minWidth: 420)
        }
        .onAppear { width = store.data.settings.corridorMeters }
    }

    private var panel: some View {
        VStack(alignment: .leading, spacing: 10) {
            LocationField(title: L10n.Route.origin, location: $origin)
            HStack {
                Spacer()
                Button(L10n.Route.swap, systemImage: "arrow.up.arrow.down") { swap(&origin, &destination) }
                    .labelStyle(.iconOnly).help(L10n.Route.swap)
            }
            LocationField(title: L10n.Route.destination, location: $destination)
            HStack {
                Picker("", selection: $mode) {
                    ForEach(TransportMode.allCases) { Label($0.label, systemImage: $0.icon).tag($0) }
                }
                .pickerStyle(.segmented).labelsHidden().fixedSize()
                .onChange(of: mode) { _, _ in if route != nil { query() } }
                Spacer()
                Button(loading ? L10n.Route.querying : L10n.Route.query, action: query)
                    .keyboardShortcut(.defaultAction)
                    .disabled(loading)
            }
            if mode == .bicycle || mode == .motorcycle {
                Text(mode == .bicycle ? L10n.estimatedNote : L10n.motorcycleNote)
                    .font(.caption).foregroundStyle(.secondary)
            }
            PlanningFilterBar()
            VStack(alignment: .leading, spacing: 2) {
                Text("\(L10n.Route.corridor)：\(L10n.meters(width))").font(.caption)
                Slider(value: $width, in: 100...3000, step: 100)
            }
            if routes.count > 1 {
                Picker("", selection: $routeIndex) {
                    ForEach(routes.indices, id: \.self) { Text(L10n.Route.routeName($0, routes[$0])).tag($0) }
                }
                .labelsHidden()
            } else if let route {
                Text(L10n.Route.routeName(0, route)).font(.caption)
            }
            Divider()
            results
        }
        .padding()
    }

    @ViewBuilder private var results: some View {
        if let message {
            Text(message).foregroundStyle(.secondary)
        }
        if route == nil {
            if message == nil { Text(L10n.Route.intro).foregroundStyle(.secondary) }
            Spacer()
        } else {
            let hits = self.hits
            HStack {
                Text(L10n.Route.summary(hits.count, avoidedHits.count)).font(.headline)
                Spacer()
                Toggle(L10n.Route.showAvoided, isOn: $showAvoided).toggleStyle(.checkbox).font(.caption)
            }
            if hits.isEmpty {
                Text(L10n.Route.empty).foregroundStyle(.secondary)
                Spacer()
            } else {
                List(hits, selection: $focused) { hit in
                    if let p = store.place(hit.placeID) { row(p, hit).tag(p.id) }
                }
                .onChange(of: focused) { _, id in if let id { computeDetour(id) } }
                HStack {
                    Text(L10n.Route.maxWaypoints).font(.caption).foregroundStyle(.secondary)
                    Spacer()
                    Button(L10n.Route.navigate(selected.count), systemImage: mode.icon, action: navigate)
                }
            }
        }
    }

    private func row(_ p: Place, _ hit: CorridorHit) -> some View {
        HStack(alignment: .top) {
            Toggle("", isOn: Binding(
                get: { selected.contains(p.id) },
                set: { on in
                    if on { if selected.count < 3 { selected.append(p.id) } } else { selected.removeAll { $0 == p.id } }
                }))
                .toggleStyle(.checkbox).labelsHidden()
            VStack(alignment: .leading, spacing: 2) {
                Text(p.name).fontWeight(.medium)
                HStack(spacing: 6) {
                    Text(p.category)
                    Text("·")
                    Text(L10n.Route.offRoute(hit.distance))
                    if p.status == .visited { Text("· " + L10n.status(.visited)) }
                }
                .font(.caption).foregroundStyle(.secondary)
                if let d = detours[p.id] {
                    Text(d.map(L10n.Route.detour) ?? L10n.Route.detourUnavailable).font(.caption).foregroundStyle(.blue)
                } else if focused == p.id {
                    Text(L10n.Route.detourCalculating).font(.caption).foregroundStyle(.secondary)
                }
            }
            Spacer()
            Button(L10n.openInGoogle, systemImage: "safari") { Open.google(p) }
                .labelStyle(.iconOnly).buttonStyle(.borderless).help(L10n.openInGoogle)
        }
    }

    private var map: some View {
        Map(position: $camera, selection: $focused) {
            if let route {
                ForEach(Array(routes.enumerated()), id: \.offset) { i, r in
                    if i != routeIndex { MapPolyline(r.polyline).stroke(.gray.opacity(0.5), lineWidth: 3) }
                }
                MapPolyline(route.polyline).stroke(.blue, lineWidth: 6)
            }
            if let origin { Marker(L10n.Route.origin, systemImage: "flag", coordinate: origin.coordinate.cl).tint(.green) }
            if let destination { Marker(L10n.Route.destination, systemImage: "flag.checkered", coordinate: destination.coordinate.cl).tint(.black) }
            ForEach(hits) { hit in
                if let p = store.place(hit.placeID), let c = p.coordinate {
                    Marker(p.name, systemImage: "fork.knife", coordinate: c.cl)
                        .tint(selected.contains(p.id) ? .orange : .red)
                        .tag(p.id)
                }
            }
            if showAvoided {
                ForEach(avoidedHits) { hit in
                    if let p = store.place(hit.placeID), let c = p.coordinate {
                        Marker(p.name, systemImage: "exclamationmark.triangle", coordinate: c.cl).tint(.purple)
                    }
                }
            }
        }
        .mapControls { MapZoomStepper(); MapCompass(); MapScaleView() }
    }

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
                detours = [:]
                if let r = found.first { camera = .rect(r.polyline.boundingMapRect.padded()) } else { message = L10n.Route.noRoute }
            } catch {
                routes = []
                message = (error as? MKError)?.code == .directionsNotFound ? L10n.Route.noRoute : L10n.Route.failed(error)
            }
        }
    }

    private func computeDetour(_ id: UUID) {
        guard detours[id] == nil, let route, let o = origin, let d = destination,
              let c = store.place(id)?.coordinate else { return }
        let base = route.expectedTravelTime, mode = self.mode
        Task {
            do {
                async let a = MapServices.eta(from: o.coordinate, to: c, mode: mode)
                async let b = MapServices.eta(from: c, to: d.coordinate, mode: mode)
                detours[id] = .some(try await a + b - base)
            } catch {
                detours[id] = .some(nil)
            }
        }
    }

    private func navigate() {
        guard let o = origin, let d = destination else { return }
        let order = hits.filter { selected.contains($0.placeID) }.compactMap { store.place($0.placeID)?.coordinate }
        Open.url(GoogleLinks.directions(origin: o.coordinate, destination: d.coordinate, waypoints: order, mode: mode.google))
    }
}
