import Foundation
import CoreLocation
import MapKit
import AVFoundation

enum SheetMode: Equatable {
    case home
    case completions
    case results
    case place
    case directions
    case navigating
    case favorites
    case settings
}

@MainActor
final class AppState: NSObject, ObservableObject {
    // MARK: إعدادات محفوظة
    @Published var engine: MapEngine {
        didSet { defaults.set(engine.rawValue, forKey: "engine") }
    }
    @Published var appleStyle: AppleStyle {
        didSet { defaults.set(appleStyle.rawValue, forKey: "appleStyle") }
    }
    @Published var openStyle: OpenStyle {
        didSet { defaults.set(openStyle.rawValue, forKey: "openStyle") }
    }
    @Published var unit: DistanceUnit {
        didSet { defaults.set(unit.rawValue, forKey: "unit") }
    }
    @Published var showTraffic: Bool {
        didSet { defaults.set(showTraffic, forKey: "traffic") }
    }
    @Published var voiceGuidance: Bool {
        didSet { defaults.set(voiceGuidance, forKey: "voice") }
    }

    // MARK: حالة الخريطة
    @Published var visibleRegion = MKCoordinateRegion(
        center: CLLocationCoordinate2D(latitude: 24.7136, longitude: 46.6753),
        span: MKCoordinateSpan(latitudeDelta: 0.12, longitudeDelta: 0.12))
    @Published var cameraTarget: (center: CLLocationCoordinate2D, span: MKCoordinateSpan)?
    @Published var cameraVersion = 0
    @Published var heading: CLLocationDirection = 0
    @Published var followUser = false
    @Published var followHeading = false
    @Published var userLocation: CLLocation?
    @Published var locationDenied = false

    // MARK: بحث وأماكن
    @Published var sheetMode: SheetMode = .home
    @Published var searchText = ""
    @Published var completions: [MKLocalSearchCompletion] = []
    @Published var results: [Place] = []
    @Published var resultsTitle = ""
    @Published var selectedPlace: Place?
    @Published var isSearching = false
    @Published var errorMessage: String?

    // MARK: اتجاهات وتنقّل
    @Published var transport: TransportMode = .car
    @Published var routes: [MKRoute] = []
    @Published var selectedRouteIndex = 0
    @Published var isRouting = false
    @Published var currentStepIndex = 0
    @Published var remainingDistance: CLLocationDistance = 0
    @Published var remainingTime: TimeInterval = 0

    // MARK: مكتبة محلية
    @Published var favorites: [SavedPlace] = [] { didSet { save(favorites, key: "favorites") } }
    @Published var recents: [Place] = [] { didSet { save(recents, key: "recents") } }
    @Published var lists: [String] = ["المفضلة"] { didSet { defaults.set(lists, forKey: "lists") } }

    private let defaults = UserDefaults.standard
    private let locationManager = CLLocationManager()
    private let completer = MKLocalSearchCompleter()
    private let geocoder = CLGeocoder()
    private let synthesizer = AVSpeechSynthesizer()
    private var didCenterOnUser = false

    var selectedRoute: MKRoute? {
        routes.indices.contains(selectedRouteIndex) ? routes[selectedRouteIndex] : nil
    }
    var routeCoordinates: [CLLocationCoordinate2D] {
        guard let route = selectedRoute else { return [] }
        let polyline = route.polyline
        var coords = [CLLocationCoordinate2D](
            repeating: CLLocationCoordinate2D(), count: polyline.pointCount)
        polyline.getCoordinates(&coords, range: NSRange(location: 0, length: polyline.pointCount))
        return coords
    }
    var mapAnnotations: [Place] {
        var places = results
        if let selectedPlace, !places.contains(where: { $0.id == selectedPlace.id }) {
            places.append(selectedPlace)
        }
        return places
    }

