import AppKit
import RouteEatsCore
import SwiftUI

@main
struct RouteEatsApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @StateObject private var store = AppStore()
    @StateObject private var location = LocationService()
    @StateObject private var resolver = CoordinateResolver()
    @StateObject private var namer = AreaNamer()

    var body: some Scene {
        WindowGroup(L10n.appName) {
            RootView()
                .environmentObject(store)
                .environmentObject(location)
                .environmentObject(resolver)
                .environmentObject(namer)
                .frame(minWidth: 1000, minHeight: 640)
        }
        .defaultSize(width: 1280, height: 820)
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        // 以 swift run 直接執行時也能顯示成一般視窗 App
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
}

enum AppTab: String, CaseIterable, Identifiable {
    case route, explore, weekly, mine, settings
    var id: String { rawValue }

    var title: String {
        switch self {
        case .route: return L10n.Nav.route
        case .explore: return L10n.Nav.explore
        case .weekly: return L10n.Nav.weekly
        case .mine: return L10n.Nav.mine
        case .settings: return L10n.Nav.settings
        }
    }
}

enum MineSection: String, CaseIterable, Identifiable {
    case places, lists, closure
    var id: String { rawValue }

    var title: String {
        switch self {
        case .places: return L10n.Nav.places
        case .lists: return L10n.Nav.lists
        case .closure: return L10n.Nav.closure
        }
    }
}

struct RootView: View {
    @EnvironmentObject var store: AppStore
    @State private var tab: AppTab = .route
    @State private var mine: MineSection = .places

    var body: some View {
        VStack(spacing: 0) {
            header
            if let banner = store.banner {
                HStack {
                    Text(banner).font(.callout)
                    Spacer()
                    Button(L10n.close) { store.banner = nil }
                }
                .padding(8)
                .background(Color.yellow.opacity(0.25))
            }
            content
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Theme.background)
        }
        .preferredColorScheme(.light)
        .tint(Theme.accent)
        .onAppear {
            if store.data.places.isEmpty { tab = .mine; mine = .lists }
        }
    }

    private var header: some View {
        HStack(spacing: 28) {
            (Text("Route").foregroundColor(Theme.ink) + Text("Eats").foregroundColor(Theme.accent))
                .font(.system(size: 18, weight: .bold))
            HStack(spacing: 4) {
                ForEach([AppTab.route, .explore, .weekly, .mine]) { tabButton($0) }
            }
            Spacer()
            tabButton(.settings)
        }
        .padding(.horizontal, 28)
        .frame(height: 64)
        .background(Color.white)
        .overlay(alignment: .bottom) { Rectangle().fill(Theme.border).frame(height: 1) }
    }

    private func tabButton(_ t: AppTab) -> some View {
        let selected = tab == t
        let fix = t == .mine ? store.data.places.filter(\.needsFix).count : 0
        return Button { tab = t } label: {
            HStack(spacing: 6) {
                Text(t.title)
                if fix > 0 {
                    Text("\(fix)").font(.system(size: 11, weight: .bold)).foregroundStyle(.white)
                        .padding(.horizontal, 6).padding(.vertical, 1)
                        .background(Capsule().fill(Theme.warn))
                }
            }
            .font(.system(size: 14, weight: selected ? .bold : .regular))
            .foregroundStyle(selected ? Theme.accentInk : Theme.tabText)
            .padding(.horizontal, 16)
            .frame(height: 40)
            .background(RoundedRectangle(cornerRadius: 10).fill(selected ? Theme.accentSoft : .clear))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    /// 規劃類分頁保持存活，切換分頁不會清掉查到的路線。
    @ViewBuilder private var content: some View {
        ZStack {
            keepAlive(.route) { RouteView() }
            keepAlive(.explore) { ExploreView() }
            keepAlive(.weekly) { WeeklyView() }
            if tab == .mine {
                VStack(spacing: 0) {
                    Picker("", selection: $mine) {
                        ForEach(MineSection.allCases) { Text($0.title).tag($0) }
                    }
                    .pickerStyle(.segmented).labelsHidden().fixedSize()
                    .padding(.vertical, 12)
                    switch mine {
                    case .places: PlacesView()
                    case .lists: ListsView()
                    case .closure: ClosureCheckView()
                    }
                }
            }
            if tab == .settings { SettingsView() }
        }
    }

    private func keepAlive<V: View>(_ t: AppTab, @ViewBuilder _ view: () -> V) -> some View {
        view()
            .opacity(tab == t ? 1 : 0)
            .allowsHitTesting(tab == t)
            .accessibilityHidden(tab != t)
    }
}
