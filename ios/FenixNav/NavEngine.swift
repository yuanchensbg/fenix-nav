import CoreLocation
import Foundation
import GoogleMaps
import GoogleNavigation

/// Runs Google turn-by-turn guidance headless (no map on the phone needed) and streams it to the watch.
/// Routing, traffic, rerouting and map data all come from Google; this class only forwards them.
final class NavEngine: NSObject, ObservableObject, GMSNavigatorListener, GMSRoadSnappedLocationProviderListener {
    enum Mode: String, CaseIterable, Identifiable {
        case driving = "Auto", walking = "Zu Fuß", cycling = "Fahrrad"
        var id: String { rawValue }
        var travelMode: GMSNavigationTravelMode {
            switch self {
            case .driving: return .driving
            case .walking: return .walking
            case .cycling: return .cycling
            }
        }
    }

    @Published private(set) var guiding = false
    @Published private(set) var instruction = ""
    @Published private(set) var detail = ""
    @Published var errorText: String?

    let link: WatchLink
    let favorites: Favorites
    private let staticKey: String
    private var session: GMSNavigationSession?
    private let map = StaticMap()
    private let locationManager = CLLocationManager()
    private var lastLoc: CLLocation?
    private var lastNav: [String: Any]?
    private var timer: Timer?
    private var arrived = false

    init(link: WatchLink, favorites: Favorites, staticMapsKey: String) {
        self.link = link
        self.favorites = favorites
        self.staticKey = staticMapsKey
        super.init()
        link.onMessage = { [weak self] msg in self?.onWatch(msg) }
    }

    // MARK: control

    func requestPermissions() {
        locationManager.requestAlwaysAuthorization()
    }

    func start(to place: Place, mode: Mode, simulate: Bool) {
        errorText = nil
        let options = GMSNavigationTermsAndConditionsOptions(companyName: "Fenix Nav")
        GMSNavigationServices.showTermsAndConditionsDialogIfNeeded(with: options) { [weak self] accepted in
            guard accepted else { self?.errorText = "Google-Nutzungsbedingungen nicht akzeptiert."; return }
            self?.startAccepted(place, mode, simulate)
        }
    }

    private func startAccepted(_ place: Place, _ mode: Mode, _ simulate: Bool) {
        if session == nil {
            session = GMSNavigationServices.createNavigationSession()
            session?.navigator?.add(self)
            session?.roadSnappedLocationProvider?.add(self)
        }
        guard let session, let nav = session.navigator else {
            errorText = "Google-Navigation konnte nicht gestartet werden."
            return
        }
        session.travelMode = mode.travelMode
        session.isStarted = true
        session.roadSnappedLocationProvider?.allowsBackgroundLocationUpdates = true
        session.roadSnappedLocationProvider?.startUpdatingLocation()
        nav.voiceGuidance = .alertsAndGuidance

        guard let wp = GMSNavigationWaypoint(location: place.coordinate, title: place.name) else { return }
        nav.setDestinations([wp]) { [weak self] status in
            guard let self else { return }
            guard status == .OK else {
                self.errorText = Self.routeError(status)
                return
            }
            nav.isGuidanceActive = true
            if simulate { session.locationSimulator?.simulateLocationsAlongExistingRoute() }
            self.arrived = false
            self.guiding = true
            self.instruction = "Route zu \(place.name)"
            self.map.reset()
            self.map.routeStamp += 1
            self.link.openWatchApp()
            self.startTimer()
        }
    }

    /// Plain-language reason for a failed route request (code in brackets for support).
    static func routeError(_ status: GMSRouteStatus) -> String {
        let why: String
        switch status {
        case .noRouteFound: why = "Google findet keinen Weg zu diesem Ziel."
        case .networkError: why = "Keine Internetverbindung."
        case .quotaExceeded: why = "Tageslimit in der Google Cloud erreicht (Kontingente)."
        case .apiKeyNotAuthorized: why = "Google-Schlüssel nicht freigegeben: Navigation SDK aktivieren und Bundle-ID beim Schlüssel prüfen."
        case .locationUnavailable: why = "Dein Standort ist nicht verfügbar: Standortzugriff erlauben oder ans Fenster gehen."
        case .travelModeUnsupported: why = "Diese Fortbewegungsart wird hier nicht unterstützt: Auto wählen."
        case .waypointError, .duplicateWaypointsError, .noWaypointsError: why = "Das Ziel ist ungültig."
        case .canceled: why = "Abgebrochen."
        default: why = "Interner Fehler bei Google."
        }
        return "Keine Route: \(why) (Code \(status.rawValue))"
    }

