import SwiftUI
import MapKit

final class PlaceAnnotation: MKPointAnnotation {
    var placeID: String = ""
    var iconName: String = "mappin"
}

struct AppleMapView: UIViewRepresentable {
    @EnvironmentObject var state: AppState

    func makeCoordinator() -> Coordinator { Coordinator(state: state) }

    func makeUIView(context: Context) -> MKMapView {
        let map = MKMapView()
        map.delegate = context.coordinator
        map.showsUserLocation = true
        map.showsCompass = true
        map.showsScale = true
        map.showsBuildings = true
        map.isPitchEnabled = true
        map.isRotateEnabled = true
        map.pointOfInterestFilter = .includingAll
        map.setRegion(state.visibleRegion, animated: false)
        let longPress = UILongPressGestureRecognizer(
            target: context.coordinator,
            action: #selector(Coordinator.handleLongPress(_:)))
        longPress.minimumPressDuration = 0.55
        map.addGestureRecognizer(longPress)
        context.coordinator.mapView = map
        return map
    }

    func updateUIView(_ map: MKMapView, context: Context) {
        let coordinator = context.coordinator
        map.mapType = state.appleStyle.mapType
        map.showsTraffic = state.showTraffic && state.appleStyle == .standard

        if coordinator.lastCameraVersion != state.cameraVersion,
           let target = state.cameraTarget {
            coordinator.lastCameraVersion = state.cameraVersion
            let region = MKCoordinateRegion(center: target.center, span: target.span)
            map.setRegion(region, animated: true)
        }

        let desiredMode: MKUserTrackingMode = state.followUser
            ? (state.followHeading ? .followWithHeading : .follow)
            : .none
        if map.userTrackingMode != desiredMode {
            map.setUserTrackingMode(desiredMode, animated: true)
        }

        coordinator.syncAnnotations(on: map, places: state.mapAnnotations,
                                    selectedID: state.selectedPlace?.id)
        coordinator.syncRoute(on: map, coordinates: state.routeCoordinates)
    }

    final class Coordinator: NSObject, MKMapViewDelegate {
        let state: AppState
        weak var mapView: MKMapView?
        var lastCameraVersion = 0
        private var routeOverlay: MKPolyline?
        private var routeSignature = ""

        init(state: AppState) { self.state = state }

        @objc func handleLongPress(_ gesture: UILongPressGestureRecognizer) {
            guard gesture.state == .began, let map = mapView else { return }
            let coordinate = map.convert(gesture.location(in: map), toCoordinateFrom: map)
            Task { @MainActor in await state.dropPin(at: coordinate) }
        }

        func syncAnnotations(on map: MKMapView, places: [Place], selectedID: String?) {
            let existing = map.annotations.compactMap { $0 as? PlaceAnnotation }
            let existingIDs = Set(existing.map(\.placeID))
            let wantedIDs = Set(places.map(\.id))
            let stale = existing.filter { !wantedIDs.contains($0.placeID) }
            if !stale.isEmpty { map.removeAnnotations(stale) }
            for place in places where !existingIDs.contains(place.id) {
                let annotation = PlaceAnnotation()
                annotation.placeID = place.id
                annotation.iconName = place.categoryIcon
                annotation.coordinate = place.coordinate
                annotation.title = place.name
                annotation.subtitle = place.address
                map.addAnnotation(annotation)
            }
            if let selectedID,
               let annotation = map.annotations
                   .compactMap({ $0 as? PlaceAnnotation })
                   .first(where: { $0.placeID == selectedID }),
               !(map.selectedAnnotations.contains { ($0 as? PlaceAnnotation)?.placeID == selectedID }) {
                map.selectAnnotation(annotation, animated: true)
            }
        }

        func syncRoute(on map: MKMapView, coordinates: [CLLocationCoordinate2D]) {
            let signature = coordinates.isEmpty
                ? ""
                : "\(coordinates.count)|\(coordinates.first!.latitude)|\(coordinates.last!.latitude)"
            guard signature != routeSignature else { return }
            routeSignature = signature
            if let routeOverlay { map.removeOverlay(routeOverlay) }
            routeOverlay = nil
            guard coordinates.count > 1 else { return }
            let polyline = MKPolyline(coordinates: coordinates, count: coordinates.count)
            routeOverlay = polyline
            map.addOverlay(polyline, level: .aboveRoads)
        }

        // MARK: MKMapViewDelegate

        func mapView(_ mapView: MKMapView, viewFor annotation: MKAnnotation) -> MKAnnotationView? {
            guard let placeAnnotation = annotation as? PlaceAnnotation else { return nil }
            let identifier = "place"
            let view = (mapView.dequeueReusableAnnotationView(withIdentifier: identifier)
                as? MKMarkerAnnotationView)
                ?? MKMarkerAnnotationView(annotation: placeAnnotation, reuseIdentifier: identifier)
            view.annotation = placeAnnotation
            view.canShowCallout = false
            view.markerTintColor = .systemTeal
            view.glyphImage = UIImage(systemName: placeAnnotation.iconName)
            view.displayPriority = .required
            return view
        }

        func mapView(_ mapView: MKMapView, rendererFor overlay: MKOverlay) -> MKOverlayRenderer {
            guard let polyline = overlay as? MKPolyline else {
                return MKOverlayRenderer(overlay: overlay)
            }
            let renderer = MKPolylineRenderer(polyline: polyline)
            renderer.strokeColor = .systemBlue
            renderer.lineWidth = 6
            renderer.lineCap = .round
            renderer.lineJoin = .round
            return renderer
        }

        func mapView(_ mapView: MKMapView, didSelect view: MKAnnotationView) {
            guard let annotation = view.annotation as? PlaceAnnotation else { return }
            Task { @MainActor in
                if let place = state.mapAnnotations.first(where: { $0.id == annotation.placeID }),
                   state.selectedPlace?.id != place.id {
                    state.select(place: place)
                }
            }
        }

        func mapView(_ mapView: MKMapView, regionDidChangeAnimated animated: Bool) {
            let region = mapView.region
            let heading = mapView.camera.heading
            Task { @MainActor in
                state.regionChanged(region, heading: heading)
            }
        }

        func mapView(_ mapView: MKMapView, didChange mode: MKUserTrackingMode, animated: Bool) {
            Task { @MainActor in
                if mode == .none, state.sheetMode != .navigating {
                    state.followUser = false
                    state.followHeading = false
                }
            }
        }
    }
}
