import SwiftUI

/// Where to sleep on a trip. Per-night prices are for one person at average-city prices (in euros),
/// scaled by each city's cost level. Estimates, labelled so.
enum TripStyle: String, CaseIterable, Identifiable {
    case shoestring, comfortable, treat
    var id: String { rawValue }
    var title: String {
        switch self {
        case .shoestring: return "Shoestring"
        case .comfortable: return "Comfortable"
        case .treat: return "Treat yourself"
        }
    }
    var stay: String {
        switch self {
        case .shoestring: return "A bed in a hostel dorm"
        case .comfortable: return "A private room or a shared Airbnb"
        case .treat: return "A nice hotel room"
        }
    }
    /// Matches a stay's style in the city data: 0 shoestring, 1 comfortable, 2 treat.
    var level: Int {
        switch self {
        case .shoestring: return 0
        case .comfortable: return 1
        case .treat: return 2
        }
    }
    /// What to look for on a booking site.
    var lookFor: String {
        switch self {
        case .shoestring: return "Find a hostel bed"
        case .comfortable: return "Find a room"
        case .treat: return "Find a hotel"
        }
    }
    var nightEUR: Double {
        switch self {
        case .shoestring: return 28
        case .comfortable: return 60
        case .treat: return 115
        }
    }
    /// The least a day of food and doing things should leave, in euros at average prices.
    var dayFloorEUR: Double {
        switch self {
        case .shoestring: return 22
        case .comfortable: return 40
        case .treat: return 70
        }
    }
}

/// Booking.com searches for a trip's dates, for one person. Prices and availability live there, not in the app;
/// the link opens only when someone taps it.
///
/// With a Booking.com Affiliate Partner ID set (`BOOKING_AFFILIATE_ID` in project.yml), every link carries it as
/// `aid`, plus a `label` saying which button was tapped, so bookings made from the app earn a commission and show up
/// in the partner dashboard by placement. Nothing about the person is added; with no ID the links are plain.
enum StayLinks {
    /// Where in the app a link was tapped, sent as Booking.com's `label` to compare placements.
    enum Placement: String {
        case stay = "trip-stay"      // "Prices" next to a suggested stay
        case area = "trip-area"      // "Find a room in …" for the whole area
    }

    static let affiliateID: String? = {
        let id = (Bundle.main.object(forInfoDictionaryKey: "BookingAffiliateID") as? String)?
            .trimmingCharacters(in: .whitespaces) ?? ""
        // an unexpanded "$(…)" means the build setting is missing
        return id.isEmpty || id.hasPrefix("$(") ? nil : id
    }()

    static var isAffiliate: Bool { affiliateID != nil }

    /// Appended to Settings' privacy text when links earn a commission.
    static var privacyNote: String {
        isAffiliate
            ? " Booking.com links carry Semester Wallet's partner ID, so if you book through one, Booking.com may pay us a commission. It costs you nothing extra, and nothing about you is added to the link."
            : ""
    }

    static func search(_ query: String, checkin: String, checkout: String, style: TripStyle?,
                       placement: Placement = .area) -> URL? {
        var c = URLComponents(string: "https://www.booking.com/searchresults.html")
        c?.queryItems = [
            URLQueryItem(name: "ss", value: query),
            URLQueryItem(name: "checkin", value: checkin),
            URLQueryItem(name: "checkout", value: checkout),
            URLQueryItem(name: "group_adults", value: "1"),
            URLQueryItem(name: "no_rooms", value: "1"),
            URLQueryItem(name: "group_children", value: "0"),
        ]
        if let aid = affiliateID {
            c?.queryItems?.append(URLQueryItem(name: "aid", value: aid))
            c?.queryItems?.append(URLQueryItem(name: "label", value: "semesterwallet-\(placement.rawValue)"))
        }
        // shoestring: only hostels
        if style == .shoestring, let q = c?.percentEncodedQuery { c?.percentEncodedQuery = q + "&nflt=ht_id%3D203" }
        return c?.url
    }
}

/// Plan a trip to any city in the app: where, when and how much. The planner picks where to sleep
/// so the budget works, plans each day with places in that city, and shows whether it all fits.
struct TripsView: View {
    @Environment(AppStore.self) private var store
    @Environment(CityStore.self) private var cities
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL

