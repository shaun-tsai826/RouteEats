import AppKit
import RouteEatsCore
import SwiftUI
import UniformTypeIdentifiers

struct SettingsView: View {
    @EnvironmentObject var store: AppStore
    @State private var homeDraft: SavedLocation?
    @State private var message: String?
    @State private var confirmRestore: URL?
    @State private var confirmClear = false

    private var s: Binding<AppSettings> { $store.data.settings }

    var body: some View {
        Form {
            Section(L10n.Settings.homeSection) {
                Text(store.data.settings.home.map { L10n.Settings.homeIs($0.name) } ?? L10n.Settings.noHome)
                LocationField(title: L10n.home, location: $homeDraft, allowHome: false)
                HStack {
                    Button(L10n.Settings.setHome) {
                        if let h = homeDraft { store.data.settings.home = h }
                    }
                    .disabled(homeDraft == nil)
                    Button(L10n.Settings.clearHome) { store.data.settings.home = nil }
                        .disabled(store.data.settings.home == nil)
                }
            }

            Section(L10n.Settings.clusterSection) {
                Slider(value: s.clusterRadius, in: 100...1000, step: 50) { Text(L10n.Settings.radius(store.data.settings.clusterRadius)) }
                Stepper(L10n.Settings.minSize(store.data.settings.minClusterSize), value: s.minClusterSize, in: 2...10)
                Slider(value: s.corridorMeters, in: 100...3000, step: 100) { Text(L10n.Settings.corridor(store.data.settings.corridorMeters)) }
            }

            Section(L10n.Settings.planningSection) {
                PlanningFilterBar()
            }

            Section(L10n.Settings.weeklySection) {
                Picker(L10n.Settings.pickDay, selection: s.weekly.pickWeekday) {
                    ForEach(1...7, id: \.self) { Text(L10n.weekdays[$0 - 1]).tag($0) }
                }
                Picker(L10n.Settings.effort, selection: s.weekly.effort) {
                    ForEach(Effort.allCases, id: \.self) { Text(L10n.effort($0, store.data.settings.weekly)).tag($0) }
                }
                let w = store.data.settings.weekly
                Stepper(L10n.Settings.nearKm(w.nearKm), value: s.weekly.nearKm, in: 1...(w.mediumKm - 1))
                Stepper(L10n.Settings.mediumKm(w.mediumKm), value: s.weekly.mediumKm, in: (w.nearKm + 1)...(w.farKm - 1))
                Stepper(L10n.Settings.farKm(w.farKm), value: s.weekly.farKm, in: (w.mediumKm + 1)...100, step: 5)
                Stepper(L10n.Settings.cooldown(w.cooldownWeeks), value: s.weekly.cooldownWeeks, in: 0...12)
                Toggle(L10n.Settings.includeVisited, isOn: s.weekly.includeVisited)
            }

            Section(L10n.Settings.backupSection) {
                HStack {
                    Button(L10n.Settings.export, action: export)
                    Button(L10n.Settings.restore, action: pickRestore)
                    Spacer()
                    Button(L10n.Settings.clearAll, role: .destructive) { confirmClear = true }
                }
                if let message { Text(message).font(.callout) }
                LabeledContent(L10n.Settings.dataLocation) {
                    Button(store.fileURL.deletingLastPathComponent().path) {
                        NSWorkspace.shared.activateFileViewerSelecting([store.fileURL])
                    }
                    .buttonStyle(.link)
                }
            }

            Section {
                Text(L10n.Settings.about).font(.caption).foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .confirmationDialog(L10n.Settings.restoreConfirm, isPresented: Binding(
            get: { confirmRestore != nil }, set: { if !$0 { confirmRestore = nil } })) {
            Button(L10n.confirm, role: .destructive) {
                if let url = confirmRestore { restore(url) }
                confirmRestore = nil
            }
        }
        .confirmationDialog(L10n.Settings.clearConfirm, isPresented: $confirmClear) {
            Button(L10n.Settings.clearAll, role: .destructive) {
                do {
                    let backup = try store.clearAll()
                    message = L10n.Settings.cleared + " " + L10n.Settings.autoBackup(backup.path)
                } catch {
                    message = L10n.Settings.failed(error)
                }
            }
        }
    }

    private func export() {
        let panel = NSSavePanel()
        panel.nameFieldStringValue = L10n.Settings.exportFileName
        panel.allowedContentTypes = [.json]
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            try store.writeBackup(to: url)
            message = L10n.Settings.exported(url.path)
        } catch {
            message = L10n.Settings.failed(error)
        }
    }

    private func pickRestore() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.json]
        guard panel.runModal() == .OK, let url = panel.url else { return }
        confirmRestore = url
    }

    private func restore(_ url: URL) {
        do {
            let backup = try store.restore(from: url)
            message = L10n.Settings.restored(store.data.places.count) + " " + L10n.Settings.autoBackup(backup.path)
        } catch is DecodingError {
            message = L10n.Settings.badBackup
        } catch {
            message = L10n.Settings.failed(error)
        }
    }
}
