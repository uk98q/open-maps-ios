import Foundation
import CoreLocation
import MapKit

// MARK: - المحرك والأنماط

enum MapEngine: String, CaseIterable, Identifiable {
    case apple, open
    var id: String { rawValue }
    var title: String { self == .apple ? "آبل" : "مفتوحة" }
    var subtitle: String { self == .apple ? "Apple MapKit" : "OpenStreetMap" }
    var icon: String { self == .apple ? "apple.logo" : "globe" }
}

enum AppleStyle: String, CaseIterable, Identifiable {
    case standard, satellite, hybrid
    var id: String { rawValue }
    var title: String {
        switch self {
        case .standard: return "قياسي"
        case .satellite: return "قمر صناعي"
        case .hybrid: return "هجين"
        }
    }
    var icon: String {
        switch self {
        case .standard: return "map"
        case .satellite: return "globe.americas.fill"
        case .hybrid: return "square.3.layers.3d"
        }
    }
    var mapType: MKMapType {
        switch self {
        case .standard: return .standard
        case .satellite: return .satellite
        case .hybrid: return .hybrid
        }
    }
}

enum OpenStyle: String, CaseIterable, Identifiable {
    case liberty, bright, positron, dark
    var id: String { rawValue }
    var title: String {
        switch self {
        case .liberty: return "ملوّن"
        case .bright: return "مشرق"
        case .positron: return "فاتح"
        case .dark: return "داكن"
        }
    }
    var icon: String {
        switch self {
        case .liberty: return "paintpalette"
        case .bright: return "sun.max"
        case .positron: return "circle.lefthalf.filled"
        case .dark: return "moon.fill"
        }
    }
    /// أنماط OpenFreeMap العامة — بدون مفتاح وبدون تسجيل.
    var styleURL: URL {
        URL(string: "https://tiles.openfreemap.org/styles/\(rawValue)")!
    }
}

enum DistanceUnit: String, CaseIterable, Identifiable {
    case metric, imperial
    var id: String { rawValue }
    var title: String { self == .metric ? "كيلومتر" : "ميل" }
}

enum TransportMode: String, CaseIterable, Identifiable {
    case car, walk, transit
    var id: String { rawValue }
    var title: String {
        switch self {
        case .car: return "سيارة"
        case .walk: return "مشي"
        case .transit: return "مواصلات"
        }
    }
    var icon: String {
        switch self {
        case .car: return "car.fill"
        case .walk: return "figure.walk"
        case .transit: return "tram.fill"
        }
    }
    var mkType: MKDirectionsTransportType {
        switch self {
        case .car: return .automobile
        case .walk: return .walking
        case .transit: return .transit
        }
    }
}

// MARK: - المكان

struct Place: Codable, Identifiable, Hashable {
    var name: String
    var address: String
    var category: String?
    var latitude: Double
    var longitude: Double
    var phone: String?
    var urlString: String?

    var id: String { "\(name)|\(latitude)|\(longitude)" }
    var coordinate: CLLocationCoordinate2D {
        CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
    }
    var location: CLLocation { CLLocation(latitude: latitude, longitude: longitude) }

    var categoryTitle: String? {
        guard let category else { return nil }
        return PlaceCategory.title(forRawValue: category)
    }
    var categoryIcon: String {
        PlaceCategory.icon(forRawValue: category)
    }

    init(name: String, address: String, category: String? = nil,
         coordinate: CLLocationCoordinate2D, phone: String? = nil, urlString: String? = nil) {
        self.name = name
        self.address = address
        self.category = category
        self.latitude = coordinate.latitude
        self.longitude = coordinate.longitude
        self.phone = phone
        self.urlString = urlString
    }

    init(mapItem: MKMapItem) {
        let placemark = mapItem.placemark
        self.name = mapItem.name ?? placemark.name ?? "مكان"
        self.address = placemark.title ?? ""
        self.category = mapItem.pointOfInterestCategory?.rawValue
        self.latitude = placemark.coordinate.latitude
        self.longitude = placemark.coordinate.longitude
        self.phone = mapItem.phoneNumber
        self.urlString = mapItem.url?.absoluteString
    }
}

struct SavedPlace: Codable, Identifiable, Hashable {
    var place: Place
    var listName: String
    var savedAt: Date
    var id: String { place.id + "|" + listName }
}

// MARK: - تصنيفات البحث السريع

struct QuickCategory: Identifiable {
    let id: String
    let title: String
    let icon: String
    let query: String
    let poi: MKPointOfInterestCategory

    static let all: [QuickCategory] = [
        .init(id: "restaurant", title: "مطاعم", icon: "fork.knife", query: "مطعم", poi: .restaurant),
        .init(id: "cafe", title: "قهوة", icon: "cup.and.saucer.fill", query: "قهوة", poi: .cafe),
        .init(id: "gas", title: "وقود", icon: "fuelpump.fill", query: "محطة وقود", poi: .gasStation),
        .init(id: "hotel", title: "فنادق", icon: "bed.double.fill", query: "فندق", poi: .hotel),
        .init(id: "pharmacy", title: "صيدليات", icon: "cross.case.fill", query: "صيدلية", poi: .pharmacy),
        .init(id: "parking", title: "مواقف", icon: "parkingsign.circle.fill", query: "مواقف سيارات", poi: .parking),
        .init(id: "grocery", title: "بقالة", icon: "cart.fill", query: "سوبرماركت", poi: .foodMarket),
        .init(id: "hospital", title: "مستشفيات", icon: "cross.fill", query: "مستشفى", poi: .hospital),
        .init(id: "atm", title: "صراف", icon: "banknote.fill", query: "صراف آلي", poi: .atm),
        .init(id: "park", title: "حدائق", icon: "tree.fill", query: "حديقة", poi: .park),
        .init(id: "bakery", title: "مخابز", icon: "birthday.cake.fill", query: "مخبز", poi: .bakery),
        .init(id: "museum", title: "متاحف", icon: "building.columns.fill", query: "متحف", poi: .museum),
        .init(id: "airport", title: "مطارات", icon: "airplane", query: "مطار", poi: .airport),
        .init(id: "ev", title: "شحن كهربائي", icon: "bolt.car.fill", query: "محطة شحن سيارات كهربائية", poi: .evCharger),
    ]
}

