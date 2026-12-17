import AppKit
import RouteEatsCore
import SwiftUI
import UniformTypeIdentifiers

/// 地圖與匯入：每張 Google 地圖分開管理，可標成一般或避雷。
struct ListsView: View {
    @EnvironmentObject var store: AppStore
    @EnvironmentObject var resolver: CoordinateResolver
    @State private var log: [String] = []
    @State private var deleting: PlaceList?
    @State private var sharedLink = ""
    @State private var sharedKind: PlaceList.Kind = .normal
    @State private var sharedFoodOnly = true
    @State private var sharedBusy = false
    @State private var refreshing: Set<UUID> = []

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text(L10n.Lists.title).font(.largeTitle.bold())
                Text(L10n.Lists.importHint).foregroundStyle(.secondary)
                Button(L10n.Lists.importCSV, systemImage: "square.and.arrow.down", action: pickFiles)
                    .buttonStyle(.borderedProminent)
                if !log.isEmpty {
                    VStack(alignment: .leading, spacing: 2) {
                        ForEach(log, id: \.self) { Text($0).font(.callout) }
                    }
                    .padding(10)
                    .background(RoundedRectangle(cornerRadius: 8).fill(.green.opacity(0.1)))
                }

                GroupBox {
                    if store.data.lists.isEmpty {
                        Text(L10n.Lists.empty).foregroundStyle(.secondary).frame(maxWidth: .infinity, alignment: .leading)
                    } else {
                        VStack(spacing: 8) {
                            ForEach(store.data.lists) { listRow($0) }
                        }
                    }
                }
                Text(L10n.Lists.avoidHint + L10n.Lists.bothKindsNote).font(.callout).foregroundStyle(.secondary)

                sharedSection
                resolveSection
            }
            .padding(24)
            .frame(maxWidth: 820, alignment: .leading)
        }
        .confirmationDialog(deleting.map { L10n.Lists.deleteConfirm($0.name) } ?? "", isPresented: Binding(
            get: { deleting != nil }, set: { if !$0 { deleting = nil } })) {
            Button(L10n.delete, role: .destructive) {
                if let d = deleting { store.deleteList(d.id) }
                deleting = nil
            }
        }
    }

    private func listRow(_ list: PlaceList) -> some View {
        let members = store.data.places.filter { $0.listIDs.contains(list.id) }
        return HStack {
            Image(systemName: list.kind == .avoid ? "exclamationmark.triangle.fill" : "map.fill")
                .foregroundStyle(list.kind == .avoid ? .purple : .blue)
                .frame(width: 20)
            TextField("", text: Binding(get: { list.name }, set: { store.rename(list.id, to: $0) }))
                .textFieldStyle(.plain).font(.headline).frame(maxWidth: 240)
            VStack(alignment: .leading, spacing: 0) {
                Text(L10n.Lists.count(members.count, missing: members.filter { $0.coordinate == nil }.count))
                if list.isShared { Text(L10n.Lists.sharedBy(list.sharedOwner ?? "")) }
            }
            .font(.caption).foregroundStyle(.secondary)
            Spacer()
            if list.isShared {
                if refreshing.contains(list.id) {
                    ProgressView().controlSize(.small)
                } else {
                    Button(L10n.Lists.refresh, systemImage: "arrow.clockwise") { refresh(list) }
                        .labelStyle(.iconOnly).buttonStyle(.borderless).help(L10n.Lists.refresh)
                }
            }
            Picker(L10n.Lists.kind, selection: Binding(get: { list.kind }, set: { store.setKind($0, for: list.id) })) {
                ForEach(PlaceList.Kind.allCases, id: \.self) { Text(L10n.listKind($0)).tag($0) }
            }
            .pickerStyle(.segmented).fixedSize()
            Button(L10n.delete, systemImage: "trash") { deleting = list }
                .labelStyle(.iconOnly).buttonStyle(.borderless)
        }
    }

    private var sharedSection: some View {
        GroupBox(L10n.Lists.sharedTitle) {
            VStack(alignment: .leading, spacing: 8) {
                Text(L10n.Lists.sharedHint).font(.callout).foregroundStyle(.secondary)
                HStack {
                    TextField(L10n.Lists.sharedPlaceholder, text: $sharedLink)
                        .textFieldStyle(.roundedBorder)
                        .onSubmit(importShared)
                    Picker("", selection: $sharedKind) {
                        ForEach(PlaceList.Kind.allCases, id: \.self) { Text(L10n.listKind($0)).tag($0) }
                    }
                    .pickerStyle(.segmented).labelsHidden().fixedSize()
                    .onChange(of: sharedKind) { _, k in sharedFoodOnly = k == .normal }
                    Button(sharedBusy ? L10n.Lists.sharedImporting : L10n.Lists.sharedImport, action: importShared)
                        .disabled(sharedBusy || sharedLink.trimmingCharacters(in: .whitespaces).isEmpty)
                }
                Toggle(L10n.Lists.foodOnly, isOn: $sharedFoodOnly)
                Text(L10n.Lists.foodOnlyHint).font(.caption).foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func importShared() {
        let link = sharedLink
        sharedBusy = true
        Task {
            let msg = await store.importShared(link: link, kind: sharedKind, foodOnly: sharedFoodOnly)
            log = [msg]
            sharedBusy = false
            if !msg.hasPrefix(L10n.Lists.errNotList), !msg.hasPrefix(L10n.Lists.errFetch) { sharedLink = "" }
        }
    }

    private func refresh(_ list: PlaceList) {
        refreshing.insert(list.id)
        Task {
            log = [await store.refreshShared(list.id)]
            refreshing.remove(list.id)
        }
    }

    private var resolveSection: some View {
        let missing = store.data.places.filter { $0.coordinate == nil }
        return GroupBox(L10n.Lists.resolveTitle) {
            VStack(alignment: .leading, spacing: 8) {
                Text(L10n.Lists.missing(missing.count))
                Toggle(L10n.Lists.appleFallback, isOn: $store.data.settings.useAppleSearchFallback)
                HStack {
                    if resolver.isRunning {
                        ProgressView().controlSize(.small)
                        Text(resolver.progress).font(.callout).lineLimit(1)
                        Spacer()
                        Button(L10n.Lists.resolveStop) { resolver.stop() }
                    } else {
                        Button(L10n.Lists.resolveStart) { resolver.start(store: store, ids: missing.map(\.id)) }
                            .disabled(missing.isEmpty)
                    }
                }
                if let r = resolver.lastResult { Text(r).font(.callout).foregroundStyle(.secondary) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func pickFiles() {
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = true
        panel.canChooseDirectories = true
        panel.canChooseFiles = true
        panel.allowedContentTypes = [.commaSeparatedText]
        guard panel.runModal() == .OK else { return }

        var files: [URL] = []
        for url in panel.urls {
            var isDir: ObjCBool = false
            if FileManager.default.fileExists(atPath: url.path, isDirectory: &isDir), isDir.boolValue {
                let e = FileManager.default.enumerator(at: url, includingPropertiesForKeys: nil)
                while let f = e?.nextObject() as? URL {
                    if f.pathExtension.lowercased() == "csv" { files.append(f) }
                }
            } else {
                files.append(url)
            }
        }
        log = files.isEmpty ? [L10n.Lists.noCSVInFolder] : files.sorted { $0.path < $1.path }.map(store.importCSV)
    }
}
