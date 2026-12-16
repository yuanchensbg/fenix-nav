import ConnectIQ
import Foundation

/// Bluetooth link to the Fenix watch app via the Garmin Connect IQ Mobile SDK.
final class WatchLink: NSObject, ObservableObject, IQDeviceEventDelegate, IQAppMessageDelegate {
    /// Must match the id in watch/manifest.xml.
    static let appId = UUID(uuidString: "b24c5acf-38b6-4f01-9d87-f08402626f8f")!
    static let urlScheme = "fenixnav-ciq"

    @Published private(set) var deviceName: String?
    @Published private(set) var connected = false
    @Published private(set) var watchAppOpen = false

    /// Image size the watch asked for (`hi` message).
    private(set) var mapSize = 360
    /// Called on the main queue for every message from the watch.
    var onMessage: (([String: Any]) -> Void)?

    private var device: IQDevice?
    private var app: IQApp?
    private var inFlight = false
    private var pendingNav: [String: Any]?
    private let deviceKey = "watch.device.v1"

    func setup() {
        ConnectIQ.sharedInstance().initialize(withUrlScheme: WatchLink.urlScheme, uiOverrideDelegate: nil)
        if let data = UserDefaults.standard.data(forKey: deviceKey),
           let d = (try? NSKeyedUnarchiver.unarchivedObject(ofClasses: [IQDevice.self], from: data)) as? IQDevice {
            use(d)
        }
    }

    /// Opens Garmin Connect to pick the watch; Garmin Connect returns via our URL scheme.
    func selectDevice() {
        ConnectIQ.sharedInstance().showDeviceSelection()
    }

    func handle(url: URL) {
        guard url.scheme == WatchLink.urlScheme else { return }
        let list = ConnectIQ.sharedInstance().parseDeviceSelectionResponse(from: url) ?? []
        guard let d = list.compactMap({ $0 as? IQDevice }).first else { return }
        if let data = try? NSKeyedArchiver.archivedData(withRootObject: d, requiringSecureCoding: false) {
            UserDefaults.standard.set(data, forKey: deviceKey)
        }
        use(d)
    }

    private func use(_ d: IQDevice) {
        device = d
        deviceName = d.friendlyName ?? d.modelName
        let ciq = ConnectIQ.sharedInstance()!
        ciq.register(forDeviceEvents: d, delegate: self)
        let a = IQApp(uuid: WatchLink.appId, store: WatchLink.appId, device: d)
        app = a
        ciq.register(forAppMessages: a, delegate: self)
    }

    /// Asks the watch to open the Fenix Nav app (the watch shows a confirmation).
    func openWatchApp() {
        guard let app, connected, !watchAppOpen else { return }
        ConnectIQ.sharedInstance().openAppRequest(app) { _ in }
    }

    // MARK: sending

    /// Navigation updates: only the newest one matters, so a busy link drops older ones.
    func sendNav(_ msg: [String: Any]) {
        pendingNav = msg
        flush()
    }

    /// Map / favourites / end messages: sent when the link is free.
    func send(_ msg: [String: Any]) {
        guard let app, connected, !inFlight else { return }
        inFlight = true
        ConnectIQ.sharedInstance().sendMessage(msg, to: app, progress: nil) { [weak self] _ in
            DispatchQueue.main.async {
                self?.inFlight = false
                self?.flush()
            }
        }
    }

    var isBusy: Bool { inFlight }

    private func flush() {
        guard let msg = pendingNav, app != nil, connected, !inFlight else { return }
        pendingNav = nil
        send(msg)
    }

    // MARK: IQDeviceEventDelegate

    func deviceStatusChanged(_ device: IQDevice!, status: IQDeviceStatus) {
        DispatchQueue.main.async {
            self.connected = (status == .connected)
            if !self.connected { self.watchAppOpen = false; self.inFlight = false }
        }
    }

    // MARK: IQAppMessageDelegate

    func receivedMessage(_ message: Any!, from app: IQApp!) {
        guard let d = message as? [String: Any], let t = d["t"] as? String else { return }
        DispatchQueue.main.async {
            switch t {
            case "hi":
                self.watchAppOpen = true
                if let w = d["w"] as? Int, w > 64 { self.mapSize = min(w, 400) }
            case "bye":
                self.watchAppOpen = false
            default: break
            }
            self.onMessage?(d)
        }
    }
}