    override init() {
        engine = MapEngine(rawValue: defaults.string(forKey: "engine") ?? "") ?? .apple
        appleStyle = AppleStyle(rawValue: defaults.string(forKey: "appleStyle") ?? "") ?? .standard
        openStyle = OpenStyle(rawValue: defaults.string(forKey: "openStyle") ?? "") ?? .liberty
        unit = DistanceUnit(rawValue: defaults.string(forKey: "unit") ?? "") ?? .metric
        showTraffic = defaults.object(forKey: "traffic") as? Bool ?? true
        voiceGuidance = defaults.object(forKey: "voice") as? Bool ?? true
        super.init()
        favorites = load(key: "favorites") ?? []
        recents = load(key: "recents") ?? []
        if let savedLists = defaults.stringArray(forKey: "lists"), !savedLists.isEmpty {
            lists = savedLists
        }
        locationManager.delegate = self
        locationManager.desiredAccuracy = kCLLocationAccuracyBest
        completer.delegate = self
        completer.resultTypes = [.address, .pointOfInterest]
        completer.region = visibleRegion
    }

    // MARK: موقع

    func requestLocation() {
        switch locationManager.authorizationStatus {
        case .notDetermined:
            locationManager.requestWhenInUseAuthorization()
        case .denied, .restricted:
            locationDenied = true
        default:
            locationManager.startUpdatingLocation()
            locationManager.startUpdatingHeading()
        }
    }

    func centerOnUser(heading: Bool = false) {
        requestLocation()
        followUser = true
        followHeading = heading
        if let userLocation {
            moveCamera(to: userLocation.coordinate,
                       span: MKCoordinateSpan(latitudeDelta: 0.01, longitudeDelta: 0.01))
        }
    }

    func moveCamera(to center: CLLocationCoordinate2D, span: MKCoordinateSpan) {
        cameraTarget = (center, span)
        cameraVersion += 1
    }

    func fit(coordinates: [CLLocationCoordinate2D], padding: Double = 1.35) {
        guard !coordinates.isEmpty else { return }
        let lats = coordinates.map(\.latitude)
        let lons = coordinates.map(\.longitude)
        let center = CLLocationCoordinate2D(
            latitude: (lats.min()! + lats.max()!) / 2,
            longitude: (lons.min()! + lons.max()!) / 2)
        let span = MKCoordinateSpan(
            latitudeDelta: max(0.004, (lats.max()! - lats.min()!) * padding),
            longitudeDelta: max(0.004, (lons.max()! - lons.min()!) * padding))
        moveCamera(to: center, span: span)
    }

    func regionChanged(_ region: MKCoordinateRegion, heading: CLLocationDirection) {
        visibleRegion = region
        self.heading = heading
        completer.region = region
    }

    // MARK: بحث

    func updateSearchText(_ text: String) {
        searchText = text
        let trimmed = text.trimmingCharacters(in: .whitespaces)
        if trimmed.isEmpty {
            completions = []
            if sheetMode == .completions { sheetMode = .home }
        } else {
            completer.queryFragment = trimmed
            if sheetMode == .home || sheetMode == .results { sheetMode = .completions }
        }
    }

    func search(query: String) async {
        let trimmed = query.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else { return }
        let request = MKLocalSearch.Request()
        request.naturalLanguageQuery = trimmed
        request.region = visibleRegion
        request.resultTypes = [.address, .pointOfInterest]
        await performSearch(request, title: "نتائج «\(trimmed)»")
    }

    func search(category: QuickCategory) async {
        let request = MKLocalSearch.Request()
        request.naturalLanguageQuery = category.query
        request.region = visibleRegion
        request.resultTypes = [.pointOfInterest]
        request.pointOfInterestFilter = MKPointOfInterestFilter(including: [category.poi])
        await performSearch(request, title: category.title + " بالقرب من هنا")
    }

    func select(completion: MKLocalSearchCompletion) async {
        let request = MKLocalSearch.Request(completion: completion)
        await performSearch(request, title: completion.title, openFirst: true)
    }

    private func performSearch(_ request: MKLocalSearch.Request, title: String,
                               openFirst: Bool = false) async {
        isSearching = true
        errorMessage = nil
        defer { isSearching = false }
        do {
            let response = try await MKLocalSearch(request: request).start()
            var places = response.mapItems.map(Place.init(mapItem:))
            if let userLocation {
                places.sort {
                    $0.location.distance(from: userLocation) < $1.location.distance(from: userLocation)
                }
            }
            results = places
            resultsTitle = title
            if places.isEmpty {
                errorMessage = "ما لقينا نتائج هنا. جرّب كلمة ثانية أو حرّك الخريطة."
                sheetMode = .results
            } else if openFirst, let first = places.first {
                select(place: first)
            } else {
                sheetMode = .results
                fit(coordinates: places.map(\.coordinate))
            }
        } catch {
            errorMessage = "تعذّر البحث الآن. تأكد من الاتصال وجرّب مرة ثانية."
            sheetMode = .results
        }
    }

