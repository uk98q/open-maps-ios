import SwiftUI
import MapKit
import UIKit

// MARK: - مكونات مشتركة

struct PlaceRow: View {
    @EnvironmentObject var state: AppState
    let place: Place

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: place.categoryIcon)
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 42, height: 42)
                .background(Color.teal.gradient, in: RoundedRectangle(cornerRadius: 12))
            VStack(alignment: .leading, spacing: 2) {
                Text(place.name).font(.body.weight(.semibold)).lineLimit(1)
                if !place.address.isEmpty {
                    Text(place.address)
                        .font(.caption).foregroundStyle(.secondary).lineLimit(1)
                }
            }
            Spacer()
            if let distance = state.distanceText(to: place) {
                Text(distance).font(.caption.weight(.semibold)).foregroundStyle(Color.teal)
            }
        }
        .contentShape(Rectangle())
    }
}

struct SheetHeader: View {
    let title: String
    var subtitle: String?
    var onClose: (() -> Void)?

    var body: some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.title3.weight(.bold))
                if let subtitle, !subtitle.isEmpty {
                    Text(subtitle).font(.subheadline).foregroundStyle(.secondary)
                }
            }
            Spacer()
            if let onClose {
                Button(action: onClose) {
                    Image(systemName: "xmark.circle.fill")
                        .font(.title3).foregroundStyle(.secondary)
                }
            }
        }
    }
}

// MARK: - الرئيسية

struct HomeSheet: View {
    @EnvironmentObject var state: AppState

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                HStack(spacing: 10) {
                    shortcut(icon: "star.fill", title: "المفضلة", color: .orange) {
                        state.sheetMode = .favorites
                    }
                    shortcut(icon: "clock.arrow.circlepath", title: "الأخيرة", color: .blue) {
                        state.results = state.recents
                        state.resultsTitle = "الأماكن الأخيرة"
                        state.sheetMode = .results
                    }
                    shortcut(icon: "gearshape.fill", title: "الإعدادات", color: .gray) {
                        state.sheetMode = .settings
                    }
                }

                if state.locationDenied {
                    Label("إذن الموقع غير مفعّل. فعّله من إعدادات الآيفون عشان تشوف مكانك والاتجاهات.",
                          systemImage: "location.slash.fill")
                        .font(.footnote).foregroundStyle(.orange)
                }

                if !state.favorites.isEmpty {
                    Text("المفضلة").font(.headline)
                    ForEach(state.favorites.prefix(4)) { saved in
                        Button { state.select(place: saved.place) } label: {
                            PlaceRow(place: saved.place)
                        }
                        .buttonStyle(.plain)
                    }
                }

                if !state.recents.isEmpty {
                    Text("الأخيرة").font(.headline)
                    ForEach(state.recents.prefix(5)) { place in
                        Button { state.select(place: place) } label: {
                            PlaceRow(place: place)
                        }
                        .buttonStyle(.plain)
                    }
                }

                Text("اضغط مطوّلًا على أي نقطة في الخريطة لوضع دبوس ومعرفة عنوانها.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
            .padding(.horizontal, 18)
            .padding(.top, 14)
            .padding(.bottom, 30)
        }
    }

    private func shortcut(icon: String, title: String, color: Color,
                          action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 7) {
                Image(systemName: icon)
                    .font(.system(size: 19, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: 48, height: 48)
                    .background(color.gradient, in: Circle())
                Text(title).font(.caption.weight(.semibold)).foregroundStyle(.primary)
            }
            .frame(maxWidth: .infinity)
        }
        .buttonStyle(.plain)
    }
}

// MARK: - إكمال تلقائي

