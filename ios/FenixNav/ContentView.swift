import MapKit
import SwiftUI

struct ContentView: View {
    @EnvironmentObject var link: WatchLink
    @EnvironmentObject var favorites: Favorites
    @EnvironmentObject var engine: NavEngine

    @State private var query = ""
    @State private var results: [Place] = []
    @State private var searching = false
    @State private var mode: NavEngine.Mode = .driving
    @State private var simulate = false

    var body: some View {
        NavigationStack {
            List {
                watchSection
                if engine.guiding {
                    Section("Navigation läuft") {
                        Text(engine.instruction).font(.headline)
                        if !engine.detail.isEmpty { Text(engine.detail).foregroundStyle(.secondary) }
                        Button("Navigation beenden", role: .destructive) { engine.stop() }
                    }
                }
                if let e = engine.errorText {
                    Section { Text(e).foregroundStyle(.red) }
                }
                Section("Ziel") {
                    HStack {
                        TextField("Adresse oder Ort", text: $query)
                            .textInputAutocapitalization(.never)
                            .onSubmit { search() }
                        if searching { ProgressView() }
                    }
                    Picker("Unterwegs", selection: $mode) {
                        ForEach(NavEngine.Mode.allCases) { Text($0.rawValue).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    Toggle("Testfahrt (simuliert)", isOn: $simulate)
                    ForEach(results) { p in placeRow(p, canSave: true) }
                }
                if !favorites.items.isEmpty {
                    Section("Favoriten (auch auf der Uhr)") {
                        ForEach(favorites.items) { p in placeRow(p, canSave: false) }
                            .onDelete { favorites.remove(at: $0); engine.sendFavorites() }
                    }
                }
            }
            .navigationTitle("Fenix Nav")
        }
    }

    private var watchSection: some View {
        Section("Uhr") {
            HStack {
                Image(systemName: "applewatch")
                VStack(alignment: .leading) {
                    Text(link.deviceName ?? "Keine Uhr gewählt")
                    Text(link.connected ? (link.watchAppOpen ? "Verbunden · App offen" : "Verbunden · App auf der Uhr öffnen")
                                        : "Nicht verbunden")
                        .font(.caption)
                        .foregroundStyle(link.connected ? .green : .secondary)
                }
                Spacer()
                Button(link.deviceName == nil ? "Uhr wählen" : "Ändern") { link.selectDevice() }
            }
        }
    }

    private func placeRow(_ p: Place, canSave: Bool) -> some View {
        HStack {
            Button {
                engine.start(to: p, mode: mode, simulate: simulate)
            } label: {
                Label(p.name, systemImage: "location.north.line")
            }
            Spacer()
            if canSave {
                Button {
                    favorites.add(p)
                    engine.sendFavorites()
                } label: { Image(systemName: "star") }
                .buttonStyle(.borderless)
            }
        }
    }

    /// Destination search with Apple's MapKit (free, no Google quota used).
    private func search() {
        let q = query.trimmingCharacters(in: .whitespaces)
        guard !q.isEmpty else { return }
        searching = true
        let req = MKLocalSearch.Request()
        req.naturalLanguageQuery = q
        MKLocalSearch(request: req).start { resp, _ in
            searching = false
            results = (resp?.mapItems ?? []).prefix(6).map {
                Place(name: $0.name ?? q,
                      lat: $0.placemark.coordinate.latitude,
                      lon: $0.placemark.coordinate.longitude)
            }
        }
    }
}
