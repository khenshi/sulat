import SwiftUI
import CoreLocation
import MapKit
import Observation

@MainActor @Observable final class EntryLocationCapture: NSObject, CLLocationManagerDelegate {
    private let manager = CLLocationManager()
    private var timeout: Task<Void, Never>?
    private var foreground = true
    private var awaitingAuthorization = false
    private var requestedFix = false
    private(set) var busy = false
    private(set) var result: EntryLocation?
    private(set) var problem: String?
    override init() { super.init(); manager.delegate = self; manager.desiredAccuracy = kCLLocationAccuracyReduced }
    func start() {
        cancel(); busy = true; problem = nil; result = nil
        switch manager.authorizationStatus {
        case .notDetermined: awaitingAuthorization = true; manager.requestWhenInUseAuthorization()
        case .authorizedAlways, .authorizedWhenInUse: requestFix()
        default: fail("Location access is off. You can still add a private label or manual coordinates.")
        }
    }
    private func requestFix() {
        guard busy, foreground, !requestedFix else { return }
        awaitingAuthorization = false; requestedFix = true
        manager.requestLocation()
        timeout = Task {
            do { try await Task.sleep(for: .seconds(15)); if busy { fail("No recent location was available. Retry or add a place manually.") } } catch {}
        }
    }
    func sceneChanged(_ phase: ScenePhase) {
        foreground = phase == .active
        if phase == .background || (phase == .inactive && !awaitingAuthorization) { cancel() }
        else if foreground, busy, manager.authorizationStatus == .authorizedWhenInUse || manager.authorizationStatus == .authorizedAlways { requestFix() }
    }
    func cancel() {
        busy = false; awaitingAuthorization = false; requestedFix = false
        timeout?.cancel(); timeout = nil; manager.stopUpdatingLocation()
    }
    private func fail(_ message: String) { cancel(); problem = message }
    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        guard busy else { return }
        switch manager.authorizationStatus {
        case .authorizedAlways, .authorizedWhenInUse: requestFix()
        case .denied, .restricted: fail("Location access is off. You can still add a private label or manual coordinates.")
        default: break
        }
    }
    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard busy else { return }
        guard let value = locations.reversed().first(where: { Self.validFix($0, now: Date()) }) else {
            fail("The location was stale or inaccurate. Retry or add a place manually."); return
        }
        let point = JournalPoint(latitude: value.coordinate.latitude, longitude: value.coordinate.longitude).rounded
        var candidate = EntryLocation(point: point, source: .device, capturedAt: value.timestamp, accuracy: value.horizontalAccuracy)
        do { candidate.label = ""; try candidate.validate(); result = candidate; cancel() }
        catch { fail("No valid location was available. Your entry is unchanged.") }
    }
    static func validFix(_ value: CLLocation, now: Date) -> Bool {
        let age = now.timeIntervalSince(value.timestamp)
        return age.isFinite && (-30...120).contains(age) && value.horizontalAccuracy.isFinite && value.horizontalAccuracy >= 0 &&
            value.coordinate.latitude.isFinite && value.coordinate.longitude.isFinite && (-90...90).contains(value.coordinate.latitude) && (-180...180).contains(value.coordinate.longitude)
    }
    func locationManager(_ manager: CLLocationManager, didFailWithError error: any Error) { if busy { fail("Location could not be obtained. Retry or add a place manually.") } }
}

