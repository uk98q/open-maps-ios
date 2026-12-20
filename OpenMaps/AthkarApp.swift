import SwiftUI
import UserNotifications

@main
struct AthkarApp: App {
    @AppStorage("darkMode") private var darkMode = false
    @AppStorage("fontScale") private var fontScale = 1.0
    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(\.layoutDirection, .rightToLeft)
                .environment(\.fontScale, fontScale)
                .preferredColorScheme(darkMode ? .dark : .light)
        }
    }
}

private struct FontScaleKey: EnvironmentKey { static let defaultValue: Double = 1.0 }
extension EnvironmentValues {
    var fontScale: Double {
        get { self[FontScaleKey.self] }
        set { self[FontScaleKey.self] = newValue }
    }
}

let gold = Color(red: 0.83, green: 0.68, blue: 0.22)
let deepGreen = Color(red: 0.04, green: 0.24, blue: 0.20)

struct RootView: View {
    var body: some View {
        TabView {
            HomeView().tabItem { Label("الأذكار", systemImage: "book.fill") }
            PrayerView().tabItem { Label("الصلاة", systemImage: "clock.fill") }
            QiblaView().tabItem { Label("القبلة", systemImage: "location.north.fill") }
            TasbihView().tabItem { Label("السبحة", systemImage: "circle.dotted") }
            SettingsView().tabItem { Label("الإعدادات", systemImage: "gearshape.fill") }
        }
        .tint(deepGreen)
    }
}

struct HomeView: View {
    @State private var search = ""
    @AppStorage("favorites") private var favoritesRaw = ""
    private var favorites: Set<String> { Set(favoritesRaw.split(separator: ",").map(String.init)) }

    var hijri: String {
        let f = DateFormatter()
        f.calendar = Calendar(identifier: .islamicUmmAlQura)
        f.locale = Locale(identifier: "ar_SA")
        f.dateFormat = "EEEE d MMMM yyyy"
        return f.string(from: Date())
    }

    var searchResults: [(Category, Dhikr)] {
        guard !search.isEmpty else { return [] }
        return categories.flatMap { cat in cat.items.filter { $0.text.contains(search) }.map { (cat, $0) } }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    header
                    if search.isEmpty {
                        LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 14) {
                            ForEach(categories) { cat in
                                NavigationLink { CategoryView(category: cat) } label: {
                                    VStack(spacing: 8) {
                                        Image(systemName: cat.icon).font(.system(size: 30)).foregroundStyle(gold)
                                        Text(cat.title).font(.headline).foregroundStyle(.primary)
                                        Text(cat.subtitle).font(.caption).foregroundStyle(.secondary)
                                    }
                                    .frame(maxWidth: .infinity).padding(.vertical, 22)
                                    .background(RoundedRectangle(cornerRadius: 20).fill(Color(.secondarySystemBackground)))
                                }
                            }
                            NavigationLink { NamesView() } label: {
                                VStack(spacing: 8) {
                                    Image(systemName: "sparkles").font(.system(size: 30)).foregroundStyle(gold)
                                    Text("أسماء الله الحسنى").font(.headline).foregroundStyle(.primary)
                                    Text("تسعة وتسعون اسمًا").font(.caption).foregroundStyle(.secondary)
                                }
                                .frame(maxWidth: .infinity).padding(.vertical, 22)
                                .background(RoundedRectangle(cornerRadius: 20).fill(Color(.secondarySystemBackground)))
                            }
                            NavigationLink { FavoritesView() } label: {
                                VStack(spacing: 8) {
                                    Image(systemName: "heart.fill").font(.system(size: 30)).foregroundStyle(.red)
                                    Text("المفضلة").font(.headline).foregroundStyle(.primary)
                                    Text("\(favorites.count) ذكر").font(.caption).foregroundStyle(.secondary)
                                }
                                .frame(maxWidth: .infinity).padding(.vertical, 22)
                                .background(RoundedRectangle(cornerRadius: 20).fill(Color(.secondarySystemBackground)))
                            }
                        }
                    } else {
                        ForEach(searchResults, id: \.1.id) { pair in
                            NavigationLink { CategoryView(category: pair.0) } label: {
                                VStack(alignment: .leading, spacing: 6) {
                                    Text(pair.0.title).font(.caption).foregroundStyle(gold)
                                    Text(pair.1.text).font(.body).foregroundStyle(.primary).lineLimit(3)
                                }
                                .frame(maxWidth: .infinity, alignment: .leading).padding()
                                .background(RoundedRectangle(cornerRadius: 16).fill(Color(.secondarySystemBackground)))
                            }
                        }
                        if searchResults.isEmpty { Text("لا نتائج").foregroundStyle(.secondary).padding(.top, 40) }
                    }
                }
                .padding()
            }
            .navigationTitle("أذكار")
            .searchable(text: $search, prompt: "ابحث في الأذكار")
        }
    }

    private var header: some View {
        VStack(spacing: 6) {
            Image(systemName: "moon.stars.fill").font(.system(size: 36)).foregroundStyle(gold)
            Text(hijri).font(.headline)
            Text("«فَاذْكُرُونِي أَذْكُرْكُمْ وَاشْكُرُوا لِي وَلَا تَكْفُرُونِ»")
                .font(.subheadline).foregroundStyle(.secondary).multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity).padding(.vertical, 20)
        .background(RoundedRectangle(cornerRadius: 24).fill(deepGreen.opacity(0.12)))
    }
}