    func select(place: Place) {
        selectedPlace = place
        sheetMode = .place
        followUser = false
        moveCamera(to: place.coordinate,
                   span: MKCoordinateSpan(latitudeDelta: 0.012, longitudeDelta: 0.012))
        recents.removeAll { $0.id == place.id }
        recents.insert(place, at: 0)
        recents = Array(recents.prefix(20))
    }

    func dropPin(at coordinate: CLLocationCoordinate2D) async {
        var place = Place(name: "دبوس", address: "", coordinate: coordinate)
        if let placemarks = try? await geocoder.reverseGeocodeLocation(
            CLLocation(latitude: coordinate.latitude, longitude: coordinate.longitude)),
           let placemark = placemarks.first {
            let name = placemark.name ?? placemark.thoroughfare ?? "دبوس"
            let parts = [placemark.thoroughfare, placemark.locality,
                         placemark.administrativeArea, placemark.country]
                .compactMap { $0 }
            place = Place(name: name, address: parts.joined(separator: "، "),
                          coordinate: coordinate)
        }
        results = []
        select(place: place)
    }

    // MARK: اتجاهات

    func directions(to place: Place) async {
        isRouting = true
        errorMessage = nil
        sheetMode = .directions
        defer { isRouting = false }
        let request = MKDirections.Request()
        request.source = MKMapItem.forCurrentLocation()
        request.destination = MKMapItem(placemark: MKPlacemark(coordinate: place.coordinate))
        request.transportType = transport.mkType
        request.requestsAlternateRoutes = true
        do {
            let response = try await MKDirections(request: request).calculate()
            routes = response.routes.sorted { $0.expectedTravelTime < $1.expectedTravelTime }
            selectedRouteIndex = 0
            if routes.isEmpty {
                errorMessage = "ما لقينا مسارًا لهذا المكان بوسيلة النقل المختارة."
            } else {
                fit(coordinates: routeCoordinates)
            }
        } catch {
            routes = []
            errorMessage = "تعذّر حساب الاتجاهات. تأكد إن الموقع مفعّل وجرّب وسيلة نقل ثانية."
        }
    }

    func startNavigation() {
        guard let route = selectedRoute else { return }
        currentStepIndex = 0
        remainingDistance = route.distance
        remainingTime = route.expectedTravelTime
        sheetMode = .navigating
        followUser = true
        followHeading = true
        requestLocation()
        if let userLocation {
            moveCamera(to: userLocation.coordinate,
                       span: MKCoordinateSpan(latitudeDelta: 0.006, longitudeDelta: 0.006))
        }
        speak(currentInstruction)
    }

    func endNavigation() {
        sheetMode = .directions
        followHeading = false
        synthesizer.stopSpeaking(at: .immediate)
    }

    var currentInstruction: String {
        guard let route = selectedRoute else { return "" }
        let steps = route.steps.filter { !$0.instructions.isEmpty }
        guard steps.indices.contains(currentStepIndex) else { return "وصلت إلى وجهتك" }
        return steps[currentStepIndex].instructions
    }

    var nextInstruction: String? {
        guard let route = selectedRoute else { return nil }
        let steps = route.steps.filter { !$0.instructions.isEmpty }
        let next = currentStepIndex + 1
        return steps.indices.contains(next) ? steps[next].instructions : nil
    }

