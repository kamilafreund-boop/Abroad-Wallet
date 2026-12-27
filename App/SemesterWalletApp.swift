import SwiftUI

@main
struct SemesterWalletApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @State private var store = AppStore()
    @State private var cities = CityStore()
    @Environment(\.scenePhase) private var scenePhase

    init() {
        // set up early so a visit iOS reports while the app is closed isn't missed
        _ = Signals.shared
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(store)
                .environment(cities)
                .preferredColorScheme(store.data.settings.appearance.scheme)
                .tint(Theme.accent)
                .font(.jost(.body))   // body text that doesn't set its own font: Jost Light
                .lineSpacing(2)       // a little air between lines of longer text
                .dynamicTypeSize((store.data.settings.textSize ?? .phone).range)
                // sheets live in their own windows layer, so set the size on the scene too
                .onChange(of: store.data.settings.textSize, initial: true) { _, size in TextSizeBridge.apply(size) }
                .onOpenURL { url in
                    if let p = SharePayload.decode(url) { store.pendingShare = p }
                }
                .task { Signals.shared.connect(store: store) }
                // detached: just starting up networking can block, and it must never hold up the first screen
                .task { await Task.detached(priority: .utility) { await Deals.refreshIfNeeded() }.value }
                .task { await Sync.shared.connect(store: store) }
                .task { await Groups.shared.connect(store: store) }
        }
        .onChange(of: scenePhase) { _, phase in
            switch phase {
            case .background, .inactive:
                store.flush()
                WidgetBridge.refresh(store: store, cities: cities)
                if phase == .background { Sync.shared.syncBeforeSuspend() }
            case .active:
                Task { await Reminders.refresh(store: store, ctx: Ctx(store, cities)) }
                Task { await Sync.shared.sync() }
                Task { await Groups.shared.syncIfUsed() }
                if let city = cities.city { Signals.shared.resolve(city: city) }
            @unknown default: break
            }
        }
    }
}

extension Appearance {
    var scheme: ColorScheme? {
        switch self {
        case .system: return nil
        case .light: return .light
        case .dark: return .dark
        }
    }
}

// MARK: - Opening a place from anywhere

struct OpenPlaceAction {
    var action: (Place) -> Void = { _ in }
    func callAsFunction(_ p: Place) { action(p) }
}

private struct OpenPlaceKey: EnvironmentKey {
    static let defaultValue = OpenPlaceAction()
}

extension EnvironmentValues {
    var openPlace: OpenPlaceAction {
        get { self[OpenPlaceKey.self] }
        set { self[OpenPlaceKey.self] = newValue }
    }
}

// MARK: - Root: onboarding gate, top bar, tab content, tab bar

struct RootView: View {
    @Environment(AppStore.self) private var store
    @Environment(CityStore.self) private var cities
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage("root.tab") private var tabRaw = AppTab.plan.rawValue
    @State private var opened: PlaceRef?
    @State private var showSettings = false
    @AppStorage("discover.segment") private var exploreRaw = DiscoverSegment.forYou.rawValue
    @AppStorage("lists.segment") private var listsRaw = ListsSegment.been.rawValue
    @State private var showMenu = false
    @State private var picked: MenuTarget?
    @State private var menuPage: MenuPage?
    @State private var confirmClear = false

    private var tab: Binding<AppTab> {
        Binding(get: { AppTab(rawValue: tabRaw) ?? .plan }, set: { tabRaw = $0.rawValue })
    }

    var body: some View {
        Group {
            if !store.data.settings.onboarded || store.data.settings.cityId == nil || store.settingUpOwn || store.quizLeftInSetup {
                OnboardingView()
            } else {
                main
            }
        }
        .task(id: "\(store.data.settings.cityId ?? "")|\(store.loadSampleWhenReady)") { await loadCity() }
    }

