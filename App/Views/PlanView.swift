import SwiftUI

struct PlanView: View {
    @Environment(AppStore.self) private var store
    @Environment(CityStore.self) private var cities
    @Environment(\.openPlace) private var openPlace
    @State private var selectedDay: String?
    @State private var showAdd = false
    @State private var memoryDraft: JournalDraft?
    @State private var mood: Mood?
    @State private var moodNote = ""
    @State private var showTrips = false
    @State private var slowDayKey: String?
    @State private var showAllFirsts = false

    var body: some View {
        let ctx = Ctx(store, cities)
        let day = selectedDay ?? ctx.clock.todayKey
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                if let id = ctx.city?.id, InkArt.exists("cover-\(id)") {
                    InkArt(name: "cover-\(id)", opacity: 0.9)
                        .frame(maxWidth: .infinity)
                        .padding(.horizontal, 12)
                        .padding(.top, 12)
                        .padding(.bottom, -8) // the drawing fades out at its foot; let "Today" sit closer
                }
                dayStrip(ctx, day: day)
                timeline(ctx, day: day)
                Hairline()
                if day == ctx.clock.todayKey { tonight(ctx); Hairline() }
                if day == ctx.clock.todayKey && showCheckIn(ctx) { checkIn(ctx); Hairline() }
                slowDay(ctx)
                Hairline()
                season(ctx)
                Hairline()
                weekends(ctx)
                OSMCredit().padding(.horizontal, 20).padding(.bottom, 24)
            }
        }
        .scrollIndicators(.hidden)
        .sheet(isPresented: $showAdd) { AddPlanSheet(day: day).presentationDetents([.large]) }
        .sheet(item: $memoryDraft) { JournalEditor(draft: $0) }
        .sheet(isPresented: $showTrips) { TripsView() }
    }

    // MARK: Day strip (this week)

    private func dayStrip(_ ctx: Ctx, day: String) -> some View {
        let start = ctx.clock.weekStart(ctx.clock.now)
        let keys = (0..<7).map { ctx.clock.dayKey(ctx.clock.addDays($0, to: start)) }
        let planned = Set(store.data.plan.map(\.day))
        return VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 3) {
                    Kicker(day == ctx.clock.todayKey ? "Today" : "My week")
                    Text(ctx.clock.dayTitle(day)).font(.serif(.title2)).foregroundStyle(Theme.ink)
                }
                Spacer()
                ShareLink(item: SharePayload.dayPlan(ctx: ctx, day: day).shareText) {
                    Image(systemName: "square.and.arrow.up").font(.system(size: 16)).foregroundStyle(Theme.inkSoft).frame(width: 44, height: 44)
                }
                .accessibilityLabel("Share this day's plan")
            }
            HStack(spacing: 0) {
                ForEach(keys, id: \.self) { k in
                    let d = ctx.clock.date(fromKey: k) ?? Date()
                    let on = k == day
                    Button { selectedDay = k } label: {
                        VStack(spacing: 4) {
                            Text(ctx.clock.format(d, "EEEEE")).font(.caption2).foregroundStyle(Theme.inkSoft)
                            Text(ctx.clock.format(d, "d")).font(.serif(.body, weight: on ? .semibold : .regular)).monospacedDigit()
                                .foregroundStyle(on ? Theme.paper : (k == ctx.clock.todayKey ? Theme.brass : Theme.ink))
                                .frame(width: 32, height: 32)
                                .background(Circle().fill(on ? Theme.ink : Color.clear))
                            Circle().fill(planned.contains(k) ? Theme.brassFill : Color.clear).frame(width: 4, height: 4)
                        }
                        .frame(maxWidth: .infinity, minHeight: 60)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(ctx.clock.dayTitle(k) + (planned.contains(k) ? ", has plans" : ""))
                    .accessibilityAddTraits(on ? .isSelected : [])
                }
            }
        }
        .padding(.horizontal, 20)
        .padding(.top, 18)
    }

    // MARK: Timeline

    private enum Entry: Identifiable {
        case item(PlanItem)
        case event(ProgramEvent)
        case sunset(Int, Place?)
        case free(Int, Int)
        var id: String {
            switch self {
            case .item(let i): return i.id.uuidString
            case .event(let e): return e.id.uuidString
            case .sunset(let m, _): return "sunset\(m)"
            case .free(let a, let b): return "free\(a)-\(b)"
            }
        }
        var start: Int {
            switch self {
            case .item(let i): return i.start
            case .event(let e): return e.start
            case .sunset(let m, _): return m
            case .free(let a, _): return a
            }
        }
    }

    private func sunsetSpot(_ ctx: Ctx) -> Place? {
        guard let city = ctx.city else { return nil }
        let candidates = city.places.filter { $0.kind == "viewpoint" }
        let pool = candidates.isEmpty ? city.places.filter { $0.kind == "beach" || ($0.kind == "park" && $0.percentile > 85) } : candidates
        return pool.filter { ctx.walk($0) <= 40 }.max { a, b in
            (Double(a.percentile) - Double(ctx.walk(a)) * 1.2) < (Double(b.percentile) - Double(ctx.walk(b)) * 1.2)
        } ?? pool.min { ctx.walk($0) < ctx.walk($1) }
    }

    private func entries(_ ctx: Ctx, day: String) -> [Entry] {
        var out: [Entry] = store.data.plan.filter { $0.day == day }.map { .item($0) }
        out += store.data.events.filter { $0.day == day }.map { .event($0) }
        if let city = ctx.city, let date = ctx.clock.date(fromKey: day), day >= ctx.clock.todayKey,
           case .time(let t) = Sun.sunset(on: date.addingTimeInterval(12 * 3600), lat: city.centerLat, lon: city.centerLon, tz: city.timeZone) {
            out.append(.sunset(CityClock(tz: city.timeZone, now: t).minuteOfDay, sunsetSpot(ctx)))
        }
        // free blocks of two hours or more between 09:00 and 23:00
        let busy = out.compactMap { e -> (Int, Int)? in
            switch e {
            case .item(let i): return (i.start, i.end)
            case .event(let ev): return (ev.start, ev.end ?? ev.start + 90)
            default: return nil
            }
        }.sorted { $0.0 < $1.0 }
        var cursor = 9 * 60
        if day == ctx.clock.todayKey { cursor = max(cursor, ((ctx.clock.minuteOfDay + 29) / 30) * 30) }
        var frees: [(Int, Int)] = []
        for (a, b) in busy {
            if a - cursor >= 120 { frees.append((cursor, a)) }
            cursor = max(cursor, b)
        }
        if 23 * 60 - cursor >= 120 { frees.append((cursor, 23 * 60)) }
        out += frees.prefix(2).map { .free($0.0, $0.1) }
        return out.sorted { $0.start < $1.start }
    }

    private func timeline(_ ctx: Ctx, day: String) -> some View {
        let list = entries(ctx, day: day)
        return VStack(alignment: .leading, spacing: 0) {
            ForEach(list) { e in
                HStack(alignment: .top, spacing: 12) {
                    Text(hhmm(e.start))
                        .font(.system(.footnote, design: .serif).monospacedDigit())
                        .foregroundStyle(Theme.inkSoft)
                        .frame(width: 44, alignment: .leading)
                        .padding(.top, 2)
                    VHairline()
                    entryView(ctx, e, day: day)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .padding(.vertical, 2)
            }
            if list.allSatisfy({ if case .free = $0 { return true }; if case .sunset = $0 { return true }; return false }) {
                Text("Nothing planned yet. Free time is allowed.")
                    .font(.footnote).foregroundStyle(Theme.inkSoft).padding(.top, 6)
            }
            Button { showAdd = true } label: {
                Label("Add to \(day == ctx.clock.todayKey ? "today" : "this day")", systemImage: "plus")
            }
            .buttonStyle(QuietButtonStyle())
            .padding(.top, 4)
        }
        .padding(.horizontal, 20)
        .padding(.top, 14)
        .padding(.bottom, 18)
    }

    @ViewBuilder
    private func entryView(_ ctx: Ctx, _ e: Entry, day: String) -> some View {
        switch e {
        case .item(let item):
            let place = item.placeId.flatMap { cities.places[$0] }
            HStack(alignment: .top, spacing: 10) {
                if let place { CategoryTile(category: place.category, size: 30) }
                else {
                    Image(systemName: item.kind == .wander ? "figure.walk" : "pencil")
                        .font(.system(size: 14)).foregroundStyle(Theme.inkSoft).frame(width: 30, height: 30)
                        .overlay(RoundedRectangle(cornerRadius: 3).strokeBorder(Theme.rule, lineWidth: 0.5))
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(item.kind == .wander ? "Wander · \(item.areaName ?? "somewhere new")" : item.title)
                        .font(.serif(.body, weight: .medium)).foregroundStyle(Theme.ink)
                        .strikethrough(item.done, color: Theme.inkSoft)
                    Text(itemDetail(ctx, item, place: place)).font(.footnote).foregroundStyle(Theme.inkSoft)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
                Menu {
                    if let place { Button("Open place") { openPlace(place) } }
                    Button(item.done ? "Not done" : "Mark done") { store.toggleDone(item.id) }
                    Button("Remove", role: .destructive) { store.removePlan(item.id) }
                } label: {
                    Image(systemName: "ellipsis").foregroundStyle(Theme.inkSoft).frame(width: 40, height: 40)
                }
                .accessibilityLabel("Options for \(item.title)")
            }
            .contentShape(Rectangle())
            .onTapGesture { if let place { openPlace(place) } }
            .padding(.vertical, 8)
        case .event(let ev):
            VStack(alignment: .leading, spacing: 2) {
                Text(ev.title).font(.serif(.body, weight: .medium)).foregroundStyle(Theme.ink)
                Text(["Program event", ev.location, ev.cost.map { ctx.money($0) }].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · "))
                    .font(.footnote).foregroundStyle(Theme.inkSoft)
            }
            .padding(.vertical, 8)
        case .sunset(let m, let spot):
            Button { if let spot { openPlace(spot) } } label: {
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Image(systemName: "sun.horizon").foregroundStyle(Theme.brass)
                        Text("Sunset \(hhmm(m))").font(.serif(.body, weight: .medium)).foregroundStyle(Theme.ink)
                    }
                    if let spot {
                        let walk = ctx.walk(spot)
                        Text("Be at \(spot.name) by \(hhmm(max(0, m - 20))) · \(Geo.walkLabel(walk)) from \(ctx.homeName)")
                            .font(.footnote).foregroundStyle(Theme.inkSoft).multilineTextAlignment(.leading)
                    }
                }
                .padding(.vertical, 8)
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        case .free(let a, let b):
            freeBlock(ctx, a, b, day: day)
        }
    }

    private func itemDetail(_ ctx: Ctx, _ item: PlanItem, place: Place?) -> String {
        var bits: [String] = []
        bits.append("\(hhmm(item.start))–\(hhmm(item.end))")
        if item.kind == .wander { bits.append("Protected free time, no destination") }
        else if let a = item.areaName { bits.append(a) }
        if let place, !place.free { bits.append(ctx.spendText(place)) }
        if !item.note.isEmpty { bits.append(item.note) }
        if item.slowDay { bits.append("Slow day") }
        return bits.joined(separator: " · ")
    }

    private func freeBlock(_ ctx: Ctx, _ a: Int, _ b: Int, day: String) -> some View {
        let evening = a >= 18 * 60 || (b >= 20 * 60 && b - a <= 240)
        let suggestion: Place? = {
            guard let rec = ctx.recommender(), let city = ctx.city else { return nil }
            let pool = city.places.filter { evening ? ($0.category == .food || $0.isGoingOut) : ($0.category == .culture || $0.category == .coffee || $0.category == .shops || $0.category == .outdoors) }
            return rec.recommend(from: pool, limit: 1).first?.place
        }()
        let area = nextArea(ctx)
        return VStack(alignment: .leading, spacing: 6) {
            Text("Free \(hhmm(a))–\(hhmm(b))").font(.serif(.body)).foregroundStyle(Theme.inkSoft)
            HStack(spacing: 8) {
                if let area, !evening {
                    Button {
                        store.addPlan(PlanItem(day: day, start: a, end: min(b, a + 150), kind: .wander, title: "Wander", areaName: area.name))
                    } label: {
                        Label("Wander \(area.name)", systemImage: "figure.walk").lineLimit(1)
                    }
                    .buttonStyle(InkButtonStyle(filled: false, tint: Theme.ink))
                    .font(.footnote)
                }
                if let s = suggestion {
                    Button {
                        store.addPlan(PlanItem(day: day, start: evening ? max(a, 20 * 60) : a, end: (evening ? max(a, 20 * 60) : a) + 90, kind: .place, title: s.name, placeId: s.id, areaName: ctx.areaName(s)))
                    } label: {
                        Label(s.name, systemImage: s.category.icon).lineLimit(1)
                    }
                    .buttonStyle(InkButtonStyle(filled: false, tint: Theme.ink))
                    .font(.footnote)
                }
            }
        }
        .padding(.vertical, 8)
    }

    // MARK: Tonight

    private func tonight(_ ctx: Ctx) -> some View {
        let m = ctx.clock.minuteOfDay
        let label = m < 11 * 60 ? "This morning" : m < 17 * 60 ? "This afternoon" : "Tonight"
        let left = ctx.budget.leftToday
        var recs: [Recommendation] = []
        if let rec = ctx.recommender(), let city = ctx.city {
            var pool = city.places
            if ctx.budget.isSet && left <= 0 { pool = pool.filter { $0.free || $0.spend <= max(ctx.budget.daily * 0.3, 0) } }
            else if ctx.budget.isSet { pool = pool.filter { $0.spend <= max(left, 0) * 1.15 || $0.free } }
            recs = rec.recommend(from: pool, context: .tonight, limit: 4)
        }
        let line: String = {
            guard ctx.budget.isSet else { return "Set a budget to see what fits." }
            if left <= 0 { return "Today's figure is spent, so here are free and very cheap ideas." }
            return "\(ctx.money(left)) left today · \(hhmm(m)) in \(ctx.city?.name ?? "town")"
        }()
        return SectionBlock(kicker: label, title: "Worth going to now") {
            Text(line).font(.footnote).foregroundStyle(Theme.inkSoft)
            if recs.isEmpty {
                EmptyNote(title: "Not much is open right now.", detail: "Try Discover for tomorrow, or have an early night.")
            }
            ForEach(recs) { r in
                Button { openPlace(r.place) } label: { PlaceRow(place: r.place, ctx: ctx, reason: r.reason) }
                    .buttonStyle(.plain)
                if r.id != recs.last?.id { Hairline() }
            }
        }
    }

    // MARK: Slow day

    private func nextSlowDayKey(_ ctx: Ctx) -> String {
        // a slow day needs a morning: today if it's still early, otherwise the next weekend day
        let wd = ctx.clock.weekdayIndex(ctx.clock.now)
        let early = ctx.clock.minuteOfDay < (wd >= 5 ? 13 * 60 : 10 * 60)
        if early { return ctx.clock.todayKey }
        let ahead = wd == 5 ? 1 : wd == 6 ? 6 : 5 - wd
        return ctx.clock.addDays(ahead, toKey: ctx.clock.todayKey)
    }

    private func nextArea(_ ctx: Ctx) -> (name: String, index: Int, walk: Int)? {
        guard let city = ctx.city, !city.areas.isEmpty else { return nil }
        let explored = store.exploredAreas(cityId: city.id)
        let home = ctx.home
        let options = city.areas.enumerated().filter { !explored.contains($0.offset) && $0.element.c >= 5 }
        guard let best = options.min(by: { Geo.metres(home.lat, home.lon, $0.element.y, $0.element.x) < Geo.metres(home.lat, home.lon, $1.element.y, $1.element.x) }) else { return nil }
        return (best.element.n, best.offset, Geo.walkMinutes(Geo.metres(home.lat, home.lon, best.element.y, best.element.x)))
    }

    private func buildSlowDay(_ ctx: Ctx, day: String, shuffle: Bool) {
        guard let city = ctx.city else { return }
        store.data.plan.removeAll { $0.day == day && $0.slowDay }
        let explored = store.exploredAreas(cityId: city.id)
        let home = ctx.home
        let areas = city.areas.enumerated().filter { $0.element.c >= 5 }
        let fresh = areas.filter { !explored.contains($0.offset) }
        let pickFrom = (fresh.isEmpty ? areas : fresh).sorted {
            Geo.metres(home.lat, home.lon, $0.element.y, $0.element.x) < Geo.metres(home.lat, home.lon, $1.element.y, $1.element.x)
        }
        let area = shuffle ? pickFrom.prefix(5).randomElement() : pickFrom.first
        let rec = ctx.recommender()
        func best(_ test: (Place) -> Bool, near: (Double, Double)?) -> Place? {
            var pool = city.places.filter(test)
            if let near { pool = pool.filter { Geo.metres(near.0, near.1, $0.lat, $0.lon) < 1800 } }
            if pool.isEmpty { pool = city.places.filter(test) }
            let spots = pool.filter { store.isYourSpot($0.id) }
            if !shuffle, let s = spots.first { return s }
            let ranked = pool.sorted { (rec?.score($0, mode: .everyday, minute: 10 * 60) ?? 0) > (rec?.score($1, mode: .everyday, minute: 10 * 60) ?? 0) }
            return shuffle ? ranked.prefix(5).randomElement() : ranked.first
        }
        let near = area.map { ($0.element.y, $0.element.x) }
        var items: [PlanItem] = []
        if let c = best({ $0.category == .coffee && !$0.chain }, near: (home.lat, home.lon)) {
            items.append(PlanItem(day: day, start: 9 * 60 + 30, end: 11 * 60, kind: .place, title: c.name, placeId: c.id, areaName: city.areaName(c.area), note: "Café morning", slowDay: true))
        }
        if let area {
            items.append(PlanItem(day: day, start: 11 * 60 + 15, end: 13 * 60 + 45, kind: .wander, title: "Wander", areaName: area.element.n, slowDay: true))
        }
        if let a = best({ ["museum", "gallery", "market", "garden", "bookshop"].contains($0.kind) && $0.price <= 2 }, near: near) {
            items.append(PlanItem(day: day, start: 15 * 60, end: 16 * 60 + 30, kind: .place, title: a.name, placeId: a.id, areaName: city.areaName(a.area), note: "One gentle anchor", slowDay: true))
        }
        let date = ctx.clock.date(fromKey: day)?.addingTimeInterval(12 * 3600) ?? Date()
        if case .time(let t) = Sun.sunset(on: date, lat: city.centerLat, lon: city.centerLon, tz: city.timeZone), let spot = sunsetSpot(ctx) {
            let m = CityClock(tz: city.timeZone, now: t).minuteOfDay
            items.append(PlanItem(day: day, start: m - 30, end: m + 20, kind: .place, title: spot.name, placeId: spot.id, areaName: city.areaName(spot.area), note: "Sunset spot", slowDay: true))
        }
        store.data.plan.append(contentsOf: items)
        selectedDay = day
    }

    private func slowDay(_ ctx: Ctx) -> some View {
        let day = slowDayKey ?? nextSlowDayKey(ctx)
        let existing = store.data.plan.filter { $0.day == day && $0.slowDay }.sorted { $0.start < $1.start }
        let dayName = day == ctx.clock.todayKey ? "today" : day == ctx.clock.addDays(1, toKey: ctx.clock.todayKey) ? "tomorrow" : (ctx.clock.date(fromKey: day).map { ctx.clock.format($0, "EEEE") } ?? "")
        return SectionBlock(kicker: "Slow days", title: "A slow day") {
            Text("A café morning, a wander with no destination, one gentle anchor and a sunset spot. Nothing to rush.")
                .font(.subheadline).foregroundStyle(Theme.inkSoft).fixedSize(horizontal: false, vertical: true)
            if existing.isEmpty {
                Button { buildSlowDay(ctx, day: day, shuffle: false) } label: {
                    Text("Build a slow day for \(dayName)").frame(maxWidth: .infinity)
                }
                .buttonStyle(InkButtonStyle())
            } else {
                VStack(alignment: .leading, spacing: 8) {
                    ForEach(existing) { i in
                        HStack(spacing: 10) {
                            Text(hhmm(i.start)).font(.system(.footnote, design: .serif).monospacedDigit()).foregroundStyle(Theme.inkSoft).frame(width: 44, alignment: .leading)
                            Text(i.kind == .wander ? "Wander · \(i.areaName ?? "")" : i.title).font(.subheadline).foregroundStyle(Theme.ink)
                            Spacer()
                            Text(i.note).font(.caption).foregroundStyle(Theme.inkSoft)
                        }
                    }
                }
                HStack {
                    Button("Shuffle") { buildSlowDay(ctx, day: day, shuffle: true) }.buttonStyle(InkButtonStyle(filled: false))
                    Button("See it on \(dayName)") { selectedDay = day }.buttonStyle(QuietButtonStyle())
                    Spacer()
                    Button("Clear") { store.data.plan.removeAll { $0.day == day && $0.slowDay } }.buttonStyle(QuietButtonStyle(tint: Theme.inkSoft))
                }
            }
        }
    }

    // MARK: Evening check-in

    private func showCheckIn(_ ctx: Ctx) -> Bool {
        let today = ctx.clock.todayKey
        return ctx.clock.minuteOfDay >= 19 * 60
            && !store.data.checkins.contains { $0.day == today }
            && store.data.dismissed["checkin-\(today)"] == nil
    }

    private func checkIn(_ ctx: Ctx) -> some View {
        let today = ctx.clock.todayKey
        let todays = store.data.visits.filter { ctx.clock.dayKey($0.date) == today }
        return SectionBlock(kicker: "Evening check-in", title: "How was today?") {
            HStack(spacing: 8) {
                ForEach(Mood.allCases, id: \.self) { m in
                    Chip(title: m.title, selected: mood == m) { mood = m }
                }
            }
            TextField("One line to remember it by (optional)", text: $moodNote, axis: .vertical)
                .font(.serif(.body))
                .padding(.vertical, 10)
                .overlay(alignment: .bottom) { Hairline() }
            HStack {
                Button("Save") {
                    guard let mood else { return }
                    store.data.checkins.append(CheckIn(day: today, mood: mood, note: moodNote))
                    if !moodNote.trimmingCharacters(in: .whitespaces).isEmpty {
                        store.addJournal(JournalEntry(date: Date(), placeId: todays.last?.placeId, placeName: todays.last?.placeName, line: moodNote))
                    }
                    self.mood = nil
                    moodNote = ""
                }
                .buttonStyle(InkButtonStyle())
                .disabled(mood == nil)
                .opacity(mood == nil ? 0.5 : 1)
                Button("Not now") { store.data.dismissed["checkin-\(today)"] = Date() }
                    .buttonStyle(QuietButtonStyle(tint: Theme.inkSoft))
            }
            Text("A line you write here goes into your journal. It never leaves this phone.")
                .font(.caption).foregroundStyle(Theme.inkSoft)
        }
    }

    // MARK: Season nudges

    @ViewBuilder
    private func season(_ ctx: Ctx) -> some View {
        let b = ctx.budget
        let early: Bool = { if case .before = b.phase { return true }; return b.weekNumber <= 4 }()
        let late = b.phase == .during && b.weekCount - b.weekNumber < 3
        if late { beforeYouLeave(ctx) } else { firsts(ctx, expanded: early || showAllFirsts) }
    }

    private func firsts(_ ctx: Ctx, expanded: Bool) -> some View {
        let done = Firsts.all.filter { store.data.firsts[$0.id] != nil }.count
        return SectionBlock(kicker: "Firsts · \(done) of \(Firsts.all.count)", title: expanded ? "Your firsts" : nil) {
            if expanded {
                Text("The small milestones of a new city. Tick one off and keep a line about it.")
                    .font(.subheadline).foregroundStyle(Theme.inkSoft)
                VStack(spacing: 0) {
                    ForEach(Firsts.all) { f in
                        let isDone = store.data.firsts[f.id] != nil
                        Button {
                            store.toggleFirst(f.id)
                            if !isDone { memoryDraft = JournalDraft(firstId: f.id, prompt: f.prompt) }
                        } label: {
                            HStack(spacing: 12) {
                                Image(systemName: isDone ? "checkmark.circle.fill" : "circle")
                                    .font(.system(size: 20)).foregroundStyle(isDone ? Theme.brass : Theme.ruleStrong)
                                Text(f.title).font(.subheadline).foregroundStyle(isDone ? Theme.inkSoft : Theme.ink)
                                Spacer()
                            }
                            .frame(minHeight: 44)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(isDone ? .isSelected : [])
                        Hairline()
                    }
                }
            } else {
                HStack {
                    Text(Firsts.all.first { store.data.firsts[$0.id] == nil }.map { "Next, maybe: \($0.title.lowercased())." } ?? "Every first is done. Not bad.")
                        .font(.subheadline).foregroundStyle(Theme.ink)
                    Spacer()
                    Button("See all") { showAllFirsts = true }.buttonStyle(QuietButtonStyle())
                }
            }
        }
    }

    private func beforeYouLeave(_ ctx: Ctx) -> some View {
        let wants = store.data.saved.filter { $0.cityId == store.cityId }.compactMap { cities.places[$0.placeId] }
        let unfinished = Firsts.all.filter { store.data.firsts[$0.id] == nil }
        return SectionBlock(kicker: "Last weeks", title: "Before you leave") {
            Text("Built from the places you saved and the firsts still open. No rush, just a reminder.")
                .font(.subheadline).foregroundStyle(Theme.inkSoft)
            ForEach(wants.prefix(6)) { p in
                Button { openPlace(p) } label: { PlaceRow(place: p, ctx: ctx) }.buttonStyle(.plain)
                Hairline()
            }
            ForEach(unfinished.prefix(4)) { f in
                Button {
                    store.toggleFirst(f.id)
                    memoryDraft = JournalDraft(firstId: f.id, prompt: f.prompt)
                } label: {
                    HStack { Image(systemName: "circle").foregroundStyle(Theme.ruleStrong); Text(f.title).foregroundStyle(Theme.ink); Spacer() }
                        .font(.subheadline).frame(minHeight: 44).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
    }

    // MARK: Weekends & trips

    private func weekends(_ ctx: Ctx) -> some View {
        let n = ctx.budget.weekendsLeft
        let trips = store.data.trips.filter { $0.endDay >= ctx.clock.todayKey }.sorted { $0.startDay < $1.startDay }
        return SectionBlock(kicker: "Weekends", title: n == 1 ? "1 weekend left" : "\(n) weekends left") {
            Text(n > 6 ? "Plenty of room for a few trips and some very good nights." : n > 0 ? "Enough for the things you'd regret skipping." : "The semester's weekends are behind you. Hope they were good ones.")
                .font(.subheadline).foregroundStyle(Theme.inkSoft)
            ForEach(trips) { t in
                HStack {
                    Image(systemName: "suitcase").foregroundStyle(Theme.inkSoft)
                    Text(t.cityName).font(.serif(.body)).foregroundStyle(Theme.ink)
                    Spacer()
                    Text(ctx.clock.date(fromKey: t.startDay).map { ctx.clock.format($0, "EEEdMMM") } ?? t.startDay).font(.footnote).foregroundStyle(Theme.inkSoft)
                }
                .frame(minHeight: 36)
            }
            Button { showTrips = true } label: { Text("Plan a weekend trip").frame(maxWidth: .infinity) }
                .buttonStyle(InkButtonStyle(filled: false))
        }
    }
}

struct JournalDraft: Identifiable {
    let id = UUID()
    var placeId: String? = nil
    var placeName: String? = nil
    var firstId: String? = nil
    var prompt: String? = nil
}

// MARK: - Add to a day

struct AddPlanSheet: View {
    let day: String
    @Environment(AppStore.self) private var store
    @Environment(CityStore.self) private var cities
    @Environment(\.dismiss) private var dismiss
    @State private var mode = 0
    @State private var time = Calendar.current.date(bySettingHour: 19, minute: 0, second: 0, of: Date()) ?? Date()
    @State private var title = ""
    @State private var area = 0

    var body: some View {
        let ctx = Ctx(store, cities)
        VStack(alignment: .leading, spacing: 0) {
            SheetHeader(kicker: ctx.clock.dayTitle(day), title: "Add to the day") { dismiss() }
            Picker("What", selection: $mode) {
                Text("Saved place").tag(0)
                Text("Wander").tag(1)
                Text("Something else").tag(2)
            }
            .pickerStyle(.segmented)
            .padding(20)
            DatePicker("Time", selection: $time, displayedComponents: .hourAndMinute)
                .padding(.horizontal, 20)
            Hairline().padding(.top, 12)
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    switch mode {
                    case 0:
                        let saved = store.data.saved.filter { $0.cityId == store.cityId }.compactMap { cities.places[$0.placeId] }
                        if saved.isEmpty { EmptyNote(title: "Nothing saved yet.", detail: "Save places from Discover and they'll show up here.") }
                        ForEach(saved) { p in
                            Button { add(.place, title: p.name, place: p) } label: { PlaceRow(place: p, ctx: ctx) }.buttonStyle(.plain)
                            Hairline()
                        }
                    case 1:
                        Text("A wander is protected free time: a neighbourhood to drift through, no destination.")
                            .font(.subheadline).foregroundStyle(Theme.inkSoft).padding(.vertical, 12)
                        if let city = ctx.city {
                            Picker("Neighbourhood", selection: $area) {
                                ForEach(city.areas.indices, id: \.self) { i in Text(city.areas[i].n).tag(i) }
                            }
                            .pickerStyle(.wheel)
                            Button { add(.wander, title: "Wander", areaName: city.areaName(area)) } label: { Text("Add a wander").frame(maxWidth: .infinity) }
                                .buttonStyle(InkButtonStyle())
                        }
                    default:
                        TextField("What's happening?", text: $title)
                            .font(.serif(.title3)).padding(.vertical, 14).overlay(alignment: .bottom) { Hairline() }
                        Button { add(.custom, title: title) } label: { Text("Add").frame(maxWidth: .infinity) }
                            .buttonStyle(InkButtonStyle()).padding(.top, 16)
                            .disabled(title.trimmingCharacters(in: .whitespaces).isEmpty)
                    }
                }
                .padding(.horizontal, 20)
            }
        }
        .paperBackground()
    }

    private func add(_ kind: PlanKind, title: String, place: Place? = nil, areaName: String? = nil) {
        let c = Calendar.current.dateComponents([.hour, .minute], from: time)
        let start = (c.hour ?? 19) * 60 + (c.minute ?? 0)
        store.addPlan(PlanItem(day: day, start: start, end: start + (kind == .wander ? 150 : 90), kind: kind, title: title, placeId: place?.id,
                               areaName: areaName ?? place.flatMap { cities.city?.areaName($0.area) }))
        dismiss()
    }
}
