import SwiftUI
import MapKit
import MapLibre

/// محرك الخريطة المفتوح: MapLibre Native + أنماط OpenFreeMap (بيانات OpenStreetMap)
/// بدون أي مفتاح API. الإسناد يظهر من MapLibre نفسه + شريط إسناد في الواجهة.
final class OpenPlaceAnnotation: MLNPointAnnotation {
    var placeID: String = ""
    var iconName: String = "mappin.circle.fill"
}

struct OpenMapView: UIViewRepresentable {
    @EnvironmentObject var state: AppState

    func makeCoordinator() -> Coordinator { Coordinator(state: state) }

    func makeUIView(context: Context) -> MLNMapView {
        let map = MLNMapView(frame: .zero, styleURL: state.openStyle.styleURL)
        map.delegate = context.coordinator
        map.showsUserLocation = true
        map.showsScale = true
        map.scaleBarUsesMetricSystem = state.unit == .metric
        map.pitchEnabled = true
        let region = state.visibleRegion
        map.setCenterCoordinate(region.center,
                                zoomLevel: Coordinator.zoom(for: region.span),
                                animated: false)
        let longPress = UILongPressGestureRecognizer(
            target: context.coordinator,
            action: #selector(Coordinator.handleLongPress(_:)))
        longPress.minimumPressDuration = 0.55
        map.addGestureRecognizer(longPress)
        context.coordinator.mapView = map
        context.coordinator.currentStyle = state.openStyle
        return map
    }

    func updateUIView(_ map: MLNMapView, context: Context) {
        let coordinator = context.coordinator
        if coordinator.currentStyle != state.openStyle {
            coordinator.currentStyle = state.openStyle
            map.styleURL = state.openStyle.styleURL
            // إعادة رسم الدبابيس والمسار بعد تبديل النمط
            coordinator.invalidateOverlays()
        }
        map.scaleBarUsesMetricSystem = state.unit == .metric

        if coordinator.lastCameraVersion != state.cameraVersion,
           let target = state.cameraTarget {
            coordinator.lastCameraVersion = state.cameraVersion
            map.setCenterCoordinate(target.center,
                                    zoomLevel: Coordinator.zoom(for: target.span),
                                    animated: true)
        }

        let desiredMode: MLNUserTrackingMode = state.followUser
            ? (state.followHeading ? .followWithHeading : .follow)
            : .none
        if map.userTrackingMode != desiredMode {
            map.setUserTrackingMode(desiredMode, animated: true)
        }

        coordinator.syncAnnotations(on: map, places: state.mapAnnotations)
        coordinator.syncRoute(on: map, coordinates: state.routeCoordinates)
    }

    final class Coordinator: NSObject, MLNMapViewDelegate {
        let state: AppState
        weak var mapView: MLNMapView?
        var lastCameraVersion = 0
        var currentStyle: OpenStyle = .liberty
        private var routeOverlay: MLNPolyline?
        private var routeSignature = ""
        private var annotationSignature = ""

        init(state: AppState) { self.state = state }

        static func zoom(for span: MKCoordinateSpan) -> Double {
            let delta = max(span.longitudeDelta, 0.0005)
            return min(19, max(1, log2(360.0 / delta)))
        }

        func invalidateOverlays() {
            routeSignature = "invalid"
            annotationSignature = "invalid"
            if let mapView {
                if let routeOverlay { mapView.removeOverlay(routeOverlay) }
                routeOverlay = nil
                let existing = (mapView.annotations ?? [])
                    .compactMap { $0 as? OpenPlaceAnnotation }
                if !existing.isEmpty { mapView.removeAnnotations(existing) }
            }
        }

        @objc func handleLongPress(_ gesture: UILongPressGestureRecognizer) {
            guard gesture.state == .began, let map = mapView else { return }
            let coordinate = map.convert(gesture.location(in: map), toCoordinateFrom: map)
            Task { @MainActor in await state.dropPin(at: coordinate) }
        }

        func syncAnnotations(on map: MLNMapView, places: [Place]) {
            let signature = places.map(\.id).joined(separator: ",")
            guard signature != annotationSignature else { return }
            annotationSignature = signature
            let existing = (map.annotations ?? []).compactMap { $0 as? OpenPlaceAnnotation }
            if !existing.isEmpty { map.removeAnnotations(existing) }
            let annotations = places.map { place -> OpenPlaceAnnotation in
                let annotation = OpenPlaceAnnotation()
                annotation.placeID = place.id
                annotation.iconName = place.categoryIcon
                annotation.coordinate = place.coordinate
                annotation.title = place.name
                annotation.subtitle = place.address
                return annotation
            }
            if !annotations.isEmpty { map.addAnnotations(annotations) }
        }

        func syncRoute(on map: MLNMapView, coordinates: [CLLocationCoordinate2D]) {
            let signature = coordinates.isEmpty
                ? ""
                : "\(coordinates.count)|\(coordinates.first!.latitude)|\(coordinates.last!.latitude)"
            guard signature != routeSignature else { return }
            routeSignature = signature
            if let routeOverlay { map.removeOverlay(routeOverlay) }
            routeOverlay = nil
            guard coordinates.count > 1 else { return }
            var coords = coordinates
            let polyline = MLNPolyline(coordinates: &coords, count: UInt(coords.count))
            routeOverlay = polyline
            map.addOverlay(polyline)
        }

        // MARK: MLNMapViewDelegate

        func mapView(_ mapView: MLNMapView,
                     viewFor annotation: MLNAnnotation) -> MLNAnnotationView? {
            guard let placeAnnotation = annotation as? OpenPlaceAnnotation else { return nil }
            let identifier = "place"
            var view = mapView.dequeueReusableAnnotationView(withIdentifier: identifier)
            if view == nil {
                view = MLNAnnotationView(annotation: placeAnnotation, reuseIdentifier: identifier)
                view?.frame = CGRect(x: 0, y: 0, width: 38, height: 38)
                let imageView = UIImageView(frame: CGRect(x: 2, y: 2, width: 34, height: 34))
                imageView.tag = 7
                imageView.contentMode = .scaleAspectFit
                view?.addSubview(imageView)
            }
            view?.annotation = placeAnnotation
            if let imageView = view?.viewWithTag(7) as? UIImageView {
                imageView.image = UIImage(systemName: placeAnnotation.iconName)
                imageView.tintColor = .systemTeal
            }
            return view
        }

        func mapView(_ mapView: MLNMapView,
                     strokeColorForShapeAnnotation annotation: MLNShape) -> UIColor {
            .systemBlue
        }

        func mapView(_ mapView: MLNMapView,
                     lineWidthForPolylineAnnotation annotation: MLNPolyline) -> CGFloat {
            6
        }

        func mapView(_ mapView: MLNMapView,
                     alphaForShapeAnnotation annotation: MLNShape) -> CGFloat {
            0.92
        }

        func mapView(_ mapView: MLNMapView, annotationCanShowCallout annotation: MLNAnnotation) -> Bool {
            false
        }

        func mapView(_ mapView: MLNMapView, didSelect annotation: MLNAnnotation) {
            guard let placeAnnotation = annotation as? OpenPlaceAnnotation else { return }
            Task { @MainActor in
                if let place = state.mapAnnotations.first(where: { $0.id == placeAnnotation.placeID }),
                   state.selectedPlace?.id != place.id {
                    state.select(place: place)
                }
            }
        }

        func mapView(_ mapView: MLNMapView, regionDidChangeAnimated animated: Bool) {
            let bounds = mapView.visibleCoordinateBounds
            let center = CLLocationCoordinate2D(
                latitude: (bounds.sw.latitude + bounds.ne.latitude) / 2,
                longitude: (bounds.sw.longitude + bounds.ne.longitude) / 2)
            let span = MKCoordinateSpan(
                latitudeDelta: max(0.0005, abs(bounds.ne.latitude - bounds.sw.latitude)),
                longitudeDelta: max(0.0005, abs(bounds.ne.longitude - bounds.sw.longitude)))
            let direction = mapView.direction
            Task { @MainActor in
                state.regionChanged(MKCoordinateRegion(center: center, span: span),
                                    heading: direction)
            }
        }
    }
}