struct CompletionsSheet: View {
    @EnvironmentObject var state: AppState

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 4) {
                if state.completions.isEmpty {
                    Text("اكتب اسم مكان أو مدينة أو عنوان…")
                        .foregroundStyle(.secondary)
                        .padding(.top, 10)
                }
                ForEach(Array(state.completions.enumerated()), id: \.offset) { _, completion in
                    Button {
                        Task { await state.select(completion: completion) }
                    } label: {
                        HStack(spacing: 12) {
                            Image(systemName: "magnifyingglass")
                                .foregroundStyle(.secondary)
                                .frame(width: 36, height: 36)
                                .background(.quaternary, in: Circle())
                            VStack(alignment: .leading, spacing: 1) {
                                Text(completion.title).foregroundStyle(.primary).lineLimit(1)
                                if !completion.subtitle.isEmpty {
                                    Text(completion.subtitle)
                                        .font(.caption).foregroundStyle(.secondary).lineLimit(1)
                                }
                            }
                            Spacer()
                        }
                        .contentShape(Rectangle())
                        .padding(.vertical, 6)
                    }
                    .buttonStyle(.plain)
                    Divider()
                }
            }
            .padding(.horizontal, 18)
            .padding(.top, 12)
            .padding(.bottom, 30)
        }
    }
}

// MARK: - النتائج

struct ResultsSheet: View {
    @EnvironmentObject var state: AppState

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                SheetHeader(title: state.resultsTitle,
                            subtitle: state.results.isEmpty ? nil : "\(state.results.count) نتيجة") {
                    state.results = []
                    state.sheetMode = .home
                }
                if state.isSearching {
                    HStack { Spacer(); ProgressView(); Spacer() }.padding(.top, 20)
                } else if state.results.isEmpty {
                    ContentUnavailableView("لا توجد نتائج", systemImage: "mappin.slash",
                                           description: Text("جرّب بحثًا آخر أو حرّك الخريطة لمنطقة ثانية."))
                        .padding(.top, 10)
                } else {
                    ForEach(state.results) { place in
                        Button { state.select(place: place) } label: {
                            PlaceRow(place: place)
                        }
                        .buttonStyle(.plain)
                        Divider()
                    }
                }
            }
            .padding(.horizontal, 18)
            .padding(.top, 14)
            .padding(.bottom, 30)
        }
    }
}

// MARK: - بطاقة مكان

struct PlaceSheet: View {
    @EnvironmentObject var state: AppState
    @Environment(\.openURL) var openURL
    let place: Place
    @State private var lookAroundScene: MKLookAroundScene?
    @State private var copied = false

