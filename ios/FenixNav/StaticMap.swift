import CoreLocation
import Foundation
import GoogleMaps

/// Builds Google Maps Static API URLs for the watch and decides when a new image is needed.
///
/// The watch rotates the image itself (heading-up) and shifts it between downloads using
/// the live position, so a new image is only requested when the car has moved a quarter of
/// the image width away from the last image centre, the zoom changed, or the route changed.
/// That keeps the Static Maps usage at roughly 600 images per hour in town and far fewer
/// on the motorway or on foot.
final class StaticMap {
    private var lastCenter: CLLocation?
    private var lastZoom = 0
    private var lastRouteStamp = 0
    var routeStamp = 0          // bump when the route changes

    /// Zoom by speed (m/s): on foot 18, town 17, country road 16, motorway 15.
    static func zoom(for speed: Double) -> Int {
        switch speed {
        case ..<3: return 18
        case ..<15: return 17
        case ..<25: return 16
        default: return 15
        }
    }

    static func metersPerPixel(lat: Double, zoom: Int) -> Double {
        156_543.03392 * cos(lat * .pi / 180) / pow(2, Double(zoom))
    }

    func needsUpdate(at loc: CLLocation, speed: Double, size: Int) -> Bool {
        let z = StaticMap.zoom(for: speed)
        guard let c = lastCenter, z == lastZoom, routeStamp == lastRouteStamp else { return true }
        let quarter = StaticMap.metersPerPixel(lat: loc.coordinate.latitude, zoom: z) * Double(size) / 4
        return loc.distance(from: c) > quarter
    }

    func markSent(at loc: CLLocation, speed: Double) {
        lastCenter = loc
        lastZoom = StaticMap.zoom(for: speed)
        lastRouteStamp = routeStamp
    }

    func reset() {
        lastCenter = nil
        lastZoom = 0
    }

    /// Route ahead, cut to ~3 km so the URL stays short.
    static func pathAhead(_ path: GMSPath?, from loc: CLLocation, maxMeters: Double = 3000) -> String? {
        guard let path, path.count() > 1 else { return nil }
        // start at the path point closest to us
        var best = 0
        var bestD = Double.greatestFiniteMagnitude
        for i in 0..<path.count() {
            let c = path.coordinate(at: i)
            let d = loc.distance(from: CLLocation(latitude: c.latitude, longitude: c.longitude))
            if d < bestD { bestD = d; best = Int(i) }
        }
        let cut = GMSMutablePath()
        cut.add(loc.coordinate)
        for i in UInt(best)..<path.count() {
            let c = path.coordinate(at: i)
            cut.add(c)
            if loc.distance(from: CLLocation(latitude: c.latitude, longitude: c.longitude)) > maxMeters { break }
        }
        return cut.encodedPath()
    }

    static func url(center: CLLocationCoordinate2D, zoom: Int, size: Int, encodedPath: String?, key: String) -> String {
        var c = URLComponents(string: "https://maps.googleapis.com/maps/api/staticmap")!
        var q: [URLQueryItem] = [
            .init(name: "center", value: String(format: "%.6f,%.6f", center.latitude, center.longitude)),
            .init(name: "zoom", value: String(zoom)),
            .init(name: "size", value: "\(size)x\(size)"),
            .init(name: "scale", value: "1"),
            .init(name: "format", value: "png"),
            .init(name: "maptype", value: "roadmap"),
            // calmer navigation look: no POI clutter, no transit lines
            .init(name: "style", value: "feature:poi|visibility:off"),
            .init(name: "style", value: "feature:transit|visibility:off"),
            .init(name: "key", value: key),
        ]
        if let p = encodedPath {
            q.append(.init(name: "path", value: "color:0x1A73E8ff|weight:9|enc:\(p)"))
        }
        c.queryItems = q
        return c.url!.absoluteString
    }
}
