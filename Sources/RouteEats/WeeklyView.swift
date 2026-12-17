import RouteEatsCore
import SwiftUI

/// 每週探險：每週從住家附近挑一個聚落推薦，去完回報。
struct WeeklyView: View {
    @EnvironmentObject var store: AppStore
    @EnvironmentObject var namer: AreaNamer

    @State private var rejected: Set<UUID> = []
    @State private var message: String?
    @State private var reporting: WeeklyPick?
    @State private var scheduleDate = Date()
    @State private var showSchedule = false

    private var settings: WeeklySettings { store.data.settings.weekly }
    private var now: Date { Date() }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text(L10n.Weekly.title).font(.largeTitle.bold())
                Text(L10n.Weekly.stats(WeeklyPlanner.stats(store.data.weeklyPicks, now: now)))
                    .foregroundStyle(.secondary)

                if store.data.settings.home == nil {
                    callout(L10n.Weekly.needHome)
                } else {
                    pending
                    current
                }
                if let message { callout(message) }
                history
            }
            .padding(24)
            .frame(maxWidth: 760, alignment: .leading)
        }
        .onAppear {
            if WeeklyPlanner.isDue(now: now, settings: settings, picks: store.data.weeklyPicks) { generate() }
        }
        .sheet(item: $reporting) { pick in
            ReportSheet(pick: pick) { reporting = nil }
        }
    }

    // MARK: 區塊

    @ViewBuilder private var pending: some View {
        let list = WeeklyPlanner.pendingReports(store.data.weeklyPicks, now: now)
        if !list.isEmpty {
            GroupBox(L10n.Weekly.pendingTitle) {
                ForEach(list) { pick in
                    HStack {
                        Text("\(pick.weekKey) · \(pick.memberNames.prefix(3).joined(separator: "、"))")
                        Spacer()
                        Button(L10n.Weekly.report) { reporting = pick }
                    }
                }
            }
        }
    }

    @ViewBuilder private var current: some View {
        if let pick = WeeklyPlanner.currentPick(store.data.weeklyPicks, now: now) {
            card(pick)
        } else {
            VStack(alignment: .leading, spacing: 8) {
                Text(L10n.Weekly.notYet(settings.pickWeekday)).foregroundStyle(.secondary)
                Button(L10n.Weekly.generate, action: generate).buttonStyle(.borderedProminent)
            }
        }
    }

    private func card(_ pick: WeeklyPick) -> some View {
        let members = pick.memberIDs.compactMap(store.place)
        return GroupBox {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text(namer.names[pick.clusterID] ?? L10n.Explore.unnamed).font(.title2.bold())
                    Text(L10n.Weekly.state(pick.state))
                        .font(.caption).padding(.horizontal, 8).padding(.vertical, 2)
                        .background(Capsule().fill(.blue.opacity(0.15)))
                    Spacer()
                    Text("\(L10n.Weekly.distance(pick.distanceKm)) · \(L10n.effort(pick.effort, settings))")
                        .font(.caption).foregroundStyle(.secondary)
                }
                if members.count < pick.memberIDs.count {
                    Text(L10n.Weekly.removedNote).font(.caption).foregroundStyle(.orange)
                }
                ForEach(members) { p in
                    HStack {
                        Image(systemName: "fork.knife").foregroundStyle(.orange)
                        Text(p.name)
                        Text("\(p.category) · \(L10n.status(p.status))").font(.caption).foregroundStyle(.secondary)
                        Spacer()
                        Button(L10n.openInGoogle, systemImage: "safari") { Open.google(p) }
                            .labelStyle(.iconOnly).buttonStyle(.borderless)
                    }
                }
                if let d = pick.scheduledDate {
                    Text("\(L10n.Weekly.scheduled)：\(d.formatted(date: .abbreviated, time: .omitted))")
                }
                actions(pick)
            }
            .padding(6)
        }
        .onAppear {
            _ = namer.name(for: FoodCluster(id: pick.clusterID, memberIDs: pick.memberIDs, centroid: pick.centroid))
        }
    }

    @ViewBuilder private func actions(_ pick: WeeklyPick) -> some View {
        switch pick.state {
        case .recommended:
            HStack {
                Button(L10n.Weekly.accept) { showSchedule = true }.buttonStyle(.borderedProminent)
                    .popover(isPresented: $showSchedule) {
                        VStack {
                            DatePicker(L10n.Weekly.scheduled, selection: $scheduleDate, displayedComponents: .date)
                                .datePickerStyle(.graphical)
                            Button(L10n.confirm) {
                                updatePick(pick.id) { $0.state = .accepted; $0.scheduledDate = scheduleDate }
                                showSchedule = false
                            }
                        }
                        .padding()
                    }
                Button(L10n.Weekly.another) { reroll(pick) }
                Button(L10n.Weekly.skipWeek) { updatePick(pick.id) { $0.state = .skipped } }
            }
        case .accepted:
            HStack {
                Button(L10n.startNavigation, systemImage: "map") { navigate(pick) }
                Button(L10n.Weekly.report) { reporting = pick }.buttonStyle(.borderedProminent)
            }
        case .skipped:
            Text(L10n.Weekly.skippedNote).foregroundStyle(.secondary)
        case .completed:
            Text(L10n.Weekly.doneNote).foregroundStyle(.secondary)
        }
    }

    @ViewBuilder private var history: some View {
        let past = store.data.weeklyPicks.reversed().filter { $0.state == .completed || $0.state == .skipped }
        if !past.isEmpty {
            GroupBox(L10n.Weekly.history) {
                ForEach(Array(past.prefix(20))) { p in
                    HStack {
                        Text(p.weekKey).monospacedDigit()
                        Text(L10n.Weekly.state(p.state)).foregroundStyle(.secondary)
                        Text(p.memberNames.prefix(3).joined(separator: "、")).lineLimit(1)
                        Spacer()
                        if let r = p.rating { Text(String(repeating: "★", count: r)).foregroundStyle(.orange) }
                    }
                    .font(.callout)
                }
            }
        }
    }

    private func callout(_ text: String) -> some View {
        Text(text).padding(10).frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 8).fill(.secondary.opacity(0.1)))
    }

    // MARK: 動作

    private func clusters() -> [FoodCluster] {
        guard let home = store.data.settings.home else { return [] }
        var filter = store.data.settings.planning
        filter.visitFilter = settings.includeVisited ? .both : .newOnly
        let maxMeters = settings.farKm * 1000
        let pts = store.eligiblePlaces(filter).compactMap { p -> (id: UUID, coordinate: Coordinate)? in
            guard let c = p.coordinate, Geo.distance(home.coordinate, c) <= maxMeters else { return nil }
            return (p.id, c)
        }
        return Clustering.cluster(pts, radius: store.data.settings.clusterRadius, minSize: store.data.settings.minClusterSize).clusters
    }

    private func makePick(excluding: Set<UUID>) -> WeeklyPick? {
        guard let home = store.data.settings.home else { return nil }
        var rng = SystemRandomNumberGenerator()
        guard let c = WeeklyPlanner.choose(
            clusters: clusters(), home: home.coordinate, settings: settings,
            picks: store.data.weeklyPicks, now: now, excluding: excluding, using: &rng) else { return nil }
        return WeeklyPick(
            weekKey: WeeklyPlanner.weekKey(for: now), createdAt: now, cluster: c,
            memberNames: c.memberIDs.compactMap { store.place($0)?.name },
            distanceKm: Geo.distance(home.coordinate, c.centroid) / 1000, effort: settings.effort)
    }

    private func generate() {
        message = nil
        if let pick = makePick(excluding: rejected) {
            store.data.weeklyPicks.append(pick)
        } else {
            message = L10n.Weekly.noCandidate
        }
    }

    private func reroll(_ pick: WeeklyPick) {
        rejected.insert(pick.clusterID)
        guard let next = makePick(excluding: rejected) else { message = L10n.Weekly.noCandidate; return }
        message = nil
        store.data.weeklyPicks.removeAll { $0.id == pick.id }
        store.data.weeklyPicks.append(next)
    }

    private func updatePick(_ id: UUID, _ change: (inout WeeklyPick) -> Void) {
        guard let i = store.data.weeklyPicks.firstIndex(where: { $0.id == id }) else { return }
        change(&store.data.weeklyPicks[i])
    }

    private func navigate(_ pick: WeeklyPick) {
        guard let home = store.data.settings.home else { return }
        let stops = pick.memberIDs.compactMap { store.place($0)?.coordinate }.prefix(4)
        let order = RouteOrder.optimize(origin: home.coordinate, stops: Array(stops), returnToOrigin: false)
        Open.url(GoogleLinks.multiStop(origin: home.coordinate, stops: order.map { Array(stops)[$0] }, returnToOrigin: false, mode: .driving))
    }
}

