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
    @AppStorage(Appearance.storageKey) private var appearance: Appearance = .system

    private var s: Binding<AppSettings> { $store.data.settings }

    var body: some View {
        let w = store.data.settings.weekly
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                PageHeader(title: L10n.Settings.title, subtitle: L10n.Settings.subtitle)
                if let message { Callout(text: message, tone: .ok) }

                SectionCard(title: L10n.Settings.appearanceSection, icon: "paintpalette", subtitle: L10n.Settings.appearanceHint) {
                    HStack(spacing: 10) {
                        ForEach(Appearance.allCases) { a in
                            Button { appearance = a } label: { Label(a.label, systemImage: a.icon) }
                                .buttonStyle(ChoiceButtonStyle(selected: appearance == a))
                        }
                    }
                }

                SectionCard(title: L10n.Settings.homeSection, icon: "house", subtitle: L10n.Settings.homeHint) {
                    Text(store.data.settings.home.map { L10n.Settings.homeIs($0.name) } ?? L10n.Settings.noHome)
                        .font(.system(size: 13, weight: .medium)).foregroundStyle(Theme.ink)
                    LocationField(title: L10n.home, location: $homeDraft, allowHome: false)
                    HStack(spacing: 10) {
                        Button(L10n.Settings.setHome) { if let h = homeDraft { store.data.settings.home = h } }
                            .buttonStyle(PrimaryButtonStyle(height: 36)).frame(width: 120)
                            .disabled(homeDraft == nil)
                        Button(L10n.Settings.clearHome) { store.data.settings.home = nil }
                            .buttonStyle(SecondaryButtonStyle(height: 36))
                            .disabled(store.data.settings.home == nil)
                    }
                }

                SectionCard(title: L10n.Settings.clusterSection, icon: "circle.hexagongrid", subtitle: L10n.Settings.clusterHint) {
                    SettingRow(title: L10n.Settings.radiusTitle) {
                        sliderValue(L10n.meters(store.data.settings.clusterRadius))
                        Slider(value: s.clusterRadius, in: 100...1000, step: 50).frame(width: 240)
                    }
                    SettingRow(title: L10n.Settings.minSizeTitle) {
                        Stepper(L10n.Settings.countStores(store.data.settings.minClusterSize), value: s.minClusterSize, in: 2...10)
                    }
                    SettingRow(title: L10n.Settings.corridorTitle) {
                        sliderValue(L10n.meters(store.data.settings.corridorMeters))
                        Slider(value: s.corridorMeters, in: 100...3000, step: 100).frame(width: 240)
                    }
                }

                SectionCard(title: L10n.Settings.planningSection, icon: "line.3.horizontal.decrease.circle") {
                    PlanningFilterBar()
                }

                SectionCard(title: L10n.Settings.weeklySection, icon: "calendar") {
                    SettingRow(title: L10n.Settings.pickDay) {
                        Picker("", selection: s.weekly.pickWeekday) {
                            ForEach(1...7, id: \.self) { Text(L10n.weekdays[$0 - 1]).tag($0) }
                        }
                        .labelsHidden().fixedSize()
                    }
                    SettingRow(title: L10n.Settings.effort) {
                        HStack(spacing: 4) {
                            ForEach(Effort.allCases, id: \.self) { e in
                                Button(L10n.effort(e, w)) { store.data.settings.weekly.effort = e }
                                    .buttonStyle(ChipButtonStyle(selected: w.effort == e))
                            }
                        }
                    }
                    SettingRow(title: L10n.Settings.farTitle) {
                        VStack(alignment: .trailing, spacing: 4) {
                            Stepper(L10n.Settings.nearKm(w.nearKm), value: s.weekly.nearKm, in: 1...(w.mediumKm - 1))
                            Stepper(L10n.Settings.mediumKm(w.mediumKm), value: s.weekly.mediumKm, in: (w.nearKm + 1)...(w.farKm - 1))
                            Stepper(L10n.Settings.farKm(w.farKm), value: s.weekly.farKm, in: (w.mediumKm + 1)...100, step: 5)
                        }
                    }
                    SettingRow(title: L10n.Settings.cooldownTitle, detail: L10n.Settings.cooldown(w.cooldownWeeks)) {
                        Stepper(L10n.Settings.weeks(w.cooldownWeeks), value: s.weekly.cooldownWeeks, in: 0...12)
                    }
                    Toggle(L10n.Settings.includeVisited, isOn: s.weekly.includeVisited).font(.system(size: 13))
                }

                SectionCard(title: L10n.Settings.backupSection, icon: "externaldrive", subtitle: L10n.Settings.backupHint) {
                    HStack(spacing: 10) {
                        Button(L10n.Settings.export, action: export).buttonStyle(PrimaryButtonStyle(height: 38)).frame(width: 160)
                        Button(L10n.Settings.restore, action: pickRestore).buttonStyle(SecondaryButtonStyle(height: 38))
                        Spacer()
                        Button(L10n.Settings.clearAll) { confirmClear = true }
                            .buttonStyle(SecondaryButtonStyle(height: 38))
                            .foregroundStyle(Theme.danger)
                    }
                    SettingRow(title: L10n.Settings.dataLocation) {
                        Button(store.fileURL.deletingLastPathComponent().path) {
                            NSWorkspace.shared.activateFileViewerSelecting([store.fileURL])
                        }
                        .buttonStyle(.link)
                    }
                }

                Text(L10n.Settings.about).font(.system(size: 11)).foregroundStyle(Theme.subtle)
            }
            .padding(28)
            .frame(maxWidth: 820, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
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

    private func sliderValue(_ text: String) -> some View {
        Text(text).font(.system(size: 13, weight: .bold)).foregroundStyle(Theme.accentInk).frame(width: 80, alignment: .trailing)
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
