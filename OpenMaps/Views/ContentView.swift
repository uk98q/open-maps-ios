import SwiftUI
import MapKit

struct ContentView: View {
    @EnvironmentObject var state: AppState
    @State private var sheetPresented = true
    @State private var detent: PresentationDetent = .height(150)
    @State private var showLayers = false
    @FocusState private var searchFocused: Bool

    var body: some View {
        ZStack {
            Group {
                if state.engine == .apple {
                    AppleMapView()
                } else {
                    OpenMapView()
                }
            }
            .ignoresSafeArea()

            VStack(spacing: 10) {
                searchBar
                categoryChips
                Spacer()
            }
            .padding(.horizontal, 14)
            .padding(.top, 8)

            floatingButtons

            if state.engine == .open {
                VStack {
                    Spacer()
                    HStack {
                        Text("© OpenStreetMap contributors · OpenFreeMap")
                            .font(.caption2)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background(.ultraThinMaterial, in: Capsule())
                        Spacer()
                    }
                    .padding(.leading, 12)
                    .padding(.bottom, 160)
                }
            }
        }
        .sheet(isPresented: $sheetPresented) {
            SheetContent(detent: $detent)
                .environmentObject(state)
                .presentationDetents([.height(150), .medium, .large], selection: $detent)
                .presentationBackgroundInteraction(.enabled(upThrough: .medium))
                .presentationDragIndicator(.visible)
                .presentationCornerRadius(26)
                .interactiveDismissDisabled()
                .environment(\.layoutDirection, .rightToLeft)
        }
        .sheet(isPresented: $showLayers) {
            LayersSheet()
                .environmentObject(state)
                .presentationDetents([.height(340)])
                .presentationDragIndicator(.visible)
                .environment(\.layoutDirection, .rightToLeft)
        }
        .onAppear { state.requestLocation() }
        .onChange(of: state.sheetMode) { _, mode in
            withAnimation(.spring(duration: 0.35)) {
                switch mode {
                case .home: detent = .height(150)
                case .completions, .results: detent = .medium
                case .place, .directions: detent = .medium
                case .navigating: detent = .height(210)
                case .favorites, .settings: detent = .large
                }
            }
        }
        .alert("تنبيه", isPresented: Binding(
            get: { state.errorMessage != nil },
            set: { if !$0 { state.errorMessage = nil } })) {
            Button("حسنًا", role: .cancel) { state.errorMessage = nil }
        } message: {
            Text(state.errorMessage ?? "")
        }
    }

    // MARK: شريط البحث