struct ReportSheet: View {
    let pick: WeeklyPick
    let done: () -> Void

    @EnvironmentObject var store: AppStore
    @State private var went = true
    @State private var rating: Int?
    @State private var note = ""
    @State private var markVisited = true

    var body: some View {
        Form {
            Picker("", selection: $went) {
                Text(L10n.Weekly.went).tag(true)
                Text(L10n.Weekly.didNotGo).tag(false)
            }
            .pickerStyle(.segmented)
            if went {
                LabeledContent(L10n.Weekly.rating) { RatingPicker(rating: $rating) }
                Toggle(L10n.Weekly.markVisited, isOn: $markVisited)
            }
            TextField(L10n.Weekly.note, text: $note, axis: .vertical).lineLimit(3...6)
            HStack {
                Spacer()
                Button(L10n.cancel, action: done)
                Button(L10n.Weekly.finishReport, action: finish).buttonStyle(.borderedProminent)
            }
        }
        .padding()
        .frame(width: 420)
    }

    private func finish() {
        if let i = store.data.weeklyPicks.firstIndex(where: { $0.id == pick.id }) {
            store.data.weeklyPicks[i].state = .completed
            store.data.weeklyPicks[i].went = went
            store.data.weeklyPicks[i].rating = went ? rating : nil
            store.data.weeklyPicks[i].note = note
            store.data.weeklyPicks[i].reportedAt = Date()
        }
        if went && markVisited {
            for id in pick.memberIDs {
                store.mutate(id) { p in
                    if p.status == .want { p.status = .visited }
                    if p.visitedDate == nil { p.visitedDate = pick.scheduledDate ?? Date() }
                }
            }
        }
        done()
    }
}