    private var shareURL: URL {
        URL(string: "https://maps.apple.com/?ll=\(place.latitude),\(place.longitude)&q=\(place.name.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? "")")!
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                SheetHeader(title: place.name, subtitle: place.address) {
                    state.selectedPlace = nil
                    state.sheetMode = state.results.isEmpty ? .home : .results
                }

                HStack(spacing: 8) {
                    if let category = place.categoryTitle {
                        chip(icon: place.categoryIcon, text: category)
                    }
                    if let distance = state.distanceText(to: place) {
                        chip(icon: "location.fill", text: distance)
                    }
                    chip(icon: "mappin.and.ellipse",
                         text: String(format: "%.5f, %.5f", place.latitude, place.longitude))
                }

                if let lookAroundScene {
                    LookAroundPreview(initialScene: lookAroundScene)
                        .frame(height: 170)
                        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                }

                HStack(spacing: 10) {
                    Button {
                        Task { await state.directions(to: place) }
                    } label: {
                        Label("اتجاهات", systemImage: "arrow.triangle.turn.up.right.diamond.fill")
                            .font(.headline)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 13)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(.teal)

                    Menu {
                        ForEach(state.lists, id: \.self) { list in
                            Button {
                                state.toggleFavorite(place, list: list)
                            } label: {
                                Label(list, systemImage: state.favorites.contains {
                                    $0.place.id == place.id && $0.listName == list
                                } ? "star.fill" : "star")
                            }
                        }
                    } label: {
                        Image(systemName: state.isFavorite(place) ? "star.fill" : "star")
                            .font(.headline)
                            .frame(width: 52, height: 48)
                            .background(.quaternary, in: RoundedRectangle(cornerRadius: 14))
                    }

                    ShareLink(item: shareURL) {
                        Image(systemName: "square.and.arrow.up")
                            .font(.headline)
                            .frame(width: 52, height: 48)
                            .background(.quaternary, in: RoundedRectangle(cornerRadius: 14))
                    }
                }

                VStack(spacing: 0) {
                    if let phone = place.phone, !phone.isEmpty {
                        actionRow(icon: "phone.fill", title: phone, subtitle: "اتصال") {
                            if let url = URL(string: "tel://\(phone.filter { $0.isNumber || $0 == "+" })") {
                                openURL(url)
                            }
                        }
                        Divider()
                    }
                    if let urlString = place.urlString, let url = URL(string: urlString) {
                        actionRow(icon: "safari.fill", title: "الموقع الإلكتروني",
                                  subtitle: url.host() ?? urlString) {
                            openURL(url)
                        }
                        Divider()
                    }
                    actionRow(icon: copied ? "checkmark.circle.fill" : "doc.on.doc.fill",
                              title: copied ? "تم النسخ" : "نسخ الإحداثيات",
                              subtitle: String(format: "%.6f, %.6f", place.latitude, place.longitude)) {
                        UIPasteboard.general.string = "\(place.latitude), \(place.longitude)"
                        copied = true
                    }
                    Divider()
                    actionRow(icon: "apple.logo", title: "فتح في خرائط آبل", subtitle: nil) {
                        openURL(shareURL)
                    }
                    Divider()
                    actionRow(icon: "globe", title: "فتح في خرائط قوقل", subtitle: nil) {
                        let query = "\(place.latitude),\(place.longitude)"
                        if let appURL = URL(string: "comgooglemaps://?q=\(query)"),
                           UIApplication.shared.canOpenURL(appURL) {
                            openURL(appURL)
                        } else if let webURL = URL(string: "https://www.google.com/maps/search/?api=1&query=\(query)") {
                            openURL(webURL)
                        }
                    }
                }
                .background(.quaternary.opacity(0.5),
                            in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            }
            .padding(.horizontal, 18)
            .padding(.top, 14)
            .padding(.bottom, 34)
        }
        .task(id: place.id) {
            lookAroundScene = nil
            lookAroundScene = try? await MKLookAroundSceneRequest(coordinate: place.coordinate).scene
        }
    }

    private func chip(icon: String, text: String) -> some View {
        Label(text, systemImage: icon)
            .font(.caption.weight(.semibold))
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(.quaternary, in: Capsule())
    }

    private func actionRow(icon: String, title: String, subtitle: String?,
                           action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Image(systemName: icon).foregroundStyle(Color.teal).frame(width: 26)
                VStack(alignment: .leading, spacing: 1) {
                    Text(title).foregroundStyle(.primary)
                    if let subtitle {
                        Text(subtitle).font(.caption).foregroundStyle(.secondary)
                    }
                }
                Spacer()
                Image(systemName: "chevron.left").font(.caption).foregroundStyle(.tertiary)
            }
            .contentShape(Rectangle())
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
        }
        .buttonStyle(.plain)
    }
}

// MARK: - الاتجاهات

struct DirectionsSheet: View {
    @EnvironmentObject var state: AppState

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                SheetHeader(title: "الاتجاهات",
                            subtitle: state.selectedPlace.map { "إلى \($0.name)" }) {
                    state.routes = []
                    state.sheetMode = .place
                }

                Picker("وسيلة النقل", selection: $state.transport) {
                    ForEach(TransportMode.allCases) { mode in
                        Label(mode.title, systemImage: mode.icon).tag(mode)
                    }
                }
                .pickerStyle(.segmented)
                .onChange(of: state.transport) { _, _ in
                    if let place = state.selectedPlace {
                        Task { await state.directions(to: place) }
                    }
                }

