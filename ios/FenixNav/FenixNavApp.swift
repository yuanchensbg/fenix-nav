import GoogleMaps
import GoogleNavigation
import SwiftUI

final class AppDelegate: NSObject, UIApplicationDelegate {
    func application(_ application: UIApplication,
                     didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        GMSServices.provideAPIKey(Keys.navigation)
        return true
    }
}

/// API keys come from Secrets.xcconfig via Info.plist (never commit real keys).
enum Keys {
    static var navigation: String { Bundle.main.object(forInfoDictionaryKey: "GMS_API_KEY") as? String ?? "" }
    static var staticMaps: String { Bundle.main.object(forInfoDictionaryKey: "STATIC_MAPS_KEY") as? String ?? "" }
}

@main
struct FenixNavApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @StateObject private var link: WatchLink
    @StateObject private var favorites: Favorites
    @StateObject private var engine: NavEngine

    init() {
        let l = WatchLink()
        let f = Favorites()
        _link = StateObject(wrappedValue: l)
        _favorites = StateObject(wrappedValue: f)
        _engine = StateObject(wrappedValue: NavEngine(link: l, favorites: f, staticMapsKey: Keys.staticMaps))
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(link)
                .environmentObject(favorites)
                .environmentObject(engine)
                .onAppear {
                    link.setup()
                    engine.requestPermissions()
                }
                .onOpenURL { url in link.handle(url: url) }
        }
    }
}