struct CategoryView: View {
    let category: Category
    @State private var counts: [String: Int] = [:]
    @AppStorage("favorites") private var favoritesRaw = ""
    @Environment(\.fontScale) private var fontScale

    private var favorites: Set<String> { Set(favoritesRaw.split(separator: ",").map(String.init)) }
    private var doneCount: Int { category.items.filter { (counts[$0.id] ?? 0) >= $0.repeatCount }.count }

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                ProgressView(value: Double(doneCount), total: Double(max(category.items.count, 1)))
                    .tint(gold)
                Text("أنجزت \(doneCount) من \(category.items.count)")
                    .font(.caption).foregroundStyle(.secondary)
                ForEach(category.items) { item in
                    card(item)
                }
                Button("إعادة من البداية") { counts = [:] }
                    .foregroundStyle(deepGreen).padding(.vertical, 8)
            }
            .padding()
        }
        .navigationTitle(category.title)
        .navigationBarTitleDisplayMode(.inline)
    }

    private func card(_ item: Dhikr) -> some View {
        let count = counts[item.id] ?? 0
        let done = count >= item.repeatCount
        return VStack(spacing: 12) {
            Text(item.text)
                .font(.system(size: 20 * fontScale))
                .lineSpacing(8)
                .frame(maxWidth: .infinity, alignment: .leading)
            if !item.virtue.isEmpty {
                Text(item.virtue).font(.caption).foregroundStyle(gold)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            HStack {
                Button {
                    toggleFavorite(item.id)
                } label: {
                    Image(systemName: favorites.contains(item.id) ? "heart.fill" : "heart")
                        .foregroundStyle(.red)
                }
                Spacer()
                Button {
                    if count < item.repeatCount {
                        counts[item.id] = count + 1
                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    }
                } label: {
                    ZStack {
                        Circle().stroke(Color.gray.opacity(0.25), lineWidth: 5)
                        Circle().trim(from: 0, to: item.repeatCount == 0 ? 1 : Double(count) / Double(item.repeatCount))
                            .stroke(done ? Color.green : gold, style: StrokeStyle(lineWidth: 5, lineCap: .round))
                            .rotationEffect(.degrees(-90))
                        if done {
                            Image(systemName: "checkmark").font(.headline).foregroundStyle(.green)
                        } else {
                            VStack(spacing: 0) {
                                Text("\(count)").font(.headline)
                                Text("من \(item.repeatCount)").font(.caption2).foregroundStyle(.secondary)
                            }
                        }
                    }
                    .frame(width: 64, height: 64)
                }
                .buttonStyle(.plain)
            }
        }
        .padding()
        .background(RoundedRectangle(cornerRadius: 20).fill(Color(.secondarySystemBackground)))
        .opacity(done ? 0.65 : 1)
    }

    private func toggleFavorite(_ id: String) {
        var set = favorites
        if set.contains(id) { set.remove(id) } else { set.insert(id) }
        favoritesRaw = set.sorted().joined(separator: ",")
    }
}

struct FavoritesView: View {
    @AppStorage("favorites") private var favoritesRaw = ""
    var items: [(Category, Dhikr)] {
        let set = Set(favoritesRaw.split(separator: ",").map(String.init))
        return categories.flatMap { cat in cat.items.filter { set.contains($0.id) }.map { (cat, $0) } }
    }
    var body: some View {
        List(items, id: \.1.id) { pair in
            VStack(alignment: .leading, spacing: 6) {
                Text(pair.0.title).font(.caption).foregroundStyle(gold)
                Text(pair.1.text).font(.body)
            }
            .padding(.vertical, 4)
        }
        .overlay { if items.isEmpty { Text("ما عندك مفضلة بعد\nاضغط القلب على أي ذكر").multilineTextAlignment(.center).foregroundStyle(.secondary) } }
        .navigationTitle("المفضلة")
    }
}