    private var main: some View {
        let ctx = Ctx(store, cities)
        return VStack(spacing: 0) {
            TopBar(ctx: ctx, onMoney: { tab.wrappedValue = .money }, onYou: { showSettings = true }, onMenu: { showMenu = true }, planMarks: tab.wrappedValue == .plan)
            if store.data.hasSample {
                SampleBanner { confirmClear = true }
            }
            ZStack(alignment: .top) {
                Group {
                    if cities.city == nil {
                        loadingState
                    } else {
                        switch tab.wrappedValue {
                        case .plan: PlanView()
                        case .discover: DiscoverView()
                        case .groups: GroupsTab()
                        case .money: MoneyView()
                        }
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                if let m = store.moment {
                    MomentBanner(moment: m)
                        .padding(.top, 8)
                        .transition(reduceMotion ? .opacity : .move(edge: .top).combined(with: .opacity))
                        .onTapGesture { store.moment = nil }
                        .task(id: m.id) {
                            try? await Task.sleep(nanoseconds: 3_500_000_000)
                            if store.moment?.id == m.id {
                                withAnimation(reduceMotion ? nil : .calm) { store.moment = nil }
                            }
                        }
                        .zIndex(1)
                }
            }
            .animation(reduceMotion ? nil : .calm, value: store.moment)
            TabBar(tab: tab)
        }
        .paperBackground()
        .environment(\.openPlace, OpenPlaceAction { opened = PlaceRef(place: $0) })
        .sheet(item: $opened) { ref in
            PlaceDetailView(place: ref.place)
                .environment(\.openPlace, OpenPlaceAction { opened = PlaceRef(place: $0) })
                .presentationDragIndicator(.visible)
        }
        .sheet(isPresented: $showSettings) { YouView() }
        .sheet(item: Binding(get: { Groups.shared.presented }, set: { Groups.shared.presented = $0 })) { GroupSheet(zone: $0.zone) }
        // the Menu closes first, then its choice opens: two sheets can't swap places in one step
        .sheet(isPresented: $showMenu, onDismiss: { if let picked { go(picked) }; picked = nil }) {
            MenuSheet { picked = $0; showMenu = false }
        }
        .sheet(item: $menuPage) { $0.page }
        .sheet(item: Binding(get: { store.pendingShare }, set: { store.pendingShare = $0 })) { p in
            ImportedShareView(payload: p)
        }
        .confirmationDialog("Clear the sample semester?", isPresented: $confirmClear, titleVisibility: .visible) {
            Button("Start with my own") { store.startOwn() }
        } message: {
            Text("Removes the made-up places, memories, spending and jar deposits. Your own places, plans and spending stay.")
        }
    }

    private func go(_ target: MenuTarget) {
        switch target {
        case .plan(let anchor):
            tabRaw = AppTab.plan.rawValue
            Navigator.shared.planAnchor = anchor
        case .explore(let segment):
            exploreRaw = segment.rawValue
            tabRaw = AppTab.discover.rawValue
        case .lists(let segment):
            listsRaw = segment.rawValue
            exploreRaw = DiscoverSegment.mine.rawValue
            tabRaw = AppTab.discover.rawValue
        case .tab(let t): tabRaw = t.rawValue
        case .page(let p): menuPage = p
        }
    }

    private var loadingState: some View {
        VStack(spacing: 12) {
            if let e = cities.error {
                Text(e).font(.serif(.body)).foregroundStyle(Theme.ink)
                Text("Try choosing the city again in Settings.").font(.footnote).foregroundStyle(Theme.inkSoft)
            } else {
                ProgressView()
                Text("Opening the city map…").font(.footnote).foregroundStyle(Theme.inkSoft)
            }
        }
        .padding(40)
    }

    private func loadCity() async {
        guard let id = store.data.settings.cityId else { return }
        await cities.load(id)
        guard let city = cities.city, city.id == id else { return }
        var byName: [String: Int] = [:]
        for (i, a) in city.areas.enumerated() { byName[a.n] = i }
        store.areaIndexByName = byName
        store.matchAreas(to: city)
        Signals.shared.resolve(city: city)
        if store.loadSampleWhenReady {
            store.loadSampleWhenReady = false
            let clock = CityClock(tz: city.timeZone)
            SampleData.load(into: store, city: city, clock: clock, perEur: cities.index?.fxPerEur ?? [:])
        }
        let keep = Set(store.data.journal.compactMap(\.photo))
        Task.detached(priority: .background) { PhotoStore.prune(keeping: keep) }
    }
}


/// Applies the in-app text size to the whole window scene, so every sheet and popup follows it too.
enum TextSizeBridge {
    @MainActor static func apply(_ size: TextSize?) {
        for case let scene as UIWindowScene in UIApplication.shared.connectedScenes {
            if let category = size?.category {
                scene.traitOverrides.preferredContentSizeCategory = category
            } else {
                scene.traitOverrides.remove(UITraitPreferredContentSizeCategory.self)
            }
        }
    }
}

extension TextSize {
    var category: UIContentSizeCategory? {
        switch self {
        case .phone: return nil
        case .standard: return .large
        case .large: return .extraLarge
        case .larger: return .extraExtraLarge
        case .largest: return .extraExtraExtraLarge
        }
    }
}