    private func updateNavigation(with location: CLLocation) {
        guard sheetMode == .navigating, let route = selectedRoute else { return }
        let steps = route.steps.filter { !$0.instructions.isEmpty }
        guard steps.indices.contains(currentStepIndex) else { return }
        // نهاية الخطوة الحالية = آخر نقطة في خطها
        let step = steps[currentStepIndex]
        let polyline = step.polyline
        if polyline.pointCount > 0 {
            var coords = [CLLocationCoordinate2D](
                repeating: CLLocationCoordinate2D(), count: polyline.pointCount)
            polyline.getCoordinates(&coords, range: NSRange(location: 0, length: polyline.pointCount))
            if let end = coords.last {
                let endLocation = CLLocation(latitude: end.latitude, longitude: end.longitude)
                if location.distance(from: endLocation) < 45 {
                    currentStepIndex += 1
                    speak(currentInstruction)
                }
            }
        }
        let remainingSteps = steps.dropFirst(currentStepIndex)
        remainingDistance = remainingSteps.reduce(0) { $0 + $1.distance }
        if route.distance > 0 {
            remainingTime = route.expectedTravelTime * (remainingDistance / route.distance)
        }
        if let destination = selectedPlace,
           location.distance(from: destination.location) < 40 {
            speak("وصلت إلى وجهتك")
            endNavigation()
            sheetMode = .place
        }
    }

    private func speak(_ text: String) {
        guard voiceGuidance, !text.isEmpty else { return }
        let utterance = AVSpeechUtterance(string: text)
        utterance.voice = AVSpeechSynthesisVoice(language: "ar-SA")
            ?? AVSpeechSynthesisVoice(language: "ar")
        utterance.rate = AVSpeechUtteranceDefaultSpeechRate
        synthesizer.speak(utterance)
    }

    // MARK: مكتبة

    func isFavorite(_ place: Place) -> Bool {
        favorites.contains { $0.place.id == place.id }
    }

    func toggleFavorite(_ place: Place, list: String = "المفضلة") {
        if let index = favorites.firstIndex(where: { $0.place.id == place.id && $0.listName == list }) {
            favorites.remove(at: index)
        } else {
            if !lists.contains(list) { lists.append(list) }
            favorites.insert(SavedPlace(place: place, listName: list, savedAt: Date()), at: 0)
        }
    }

    func addList(_ name: String) {
        let trimmed = name.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty, !lists.contains(trimmed) else { return }
        lists.append(trimmed)
    }

    func distanceText(to place: Place) -> String? {
        guard let userLocation else { return nil }
        return Format.distance(place.location.distance(from: userLocation), unit: unit)
    }

    // MARK: تخزين

    private func save<T: Encodable>(_ value: T, key: String) {
        if let data = try? JSONEncoder().encode(value) {
            defaults.set(data, forKey: key)
        }
    }

    private func load<T: Decodable>(key: String) -> T? {
        guard let data = defaults.data(forKey: key) else { return nil }
        return try? JSONDecoder().decode(T.self, from: data)
    }
}

// MARK: - CLLocationManagerDelegate

extension AppState: CLLocationManagerDelegate {
    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        let status = manager.authorizationStatus
        Task { @MainActor in
            switch status {
            case .authorizedWhenInUse, .authorizedAlways:
                locationDenied = false
                locationManager.startUpdatingLocation()
                locationManager.startUpdatingHeading()
            case .denied, .restricted:
                locationDenied = true
            default:
                break
            }
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager,
                                     didUpdateLocations locations: [CLLocation]) {
        guard let location = locations.last else { return }
        Task { @MainActor in
            userLocation = location
            if !didCenterOnUser {
                didCenterOnUser = true
                moveCamera(to: location.coordinate,
                           span: MKCoordinateSpan(latitudeDelta: 0.05, longitudeDelta: 0.05))
            }
            updateNavigation(with: location)
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager,
                                     didUpdateHeading newHeading: CLHeading) {
        let value = newHeading.trueHeading >= 0 ? newHeading.trueHeading : newHeading.magneticHeading
        Task { @MainActor in
            if followHeading { heading = value }
        }
    }
}

// MARK: - MKLocalSearchCompleterDelegate

extension AppState: MKLocalSearchCompleterDelegate {
    nonisolated func completerDidUpdateResults(_ completer: MKLocalSearchCompleter) {
        let found = completer.results
        Task { @MainActor in completions = found }
    }

    nonisolated func completer(_ completer: MKLocalSearchCompleter,
                               didFailWithError error: Error) {
        Task { @MainActor in completions = [] }
    }
}