struct NamesView: View {
    var body: some View {
        ScrollView {
            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible())], spacing: 12) {
                ForEach(Array(allNames.enumerated()), id: \.offset) { idx, name in
                    VStack(spacing: 4) {
                        Text("\(idx + 1)").font(.caption2).foregroundStyle(gold)
                        Text(name).font(.headline).multilineTextAlignment(.center)
                    }
                    .frame(maxWidth: .infinity).padding(.vertical, 16)
                    .background(RoundedRectangle(cornerRadius: 16).fill(Color(.secondarySystemBackground)))
                }
            }
            .padding()
        }
        .navigationTitle("أسماء الله الحسنى")
    }
}

struct TasbihView: View {
    @State private var count = 0
    @State private var target = 33
    @State private var phraseIndex = 0
    private let phrases = ["سبحان الله", "الحمد لله", "الله أكبر", "لا إله إلا الله", "أستغفر الله", "اللهم صل على محمد"]
    var body: some View {
        NavigationStack {
            VStack(spacing: 28) {
                Picker("الذكر", selection: $phraseIndex) {
                    ForEach(phrases.indices, id: \.self) { Text(phrases[$0]).tag($0) }
                }
                .pickerStyle(.menu).font(.title3)
                Button {
                    count += 1
                    UIImpactFeedbackGenerator(style: count % target == 0 ? .heavy : .light).impactOccurred()
                } label: {
                    ZStack {
                        Circle().stroke(Color.gray.opacity(0.2), lineWidth: 12)
                        Circle().trim(from: 0, to: Double(count % target) / Double(target))
                            .stroke(gold, style: StrokeStyle(lineWidth: 12, lineCap: .round))
                            .rotationEffect(.degrees(-90))
                        VStack {
                            Text(phrases[phraseIndex]).font(.title2)
                            Text("\(count)").font(.system(size: 64, weight: .bold))
                            Text("اضغط للتسبيح").font(.caption).foregroundStyle(.secondary)
                        }
                    }
                    .frame(width: 260, height: 260)
                }
                .buttonStyle(.plain)
                Picker("الهدف", selection: $target) {
                    Text("33").tag(33); Text("99").tag(99); Text("100").tag(100); Text("500").tag(500)
                }
                .pickerStyle(.segmented)
                Button("تصفير") { count = 0 }.foregroundStyle(.red)
            }
            .padding()
            .navigationTitle("السبحة")
        }
    }
}

struct PrayerView: View {
    @StateObject private var loc = LocationManager()
    @State private var now = Date()
    private let timer = Timer.publish(every: 30, on: .main, in: .common).autoconnect()

    var body: some View {
        NavigationStack {
            Group {
                if let location = loc.location {
                    let times = PrayerCalculator.times(for: now, lat: location.coordinate.latitude, lon: location.coordinate.longitude)
                    let next = times.first { $0.date > now }
                    List {
                        if let next {
                            Section {
                                VStack(spacing: 4) {
                                    Text("الصلاة القادمة: \(next.name)").font(.headline)
                                    Text(next.date, style: .time).font(.largeTitle.bold()).foregroundStyle(deepGreen)
                                    Text("بعد \(countdown(to: next.date))").foregroundStyle(.secondary)
                                }
                                .frame(maxWidth: .infinity).padding(.vertical, 8)
                            }
                        }
                        Section("مواقيت اليوم — حساب أم القرى") {
                            ForEach(times) { t in
                                HStack {
                                    Text(t.name)
                                    Spacer()
                                    Text(t.date, style: .time).foregroundStyle(next?.id == t.id ? deepGreen : .primary)
                                        .fontWeight(next?.id == t.id ? .bold : .regular)
                                }
                            }
                        }
                    }
                } else {
                    VStack(spacing: 16) {
                        Image(systemName: "location.fill").font(.largeTitle).foregroundStyle(gold)
                        Text(loc.denied ? "فعّل إذن الموقع من الإعدادات لحساب المواقيت" : "نحتاج موقعك لحساب مواقيت الصلاة")
                            .multilineTextAlignment(.center)
                        Button("تحديد موقعي") { loc.request() }
                            .buttonStyle(.borderedProminent).tint(deepGreen)
                    }
                    .padding()
                }
            }
            .navigationTitle("مواقيت الصلاة")
            .onAppear { loc.request() }
            .onReceive(timer) { now = $0 }
        }
    }

    private func countdown(to date: Date) -> String {
        let s = Int(date.timeIntervalSince(now))
        if s <= 0 { return "الآن" }
        let h = s / 3600, m = (s % 3600) / 60
        return h > 0 ? "\(h) ساعة و\(m) دقيقة" : "\(m) دقيقة"
    }
}