enum PlaceCategory {
    static func title(forRawValue raw: String) -> String? {
        let map: [String: String] = [
            MKPointOfInterestCategory.restaurant.rawValue: "مطعم",
            MKPointOfInterestCategory.cafe.rawValue: "مقهى",
            MKPointOfInterestCategory.gasStation.rawValue: "محطة وقود",
            MKPointOfInterestCategory.hotel.rawValue: "فندق",
            MKPointOfInterestCategory.pharmacy.rawValue: "صيدلية",
            MKPointOfInterestCategory.parking.rawValue: "مواقف",
            MKPointOfInterestCategory.hospital.rawValue: "مستشفى",
            MKPointOfInterestCategory.foodMarket.rawValue: "سوبرماركت",
            MKPointOfInterestCategory.bakery.rawValue: "مخبز",
            MKPointOfInterestCategory.park.rawValue: "حديقة",
            MKPointOfInterestCategory.museum.rawValue: "متحف",
            MKPointOfInterestCategory.airport.rawValue: "مطار",
            MKPointOfInterestCategory.atm.rawValue: "صراف آلي",
            MKPointOfInterestCategory.bank.rawValue: "بنك",
            MKPointOfInterestCategory.school.rawValue: "مدرسة",
            MKPointOfInterestCategory.university.rawValue: "جامعة",
            MKPointOfInterestCategory.store.rawValue: "متجر",
            MKPointOfInterestCategory.beach.rawValue: "شاطئ",
            MKPointOfInterestCategory.theater.rawValue: "مسرح",
            MKPointOfInterestCategory.movieTheater.rawValue: "سينما",
            MKPointOfInterestCategory.nightlife.rawValue: "ترفيه ليلي",
            MKPointOfInterestCategory.fitnessCenter.rawValue: "نادي رياضي",
            MKPointOfInterestCategory.library.rawValue: "مكتبة",
            MKPointOfInterestCategory.postOffice.rawValue: "بريد",
            MKPointOfInterestCategory.police.rawValue: "شرطة",
            MKPointOfInterestCategory.fireStation.rawValue: "إطفاء",
            MKPointOfInterestCategory.evCharger.rawValue: "شحن كهربائي",
            MKPointOfInterestCategory.campground.rawValue: "تخييم",
            MKPointOfInterestCategory.marina.rawValue: "مرسى",
            MKPointOfInterestCategory.winery.rawValue: "مصنع نبيذ",
            MKPointOfInterestCategory.brewery.rawValue: "مصنع جعة",
            MKPointOfInterestCategory.distillery.rawValue: "معمل تقطير",
            MKPointOfInterestCategory.stadium.rawValue: "ملعب",
            MKPointOfInterestCategory.zoo.rawValue: "حديقة حيوان",
            MKPointOfInterestCategory.aquarium.rawValue: "أكواريوم",
            MKPointOfInterestCategory.amusementPark.rawValue: "ملاهي",
            MKPointOfInterestCategory.nationalPark.rawValue: "محمية وطنية",
            MKPointOfInterestCategory.publicTransport.rawValue: "نقل عام",
            MKPointOfInterestCategory.restroom.rawValue: "دورات مياه",
            MKPointOfInterestCategory.laundry.rawValue: "مغسلة",
            MKPointOfInterestCategory.carRental.rawValue: "تأجير سيارات",
            MKPointOfInterestCategory.conventionCenter.rawValue: "مركز مؤتمرات",
        ]
        return map[raw]
    }

    static func icon(forRawValue raw: String?) -> String {
        guard let raw else { return "mappin.circle.fill" }
        if let quick = QuickCategory.all.first(where: { $0.poi.rawValue == raw }) {
            return quick.icon
        }
        return "mappin.circle.fill"
    }
}

// MARK: - تنسيق

enum Format {
    static func distance(_ meters: CLLocationDistance, unit: DistanceUnit) -> String {
        switch unit {
        case .metric:
            if meters < 1000 { return "\(Int(meters.rounded())) م" }
            return String(format: "%.1f كم", meters / 1000)
        case .imperial:
            let feet = meters * 3.28084
            if feet < 5280 { return "\(Int(feet.rounded())) قدم" }
            return String(format: "%.1f ميل", meters / 1609.344)
        }
    }

    static func duration(_ seconds: TimeInterval) -> String {
        let minutes = Int((seconds / 60).rounded())
        if minutes < 1 { return "أقل من دقيقة" }
        if minutes < 60 { return "\(minutes) دقيقة" }
        let hours = minutes / 60
        let rest = minutes % 60
        return rest == 0 ? "\(hours) ساعة" : "\(hours) ساعة و\(rest) دقيقة"
    }

    static func arrivalTime(after seconds: TimeInterval) -> String {
        let date = Date().addingTimeInterval(seconds)
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "ar_SA")
        formatter.timeStyle = .short
        return formatter.string(from: date)
    }
}
