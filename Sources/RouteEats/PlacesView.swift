import RouteEatsCore
import SwiftUI

enum CoordFilter: String, CaseIterable, Identifiable {
    case all, needsFix
    var id: String { rawValue }
    var label: String { self == .all ? L10n.Places.coordAll : L10n.Places.coordFix }
}

/// 收藏清單：瀏覽、篩選、編輯所有地點。
struct PlacesView: View {
    @EnvironmentObject var store: AppStore
    @State private var query = ""
    @State private var listFilter: UUID?
    @State private var statusFilter: PlaceStatus?
    @State private var coordFilter: CoordFilter = .all
    @State private var selection: UUID?

    private var filtered: [Place] {
        let q = query.trimmingCharacters(in: .whitespaces).lowercased()
        return store.data.places.filter { p in
            (q.isEmpty || p.name.lowercased().contains(q) || p.originalNote.lowercased().contains(q)
                || p.personalNote.lowercased().contains(q) || p.tags.contains { $0.lowercased().contains(q) })
                && (listFilter == nil || p.listIDs.contains(listFilter!))
                && (statusFilter == nil || p.status == statusFilter)
                && (coordFilter == .all || p.needsFix)
        }
        .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    var body: some View {
        let rows = filtered
        HStack(alignment: .top, spacing: 18) {
            VStack(spacing: 0) {
                HStack(spacing: 8) {
                    ThemedField(placeholder: L10n.Places.searchPrompt, text: $query).frame(maxWidth: 240)
                    Picker("", selection: $listFilter) {
                        Text(L10n.Places.allLists).tag(UUID?.none)
                        ForEach(store.data.lists) { Text($0.name).tag(UUID?.some($0.id)) }
                    }
                    .labelsHidden().fixedSize()
                    Picker("", selection: $statusFilter) {
                        Text(L10n.Places.allStatus).tag(PlaceStatus?.none)
                        ForEach(PlaceStatus.allCases, id: \.self) { Text(L10n.status($0)).tag(PlaceStatus?.some($0)) }
                    }
                    .labelsHidden().fixedSize()
                    Picker("", selection: $coordFilter) {
                        ForEach(CoordFilter.allCases) { Text($0.label).tag($0) }
                    }
                    .labelsHidden().fixedSize()
                    Spacer()
                    Text(L10n.Places.count(rows.count, store.data.places.count)).font(.system(size: 12)).foregroundStyle(Theme.subtle)
                }
                .padding(12)
                Divider().overlay(Theme.border)
                if store.data.places.isEmpty {
                    Spacer()
                    Text(L10n.Places.empty).foregroundStyle(Theme.subtle)
                    Spacer()
                } else {
                    Table(rows, selection: $selection) {
                        TableColumn(L10n.Places.colName) { p in
                            HStack(spacing: 4) {
                                Text(p.name)
                                if store.isAvoided(p) {
                                    Text(L10n.Places.avoidBadge).font(.caption2).foregroundStyle(Theme.avoid)
                                        .padding(.horizontal, 6).background(Capsule().fill(Theme.avoidSoft))
                                }
                            }
                        }
                        .width(min: 160, ideal: 220)
                        TableColumn(L10n.Places.colLists) { p in Text(store.listNames(p)).foregroundStyle(Theme.subtle) }
                        TableColumn(L10n.Places.colCategory) { p in Text(p.category) }
                        TableColumn(L10n.Places.colStatus) { p in Text(L10n.status(p.status)) }.width(70)
                        TableColumn(L10n.Places.colCoord) { p in
                            Text(L10n.coord(p)).foregroundStyle(p.needsFix ? Theme.warn : Theme.subtle)
                        }
                        .width(90)
                        TableColumn(L10n.Places.colRating) { p in
                            Text(p.rating.map { String(repeating: "★", count: $0) } ?? "").foregroundStyle(Theme.star)
                        }
                        .width(70)
                    }
                    .scrollContentBackground(.hidden)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(RoundedRectangle(cornerRadius: 16).fill(Theme.card))
            .clipShape(RoundedRectangle(cornerRadius: 16))
            .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(Theme.border))

            Group {
                if let id = selection, let p = store.place(id) {
                    PlaceEditor(place: p).id(p.id)
                } else {
                    VStack(spacing: 10) {
                        Image(systemName: "hand.point.left").font(.system(size: 30)).foregroundStyle(Theme.accent)
                        Text(L10n.Places.selectHint).foregroundStyle(Theme.subtle)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
            .frame(width: 380)
            .frame(maxHeight: .infinity)
            .background(RoundedRectangle(cornerRadius: 16).fill(Theme.card))
            .clipShape(RoundedRectangle(cornerRadius: 16))
            .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(Theme.border))
        }
        .padding(.horizontal, 28).padding(.vertical, 16)
    }
}

struct PlaceEditor: View {
    @EnvironmentObject var store: AppStore
    @EnvironmentObject var resolver: CoordinateResolver
    @State var place: Place
    @State private var tagsText = ""
    @State private var coordText = ""
    @State private var coordMessage: String?
    @State private var working = false
    @State private var confirmDelete = false

    var body: some View {
        Form {
            Section {
                TextField(L10n.Detail.name, text: $place.name)
                if let g = place.googleName, g != place.name {
                    LabeledContent(L10n.Detail.googleName, value: g)
                }
                LabeledContent(L10n.Detail.lists, value: store.listNames(place))
                Picker(L10n.Detail.category, selection: $place.category) {
                    ForEach(Category.all, id: \.self) { Text($0).tag($0) }
                }
                Picker(L10n.Detail.status, selection: $place.status) {
                    ForEach(PlaceStatus.allCases, id: \.self) { Text(L10n.status($0)).tag($0) }
                }
                LabeledContent(L10n.Detail.rating) { RatingPicker(rating: $place.rating) }
                Toggle(L10n.Detail.visitedDate, isOn: Binding(
                    get: { place.visitedDate != nil },
                    set: { place.visitedDate = $0 ? (place.visitedDate ?? Date()) : nil }))
                if place.visitedDate != nil {
                    DatePicker("", selection: Binding(get: { place.visitedDate ?? Date() }, set: { place.visitedDate = $0 }), displayedComponents: .date)
                }
                TextField(L10n.Detail.tags, text: $tagsText)
                    .onSubmit(applyTags)
                if !place.originalNote.isEmpty {
                    LabeledContent(L10n.Detail.originalNote) { Text(place.originalNote).textSelection(.enabled) }
                }
                TextField(L10n.Detail.personalNote, text: $place.personalNote, axis: .vertical).lineLimit(3...8)
                if let a = place.address { LabeledContent(L10n.Detail.address, value: a) }
            }
            Section(L10n.Detail.coordinate) {
                HStack {
                    Text(place.coordinate.map { String(format: "%.6f, %.6f", $0.latitude, $0.longitude) } ?? L10n.none)
                        .textSelection(.enabled)
                    Text(L10n.coord(place)).font(.caption).foregroundStyle(place.needsFix ? Theme.warn : Theme.subtle)
                }
                HStack {
                    TextField(L10n.Detail.coordInput, text: $coordText).onSubmit(applyCoord)
                    Button(L10n.Detail.applyCoord, action: applyCoord)
                }
                HStack {
                    Button(L10n.Detail.resolveGoogle) { resolve(apple: false) }.disabled(working || place.googleURL == nil)
                    Button(L10n.Detail.searchApple) { resolve(apple: true) }.disabled(working)
                    if working { ProgressView().controlSize(.small) }
                }
                if place.coordinate != nil && !place.coordVerified {
                    Button(L10n.Detail.verify) { place.coordVerified = true }
                }
                if let coordMessage { Text(coordMessage).font(.caption).foregroundStyle(Theme.danger) }
            }
            Section {
                HStack {
                    Button(L10n.openInGoogle) { Open.google(place) }
                    Spacer()
                    Button(L10n.Detail.deletePlace, role: .destructive) { confirmDelete = true }
                }
            }
        }
        .formStyle(.grouped)
        .scrollContentBackground(.hidden)
        .onAppear { tagsText = place.tags.joined(separator: ", ") }
        .onChange(of: place) { _, p in store.update(p) }
        .onChange(of: store.place(place.id)) { _, latest in
            // 背景補座標等外部變更同步回編輯中的副本
            if let latest, latest.coordinate != place.coordinate || latest.googleName != place.googleName {
                place.setCoordinate(latest.coordinate, source: latest.coordSource, verified: latest.coordVerified)
                place.googleName = latest.googleName
                place.address = latest.address
            }
        }
        .onDisappear(perform: applyTags)
        .confirmationDialog(L10n.Detail.deletePlace, isPresented: $confirmDelete) {
            Button(L10n.delete, role: .destructive) { store.deletePlace(place.id) }
        }
    }

    private func applyTags() {
        let tags = tagsText.split(whereSeparator: { $0 == "," || $0 == "，" })
            .map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        if tags != place.tags { place.tags = tags }
    }

    private func applyCoord() {
        let text = coordText.trimmingCharacters(in: .whitespaces)
        var c = Takeout.coordinate(from: text)
        if c == nil {
            let parts = text.split(whereSeparator: { $0 == "," || $0 == "，" || $0 == " " }).compactMap { Double($0) }
            if parts.count == 2 { c = Coordinate(latitude: parts[0], longitude: parts[1]) }
        }
        guard let c, c.isValid else { coordMessage = L10n.Detail.badCoordInput; return }
        coordMessage = nil
        coordText = ""
        place.setCoordinate(c, source: .manual, verified: true)
    }

    private func resolve(apple: Bool) {
        working = true
        coordMessage = nil
        let snapshot = place
        Task {
            defer { working = false }
            var p = snapshot
            if apple { p.googleURL = nil } // 直接走 Apple 搜尋
            let outcome = await resolver.resolve(p, store: store, allowApple: apple)
            if outcome == .failed { coordMessage = L10n.Detail.resolveFailed }
        }
    }
}