    private var searchBar: some View {
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(.secondary)
            TextField("ابحث عن مكان أو عنوان…", text: Binding(
                get: { state.searchText },
                set: { state.updateSearchText($0) }))
                .focused($searchFocused)
                .submitLabel(.search)
                .onSubmit {
                    searchFocused = false
                    Task { await state.search(query: state.searchText) }
                }
            if state.isSearching {
                ProgressView().controlSize(.small)
            } else if !state.searchText.isEmpty {
                Button {
                    state.updateSearchText("")
                    state.results = []
                    state.sheetMode = .home
                } label: {
                    Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary)
                }
            }
            Divider().frame(height: 22)
            Menu {
                ForEach(MapEngine.allCases) { engine in
                    Button {
                        state.engine = engine
                    } label: {
                        Label("\(engine.title) — \(engine.subtitle)", systemImage: engine.icon)
                    }
                }
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: state.engine.icon)
                    Text(state.engine.title).font(.subheadline.weight(.semibold))
                }
                .foregroundStyle(Color.teal)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .shadow(color: .black.opacity(0.14), radius: 14, y: 5)
    }

    private var categoryChips: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(QuickCategory.all) { category in
                    Button {
                        searchFocused = false
                        Task { await state.search(category: category) }
                    } label: {
                        Label(category.title, systemImage: category.icon)
                            .font(.subheadline.weight(.medium))
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8)
                            .background(.ultraThinMaterial, in: Capsule())
                            .shadow(color: .black.opacity(0.10), radius: 6, y: 2)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.vertical, 2)
        }
    }

    // MARK: أزرار عائمة

    private var floatingButtons: some View {
        VStack {
            Spacer()
            HStack {
                Spacer()
                VStack(spacing: 12) {
                    floatingButton(icon: "square.3.layers.3d") { showLayers = true }
                    floatingButton(icon: state.followHeading ? "location.north.fill" : "location.fill",
                                   active: state.followUser) {
                        if state.followUser && !state.followHeading {
                            state.centerOnUser(heading: true)
                        } else {
                            state.centerOnUser()
                        }
                    }
                    if abs(state.heading) > 1 {
                        floatingButton(icon: "safari.fill") {
                            // إعادة الشمال: تحريك الكاميرا لنفس المركز يصفّر الاتجاه في المحركين
                            state.moveCamera(to: state.visibleRegion.center,
                                             span: state.visibleRegion.span)
                        }
                    }
                }
            }
            .padding(.trailing, 14)
            .padding(.bottom, 170)
        }
    }

    private func floatingButton(icon: String, active: Bool = false,
                                action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(active ? Color.white : Color.teal)
                .frame(width: 48, height: 48)
                .background(active ? AnyShapeStyle(Color.teal) : AnyShapeStyle(.ultraThinMaterial),
                            in: Circle())
                .shadow(color: .black.opacity(0.16), radius: 10, y: 4)
        }
        .buttonStyle(.plain)
    }
}

// MARK: - طبقات الخريطة

struct LayersSheet: View {
    @EnvironmentObject var state: AppState
    @Environment(\.dismiss) var dismiss

    var body: some View {
        NavigationStack {
            List {
                Section("المحرك") {
                    ForEach(MapEngine.allCases) { engine in
                        row(title: engine.title, subtitle: engine.subtitle, icon: engine.icon,
                            selected: state.engine == engine) {
                            state.engine = engine
                        }
                    }
                }
                if state.engine == .apple {
                    Section("نمط خرائط آبل") {
                        ForEach(AppleStyle.allCases) { style in
                            row(title: style.title, subtitle: nil, icon: style.icon,
                                selected: state.appleStyle == style) {
                                state.appleStyle = style
                            }
                        }
                        Toggle("حركة المرور", isOn: $state.showTraffic)
                    }
                } else {
                    Section("نمط الخريطة المفتوحة (OpenStreetMap)") {
                        ForEach(OpenStyle.allCases) { style in
                            row(title: style.title, subtitle: nil, icon: style.icon,
                                selected: state.openStyle == style) {
                                state.openStyle = style
                            }
                        }
                    }
                }
            }
            .navigationTitle("طبقات الخريطة")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("تم") { dismiss() }
                }
            }
        }
    }

    private func row(title: String, subtitle: String?, icon: String,
                     selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack {
                Image(systemName: icon).foregroundStyle(Color.teal).frame(width: 28)
                VStack(alignment: .leading, spacing: 1) {
                    Text(title).foregroundStyle(.primary)
                    if let subtitle {
                        Text(subtitle).font(.caption).foregroundStyle(.secondary)
                    }
                }
                Spacer()
                if selected {
                    Image(systemName: "checkmark.circle.fill").foregroundStyle(Color.teal)
                }
            }
        }
    }
}

// MARK: - محتوى الورقة السفلية

struct SheetContent: View {
    @EnvironmentObject var state: AppState
    @Binding var detent: PresentationDetent

    var body: some View {
        Group {
            switch state.sheetMode {
            case .home:
                HomeSheet()
            case .completions:
                CompletionsSheet()
            case .results:
                ResultsSheet()
            case .place:
                if let place = state.selectedPlace {
                    PlaceSheet(place: place)
                } else {
                    HomeSheet()
                }
            case .directions:
                DirectionsSheet()
            case .navigating:
                NavigationSheet()
            case .favorites:
                FavoritesSheet()
            case .settings:
                SettingsSheet()
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }
}