    @State private var destination: String?
    @State private var start = Date()
    @State private var end = Date()
    @State private var budgetText = ""
    @State private var travelText = ""
    @State private var style: TripStyle?          // nil: let the planner choose
    @State private var choosing = false
    @State private var result: TripResult?
    @State private var working = false
    @State private var viewing: Trip?
    @FocusState private var focused: Bool

    struct TripResult {
        var city: CityData
        var entry: CityEntry
        var style: TripStyle
        var autoStyle: Bool
        var nights: Int
        var budget: Double
        var travel: Double
        var stay: Double
        var gettingAround: Double
        var days: [TripDay]
        var doing: Double { days.reduce(0) { $0 + $1.stops.reduce(0) { $0 + $1.cost } } }
        var total: Double { travel + stay + gettingAround + doing }
        var left: Double { budget - total }
        var savings: [Tip]
        /// The neighbourhood closest to most of the plan, and a few places to sleep there that suit the style.
        var stayArea: String?
        var stays: [Stay]
    }

    struct TripDay: Identifiable { let key: String; let title: String; let stops: [TripStop]; var id: String { key } }
    struct Tip: Identifiable { let text: String; let saves: Double; var id: String { text } }

    var body: some View {
        let ctx = Ctx(store, cities)
        VStack(spacing: 0) {
            SheetHeader(kicker: "Trips", title: viewing.map { "\($0.cityName)" } ?? "Plan a trip") {
                if viewing != nil { viewing = nil } else { dismiss() }
            }
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    if let t = viewing {
                        savedTrip(t, ctx)
                    } else {
                        form(ctx)
                        if working {
                            HStack(spacing: 10) { ProgressView(); Text("Planning your days…").foregroundStyle(Theme.inkSoft) }
                                .frame(maxWidth: .infinity).padding(.vertical, 20)
                        } else if let r = result {
                            resultView(r, ctx)
                        }
                        yourTrips(ctx)
                    }
                }
                .padding(20)
            }
            .scrollDismissesKeyboard(.interactively)
        }
        .paperBackground()
        .onAppear { defaultWeekend(ctx) }
        .sheet(isPresented: $choosing) {
            CityPicker(selected: $destination, confirmTitle: "Choose") { choosing = false }.paperBackground()
        }
        .onChange(of: destination) { _, _ in result = nil }
        .onChange(of: start) { _, new in if end < new { end = new }; result = nil }
        .onChange(of: end) { _, _ in result = nil }
    }

    // MARK: the form

    @ViewBuilder
    private func form(_ ctx: Ctx) -> some View {
        Text("Tell me where, when and how much. I'll find somewhere to sleep that fits, plan each day and show you what it all costs.")
            .font(.subheadline).foregroundStyle(Theme.inkSoft).fixedSize(horizontal: false, vertical: true)
        Button { choosing = true } label: {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Kicker("Where to")
                    Text(destination.flatMap { cities.entry($0)?.name } ?? "Choose a city").font(.serif(.title2)).foregroundStyle(Theme.ink)
                }
                Spacer()
                Image(systemName: "chevron.right").foregroundStyle(Theme.inkSoft)
            }
            .frame(minHeight: 56).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(destination.flatMap { cities.entry($0)?.name }.map { "Destination: \($0). Change" } ?? "Choose a destination")
        Hairline()
        DatePicker("Leave", selection: $start, in: Date()..., displayedComponents: .date)
        DatePicker("Come back", selection: $end, in: start..., displayedComponents: .date)
        Hairline()
        amountRow("Your budget for the whole trip", text: $budgetText, ctx: ctx, hint: "Everything: travel, sleep, food, fun")
        amountRow("Getting there and back", text: $travelText, ctx: ctx, hint: "Flight, train or bus. Leave empty if you don't know yet")
        VStack(alignment: .leading, spacing: 8) {
            Kicker("Where to sleep")
            Picker("Where to sleep", selection: $style) {
                Text("Best fit").tag(TripStyle?.none)
                ForEach(TripStyle.allCases) { s in Text(s == .treat ? "Treat" : s.title).tag(TripStyle?.some(s)) }
            }
            .pickerStyle(.segmented)
            .onChange(of: style) { _, _ in if result != nil { Task { await plan(ctx) } } }
        }
        Button {
            focused = false
            Task { await plan(ctx) }
        } label: {
            Label(result == nil ? "Plan my trip" : "Plan it again", systemImage: "wand.and.stars").frame(maxWidth: .infinity)
        }
        .buttonStyle(InkButtonStyle())
        .disabled(destination == nil || budget(ctx) == nil || working)
        .opacity(destination == nil || budget(ctx) == nil ? 0.5 : 1)
        if destination == nil || budget(ctx) == nil {
            Text(destination == nil ? "Choose a city to start." : "Add your budget to start.")
                .font(.footnote).foregroundStyle(Theme.inkSoft)
        }
    }

    private func amountRow(_ title: String, text: Binding<String>, ctx: Ctx, hint: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack {
                Text(title)
                Spacer()
                TextField(ctx.money.code, text: text)
                    .keyboardType(.decimalPad)
                    .multilineTextAlignment(.trailing)
                    .frame(width: 110)
                    .focused($focused)
                    .accessibilityLabel("\(title), in \(ctx.money.code)")
            }
            .frame(minHeight: 44)
            Text(hint).font(.caption).foregroundStyle(Theme.inkSoft)
        }
    }

    /// Typed amounts are in the currency on screen; work in the local currency underneath.
    private func toLocal(_ x: Double, _ ctx: Ctx) -> Double { ctx.money.showHome && ctx.money.rate > 0 ? x / ctx.money.rate : x }
    private func budget(_ ctx: Ctx) -> Double? { parseAmount(budgetText).flatMap { $0 > 0 ? toLocal($0, ctx) : nil } }

    // MARK: planning

    private func plan(_ ctx: Ctx) async {
        guard let d = destination, let entry = cities.entry(d), let total = budget(ctx) else { return }
        working = true
        defer { working = false }
        guard let city = await cities.data(for: d) else { return }
        let travel = parseAmount(travelText).map { toLocal($0, ctx) } ?? 0
        let clock = CityClock(tz: city.timeZone)
        let nights = max(1, Calendar.current.dateComponents([.day], from: Calendar.current.startOfDay(for: start), to: Calendar.current.startOfDay(for: end)).day ?? 1)
        let days = nights + 1
        // euros → the destination's money, and the destination's money → yours
        let perEur = cities.index?.fxPerEur ?? [:]
        let mine = perEur[ctx.money.local] ?? 1
        let theirs = perEur[city.currency] ?? 1
        func eurToMine(_ x: Double) -> Double { x * mine }
        func theirsToMine(_ x: Double) -> Double { x / theirs * mine }
        func mineToTheirs(_ x: Double) -> Double { x / mine * theirs }

        let around = eurToMine(6 * entry.cost) * Double(days)
        func stay(_ s: TripStyle) -> Double { eurToMine(s.nightEUR * entry.cost) * Double(nights) }
        // the best place to sleep that still leaves a decent amount a day for food and things to do
        let auto = style == nil
        let chosen: TripStyle = style ?? ([TripStyle.treat, .comfortable, .shoestring].first { s in
            (total - travel - around - stay(s)) / Double(days) >= eurToMine(s.dayFloorEUR * entry.cost * 1.2)
        } ?? .shoestring)
        let dayMoney = max(0, (total - travel - around - stay(chosen)) / Double(days))

        let byId = Dictionary(city.places.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        let rec = Recommender(city: city, data: store.data, budget: ctx.budget, clock: clock, money: ctx.money,
                              places: byId)
        let centre = (lat: city.center.first ?? 0, lon: city.center.count > 1 ? city.center[1] : 0)
        var used = Set<String>(), names = Set<String>()
        var out: [TripDay] = []
        let nightsOut = (store.data.profile?.nightsOut ?? 1) >= 2
        for i in 0..<days {
            let date = Calendar.current.date(byAdding: .day, value: i, to: start) ?? start
            let key = clock.dayKey(date)
            var planner = DayPlanner(city: city, data: store.data, rec: rec, clock: clock, home: centre, cap: mineToTheirs(dayMoney))
            planner.alreadyUsed = used
            planner.alreadyNames = names
            let first = i == 0, last = i == days - 1
            let stops = planner.plan(day: key, pace: .easy, nightOut: nightsOut && !last,
                                     from: first ? 13 * 60 : nil,
                                     busy: last ? [(17 * 60, 24 * 60)] : [], vary: false)
            used.formUnion(stops.map(\.place.id))
            names.formUnion(stops.map(\.place.foldedName))
            let tstops = stops.map { s in
                TripStop(day: key, start: s.start, end: s.end, slot: s.slot.rawValue, placeId: s.place.id, name: s.place.name,
                         kind: s.place.kind, area: city.areaName(s.place.area), reason: s.reason,
                         cost: theirsToMine(planner.spend(s.place, day: key, minute: s.start)))
            }
            let title = first ? "\(clock.dayTitle(key)) · arrive" : last ? "\(clock.dayTitle(key)) · head home" : clock.dayTitle(key)
            out.append(TripDay(key: key, title: title, stops: tstops))
        }

        // where to sleep: the middle of the plan, the neighbourhood nearest it, and the best mapped places to
        // sleep of the chosen style within a short ride of it
        let planned = out.flatMap(\.stops).compactMap { byId[$0.placeId] }
        let mid = planned.isEmpty ? centre
            : (lat: planned.map(\.lat).reduce(0, +) / Double(planned.count), lon: planned.map(\.lon).reduce(0, +) / Double(planned.count))
        let stayArea = city.areas.min { Geo.metres(mid.lat, mid.lon, $0.y, $0.x) < Geo.metres(mid.lat, mid.lon, $1.y, $1.x) }?.n
        let ofStyle = (city.stays ?? []).filter { $0.s == chosen.level }
        let near = ofStyle.filter { Geo.metres(mid.lat, mid.lon, $0.y, $0.x) <= 2000 }.sorted { ($0.r ?? 9999) < ($1.r ?? 9999) }
        let rest = ofStyle.filter { s in !near.contains(s) }.sorted { Geo.metres(mid.lat, mid.lon, $0.y, $0.x) < Geo.metres(mid.lat, mid.lon, $1.y, $1.x) }
        let picks = Array((near + rest).prefix(3))

        var r = TripResult(city: city, entry: entry, style: chosen, autoStyle: auto, nights: nights, budget: total, travel: travel,
                           stay: stay(chosen), gettingAround: around, days: out, savings: [], stayArea: stayArea, stays: picks)
        // ways to close a gap, biggest first
        var tips: [Tip] = []
        if chosen != .shoestring {
            let cheaper: TripStyle = chosen == .treat ? .comfortable : .shoestring
            tips.append(Tip(text: "Sleep somewhere simpler (\(cheaper.stay.lowercased()))", saves: stay(chosen) - stay(cheaper)))
        }
        if nights > 1 { tips.append(Tip(text: "One night fewer", saves: stay(chosen) / Double(nights) + r.doing / Double(days))) }
        let nightCost = out.flatMap(\.stops).filter { $0.slot == DaySlot.night.rawValue || $0.slot == DaySlot.late.rawValue }.reduce(0) { $0 + $1.cost }
        if nightCost > 0 { tips.append(Tip(text: "Skip the bars, have one big night instead", saves: nightCost * 0.6)) }
        if travel > 0 { tips.append(Tip(text: "Travel midweek or book further ahead", saves: travel * 0.3)) }
        r.savings = tips.filter { $0.saves > 1 }.sorted { $0.saves > $1.saves }
        result = r
    }

    // MARK: the result

    @ViewBuilder
    private func resultView(_ r: TripResult, _ ctx: Ctx) -> some View {
        Hairline()
        VStack(alignment: .leading, spacing: 6) {
            Kicker(r.left >= 0 ? "It fits" : "A bit over")
            Text(r.left >= 0 ? "\(ctx.money(r.left)) to spare" : "About \(ctx.money(-r.left)) over")
                .font(.serif(.title)).foregroundStyle(r.left >= 0 ? Theme.positive : Theme.ink)
            Text("About \(ctx.money(r.total)) all in for \(r.nights + 1) days in \(r.entry.name), against your \(ctx.money(r.budget)). Estimates, not quotes.")
                .font(.footnote).foregroundStyle(Theme.inkSoft).fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
        VStack(spacing: 0) {
            costRow("Getting there and back", r.travel, ctx, note: r.travel == 0 ? "not added yet" : nil)
            costRow("Sleep", r.stay, ctx, note: "\(r.style.stay), \(r.nights) \(r.nights == 1 ? "night" : "nights")")
            costRow("Food and things to do", r.doing, ctx, note: "from the plan below")
            costRow("Getting around", r.gettingAround, ctx, note: "metro, buses, the odd taxi")
        }
        if r.autoStyle {
            Text("I picked \(r.style.title.lowercased()) so there's enough left for each day. Change it above if you'd rather.")
                .font(.footnote).foregroundStyle(Theme.inkSoft).fixedSize(horizontal: false, vertical: true)
        }
        whereToSleep(r, ctx)
        if r.left < 0, !r.savings.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                Kicker("Ways to make it fit")
                ForEach(Array(r.savings.prefix(3))) { tip in
                    HStack(alignment: .firstTextBaseline) {
                        Image(systemName: "arrow.down.right").font(.footnote).foregroundStyle(Theme.accent)
                        Text(tip.text).font(.subheadline).foregroundStyle(Theme.ink)
                        Spacer()
                        Text("saves ~\(ctx.money(tip.saves))").font(.footnote.monospacedDigit()).foregroundStyle(Theme.inkSoft)
                    }
                    .accessibilityElement(children: .combine)
                }
            }
        }
        Hairline()
        Kicker("Day by day")
        ForEach(r.days) { day in
            dayBlock(day.title, day.stops, ctx)
        }
        Button {
            save(r, ctx)
        } label: { Label("Save this trip", systemImage: "suitcase").frame(maxWidth: .infinity) }
        .buttonStyle(InkButtonStyle())
        Text("Places © OpenStreetMap contributors").font(.caption2).foregroundStyle(Theme.inkSoft)
    }

    @ViewBuilder
    private func whereToSleep(_ r: TripResult, _ ctx: Ctx) -> some View {
        let checkin = r.days.first?.key ?? ctx.clock.dayKey(start)
        let checkout = r.days.last?.key ?? ctx.clock.dayKey(end)
        VStack(alignment: .leading, spacing: 10) {
            Kicker("Where to sleep")
            if let area = r.stayArea {
                Text("Stay around \(area). It's the closest neighbourhood to most of your plan.")
                    .font(.subheadline).foregroundStyle(Theme.ink).fixedSize(horizontal: false, vertical: true)
            }
            ForEach(r.stays) { s in
                HStack(alignment: .center, spacing: 12) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(s.name).font(.serif(.body, weight: .semibold)).foregroundStyle(Theme.ink)
                        Text(s.line(in: r.city))
                            .font(.caption).foregroundStyle(Theme.inkSoft)
                    }
                    Spacer()
                    if let url = StayLinks.search("\(s.name), \(r.entry.name)", checkin: checkin, checkout: checkout, style: nil, placement: .stay) {
                        Button("Prices") { openURL(url) }
                            .font(.footnote).foregroundStyle(Theme.accent).frame(minHeight: 44)
                            .accessibilityLabel("Check prices for \(s.name) on Booking.com")
                    }
                }
                .accessibilityElement(children: .combine)
            }
            if let url = StayLinks.search([r.stayArea, r.entry.name].compactMap { $0 }.joined(separator: ", "),
                                          checkin: checkin, checkout: checkout, style: r.style, placement: .area) {
                Button { openURL(url) } label: {
                    Label("\(r.style.lookFor)\(r.stayArea.map { " in \($0)" } ?? "")", systemImage: "bed.double").frame(maxWidth: .infinity)
                }
                .buttonStyle(InkButtonStyle(filled: false))
            }
            Text("\(r.stays.isEmpty ? "" : "Picked from the map, not by price. ")Prices and free beds are on Booking.com, which opens outside the app.\(StayLinks.isAffiliate ? " If you book through these links, Semester Wallet may earn a commission. It costs you nothing extra and doesn't change what we suggest." : "")")
                .font(.caption).foregroundStyle(Theme.inkSoft).fixedSize(horizontal: false, vertical: true)
        }
        .padding(.vertical, 6)
    }

    private func costRow(_ title: String, _ amount: Double, _ ctx: Ctx, note: String?) -> some View {
        HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 1) {
                Text(title).font(.subheadline).foregroundStyle(Theme.ink)
                if let note { Text(note).font(.caption).foregroundStyle(Theme.inkSoft) }
            }
            Spacer()
            Text(ctx.money(amount)).font(.subheadline.monospacedDigit()).foregroundStyle(Theme.ink)
        }
        .padding(.vertical, 8)
        .accessibilityElement(children: .combine)
    }

    private func dayBlock(_ title: String, _ stops: [TripStop], _ ctx: Ctx) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                Text(title).font(.serif(.title3)).foregroundStyle(Theme.ink)
                Spacer()
                Text(ctx.money(stops.reduce(0) { $0 + $1.cost })).font(.footnote.monospacedDigit()).foregroundStyle(Theme.inkSoft)
            }
            if stops.isEmpty {
                Text("A free day to wander.").font(.footnote).foregroundStyle(Theme.inkSoft)
            }
            ForEach(stops) { s in
                HStack(alignment: .top, spacing: 12) {
                    Text(hhmm(s.start)).font(.footnote.monospacedDigit()).foregroundStyle(Theme.inkSoft).frame(width: 44, alignment: .leading)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(s.name).font(.serif(.body, weight: .semibold)).foregroundStyle(Theme.ink)
                        Text([DaySlot(rawValue: s.slot)?.title, s.area, s.cost < 0.5 ? "free" : "~\(ctx.money(s.cost))"].compactMap { $0 }.joined(separator: " · "))
                            .font(.caption).foregroundStyle(Theme.inkSoft)
                        Text(s.reason.prefix(1).uppercased() + s.reason.dropFirst())
                            .font(.footnote.italic()).foregroundStyle(Theme.ink).fixedSize(horizontal: false, vertical: true)
                    }
                }
                .accessibilityElement(children: .combine)
            }
        }
        .padding(.vertical, 6)
    }

    private func save(_ r: TripResult, _ ctx: Ctx) {
        let trip = Trip(cityId: r.city.id, cityName: r.entry.name,
                        startDay: r.days.first?.key ?? ctx.clock.dayKey(start), endDay: r.days.last?.key ?? ctx.clock.dayKey(end),
                        transport: r.travel, budget: r.budget, style: r.style.rawValue, stops: r.days.flatMap(\.stops), estimate: r.total,
                        stayArea: r.stayArea)
        store.data.trips.append(trip)
        store.moment = Moment(kicker: "Trip saved", title: "\(r.entry.name) is on the calendar.")
        result = nil
        viewing = trip
    }

    // MARK: saved trips

    @ViewBuilder
    private func yourTrips(_ ctx: Ctx) -> some View {
        let trips = store.data.trips.sorted { $0.startDay < $1.startDay }
        if !trips.isEmpty {
            Hairline()
            Kicker("Your trips")
            ForEach(trips) { t in
                HStack {
                    Button { viewing = t } label: {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(t.cityName).font(.serif(.body, weight: .semibold)).foregroundStyle(Theme.ink)
                            Text(Self.when(t, ctx) + (t.budget.map { " · \(ctx.money($0)) budget" } ?? ""))
                                .font(.caption).foregroundStyle(Theme.inkSoft)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    Button { store.data.trips.removeAll { $0.id == t.id } } label: {
                        Image(systemName: "trash").foregroundStyle(Theme.inkSoft).frame(width: 44, height: 44)
                    }
                    .accessibilityLabel("Delete trip to \(t.cityName)")
                }
                Hairline()
            }
        }
    }

    static func when(_ t: Trip, _ ctx: Ctx) -> String {
        let today = ctx.clock.todayKey
        if t.endDay < today { return "Done" }
        if t.startDay <= today { return "Happening now" }
        guard let a = ctx.clock.date(fromKey: today), let b = ctx.clock.date(fromKey: t.startDay) else { return t.startDay }
        let n = Calendar.current.dateComponents([.day], from: a, to: b).day ?? 0
        return n == 1 ? "Tomorrow" : "In \(n) days"
    }

    @ViewBuilder
    private func savedTrip(_ t: Trip, _ ctx: Ctx) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Kicker(Self.when(t, ctx))
            if let budget = t.budget, let est = t.estimate {
                Text(budget - est >= 0 ? "\(ctx.money(budget - est)) to spare" : "About \(ctx.money(est - budget)) over")
                    .font(.serif(.title)).foregroundStyle(budget - est >= 0 ? Theme.positive : Theme.ink)
                Text("About \(ctx.money(est)) all in, against your \(ctx.money(budget)).\(t.style.flatMap { TripStyle(rawValue: $0) }.map { " Sleeping: \($0.stay.lowercased())." } ?? "")")
                    .font(.footnote).foregroundStyle(Theme.inkSoft).fixedSize(horizontal: false, vertical: true)
            } else {
                Text("\(t.startDay) → \(t.endDay)").font(.footnote).foregroundStyle(Theme.inkSoft)
            }
        }
        if t.endDay >= ctx.clock.todayKey, let style = t.style.flatMap({ TripStyle(rawValue: $0) }),
           let url = StayLinks.search([t.stayArea, t.cityName].compactMap { $0 }.joined(separator: ", "),
                                      checkin: t.startDay, checkout: t.endDay, style: style) {
            Button { openURL(url) } label: {
                Label("\(style.lookFor)\(t.stayArea.map { " in \($0)" } ?? "")", systemImage: "bed.double").frame(maxWidth: .infinity)
            }
            .buttonStyle(InkButtonStyle(filled: false))
        }
        let stops = t.stops ?? []
        if stops.isEmpty {
            Text("This trip was saved before the planner. Plan it again to get days and a budget.")
                .font(.footnote).foregroundStyle(Theme.inkSoft)
        } else {
            let days = Dictionary(grouping: stops, by: \.day).keys.sorted().map { k in
                TripDay(key: k, title: ctx.clock.dayTitle(k), stops: stops.filter { $0.day == k }.sorted { $0.start < $1.start })
            }
            ForEach(days) { d in
                dayBlock(d.title, d.stops, ctx)
            }
        }
        Button {
            destination = t.cityId
            budgetText = t.budget.map { String(Int(ctx.money.convert($0).rounded())) } ?? ""
            travelText = t.transport > 0 ? String(Int(ctx.money.convert(t.transport).rounded())) : ""
            if let a = ctx.clock.date(fromKey: t.startDay) { start = a }
            if let b = ctx.clock.date(fromKey: t.endDay) { end = b }
            style = t.style.flatMap { TripStyle(rawValue: $0) }
            viewing = nil
        } label: { Label("Change this trip", systemImage: "pencil").frame(maxWidth: .infinity) }
        .buttonStyle(InkButtonStyle(filled: false))
    }

    private func defaultWeekend(_ ctx: Ctx) {
        let wd = ctx.clock.weekdayIndex(ctx.clock.now)
        let fri = ctx.clock.addDays((4 - wd + 7) % 7 == 0 && wd != 4 ? 7 : (4 - wd + 7) % 7, to: ctx.clock.startOfDay(ctx.clock.now))
        start = fri
        end = ctx.clock.addDays(2, to: fri)
    }
}