    func stop() {
        guard let session else { return }
        session.locationSimulator?.stopSimulation()
        session.navigator?.isGuidanceActive = false
        session.navigator?.clearDestinations()
        timer?.invalidate()
        timer = nil
        guiding = false
        instruction = ""
        detail = ""
        lastNav = nil
        link.send(["t": "end"])
    }

    // MARK: watch -> phone

    private func onWatch(_ msg: [String: Any]) {
        switch msg["t"] as? String {
        case "hi":
            sendFavorites()
            map.reset()
            if let n = lastNav { link.sendNav(n) }
        case "go":
            if let i = msg["i"] as? Int, i >= 0, i < favorites.items.count {
                start(to: favorites.items[i], mode: .driving, simulate: false)
            }
        case "stop":
            stop()
        default: break
        }
    }

    func sendFavorites() {
        link.send(["t": "fav", "n": favorites.items.map { String($0.name.prefix(24)) }])
    }

    // MARK: periodic: position refresh + map images

    private func startTimer() {
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in self?.tick() }
    }

    private func tick() {
        guard guiding, var n = lastNav else { return }
        addPosition(&n)
        link.sendNav(n)

        guard link.watchAppOpen, !link.isBusy, let loc = lastLoc, !staticKey.isEmpty else { return }
        let speed = max(loc.speed, 0)
        let size = link.mapSize
        guard map.needsUpdate(at: loc, speed: speed, size: size) else { return }
        let z = StaticMap.zoom(for: speed)
        let path = StaticMap.pathAhead(session?.navigator?.currentRouteLeg?.path, from: loc)
        let url = StaticMap.url(center: loc.coordinate, zoom: z, size: size, encodedPath: path, key: staticKey)
        link.send(["t": "map", "u": url, "la": loc.coordinate.latitude, "lo": loc.coordinate.longitude,
                   "z": z, "sz": size])
        map.markSent(at: loc, speed: speed)
    }

    private func addPosition(_ n: inout [String: Any]) {
        guard let loc = lastLoc else { return }
        let v = max(loc.speed, 0)
        n["v"] = v
        n["h"] = (loc.course >= 0 && v > 2) ? loc.course : -1.0
        n["la"] = loc.coordinate.latitude
        n["lo"] = loc.coordinate.longitude
    }

    // MARK: GMSNavigatorListener

    func navigator(_ navigator: GMSNavigator, didUpdate navInfo: GMSNavigationNavInfo) {
        guard !arrived else { return }
        guard navInfo.navState == .enroute || navInfo.navState == .rerouting else { return }
        var n: [String: Any] = ["t": "nav", "ns": navInfo.navState == .rerouting ? 2 : 1]
        if let step = navInfo.currentStep {
            let man = NavMapping.maneuver(step.maneuver)
            n["m"] = man.m
            n["sd"] = man.sd
            n["ra"] = man.ra
            n["rs"] = man.rs
            n["cw"] = man.cw
            n["rx"] = step.roundaboutTurnNumber
            let road = step.simpleRoadName.isEmpty ? step.fullInstructionText : step.simpleRoadName
            n["s"] = String(road.prefix(40))
            n["ln"] = NavMapping.lanes(step.lanes)
            instruction = step.fullInstructionText
        }
        n["d"] = Int(navInfo.distanceToCurrentStepMeters.rounded())
        n["te"] = Int(navInfo.timeToFinalDestinationSeconds.rounded())
        n["de"] = Int(navInfo.distanceToFinalDestinationMeters.rounded())
        n["tr"] = NavMapping.traffic(navigator.delayCategoryToNextDestination)
        detail = "\(Int(navInfo.distanceToCurrentStepMeters)) m · noch \(Int(navInfo.timeToFinalDestinationSeconds / 60)) min"
        if navInfo.routeChanged { map.routeStamp += 1 }
        lastNav = n
        addPosition(&n)
        link.sendNav(n)
    }

    func navigatorDidChangeRoute(_ navigator: GMSNavigator) {
        map.routeStamp += 1
    }

    func navigator(_ navigator: GMSNavigator, didArriveAt waypoint: GMSNavigationWaypoint) {
        arrived = true
        var n = lastNav ?? ["t": "nav"]
        n["ns"] = 3
        n["m"] = NavMapping.DEST
        n["d"] = 0
        n["s"] = waypoint.title
        link.sendNav(n)
        instruction = "Ziel erreicht"
        DispatchQueue.main.asyncAfter(deadline: .now() + 15) { [weak self] in
            if self?.arrived == true { self?.stop() }
        }
    }

    // MARK: GMSRoadSnappedLocationProviderListener

    func locationProvider(_ locationProvider: GMSRoadSnappedLocationProvider, didUpdate location: CLLocation) {
        lastLoc = location
    }
}