struct EntryLocationEditor: View {
    @Binding var entry: JournalEntry
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var phase
    @Environment(\.journalPalette) private var palette
    @Environment(AppPreferences.self) private var preferences
    @State private var label: String
    @State private var latitude: String
    @State private var longitude: String
    @State private var capture = EntryLocationCapture()
    @State private var deviceValue: EntryLocation?
    @State private var showPin = false
    @State private var problem: String?
    @FocusState private var focused: Bool
    init(entry: Binding<JournalEntry>) {
        _entry = entry
        let value = entry.wrappedValue.location
        _label = State(initialValue: value?.label ?? "")
        _latitude = State(initialValue: value?.point.map { String($0.latitude) } ?? "")
        _longitude = State(initialValue: value?.point.map { String($0.longitude) } ?? "")
        _deviceValue = State(initialValue: value?.source == .device ? value : nil)
    }
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                Text("Private place label (optional)").font(.headline)
                TextEditor(text: $label).font(.body).frame(minHeight: 80).scrollContentBackground(.hidden)
                    .accessibilityLabel("Place label").accessibilityIdentifier("placeLabel").focused($focused)
                Text("A label alone needs no location permission or map. Saved coordinates are rounded; reduced precision is not anonymity.").font(.footnote).foregroundStyle(palette.secondary.color)
                TextField("Latitude", text: $latitude, prompt: Text("Latitude").foregroundColor(palette.secondary.color)).keyboardType(.numbersAndPunctuation).accessibilityIdentifier("placeLatitude").focused($focused)
                TextField("Longitude", text: $longitude, prompt: Text("Longitude").foregroundColor(palette.secondary.color)).keyboardType(.numbersAndPunctuation).accessibilityIdentifier("placeLongitude").focused($focused)
                Button("Add current location", systemImage: "location") { capture.start() }.disabled(capture.busy).frame(minHeight: 44).accessibilityIdentifier("captureLocation")
                if capture.busy { ProgressView("Requesting approximate location…"); Button("Cancel location request") { capture.cancel() }.frame(minHeight: 44) }
                if let message = capture.problem { Text(message).foregroundStyle(palette.secondary.color) }
                MapConsentView()
                if preferences.allowMaps { Button("Choose a pin on the map") { showPin = true }.frame(minHeight: 44) }
                if let problem { Text(problem).foregroundStyle(palette.destructive.color).accessibilityIdentifier("locationError") }
                if entry.location != nil { Button("Remove saved location", role: .destructive) { capture.cancel(); entry.location = nil; dismiss() }.frame(minHeight: 44).accessibilityIdentifier("removeLocation") }
            }.padding(24)
        }.background(palette.background.color).navigationTitle("Entry location").navigationBarTitleDisplayMode(.inline)
        .safeAreaInset(edge: .bottom) {
            HStack {
                Button("Cancel") { capture.cancel(); dismiss() }.buttonStyle(JournalActionButtonStyle(palette: palette, prominent: false))
                Button("Save place") { save() }.buttonStyle(JournalActionButtonStyle(palette: palette, prominent: true)).accessibilityIdentifier("saveLocation")
            }.padding(16).background(palette.surface.color)
        }
        .toolbar { ToolbarItemGroup(placement: .keyboard) { Spacer(); Button("Done editing") { focused = false }.accessibilityIdentifier("placeKeyboardDone") } }
        .onChange(of: capture.result) { _, value in
            guard let value, let point = value.point else { return }
            latitude = String(point.latitude); longitude = String(point.longitude); deviceValue = value
        }
        .onAppear { capture.sceneChanged(phase) }
        .onChange(of: phase) { _, value in capture.sceneChanged(value) }
        .onDisappear { capture.cancel() }
        .sheet(isPresented: $showPin) {
            LocationPinPicker(initial: parsedPoint) { point in
                latitude = String(point.latitude); longitude = String(point.longitude); deviceValue = nil; showPin = false
            }.modifier(JournalPrivacyCover())
        }
    }
    private var parsedPoint: JournalPoint? {
        guard let lat = Double(latitude.trimmingCharacters(in: .whitespacesAndNewlines)), let lon = Double(longitude.trimmingCharacters(in: .whitespacesAndNewlines)), lat.isFinite, lon.isFinite, (-90...90).contains(lat), (-180...180).contains(lon) else { return nil }
        return JournalPoint(latitude: lat, longitude: lon).rounded
    }
    private func save() {
        capture.cancel()
        let name = label.trimmingCharacters(in: .whitespacesAndNewlines)
        let hasCoordinates = !latitude.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || !longitude.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        do {
            guard !hasCoordinates || parsedPoint != nil else { throw JournalLibrary.Failure.invalidData }
            var value = EntryLocation(label: name)
            if let point = parsedPoint {
                value.point = point
                if let deviceValue, deviceValue.point == point { value.source = .device; value.capturedAt = deviceValue.capturedAt; value.accuracy = deviceValue.accuracy }
                else { value.source = .manual; value.capturedAt = Date() }
            }
            try value.validate(); entry.location = value; dismiss()
        } catch { problem = "Add a label or valid latitude/longitude pair. Latitude must be −90…90; longitude −180…180. Labels can contain up to 512 UTF-8 bytes." }
    }
}

