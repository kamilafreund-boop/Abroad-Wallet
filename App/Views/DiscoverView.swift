import SwiftUI

enum DiscoverSegment: String, CaseIterable, Identifiable {
    case forYou, map, loved, deals, goingOut, mine, browse, scene, events
    var id: String { rawValue }
    var title: String {
        switch self {
        case .forYou: return "For you"
        case .map: return "Map"
        case .mine: return "My places"
        case .loved: return "Favourites"
        case .browse: return "Browse"
        case .deals: return "Free & deals"
        case .scene: return "The scene"
        case .goingOut: return "Going out"
        case .events: return "Events"
        }
    }
}

extension DiscoverSegment {
    /// The tabs always on show; the rest sit under "More".
    static let main: [DiscoverSegment] = [.forYou, .map, .loved, .deals, .goingOut, .mine]
    static let more: [DiscoverSegment] = [.browse, .scene, .events]
}

enum BrowseFilter: Hashable {
    case all, scene, goingOut, category(PlaceCategory)
    var title: String {
        switch self {
        case .all: return "All"
        case .scene: return "The scene"
        case .goingOut: return "Going out"
        case .category(let c): return c.title
        }
    }
    static var chips: [BrowseFilter] { [.all, .scene, .goingOut] + PlaceCategory.allCases.map { .category($0) } }
}

enum PriceFilter: Hashable {
    case fits, free, level(Int)
}

enum GoingOutFilter: String, CaseIterable, Identifiable {
    case bestKnown, clubs, live, rooftops, cocktails, wine, craft, pubs, gardens
    var id: String { rawValue }
    var title: String {
        switch self {
        case .bestKnown: return "Best known"
        case .clubs: return "Clubs"
        case .live: return "Live music"
        case .rooftops: return "Rooftops"
        case .cocktails: return "Cocktails"
        case .wine: return "Wine bars"
        case .craft: return "Craft beer"
        case .pubs: return "Pubs"
        case .gardens: return "Beer gardens"
        }
    }
    func test(_ p: Place) -> Bool {
        switch self {
        case .bestKnown: return p.wellKnown
        case .clubs: return p.category == .clubs && (p.kind == "club" || p.kind == "techno club")
        case .live: return p.kind == "live music" || p.kind == "jazz" || p.kind == "live music bar"
        case .rooftops: return p.kind == "rooftop"
        case .cocktails: return p.kind == "cocktail bar"
        case .wine: return p.kind == "wine bar"
        case .craft: return p.kind == "craft beer"
        case .pubs: return p.kind == "pub"
        case .gardens: return p.kind == "beer garden"
        }
    }
}

struct DiscoverView: View {
    @Environment(AppStore.self) private var store
    @Environment(CityStore.self) private var cities
    @Environment(\.openPlace) private var openPlace
    @AppStorage("discover.segment") private var segmentRaw = DiscoverSegment.forYou.rawValue
    @State private var lovedFilter: String?
    @State private var query = ""
    @State private var mode: RecMode = .everyday
    @State private var filter: BrowseFilter = .all
    @State private var price: PriceFilter?
    @State private var area: Int?
    @State private var showMap = false
    @State private var goingOut: GoingOutFilter?
    @State private var nightArea: Int?
    @State private var showQuiz = false
    @State private var showEvent = false
    @State private var limit = 60

    private var segment: DiscoverSegment { DiscoverSegment(rawValue: segmentRaw) ?? .forYou }

