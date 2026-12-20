import Foundation
import CoreLocation

struct PrayerTime: Identifiable {
    let id: String
    let name: String
    let date: Date
}

final class LocationManager: NSObject, ObservableObject, CLLocationManagerDelegate {
    @Published var location: CLLocation?
    @Published var heading: Double = 0
    @Published var denied = false
    private let manager = CLLocationManager()

    override init() {
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyKilometer
        if let lat = UserDefaults.standard.object(forKey: "lat") as? Double,
           let lon = UserDefaults.standard.object(forKey: "lon") as? Double {
            location = CLLocation(latitude: lat, longitude: lon)
        }
    }

    func request() {
        manager.requestWhenInUseAuthorization()
        manager.requestLocation()
        manager.headingFilter = 1
        manager.startUpdatingHeading()
    }

    func locationManager(_ m: CLLocationManager, didUpdateLocations locs: [CLLocation]) {
        guard let loc = locs.last else { return }
        location = loc
        UserDefaults.standard.set(loc.coordinate.latitude, forKey: "lat")
        UserDefaults.standard.set(loc.coordinate.longitude, forKey: "lon")
    }

    func locationManager(_ m: CLLocationManager, didUpdateHeading h: CLHeading) {
        heading = h.trueHeading >= 0 ? h.trueHeading : h.magneticHeading
    }

    func locationManager(_ m: CLLocationManager, didFailWithError error: Error) {}

    func locationManagerDidChangeAuthorization(_ m: CLLocationManager) {
        denied = (m.authorizationStatus == .denied || m.authorizationStatus == .restricted)
        if m.authorizationStatus == .authorizedWhenInUse || m.authorizationStatus == .authorizedAlways {
            m.requestLocation()
            m.startUpdatingHeading()
        }
    }
}

// حساب أم القرى: الفجر 18.5°، العشاء بعد المغرب بـ 90 دقيقة
enum PrayerCalculator {
    static func times(for date: Date, lat: Double, lon: Double) -> [PrayerTime] {
        let cal = Calendar.current
        let tz = Double(TimeZone.current.secondsFromGMT(for: date)) / 3600.0
        let start = cal.startOfDay(for: date)
        let jd = julianDay(start) - lon / (15 * 24)

        func sunTime(angle: Double, direction: Double) -> Double {
            let decl = sunDeclination(jd)
            let noon = 12 + tz - lon / 15 - equationOfTime(jd) / 60
            let cosH = (-sin(rad(angle)) - sin(rad(lat)) * sin(rad(decl))) / (cos(rad(lat)) * cos(rad(decl)))
            let h = deg(acos(max(-1, min(1, cosH)))) / 15
            return noon + direction * h
        }
        let noon = 12 + tz - lon / 15 - equationOfTime(jd) / 60
        let decl = sunDeclination(jd)
        let asrAlt = deg(atan(1.0 / (1.0 + tan(rad(abs(lat - decl))))))
        func altTime(_ alt: Double, _ direction: Double) -> Double {
            let cosH = (sin(rad(alt)) - sin(rad(lat)) * sin(rad(decl))) / (cos(rad(lat)) * cos(rad(decl)))
            return noon + direction * deg(acos(max(-1, min(1, cosH)))) / 15
        }
        let fajr = sunTime(angle: 18.5, direction: -1)
        let sunrise = sunTime(angle: 0.833, direction: -1)
        let maghrib = sunTime(angle: 0.833, direction: 1)
        let isha = maghrib + 1.5
        let asr = altTime(asrAlt, 1)
        let raw: [(String, String, Double)] = [
            ("fajr", "الفجر", fajr), ("sunrise", "الشروق", sunrise), ("dhuhr", "الظهر", noon),
            ("asr", "العصر", asr), ("maghrib", "المغرب", maghrib), ("isha", "العشاء", isha)
        ]
        return raw.map { PrayerTime(id: $0.0, name: $0.1, date: start.addingTimeInterval($0.2 * 3600)) }
    }

    static func qibla(lat: Double, lon: Double) -> Double {
        let kaabaLat = 21.4225, kaabaLon = 39.8262
        let dLon = rad(kaabaLon - lon)
        let y = sin(dLon)
        let x = cos(rad(lat)) * tan(rad(kaabaLat)) - sin(rad(lat)) * cos(dLon)
        var bearing = deg(atan2(y, x))
        if bearing < 0 { bearing += 360 }
        return bearing
    }

    private static func rad(_ d: Double) -> Double { d * .pi / 180 }
    private static func deg(_ r: Double) -> Double { r * 180 / .pi }

    private static func julianDay(_ date: Date) -> Double {
        date.timeIntervalSince1970 / 86400 + 2440587.5
    }

    private static func sunDeclination(_ jd: Double) -> Double {
        let d = jd - 2451545.0
        let g = rad(357.529 + 0.98560028 * d)
        let q = 280.459 + 0.98564736 * d
        let l = rad(q + 1.915 * sin(g) + 0.020 * sin(2 * g))
        let e = rad(23.439 - 0.00000036 * d)
        return deg(asin(sin(e) * sin(l)))
    }

    private static func equationOfTime(_ jd: Double) -> Double {
        let d = jd - 2451545.0
        let g = rad(357.529 + 0.98560028 * d)
        let q = 280.459 + 0.98564736 * d
        let l = rad(q + 1.915 * sin(g) + 0.020 * sin(2 * g))
        let e = rad(23.439 - 0.00000036 * d)
        var ra = deg(atan2(cos(e) * sin(l), cos(l))) / 15
        if ra < 0 { ra += 24 }
        var eqt = q / 15 - ra
        while eqt > 12 { eqt -= 24 }
        while eqt < -12 { eqt += 24 }
        return eqt * 60
    }
}
