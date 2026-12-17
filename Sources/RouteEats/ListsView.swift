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
            VStack(alignment: .leading, spacing: 18) {
                PageHeader(title: L10n.Lists.title, subtitle: L10n.Lists.avoidHint + L10n.Lists.bothKindsNote)
                if !log.isEmpty {
                    VStack(spacing: 6) {
                        ForEach(log, id: \.self) { Callout(text: $0, tone: .ok) }
                    }
                }
                SectionCard(title: L10n.Lists.myLists, icon: "map") {
                    if store.data.lists.isEmpty {
                        Text(L10n.Lists.empty).font(.system(size: 13)).foregroundStyle(Theme.subtle)
                    } else {
                        VStack(spacing: 8) {
                            ForEach(store.data.lists) { listRow($0) }
                        }
                    }
                }
                HStack(alignment: .top, spacing: 18) {
                    SectionCard(title: L10n.Lists.takeoutTitle, icon: "square.and.arrow.down", subtitle: L10n.Lists.importHint) {
                        Button(L10n.Lists.importCSV, action: pickFiles)
                            .buttonStyle(PrimaryButtonStyle(height: 42))
                    }
                    sharedSection
                }
                resolveSection
            }
            .padding(.horizontal, 28).padding(.vertical, 16)
            .frame(maxWidth: 980, alignment: .leading)
            .frame(maxWidth: .infinity)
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
        let avoid = list.kind == .avoid
        return HStack(spacing: 12) {
            Image(systemName: avoid ? "exclamationmark.triangle.fill" : "fork.knife")
                .foregroundStyle(avoid ? Theme.avoid : Theme.accent)
                .frame(width: 32, height: 32)
                .background(RoundedRectangle(cornerRadius: 8).fill(avoid ? Theme.avoidSoft : Theme.accentSoft))
            VStack(alignment: .leading, spacing: 2) {
                TextField("", text: Binding(get: { list.name }, set: { store.rename(list.id, to: $0) }))
                    .textFieldStyle(.plain).font(.system(size: 14, weight: .bold)).foregroundStyle(Theme.ink)
                HStack(spacing: 6) {
                    Text(L10n.Lists.count(members.count, missing: members.filter { $0.coordinate == nil }.count))
                    if list.isShared { Text("· " + L10n.Lists.sharedBy(list.sharedOwner ?? "")) }
                }
                .font(.system(size: 12)).foregroundStyle(Theme.subtle)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if list.isShared {
                if refreshing.contains(list.id) {
                    ProgressView().controlSize(.small)
                } else {
                    Button { refresh(list) } label: { Image(systemName: "arrow.clockwise") }
                        .buttonStyle(SecondaryButtonStyle(height: 30)).help(L10n.Lists.refresh)
                }
            }
            HStack(spacing: 4) {
                ForEach(PlaceList.Kind.allCases, id: \.self) { k in
                    Button(L10n.listKind(k)) { store.setKind(k, for: list.id) }
                        .buttonStyle(ChipButtonStyle(selected: list.kind == k))
                }
            }
            Button { deleting = list } label: { Image(systemName: "trash").foregroundStyle(Theme.subtle) }
                .buttonStyle(.plain).help(L10n.delete)
        }
        .padding(10)
        .background(RoundedRectangle(cornerRadius: 12).fill(Theme.noteFill))
    }

    private var sharedSection: some View {
        SectionCard(title: L10n.Lists.sharedTitle, icon: "link", subtitle: L10n.Lists.sharedHint) {
            ThemedField(placeholder: L10n.Lists.sharedPlaceholder, text: $sharedLink, onSubmit: importShared)
            HStack(spacing: 6) {
                ForEach(PlaceList.Kind.allCases, id: \.self) { k in
                    Button(L10n.listKind(k)) { sharedKind = k; sharedFoodOnly = k == .normal }
                        .buttonStyle(ChipButtonStyle(selected: sharedKind == k))
                }
                Spacer()
                Button(sharedBusy ? L10n.Lists.sharedImporting : L10n.Lists.sharedImport, action: importShared)
                    .buttonStyle(PrimaryButtonStyle(height: 34)).frame(width: 110)
                    .disabled(sharedBusy || sharedLink.trimmingCharacters(in: .whitespaces).isEmpty)
            }
            Toggle(L10n.Lists.foodOnly, isOn: $sharedFoodOnly).font(.system(size: 13))
            Text(L10n.Lists.foodOnlyHint).font(.system(size: 11)).foregroundStyle(Theme.subtle)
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
        return SectionCard(title: L10n.Lists.resolveTitle, icon: "location.magnifyingglass", subtitle: L10n.Lists.missing(missing.count)) {
            Toggle(L10n.Lists.appleFallback, isOn: $store.data.settings.useAppleSearchFallback).font(.system(size: 13))
            HStack(spacing: 10) {
                if resolver.isRunning {
                    ProgressView().controlSize(.small)
                    Text(resolver.progress).font(.system(size: 13)).foregroundStyle(Theme.body).lineLimit(1)
                    Spacer()
                    Button(L10n.Lists.resolveStop) { resolver.stop() }.buttonStyle(SecondaryButtonStyle(height: 34))
                } else {
                    Button(L10n.Lists.resolveStart) { resolver.start(store: store, ids: missing.map(\.id)) }
                        .buttonStyle(PrimaryButtonStyle(height: 38)).frame(width: 160)
                        .disabled(missing.isEmpty)
                    Spacer()
                }
            }
            if let r = resolver.lastResult { Text(r).font(.system(size: 12)).foregroundStyle(Theme.subtle) }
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
