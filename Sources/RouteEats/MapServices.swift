import CoreLocation
import Foundation
import MapKit
import RouteEatsCore

extension Coordinate {
    var cl: CLLocationCoordinate2D { CLLocationCoordinate2D(latitude: latitude, longitude: longitude) }
    init(_ c: CLLocationCoordinate2D) { self.init(latitude: c.latitude, longitude: c.longitude) }
}

struct SearchResult: Identifiable, Hashable {
    let id = UUID()
    let name: String
    let address: String
    let coordinate: Coordinate

    var saved: SavedLocation { SavedLocation(name: name, coordinate: coordinate) }
}

struct RouteOption: Identifiable {
    let id = UUID()
    let polyline: MKPolyline
    let coordinates: [Coordinate]
    let expectedTravelTime: TimeInterval
    let distance: CLLocationDistance
    let hasHighways: Bool
}

/// Apple 地圖只有開車與步行路線：機車用開車路線並避開高速公路，自行車用步行路線並以車速估時間。
enum TransportMode: String, CaseIterable, Identifiable {
    case driving, motorcycle, bicycle, walking
    var id: String { rawValue }

    static let bicycleSpeed = 15_000.0 / 3600 // 公尺／秒

    var mapKit: MKDirectionsTransportType {
        switch self {
        case .driving, .motorcycle: return .automobile
        case .bicycle, .walking: return .walking
        }
    }

    var google: GoogleLinks.Mode {
        switch self {
        case .driving: return .driving
        case .motorcycle: return .twoWheeler
        case .bicycle: return .bicycling
        case .walking: return .walking
        }
    }

    var label: String {
        switch self {
        case .driving: return L10n.driving
        case .motorcycle: return L10n.motorcycle
        case .bicycle: return L10n.bicycle
        case .walking: return L10n.walking
        }
    }

    var icon: String {
        switch self {
        case .driving: return "car.fill"
        case .motorcycle: return "scooter"
        case .bicycle: return "bicycle"
        case .walking: return "figure.walk"
        }
    }

    /// 時間是否為估算值（非 Apple 地圖直接提供）。
    var isEstimated: Bool { self == .bicycle }

    func configure(_ request: MKDirections.Request) {
        request.transportType = mapKit
        if self == .motorcycle { request.highwayPreference = .avoid }
    }

    func travelTime(apple: TimeInterval, distance: CLLocationDistance) -> TimeInterval {
        self == .bicycle ? distance / Self.bicycleSpeed : apple
    }
}

/// Apple 地圖的搜尋、路線與 ETA。
enum MapServices {
    static let taiwan = MKCoordinateRegion(
        center: CLLocationCoordinate2D(latitude: 23.7, longitude: 121.0),
        span: MKCoordinateSpan(latitudeDelta: 4.5, longitudeDelta: 3.5))

    static func search(_ query: String, near: Coordinate? = nil) async throws -> [SearchResult] {
        let request = MKLocalSearch.Request()
        request.naturalLanguageQuery = query
        request.region = near.map {
            MKCoordinateRegion(center: $0.cl, latitudinalMeters: 30_000, longitudinalMeters: 30_000)
        } ?? taiwan
        let response = try await MKLocalSearch(request: request).start()
        return response.mapItems.map { item in
            let pm = item.placemark
            let address = [pm.subAdministrativeArea, pm.locality, pm.subLocality, pm.thoroughfare, pm.subThoroughfare]
                .compactMap { $0 }.joined()
            return SearchResult(name: item.name ?? query, address: address, coordinate: Coordinate(pm.coordinate))
        }
    }

    private static func item(_ c: Coordinate) -> MKMapItem {
        MKMapItem(placemark: MKPlacemark(coordinate: c.cl))
    }

    static func routes(from: Coordinate, to: Coordinate, mode: TransportMode) async throws -> [RouteOption] {
        let request = MKDirections.Request()
        request.source = item(from)
        request.destination = item(to)
        mode.configure(request)
        request.requestsAlternateRoutes = true
        let response = try await MKDirections(request: request).calculate()
        return response.routes.map { r in
            let count = r.polyline.pointCount
            let pts = r.polyline.points()
            let coords = (0..<count).map { Coordinate(pts[$0].coordinate) }
            return RouteOption(
                polyline: r.polyline, coordinates: coords,
                expectedTravelTime: mode.travelTime(apple: r.expectedTravelTime, distance: r.distance),
                distance: r.distance, hasHighways: r.hasHighways)
        }
    }

    static func eta(from: Coordinate, to: Coordinate, mode: TransportMode) async throws -> TimeInterval {
        let request = MKDirections.Request()
        request.source = item(from)
        request.destination = item(to)
        mode.configure(request)
        let eta = try await MKDirections(request: request).calculateETA()
        return mode.travelTime(apple: eta.expectedTravelTime, distance: eta.distance)
    }

    /// 反查座標附近的區域名稱，作為聚落名稱。
    static func areaName(_ c: Coordinate) async -> String? {
        let placemarks = try? await CLGeocoder().reverseGeocodeLocation(
            CLLocation(latitude: c.latitude, longitude: c.longitude),
            preferredLocale: Locale(identifier: "zh_TW"))
        guard let pm = placemarks?.first else { return nil }
        let parts = [pm.subLocality ?? pm.locality, pm.thoroughfare].compactMap { $0 }
        return parts.isEmpty ? nil : parts.joined(separator: " ")
    }
}

/// 聚落名稱快取，避免重複呼叫地理編碼（Apple 有頻率限制）。
@MainActor
final class AreaNamer: ObservableObject {
    @Published private(set) var names: [UUID: String] = [:]
    private var pending: Set<UUID> = []

    func name(for cluster: FoodCluster) -> String? {
        if names[cluster.id] == nil && !pending.contains(cluster.id) {
            pending.insert(cluster.id)
            Task {
                if let n = await MapServices.areaName(cluster.centroid) { names[cluster.id] = n }
            }
        }
        return names[cluster.id]
    }
}

/// 取得目前位置。
@MainActor
final class LocationService: NSObject, ObservableObject, CLLocationManagerDelegate {
    enum Failure: Error { case denied, unavailable }

    private let manager = CLLocationManager()
    private var continuations: [CheckedContinuation<Coordinate, Error>] = []

    override init() {
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyHundredMeters
    }

    func current() async throws -> Coordinate {
        switch manager.authorizationStatus {
        case .denied, .restricted: throw Failure.denied
        default: break
        }
        return try await withCheckedThrowingContinuation { c in
            continuations.append(c)
            if manager.authorizationStatus == .notDetermined {
                manager.requestWhenInUseAuthorization()
            } else {
                manager.requestLocation()
            }
        }
    }

    private func finish(_ result: Result<Coordinate, Error>) {
        let waiting = continuations
        continuations = []
        for c in waiting { c.resume(with: result) }
    }

    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        Task { @MainActor in
            switch manager.authorizationStatus {
            case .authorized, .authorizedAlways:
                if !continuations.isEmpty { manager.requestLocation() }
            case .denied, .restricted:
                finish(.failure(Failure.denied))
            default: break
            }
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let loc = locations.last else { return }
        let c = Coordinate(loc.coordinate)
        Task { @MainActor in finish(.success(c)) }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        Task { @MainActor in finish(.failure(Failure.unavailable)) }
    }
}