    var body: some View {
        let ctx = Ctx(store, cities)
        VStack(spacing: 0) {
            searchBar(ctx)
            if query.trimmingCharacters(in: .whitespaces).count < 2 {
                segmentBar
                Hairline()
            }
            if segment == .mine && query.trimmingCharacters(in: .whitespaces).count < 2 {
                ListsView()
            } else if segment == .map && query.trimmingCharacters(in: .whitespaces).count < 2 {
                if let city = cities.city {
                    NeighbourhoodMapView(city: city, home: ctx.home, explored: store.exploredAreas(cityId: city.id)) { i in
                        // its places, in Browse
                        filter = .all
                        price = nil
                        showMap = false
                        area = i
                        limit = 60
                        segmentRaw = DiscoverSegment.browse.rawValue
                    }
                } else {
                    ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            } else {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    if cities.city == nil {
                        ProgressView().frame(maxWidth: .infinity).padding(40)
                    } else if query.trimmingCharacters(in: .whitespaces).count >= 2 {
                        searchResults(ctx)
                    } else {
                        switch segment {
                        case .forYou: forYou(ctx)
                        case .loved: lovedView(ctx)
                        case .browse: browse(ctx)
                        case .deals: DealsSection()
                        case .scene: scene(ctx)
                        case .goingOut: goingOutView(ctx)
                        case .events: events(ctx)
                        case .mine, .map: EmptyView()
                        }
                    }
                    OSMCredit().padding(.horizontal, 20).padding(.vertical, 16)
                }
            }
            .scrollDismissesKeyboard(.immediately)
            .scrollIndicators(.hidden)
            }
        }
        .sheet(isPresented: $showQuiz) { QuizView(isOnboarding: false) }
        .sheet(isPresented: $showEvent) { EventEditor() }
        .onChange(of: segmentRaw) { _, _ in limit = 60 }
    }

    // MARK: search

    private func searchBar(_ ctx: Ctx) -> some View {
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass").foregroundStyle(Theme.inkSoft)
            TextField("Search places, kinds, neighbourhoods", text: $query)
                .font(.subheadline)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .submitLabel(.search)
            if !query.isEmpty {
                Button { query = "" } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(Theme.inkFaint) }
                    .buttonStyle(.plain).frame(width: 32, height: 44).accessibilityLabel("Clear search")
            }
            Button {
                store.data.settings.groupMode.toggle()
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "person.3")
                    Text("For six")
                }
                .font(.caption.weight(.semibold))
                .foregroundStyle(store.data.settings.groupMode ? Theme.paper : Theme.ink)
                .padding(.horizontal, 10)
                .frame(minHeight: 30)
                .background(Capsule().fill(store.data.settings.groupMode ? Theme.ink : Color.clear))
                .overlay(Capsule().strokeBorder(Theme.ruleStrong, lineWidth: 0.75))
                .frame(minHeight: 44)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Plan for a group of six")
            .accessibilityAddTraits(store.data.settings.groupMode ? .isSelected : [])
        }
        .padding(.horizontal, 20)
        .frame(minHeight: 50)
        .overlay(alignment: .bottom) { Hairline() }
    }

    private var segmentBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 22) {
                ForEach(DiscoverSegment.main) { s in
                    let on = s == segment
                    Button { segmentRaw = s.rawValue } label: {
                        VStack(spacing: 6) {
                            Text(s.title).font(.system(.subheadline, weight: on ? .semibold : .regular))
                                .foregroundStyle(on ? Theme.ink : Theme.inkSoft)
                            Rectangle().fill(on ? Theme.accentFill : Color.clear).frame(height: 1.5)
                        }
                        .frame(minHeight: 44)
                        .fixedSize()
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(on ? .isSelected : [])
                }
                Menu {
                    ForEach(DiscoverSegment.more) { s in
                        Button(s.title) { segmentRaw = s.rawValue }
                    }
                } label: {
                    VStack(spacing: 6) {
                        HStack(spacing: 3) {
                            Text(DiscoverSegment.more.contains(segment) ? segment.title : "More")
                            Image(systemName: "chevron.down").font(.caption2)
                        }
                        .font(.system(.subheadline, weight: DiscoverSegment.more.contains(segment) ? .semibold : .regular))
                        .foregroundStyle(DiscoverSegment.more.contains(segment) ? Theme.ink : Theme.inkSoft)
                        Rectangle().fill(DiscoverSegment.more.contains(segment) ? Theme.accentFill : Color.clear).frame(height: 1.5)
                    }
                    .frame(minHeight: 44)
                    .fixedSize()
                }
                .accessibilityLabel("More: browse everything, the scene, events")
            }
            .padding(.horizontal, 20)
        }
    }

    @ViewBuilder
    private func searchResults(_ ctx: Ctx) -> some View {
        let r = cities.search(query)
        VStack(alignment: .leading, spacing: 0) {
            if let other = r.otherCity {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Kicker("Another city")
                        Text("Switch to \(other.name)?").font(.serif(.body)).foregroundStyle(Theme.ink)
                        Text("Your budget, journal and lists stay as they are.").font(.caption).foregroundStyle(Theme.inkSoft)
                    }
                    Spacer()
                    Button("Switch") {
                        store.data.settings.cityId = other.id
                        store.setHome(nil, in: nil)
                        query = ""
                    }
                    .buttonStyle(InkButtonStyle())
                }
                .padding(.vertical, 14)
                Hairline()
            }
            if !r.understood.isEmpty {
                Text("Showing " + r.understood.joined(separator: " · "))
                    .font(.caption).foregroundStyle(Theme.accent).padding(.top, 12)
            }
            if r.places.isEmpty && r.otherCity == nil {
                EmptyNote(title: "Nothing matches “\(query)”.", detail: "Try a kind of place, like rooftop, jazz, brunch, vintage or free.")
            }
            ForEach(r.places) { p in
                Button { openPlace(p) } label: { PlaceRow(place: p, ctx: ctx, group: store.data.settings.groupMode) }.buttonStyle(.plain)
                Hairline()
            }
        }
        .padding(.horizontal, 20)
    }

    // MARK: For you

    @ViewBuilder
    private func forYou(_ ctx: Ctx) -> some View {
        let group = store.data.settings.groupMode
        let recs = ctx.recommender()?.recommend(from: ctx.city?.places ?? [], mode: mode, limit: 24) ?? []
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 3) {
                    Kicker("Your taste")
                    Text(store.data.profile?.summary(currency: ctx.currency) ?? "No quiz yet: learning from what you do")
                        .font(.subheadline).foregroundStyle(Theme.ink).fixedSize(horizontal: false, vertical: true)
                }
                Spacer()
                Button(store.data.profile == nil ? "Take quiz" : "Retake") { showQuiz = true }.buttonStyle(QuietButtonStyle())
            }
            HStack(spacing: 8) {
                ForEach(RecMode.allCases) { m in Chip(title: m.title, selected: mode == m) { mode = m } }
            }
            Text(modeLine(ctx)).font(.footnote).foregroundStyle(Theme.inkSoft).fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 16)
        Hairline()
        VStack(alignment: .leading, spacing: 0) {
            if recs.isEmpty { EmptyNote(title: "You've seen, saved or skipped everything that fits.", detail: "Try Browse, or Treat yourself.") }
            ForEach(recs) { r in
                Button { openPlace(r.place) } label: {
                    PlaceRow(place: r.place, ctx: ctx, reason: r.reason, match: r.match,
                             extra: treatExtra(r), extraTint: r.jarCovers ? Theme.positive : Theme.accent, group: group)
                }
                .buttonStyle(.plain)
                .contextMenu {
                    Button("Save for later", systemImage: "bookmark") { store.toggleSave(r.place, cityId: store.cityId) }
                    Button("Not for me", systemImage: "hand.thumbsdown") { store.skip(r.place) }
                }
                Hairline()
            }
        }
        .padding(.horizontal, 20)
    }

    private func treatExtra(_ r: Recommendation) -> String? {
        guard mode == .treat, let d = r.daysOfBudget else { return nil }
        let days = d < 1 ? "Under a day of budget" : String(format: d < 1.95 ? "%.1f days of budget" : "%.0f days of budget", d)
        return r.jarCovers ? "\(days) · jar covers it" : days
    }

    private func modeLine(_ ctx: Ctx) -> String {
        switch mode {
        case .everyday:
            guard ctx.budget.isSet else { return "Ranked by taste, distance and time of day." }
            return "Respects this week: about \(ctx.money(ctx.budget.daily)) a day for the rest of it."
        case .treat:
            return "The special ones, and what they really cost in days of budget. Treat jar: \(ctx.money(ctx.budget.jarBalance))."
        }
    }

    // MARK: Browse

    private func priceTest(_ p: Place, _ ctx: Ctx) -> Bool {
        switch price {
        case nil: return true
        case .fits?: return p.free || !ctx.budget.isSet || p.spend <= max(ctx.budget.daily, 0)
        case .free?: return p.free
        case .level(let l)?: return p.price == l
        }
    }

    private func filterTest(_ p: Place) -> Bool {
        switch filter {
        case .all: return true
        case .scene: return p.scene
        case .goingOut: return p.isGoingOut
        case .category(let c): return p.category == c
        }
    }

    @ViewBuilder
    private func browse(_ ctx: Ctx) -> some View {
        let list = (ctx.city?.places ?? []).filter { filterTest($0) && priceTest($0, ctx) && (area == nil || $0.area == area) }
            .sorted { ($0.wellKnown ? 0 : 1, $0.rank) < ($1.wellKnown ? 0 : 1, $1.rank) }
        VStack(alignment: .leading, spacing: 4) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(BrowseFilter.chips, id: \.self) { f in
                        let icon: String? = { if case .category(let c) = f { return c.icon }; return nil }()
                        Chip(title: f.title, icon: icon, selected: filter == f) { filter = f; limit = 60 }
                    }
                }
                .padding(.horizontal, 20)
            }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    Chip(title: "Fits my budget", selected: price == .fits) { price = price == .fits ? nil : .fits }
                    Chip(title: "Free", selected: price == .free) { price = price == .free ? nil : .free }
                    ForEach(1...4, id: \.self) { l in
                        Chip(title: MoneyFormat.tierTitle(l, code: ctx.currency), selected: price == .level(l)) { price = price == .level(l) ? nil : .level(l) }
                    }
                }
                .padding(.horizontal, 20)
            }
            HStack {
                Menu {
                    Button("All neighbourhoods") { area = nil }
                    if let city = ctx.city {
                        ForEach(city.areas.indices.sorted { city.areas[$0].n < city.areas[$1].n }, id: \.self) { i in
                            Button(city.areas[i].n) { area = i }
                        }
                    }
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "mappin.and.ellipse")
                        Text(area.flatMap { ctx.city?.areaName($0) } ?? "All neighbourhoods").lineLimit(1)
                        Image(systemName: "chevron.down").font(.caption2)
                    }
                    .font(.footnote.weight(.medium)).foregroundStyle(Theme.ink).frame(minHeight: 44)
                }
                Spacer()
                Text("\(list.count) places").font(.caption).foregroundStyle(Theme.inkSoft)
                Button { showMap.toggle() } label: {
                    Label(showMap ? "List" : "Map", systemImage: showMap ? "list.bullet" : "map").font(.footnote.weight(.medium))
                }
                .buttonStyle(QuietButtonStyle(tint: Theme.ink))
                .padding(.leading, 10)
            }
            .padding(.horizontal, 20)
        }
        .padding(.top, 10)
        Hairline()
        if showMap, let city = ctx.city {
            let pins = Array(list.prefix(30))
            CityMapView(city: city, places: pins, home: ctx.home, explored: store.exploredAreas(cityId: city.id), onTap: { openPlace($0) })
                .frame(height: 340)
                .padding(.horizontal, 20)
                .padding(.vertical, 12)
            Hairline()
            numberedList(pins, ctx)
        } else {
            placeList(list, ctx)
        }
    }

    private func numberedList(_ list: [Place], _ ctx: Ctx) -> some View {
        VStack(spacing: 0) {
            ForEach(Array(list.enumerated()), id: \.element.id) { i, p in
                Button { openPlace(p) } label: { PlaceRow(place: p, ctx: ctx, number: i + 1, group: store.data.settings.groupMode) }.buttonStyle(.plain)
                Hairline()
            }
        }
        .padding(.horizontal, 20)
    }

    @ViewBuilder
    private func placeList(_ list: [Place], _ ctx: Ctx) -> some View {
        if list.isEmpty { EmptyNote(title: "Nothing here with these filters.", detail: "Try another price or neighbourhood.").padding(.horizontal, 20) }
        ForEach(list.prefix(limit)) { p in
            Button { openPlace(p) } label: { PlaceRow(place: p, ctx: ctx, group: store.data.settings.groupMode) }
                .buttonStyle(.plain)
                .padding(.horizontal, 20)
            Hairline().padding(.horizontal, 20)
        }
        if list.count > limit {
            Button("Show more") { limit += 60 }.buttonStyle(QuietButtonStyle()).padding(.horizontal, 20)
        }
    }

    // MARK: The scene

    @ViewBuilder
    private func lovedView(_ ctx: Ctx) -> some View {
        let all = (ctx.city?.places ?? []).filter(\.loved)
        let list = all.filter { lovedFilter == nil || $0.viral == (lovedFilter == "v") }
            .sorted { ($0.viral ? 1 : 0, $0.rank) < ($1.viral ? 1 : 0, $1.rank) }
        VStack(alignment: .leading, spacing: 6) {
            Kicker("Student favourites")
            Text("Where students abroad actually end up")
                .font(.serif(.title3)).foregroundStyle(Theme.ink)
            Text("The spots that keep coming up in study-abroad blogs, Reddit threads and TikTok and Instagram posts, with why people love them. Popular means busy: go early or off-peak.")
                .font(.footnote).foregroundStyle(Theme.inkSoft).fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 8) {
                Chip(title: "All", selected: lovedFilter == nil) { lovedFilter = nil }
                Chip(title: "Students love it", selected: lovedFilter == "s") { lovedFilter = lovedFilter == "s" ? nil : "s" }
                Chip(title: "TikTok & Instagram", selected: lovedFilter == "v") { lovedFilter = lovedFilter == "v" ? nil : "v" }
            }
            .padding(.top, 6)
        }
        .padding(20)
        Hairline()
        if all.isEmpty {
            EmptyNote(title: "No student favourites for \(ctx.city?.name ?? "this place") yet.", detail: "Smaller destinations get them next. For now, try The scene.").padding(.horizontal, 20)
        }
        placeList(list, ctx)
    }

    @ViewBuilder
    private func scene(_ ctx: Ctx) -> some View {
        let list = (ctx.city?.places ?? []).filter(\.scene).sorted { $0.rank < $1.rank }
        VStack(alignment: .leading, spacing: 6) {
            Kicker("The scene")
            Text("Where the international crowd actually goes")
                .font(.serif(.title3)).foregroundStyle(Theme.ink)
            Text("Buzzy restaurants, brunch, rooftops, wine bars and the clubs everyone's heard of, best known first. Many of these are \(MoneyFormat.tier(3, code: ctx.currency)) or more, and the estimates say so.")
                .font(.footnote).foregroundStyle(Theme.inkSoft).fixedSize(horizontal: false, vertical: true)
        }
        .padding(20)
        Hairline()
        if list.isEmpty {
            EmptyNote(title: "No well-known places matched for this city yet.", detail: "The curated list for \(ctx.city?.name ?? "this city") is being reviewed.").padding(.horizontal, 20)
        }
        placeList(list, ctx)
    }

    // MARK: Going out

    @ViewBuilder
    private func goingOutView(_ ctx: Ctx) -> some View {
        let city = ctx.city
        let base = (city?.places ?? []).filter { $0.isGoingOut }
        let list = base.filter { (goingOut?.test($0) ?? true) && (nightArea == nil || $0.area == nightArea) }
            .sorted { ($0.wellKnown ? 0 : 1, $0.wellKnown ? $0.rank : -$0.percentile) < ($1.wellKnown ? 0 : 1, $1.wellKnown ? $1.rank : -$1.percentile) }
        VStack(alignment: .leading, spacing: 8) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(GoingOutFilter.allCases) { f in
                        Chip(title: f.title, selected: goingOut == f) { goingOut = goingOut == f ? nil : f; limit = 60 }
                    }
                }
                .padding(.horizontal, 20)
            }
            if let city, !city.nightlife.isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    Kicker("Where people go out").padding(.horizontal, 20)
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(city.nightlife, id: \.self) { i in
                                if let n = city.areaName(i) {
                                    Chip(title: n, icon: "moon.stars", selected: nightArea == i, tint: Theme.accent) { nightArea = nightArea == i ? nil : i; limit = 60 }
                                }
                            }
                        }
                        .padding(.horizontal, 20)
                    }
                }
            }
            Text("\(list.count) places · best known first").font(.caption).foregroundStyle(Theme.inkSoft).padding(.horizontal, 20)
        }
        .padding(.vertical, 10)
        Hairline()
        placeList(list, ctx)
    }

    // MARK: Events (the program's own, entered by the user)

    @ViewBuilder
    private func events(_ ctx: Ctx) -> some View {
        let list = store.data.events.filter { $0.day >= ctx.clock.todayKey }.sorted { ($0.day, $0.start) < ($1.day, $1.start) }
        VStack(alignment: .leading, spacing: 8) {
            Kicker("Program events")
            Text("Your program's own events: orientation, trips, dinners. Add them here and they show up on your plan.")
                .font(.footnote).foregroundStyle(Theme.inkSoft)
            Button { showEvent = true } label: { Label("Add an event", systemImage: "plus").frame(maxWidth: .infinity) }
                .buttonStyle(InkButtonStyle(filled: false))
        }
        .padding(20)
        Hairline()
        VStack(spacing: 0) {
            if list.isEmpty { EmptyNote(title: "No upcoming events.") }
            ForEach(list) { e in
                HStack(alignment: .top, spacing: 14) {
                    VStack(spacing: 0) {
                        Text(ctx.clock.date(fromKey: e.day).map { ctx.clock.format($0, "MMM") } ?? "").font(.caption2).foregroundStyle(Theme.inkSoft)
                        Text(ctx.clock.date(fromKey: e.day).map { ctx.clock.format($0, "d") } ?? "").font(.serif(.title2)).foregroundStyle(Theme.ink)
                    }
                    .frame(width: 44)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(e.title).font(.serif(.body, weight: .medium)).foregroundStyle(Theme.ink)
                        Text([hhmm(e.start), e.location, e.cost.map { ctx.money($0) }].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · "))
                            .font(.footnote).foregroundStyle(Theme.inkSoft)
                    }
                    Spacer()
                    Button { store.data.events.removeAll { $0.id == e.id } } label: {
                        Image(systemName: "trash").foregroundStyle(Theme.inkSoft).frame(width: 44, height: 44)
                    }
                    .buttonStyle(.plain).accessibilityLabel("Delete \(e.title)")
                }
                .padding(.vertical, 10)
                Hairline()
            }
        }
        .padding(.horizontal, 20)
    }
}