                if state.isRouting {
                    HStack { Spacer(); ProgressView("جارٍ حساب المسار…"); Spacer() }
                        .padding(.vertical, 24)
                } else if state.routes.isEmpty {
                    ContentUnavailableView("لا يوجد مسار", systemImage: "arrow.triangle.turn.up.right.diamond",
                                           description: Text("جرّب وسيلة نقل ثانية أو تأكد من تفعيل الموقع."))
                } else {
                    ForEach(Array(state.routes.enumerated()), id: \.offset) { index, route in
                        routeCard(index: index, route: route)
                    }

                    Button {
                        state.startNavigation()
                    } label: {
                        Label("ابدأ التنقّل", systemImage: "location.north.line.fill")
                            .font(.headline)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 14)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(.teal)

                    if let route = state.selectedRoute {
                        Text("خطوات الطريق").font(.headline)
                        ForEach(Array(route.steps.enumerated()), id: \.offset) { _, step in
                            if !step.instructions.isEmpty {
                                HStack(alignment: .top, spacing: 12) {
                                    Image(systemName: "arrow.turn.up.right")
                                        .foregroundStyle(Color.teal)
                                        .frame(width: 24)
                                    VStack(alignment: .leading, spacing: 1) {
                                        Text(step.instructions)
                                        if step.distance > 0 {
                                            Text(Format.distance(step.distance, unit: state.unit))
                                                .font(.caption).foregroundStyle(.secondary)
                                        }
                                    }
                                    Spacer()
                                }
                                Divider()
                            }
                        }
                    }
                }
            }
            .padding(.horizontal, 18)
            .padding(.top, 14)
            .padding(.bottom, 34)
        }
    }

    private func routeCard(index: Int, route: MKRoute) -> some View {
        Button {
            state.selectedRouteIndex = index
            state.fit(coordinates: state.routeCoordinates)
        } label: {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(Format.duration(route.expectedTravelTime))
                        .font(.title3.weight(.bold))
                        .foregroundStyle(state.selectedRouteIndex == index ? Color.teal : .primary)
                    Text("\(Format.distance(route.distance, unit: state.unit)) · الوصول \(Format.arrivalTime(after: route.expectedTravelTime))")
                        .font(.subheadline).foregroundStyle(.secondary)
                    if !route.name.isEmpty {
                        Text("عبر \(route.name)").font(.caption).foregroundStyle(.secondary)
                    }
                }
                Spacer()
                if index == 0 {
                    Text("الأسرع")
                        .font(.caption.weight(.bold))
                        .padding(.horizontal, 9).padding(.vertical, 4)
                        .background(Color.teal.opacity(0.16), in: Capsule())
                        .foregroundStyle(Color.teal)
                }
                Image(systemName: state.selectedRouteIndex == index
                      ? "checkmark.circle.fill" : "circle")
                    .foregroundStyle(Color.teal)
            }
            .padding(14)
            .background(state.selectedRouteIndex == index
                        ? Color.teal.opacity(0.10) : Color.secondary.opacity(0.08),
                        in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

// MARK: - التنقّل

struct NavigationSheet: View {
    @EnvironmentObject var state: AppState

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 14) {
                Image(systemName: "arrow.turn.up.right")
                    .font(.system(size: 30, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(width: 62, height: 62)
                    .background(Color.teal.gradient, in: RoundedRectangle(cornerRadius: 18))
                VStack(alignment: .leading, spacing: 4) {
                    Text(state.currentInstruction)
                        .font(.title3.weight(.bold))
                        .lineLimit(3)
                    if let next = state.nextInstruction {
                        Text("ثم: \(next)")
                            .font(.subheadline).foregroundStyle(.secondary).lineLimit(1)
                    }
                }
                Spacer()
            }

            HStack {
                VStack(alignment: .leading, spacing: 1) {
                    Text(Format.duration(state.remainingTime)).font(.headline)
                    Text("\(Format.distance(state.remainingDistance, unit: state.unit)) · الوصول \(Format.arrivalTime(after: state.remainingTime))")
                        .font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                Button(role: .destructive) {
                    state.endNavigation()
                } label: {
                    Text("إنهاء").font(.headline)
                        .padding(.horizontal, 22).padding(.vertical, 10)
                }
                .buttonStyle(.borderedProminent)
                .tint(.red)
            }
        }
        .padding(.horizontal, 18)
        .padding(.top, 16)
        .padding(.bottom, 24)
    }
}

// MARK: - المفضلة والقوائم

struct FavoritesSheet: View {
    @EnvironmentObject var state: AppState
    @State private var newListName = ""

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                SheetHeader(title: "المفضلة والقوائم") {
                    state.sheetMode = .home
                }

                HStack(spacing: 10) {
                    TextField("اسم قائمة جديدة…", text: $newListName)
                        .textFieldStyle(.roundedBorder)
                    Button("إضافة") {
                        state.addList(newListName)
                        newListName = ""
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(.teal)
                    .disabled(newListName.trimmingCharacters(in: .whitespaces).isEmpty)
                }

                if state.favorites.isEmpty {
                    ContentUnavailableView("لا توجد أماكن محفوظة", systemImage: "star",
                                           description: Text("افتح أي مكان واضغط النجمة لحفظه هنا."))
                        .padding(.top, 16)
                } else {
                    ForEach(state.lists, id: \.self) { list in
                        let items = state.favorites.filter { $0.listName == list }
                        if !items.isEmpty {
                            Text(list).font(.headline)
                            ForEach(items) { saved in
                                HStack {
                                    Button { state.select(place: saved.place) } label: {
                                        PlaceRow(place: saved.place)
                                    }
                                    .buttonStyle(.plain)
                                    Menu {
                                        ForEach(state.lists, id: \.self) { target in
                                            if target != list {
                                                Button("نقل إلى \(target)") {
                                                    state.toggleFavorite(saved.place, list: list)
                                                    state.toggleFavorite(saved.place, list: target)
                                                }
                                            }
                                        }
                                        Button("حذف", role: .destructive) {
                                            state.toggleFavorite(saved.place, list: list)
                                        }
                                    } label: {
                                        Image(systemName: "ellipsis.circle")
                                            .foregroundStyle(.secondary)
                                    }
                                }
                                Divider()
                            }
                        }
                    }
                }
            }
            .padding(.horizontal, 18)
            .padding(.top, 14)
            .padding(.bottom, 34)
        }
    }
}