struct QiblaView: View {
    @StateObject private var loc = LocationManager()
    var body: some View {
        NavigationStack {
            VStack(spacing: 24) {
                if let location = loc.location {
                    let qibla = PrayerCalculator.qibla(lat: location.coordinate.latitude, lon: location.coordinate.longitude)
                    let rotation = qibla - loc.heading
                    ZStack {
                        Circle().stroke(Color.gray.opacity(0.25), lineWidth: 2)
                        ForEach(0..<12) { i in
                            Rectangle().fill(Color.gray.opacity(0.4)).frame(width: 2, height: 12)
                                .offset(y: -124).rotationEffect(.degrees(Double(i) * 30 - loc.heading))
                        }
                        Text("ش").font(.headline).offset(y: -104).rotationEffect(.degrees(-loc.heading))
                        VStack(spacing: 0) {
                            Image(systemName: "location.north.fill").font(.system(size: 54)).foregroundStyle(deepGreen)
                            Rectangle().fill(deepGreen).frame(width: 4, height: 70)
                        }
                        .offset(y: -40)
                        .rotationEffect(.degrees(rotation))
                        Image(systemName: "cube.fill").foregroundStyle(gold).offset(y: -104).rotationEffect(.degrees(rotation))
                    }
                    .frame(width: 280, height: 280)
                    Text(abs(normalized(rotation)) < 5 ? "أنت باتجاه القبلة" : "أدر الجهاز حتى يستقر السهم على الكعبة")
                        .font(.headline)
                        .foregroundStyle(abs(normalized(rotation)) < 5 ? .green : .primary)
                    Text("اتجاه القبلة \(Int(qibla))° من الشمال").foregroundStyle(.secondary)
                } else {
                    Image(systemName: "location.north.fill").font(.largeTitle).foregroundStyle(gold)
                    Text("نحتاج موقعك لتحديد اتجاه القبلة")
                    Button("تحديد موقعي") { loc.request() }
                        .buttonStyle(.borderedProminent).tint(deepGreen)
                }
            }
            .padding()
            .navigationTitle("القبلة")
            .onAppear { loc.request() }
        }
    }

    private func normalized(_ a: Double) -> Double {
        var x = a.truncatingRemainder(dividingBy: 360)
        if x > 180 { x -= 360 }
        if x < -180 { x += 360 }
        return x
    }
}

struct SettingsView: View {
    @AppStorage("darkMode") private var darkMode = false
    @AppStorage("fontScale") private var fontScale = 1.0
    @AppStorage("morningAlert") private var morningAlert = false
    @AppStorage("eveningAlert") private var eveningAlert = false

    var body: some View {
        NavigationStack {
            Form {
                Section("المظهر") {
                    Toggle("الوضع الداكن", isOn: $darkMode)
                    VStack(alignment: .leading) {
                        Text("حجم خط الأذكار")
                        Slider(value: $fontScale, in: 0.85...1.5, step: 0.05)
                        Text("بسم الله الرحمن الرحيم").font(.system(size: 20 * fontScale))
                    }
                }
                Section("التنبيهات") {
                    Toggle("تنبيه أذكار الصباح (٦ صباحًا)", isOn: $morningAlert)
                        .onChange(of: morningAlert) { schedule(id: "morning", hour: 6, title: "أذكار الصباح", body: "ابدأ يومك بحصن الصباح", enabled: $0) }
                    Toggle("تنبيه أذكار المساء (٥ مساءً)", isOn: $eveningAlert)
                        .onChange(of: eveningAlert) { schedule(id: "evening", hour: 17, title: "أذكار المساء", body: "حصّن نفسك بأذكار المساء", enabled: $0) }
                }
                Section("عن التطبيق") {
                    Text("أذكار — صدقة جارية، بدون إعلانات وبدون جمع بيانات. مواقيت الصلاة بحساب أم القرى تقريبية، تحقق من مسجدك عند الحاجة.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
            }
            .navigationTitle("الإعدادات")
        }
    }

    private func schedule(id: String, hour: Int, title: String, body: String, enabled: Bool) {
        let center = UNUserNotificationCenter.current()
        if !enabled {
            center.removePendingNotificationRequests(withIdentifiers: [id])
            return
        }
        center.requestAuthorization(options: [.alert, .sound]) { granted, _ in
            guard granted else { return }
            let content = UNMutableNotificationContent()
            content.title = title
            content.body = body
            content.sound = .default
            var comps = DateComponents()
            comps.hour = hour
            comps.minute = 0
            let trigger = UNCalendarNotificationTrigger(dateMatching: comps, repeats: true)
            center.add(UNNotificationRequest(identifier: id, content: content, trigger: trigger))
        }
    }
}