/// On Today: the next trip, or a way to plan one.
struct TripCard: View {
    @Environment(AppStore.self) private var store
    @Environment(CityStore.self) private var cities
    @State private var open = false

    var body: some View {
        let ctx = Ctx(store, cities)
        let next = store.data.trips.filter { $0.endDay >= ctx.clock.todayKey }.min { $0.startDay < $1.startDay }
        Button { open = true } label: {
            HStack(spacing: 14) {
                Image(systemName: "suitcase.rolling")
                    .font(.system(size: 24))
                    .foregroundStyle(Theme.accent)
                    .frame(width: 40)
                VStack(alignment: .leading, spacing: 2) {
                    Kicker(next == nil ? "Trips" : "Next trip")
                    if let t = next {
                        Text("\(t.cityName) · \(TripsView.when(t, ctx).lowercased())").font(.serif(.title3)).foregroundStyle(Theme.ink)
                        if let b = t.budget { Text("\(ctx.money(b)) budget").font(.footnote).foregroundStyle(Theme.inkSoft) }
                    } else {
                        Text("Plan a trip").font(.serif(.title3)).foregroundStyle(Theme.ink)
                        Text("Say where and your budget. I'll plan the days.").font(.footnote).foregroundStyle(Theme.inkSoft)
                    }
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").font(.footnote).foregroundStyle(Theme.inkSoft)
            }
            .padding(20)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityHint("Opens the trip planner")
        .sheet(isPresented: $open) { TripsView() }
    }
}