// MARK: - الإعدادات

struct SettingsSheet: View {
    @EnvironmentObject var state: AppState

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                SheetHeader(title: "الإعدادات") {
                    state.sheetMode = .home
                }

                settingsGroup(title: "المحرك الافتراضي") {
                    Picker("المحرك", selection: $state.engine) {
                        ForEach(MapEngine.allCases) { engine in
                            Text(engine.title).tag(engine)
                        }
                    }
                    .pickerStyle(.segmented)
                    Text(state.engine == .apple
                         ? "خرائط آبل: قياسي وقمر صناعي وهجين مع حركة المرور وLook Around."
                         : "خريطة مفتوحة المصدر ببيانات OpenStreetMap عبر OpenFreeMap، بدون مفتاح.")
                        .font(.caption).foregroundStyle(.secondary)
                }

                settingsGroup(title: "النمط") {
                    if state.engine == .apple {
                        Picker("نمط آبل", selection: $state.appleStyle) {
                            ForEach(AppleStyle.allCases) { style in
                                Text(style.title).tag(style)
                            }
                        }
                        .pickerStyle(.segmented)
                        Toggle("حركة المرور", isOn: $state.showTraffic)
                    } else {
                        Picker("النمط المفتوح", selection: $state.openStyle) {
                            ForEach(OpenStyle.allCases) { style in
                                Text(style.title).tag(style)
                            }
                        }
                        .pickerStyle(.segmented)
                    }
                }

                settingsGroup(title: "وحدات المسافة") {
                    Picker("الوحدات", selection: $state.unit) {
                        ForEach(DistanceUnit.allCases) { unit in
                            Text(unit.title).tag(unit)
                        }
                    }
                    .pickerStyle(.segmented)
                }

                settingsGroup(title: "التنقّل") {
                    Toggle("إرشاد صوتي لخطوات الطريق", isOn: $state.voiceGuidance)
                }

                VStack(alignment: .leading, spacing: 6) {
                    Text("عن «خرائطي»").font(.headline)
                    Text("تطبيق مفتوح المصدر برخصة MIT. يجمع محرك خرائط آبل (MapKit) ومحركًا مفتوحًا (MapLibre + OpenStreetMap). بيانات خرائط قوقل نفسها غير مضمّنة لأنها مغلقة وتتطلب مفتاح API وفوترة؛ تقدر تفتح أي مكان في خرائط قوقل من بطاقته.")
                        .font(.footnote).foregroundStyle(.secondary)
                    Text("© OpenStreetMap contributors · OpenFreeMap · MapLibre")
                        .font(.caption2).foregroundStyle(.tertiary)
                }
            }
            .padding(.horizontal, 18)
            .padding(.top, 14)
            .padding(.bottom, 34)
        }
    }

    private func settingsGroup<Content: View>(title: String,
                                              @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title).font(.headline)
            content()
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.quaternary.opacity(0.5),
                    in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }
}