struct EventEditor: View {
    @Environment(AppStore.self) private var store
    @Environment(CityStore.self) private var cities
    @Environment(\.dismiss) private var dismiss
    @State private var title = ""
    @State private var date = Date()
    @State private var location = ""
    @State private var cost = ""

    var body: some View {
        let ctx = Ctx(store, cities)
        VStack(alignment: .leading, spacing: 0) {
            SheetHeader(kicker: "Program event", title: "Add an event") { dismiss() }
            VStack(alignment: .leading, spacing: 16) {
                TextField("What is it?", text: $title).font(.serif(.title3)).padding(.vertical, 10).overlay(alignment: .bottom) { Hairline() }
                DatePicker("When", selection: $date)
                TextField("Where (optional)", text: $location).padding(.vertical, 10).overlay(alignment: .bottom) { Hairline() }
                TextField("Cost in \(ctx.currency) (optional)", text: $cost).keyboardType(.decimalPad).padding(.vertical, 10).overlay(alignment: .bottom) { Hairline() }
                Button {
                    let cc = CityClock(tz: ctx.clock.tz, now: date)
                    store.data.events.append(ProgramEvent(title: title, day: cc.dayKey(date), start: cc.minuteOfDay, location: location, cost: parseAmount(cost)))
                    dismiss()
                } label: { Text("Add event").frame(maxWidth: .infinity) }
                .buttonStyle(InkButtonStyle())
                .disabled(title.trimmingCharacters(in: .whitespaces).isEmpty)
            }
            .padding(20)
            Spacer()
        }
        .paperBackground()
        .presentationDetents([.medium, .large])
    }
}