struct MapConsentView: View {
    @Environment(AppPreferences.self) private var preferences
    @Environment(\.journalPalette) private var palette
    @State private var consent = false
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Apple map service").font(.headline)
            Text("Loading maps connects to Apple. Viewing a saved area may disclose that area to the map service. Journal text and labels are not used for searches. A local places list works with maps off.").font(.footnote).foregroundStyle(palette.secondary.color).fixedSize(horizontal: false, vertical: true)
            Button(preferences.allowMaps ? "Turn maps off" : "Enable Apple maps") {
                if preferences.allowMaps { preferences.allowMaps = false } else { consent = true }
            }.frame(minHeight: 44).accessibilityIdentifier("allowMaps")
        }
        .confirmationDialog("Load maps from Apple?", isPresented: $consent, titleVisibility: .visible) {
            Button("Enable Apple maps") { preferences.allowMaps = true }.accessibilityIdentifier("confirmMaps")
        } message: { Text("Apple supplies the map. The areas you view may be sent to its service. You can turn maps off in Settings.") }
    }
}
struct PlaceGroup: Identifiable {
    let id: String
    let location: EntryLocation
    let entries: [AnalyticsEntry]
    static func key(_ value: EntryLocation) -> String { value.point?.label ?? "label:" + value.label }
    static func groups(_ entries: [AnalyticsEntry]) -> [Self] {
        let located = entries.filter { $0.location != nil }
        return Dictionary(grouping: located, by: { key($0.location!) }).map { key, values in
            Self(id: key, location: values[0].location!, entries: values)
        }.sorted { $0.id < $1.id }
    }
}
struct MemoryPlacesView: View {
    let period: JournalPeriod
    @Environment(AppPreferences.self) private var preferences
    @Environment(\.journalPalette) private var palette
    var body: some View {
        JournalProjectionView(period: { _ in period }, includeFuture: true) { report in
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    MapConsentView()
                    let groups = PlaceGroup.groups(report.selected)
                    if preferences.allowMaps, groups.contains(where: { $0.location.point != nil }) {
                        JournalPlacesMap(groups: groups).frame(height: 280).accessibilityIdentifier("savedPlacesMap").accessibilityLabel("Saved places map. The list below contains all entries.")
                        Text("Map tiles may be unavailable offline. Your saved places remain in the list.").font(.footnote).foregroundStyle(palette.secondary.color)
                    }
                    if groups.isEmpty { Text("No saved places in this period. Add a label or location in entry details.") }
                    ForEach(groups) { group in
                        VStack(alignment: .leading, spacing: 8) {
                            Text(group.location.title).font(.headline)
                            if let point = group.location.point { Text("Approximate: " + point.label).font(.footnote) }
                            Text("\(group.entries.count) entries")
                            NavigationLink("View entries") { AnalyticsEntryList(title: group.location.title, period: period, selection: .place(group.id), includeFuture: true) }.frame(minHeight: 44)
                        }
                    }
                }.padding(24)
            }.background(palette.background.color).navigationTitle("Places").navigationBarTitleDisplayMode(.inline)
        }
    }
}
struct JournalMapBounds: Equatable {
    let latitude: Double, longitude: Double, latitudeDelta: Double, longitudeDelta: Double
    static func fit(_ points: [JournalPoint]) -> Self {
        guard !points.isEmpty else { return Self(latitude: 0, longitude: 0, latitudeDelta: 150, longitudeDelta: 350) }
        let xs = points.map { $0.longitude < 0 ? $0.longitude + 360 : $0.longitude }.sorted()
        var largest = -1.0, start = xs[0]
        for index in xs.indices {
            let next = index + 1 < xs.count ? xs[index + 1] : xs[0] + 360
            if next - xs[index] > largest { largest = next - xs[index]; start = next.truncatingRemainder(dividingBy: 360) }
        }
        let width = 360 - largest, center = (start + width / 2).truncatingRemainder(dividingBy: 360)
        let ys = points.map(\.latitude), low = ys.min()!, high = ys.max()!
        return Self(latitude: min(85, max(-85, (low + high) / 2)), longitude: center > 180 ? center - 360 : center,
                    latitudeDelta: min(170, max(0.02, (high - low) * 1.3)), longitudeDelta: min(360, max(0.02, width * 1.3)))
    }
    var region: MKCoordinateRegion { MKCoordinateRegion(center: CLLocationCoordinate2D(latitude: latitude, longitude: longitude), span: MKCoordinateSpan(latitudeDelta: latitudeDelta, longitudeDelta: longitudeDelta)) }
}
struct JournalPlacesMap: View {
    let groups: [PlaceGroup]
    @State private var position: MapCameraPosition = .automatic
    var body: some View {
        Map(position: $position) {
            ForEach(groups.filter { $0.location.point != nil }) { group in
                let point = group.location.point!
                Marker("Saved place", coordinate: CLLocationCoordinate2D(latitude: point.latitude, longitude: point.longitude))
            }
        }
        .onAppear { position = .region(JournalMapBounds.fit(groups.compactMap { $0.location.point }).region) }
        .onChange(of: groups.map(\.id)) { _, _ in position = .region(JournalMapBounds.fit(groups.compactMap { $0.location.point }).region) }
    }
}
struct LocationPinPicker: View {
    let initial: JournalPoint?
    let save: (JournalPoint) -> Void
    @Environment(AppPreferences.self) private var preferences
    @Environment(\.dismiss) private var dismiss
    @Environment(\.journalPalette) private var palette
    @State private var point: JournalPoint?
    @State private var position: MapCameraPosition = .automatic
    var body: some View {
        NavigationStack {
            VStack(spacing: 16) {
                if preferences.allowMaps {
                    MapReader { proxy in
                        Map(position: $position) {
                            if let point { Marker("Selected place", coordinate: CLLocationCoordinate2D(latitude: point.latitude, longitude: point.longitude)) }
                        }.onTapGesture(coordinateSpace: .local) { location in
                            if let value = proxy.convert(location, from: .local) { point = JournalPoint(latitude: value.latitude, longitude: value.longitude).rounded }
                        }
                    }
                } else { Text("Maps are off. Use a label or manual coordinates instead.") }
                Text(point?.label ?? "Tap the map to choose a place.").padding()
            }.navigationTitle("Choose a place").navigationBarTitleDisplayMode(.inline)
                .safeAreaInset(edge: .bottom) {
                    HStack {
                        Button("Cancel") { dismiss() }.buttonStyle(JournalActionButtonStyle(palette: palette, prominent: false))
                        Button("Use place") { if let point { save(point) } }.disabled(point == nil || !preferences.allowMaps).buttonStyle(JournalActionButtonStyle(palette: palette, prominent: true))
                    }.padding(16).background(palette.surface.color)
                }
        }.onAppear { point = initial; position = .region(JournalMapBounds.fit(initial.map { [$0] } ?? []).region) }
    }
}
