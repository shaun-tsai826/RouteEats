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

enum SidebarItem: String, CaseIterable, Identifiable {
    case route, explore, weekly, places, lists, closure, settings
    var id: String { rawValue }

    var title: String {
        switch self {
        case .route: return L10n.Nav.route
        case .explore: return L10n.Nav.explore
        case .weekly: return L10n.Nav.weekly
        case .places: return L10n.Nav.places
        case .lists: return L10n.Nav.lists
        case .closure: return L10n.Nav.closure
        case .settings: return L10n.Nav.settings
        }
    }

    var icon: String {
        switch self {
        case .route: return "point.topleft.down.to.point.bottomright.curvepath"
        case .explore: return "circle.hexagongrid"
        case .weekly: return "calendar"
        case .places: return "list.star"
        case .lists: return "square.and.arrow.down.on.square"
        case .closure: return "xmark.seal"
        case .settings: return "gearshape"
        }
    }
}

struct RootView: View {
    @EnvironmentObject var store: AppStore
    @State private var selection: SidebarItem? = .route

    var body: some View {
        NavigationSplitView {
            List(selection: $selection) {
                Section(L10n.Nav.planGroup) {
                    ForEach([SidebarItem.route, .explore, .weekly]) { row($0) }
                }
                Section(L10n.Nav.dataGroup) {
                    ForEach([SidebarItem.places, .lists, .closure, .settings]) { row($0) }
                }
            }
            .navigationSplitViewColumnWidth(min: 170, ideal: 190)
        } detail: {
            VStack(spacing: 0) {
                if let banner = store.banner {
                    HStack {
                        Text(banner).font(.callout)
                        Spacer()
                        Button(L10n.close) { store.banner = nil }
                    }
                    .padding(8)
                    .background(.yellow.opacity(0.25))
                }
                detail
            }
        }
        .onAppear {
            if store.data.places.isEmpty { selection = .lists }
        }
    }

    @ViewBuilder private func row(_ item: SidebarItem) -> some View {
        Label(item.title, systemImage: item.icon)
            .badge(badge(item))
            .tag(item)
    }

    private func badge(_ item: SidebarItem) -> Int {
        switch item {
        case .places: return store.data.places.filter(\.needsFix).count
        default: return 0
        }
    }

    @ViewBuilder private var detail: some View {
        switch selection ?? .route {
        case .route: RouteView()
        case .explore: ExploreView()
        case .weekly: WeeklyView()
        case .places: PlacesView()
        case .lists: ListsView()
        case .closure: ClosureCheckView()
        case .settings: SettingsView()
        }
    }
}
