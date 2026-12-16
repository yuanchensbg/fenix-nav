import CoreLocation
import Foundation

struct Place: Codable, Identifiable, Hashable {
    var id = UUID()
    var name: String
    var lat: Double
    var lon: Double
    var coordinate: CLLocationCoordinate2D { .init(latitude: lat, longitude: lon) }
}

/// Favourites shown on the watch (max 8), stored in UserDefaults.
final class Favorites: ObservableObject {
    @Published private(set) var items: [Place] = []
    private let key = "favorites.v1"

    init() {
        if let d = UserDefaults.standard.data(forKey: key),
           let v = try? JSONDecoder().decode([Place].self, from: d) {
            items = v
        }
    }

    func add(_ p: Place) {
        guard !items.contains(where: { $0.name == p.name }) else { return }
        items.append(p)
        if items.count > 8 { items.removeFirst(items.count - 8) }
        save()
    }

    func remove(at offsets: IndexSet) {
        items.remove(atOffsets: offsets)
        save()
    }

    private func save() {
        if let d = try? JSONEncoder().encode(items) { UserDefaults.standard.set(d, forKey: key) }
    }
}
