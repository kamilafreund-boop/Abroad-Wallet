import SwiftUI

// MARK: - Side quests on the Plan tab

struct SideQuestsSection: View {
    @Environment(AppStore.self) private var store
    @Environment(CityStore.self) private var cities
    @State private var showBingo = false

    var body: some View {
        let ctx = Ctx(store, cities)
        if let city = ctx.city {
            let engine = QuestEngine(store: store, city: city, clock: ctx.clock, places: cities.places)
            let quests = engine.thisWeek
            let streaks = engine.streaks
            let squares = engine.bingo
            let lines = engine.lines(squares)
            let doneCount = quests.filter(\.done).count
            SectionBlock(kicker: "Side quests · \(doneCount) of \(quests.count) this week", title: "This week's quests") {
                Text("Three small dares, new every Monday. They tick themselves off as you go.")
                    .font(.subheadline).foregroundStyle(Theme.inkSoft).fixedSize(horizontal: false, vertical: true)
                VStack(spacing: 0) {
                    ForEach(quests) { q in
                        HStack(alignment: .top, spacing: 12) {
                            Image(systemName: q.done ? "checkmark.circle.fill" : q.icon)
                                .font(.system(size: 18))
                                .foregroundStyle(q.done ? Theme.brass : Theme.inkSoft)
                                .frame(width: 26)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(q.title).font(.serif(.body, weight: .medium)).foregroundStyle(q.done ? Theme.inkSoft : Theme.ink)
                                    .strikethrough(q.done, color: Theme.inkSoft)
                                Text(q.progress.map { "\(q.detail) \($0)." } ?? q.detail)
                                    .font(.footnote).foregroundStyle(Theme.inkSoft).fixedSize(horizontal: false, vertical: true)
                            }
                            Spacer(minLength: 0)
                        }
                        .padding(.vertical, 8)
                        .accessibilityElement(children: .combine)
                        .accessibilityValue(q.done ? "Done" : "Not done yet")
                        if q.id != quests.last?.id { Hairline() }
                    }
                }
                FlowLayout(spacing: 8) {
                    streakPill("flame", streaks.exploreDays == 1 ? "1 day streak" : "\(streaks.exploreDays)-day streak", on: streaks.exploreDays > 0)
                    streakPill("banknote", streaks.budgetWeeks == 1 ? "1 week on budget" : "\(streaks.budgetWeeks) weeks on budget", on: streaks.budgetWeeks > 0)
                    streakPill("sparkles", streaks.questWeeks == 1 ? "1 quest week" : "\(streaks.questWeeks) quest weeks", on: streaks.questWeeks > 0)
                }
                Button { showBingo = true } label: {
                    HStack {
                        Image(systemName: "square.grid.3x3")
                        Text("\(city.name) bingo & badges")
                        Spacer()
                        Text("\(squares.filter(\.done).count)/25 · \(lines == 1 ? "1 line" : "\(lines) lines")").font(.footnote).foregroundStyle(Theme.inkSoft)
                        Image(systemName: "chevron.right").font(.caption)
                    }
                    .frame(maxWidth: .infinity)
                }
                .buttonStyle(InkButtonStyle(filled: false))
            }
            .sheet(isPresented: $showBingo) { BingoSheet() }
            .task(id: "\(doneCount)-\(lines)") { celebrate(quests: quests, lines: lines) }
        }
    }

    private func streakPill(_ icon: String, _ text: String, on: Bool) -> some View {
        Label(text, systemImage: icon)
            .font(.caption)
            .foregroundStyle(on ? Theme.brass : Theme.inkSoft)
            .padding(.horizontal, 10)
            .frame(minHeight: 28)
            .background(Capsule().fill(on ? Theme.brassWash : Color.clear))
            .overlay(Capsule().strokeBorder(on ? Color.clear : Theme.rule, lineWidth: 0.75))
    }

    /// One banner for the newest win; past wins are marked so they never pop up again.
    private func celebrate(quests: [Quest], lines: Int) {
        var message: Moment?
        for q in quests where q.done && store.celebrateOnce("quest:\(q.id)") {
            message = Moment(kicker: "Side quest done", title: q.title)
        }
        if quests.allSatisfy(\.done), let w = quests.first?.id.split(separator: ":").first, store.celebrateOnce("week:\(w)") {
            message = Moment(kicker: "All three", title: "Every quest this week. See you Monday.")
        }
        if lines > 0, store.celebrateOnce("bingo:\(store.cityId):\(lines)") {
            message = Moment(kicker: "Bingo", title: lines == 1 ? "Your first line on the city card." : "\(lines) lines on the city card.")
        }
        if let message { store.moment = message }
    }
}

// MARK: - City bingo and badges

struct BingoSheet: View {
    @Environment(AppStore.self) private var store
    @Environment(CityStore.self) private var cities
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let ctx = Ctx(store, cities)
        VStack(spacing: 0) {
            if let city = ctx.city {
                let engine = QuestEngine(store: store, city: city, clock: ctx.clock, places: cities.places)
                let squares = engine.bingo
                let lines = engine.lines(squares)
                let badges = engine.badges(squares: squares, streaks: engine.streaks)
                SheetHeader(kicker: lines == 0 ? "City bingo" : (lines == 1 ? "City bingo · 1 line" : "City bingo · \(lines) lines"), title: "\(city.name) bingo") { dismiss() }
                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        Text("Squares fill in as you go. Tap one to tick it yourself if you did it and the app couldn't tell.")
                            .font(.subheadline).foregroundStyle(Theme.inkSoft).fixedSize(horizontal: false, vertical: true)
                        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 5), spacing: 6) {
                            ForEach(squares) { sq in
                                Button {
                                    if sq.id != "centre" && (sq.manual || !sq.done) { store.toggleBingo(cityId: city.id, squareId: sq.id) }
                                } label: {
                                    VStack(spacing: 4) {
                                        Image(systemName: sq.done ? "checkmark" : sq.icon).font(.system(size: 15, weight: .medium))
                                        Text(sq.title).font(.system(size: 9.5, weight: .medium)).multilineTextAlignment(.center)
                                            .lineLimit(3).minimumScaleFactor(0.8)
                                    }
                                    .foregroundStyle(sq.done ? Theme.onAccent : Theme.ink)
                                    .padding(4)
                                    .frame(maxWidth: .infinity, minHeight: 64)
                                    .background(RoundedRectangle(cornerRadius: 6).fill(sq.done ? Theme.brassFill : Theme.paperRaised))
                                    .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(sq.manual ? Theme.brass : Color.clear, lineWidth: 1))
                                }
                                .buttonStyle(.plain)
                                .accessibilityLabel(sq.title)
                                .accessibilityValue(sq.done ? (sq.manual ? "Ticked by you" : "Done") : "Not yet")
                            }
                        }
                        Kicker("Badges · \(badges.filter(\.earned).count) of \(badges.count)").padding(.top, 8)
                        LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 14) {
                            ForEach(badges) { b in
                                VStack(spacing: 6) {
                                    Image(systemName: b.icon)
                                        .font(.system(size: 22))
                                        .foregroundStyle(b.earned ? Theme.brass : Theme.ruleStrong)
                                        .frame(width: 52, height: 52)
                                        .background(Circle().fill(b.earned ? Theme.brassWash : Theme.paperSunk))
                                    Text(b.title).font(.caption.weight(.semibold)).foregroundStyle(b.earned ? Theme.ink : Theme.inkSoft)
                                        .multilineTextAlignment(.center)
                                    Text(b.detail).font(.caption2).foregroundStyle(Theme.inkSoft).multilineTextAlignment(.center)
                                        .fixedSize(horizontal: false, vertical: true)
                                }
                                .accessibilityElement(children: .combine)
                                .accessibilityValue(b.earned ? "Earned" : "Not yet")
                            }
                        }
                    }
                    .padding(20)
                }
            }
        }
        .paperBackground()
    }
}

// MARK: - Today: streak strip

/// One calm line on Today: the weekly streak, this week's quests and badges. Tap for the full quests page.
struct StreakStrip: View {
    @Environment(AppStore.self) private var store
    @Environment(CityStore.self) private var cities
    @State private var showQuests = false

    var body: some View {
        let ctx = Ctx(store, cities)
        if let city = ctx.city {
            let engine = QuestEngine(store: store, city: city, clock: ctx.clock, places: cities.places)
            let s = engine.streaks
            let quests = engine.thisWeek
            let done = quests.filter(\.done).count
            let badges = engine.badges(squares: engine.bingo, streaks: s).filter(\.earned).count
            Button { showQuests = true } label: {
                VStack(alignment: .leading, spacing: 10) {
                    HStack(alignment: .firstTextBaseline) {
                        Kicker("Your streak")
                        Spacer()
                        Text("Quests & badges").font(.footnote).foregroundStyle(Theme.inkSoft)
                        Image(systemName: "chevron.right").font(.caption).foregroundStyle(Theme.inkSoft)
                    }
                    HStack(alignment: .center, spacing: 12) {
                        Image(systemName: s.exploreWeeks > 0 ? "flame.fill" : "flame")
                            .font(.system(size: 26))
                            .foregroundStyle(s.exploreWeeks > 0 ? Theme.brass : Theme.inkSoft)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(title(s)).font(.serif(.title3)).foregroundStyle(Theme.ink)
                            Text(detail(s)).font(.footnote).foregroundStyle(Theme.inkSoft)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        Spacer(minLength: 0)
                    }
                    HStack(spacing: 8) {
                        pill("sparkles", "\(done) of \(quests.count) quests", on: done > 0)
                        pill("rosette", badges == 1 ? "1 badge" : "\(badges) badges", on: badges > 0)
                    }
                }
                .padding(20)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityElement(children: .combine)
            .accessibilityLabel("\(title(s)). \(detail(s)). \(done) of \(quests.count) quests done this week. \(badges) badges.")
            .accessibilityHint("Opens quests and badges")
            .sheet(isPresented: $showQuests) { QuestsSheet() }
        }
    }

    private func title(_ s: Streaks) -> String {
        switch s.exploreWeeks {
        case 0: return "Start a streak this week"
        case 1: return "1-week streak"
        default: return "\(s.exploreWeeks)-week streak"
        }
    }

    private func detail(_ s: Streaks) -> String {
        let skips = s.skipsLeft == 0 ? "no free skips left" : (s.skipsLeft == 1 ? "1 free skip if a week gets busy" : "\(s.skipsLeft) free skips if weeks get busy")
        if s.exploreWeeks == 0 { return "Go somewhere new, finish a plan or save a memory once this week." }
        if s.thisWeekActive { return "This week counts. \(skips.prefix(1).uppercased() + skips.dropFirst())." }
        return "Get out once this week to keep it going. You have \(skips)."
    }

    private func pill(_ icon: String, _ text: String, on: Bool) -> some View {
        Label(text, systemImage: icon)
            .font(.caption)
            .foregroundStyle(on ? Theme.brass : Theme.inkSoft)
            .padding(.horizontal, 10)
            .frame(minHeight: 28)
            .background(Capsule().fill(on ? Theme.brassWash : Color.clear))
            .overlay(Capsule().strokeBorder(on ? Color.clear : Theme.rule, lineWidth: 0.75))
    }
}

/// Quests, streaks, bingo and badges on their own page, so Today stays light.
struct QuestsSheet: View {
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        VStack(spacing: 0) {
            SheetHeader(kicker: "This week", title: "Quests & badges") { dismiss() }
            ScrollView { SideQuestsSection() }
        }
        .paperBackground()
    }
}

// MARK: - Today: the daily pick

/// A new place every morning, sealed until you open it.
struct DailyPickCard: View {
    @Environment(AppStore.self) private var store
    @Environment(CityStore.self) private var cities
    @Environment(\.openPlace) private var openPlace
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var flipped = false

    var body: some View {
        let ctx = Ctx(store, cities)
        let today = ctx.clock.todayKey
        let revealedId = store.data.dailyPicks?[today]
        if let pick = revealedId.flatMap({ cities.places[$0] }) ?? Self.choose(ctx) {
            let open = revealedId != nil
            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .firstTextBaseline) {
                    Kicker("Today's pick")
                    Spacer()
                    if let n = store.data.dailyPicks?.count, n > 0 {
                        Text(n == 1 ? "1 revealed" : "\(n) revealed").font(.footnote).foregroundStyle(Theme.inkSoft)
                    }
                }
                ZStack {
                    if open {
                        revealed(pick, ctx).transition(.opacity)
                    } else {
                        sealed(pick, ctx).transition(.opacity)
                    }
                }
                .rotation3DEffect(.degrees(flipped && !reduceMotion ? 360 : 0), axis: (x: 0, y: 1, z: 0))
            }
            .padding(20)
        }
    }

    private func sealed(_ pick: Place, _ ctx: Ctx) -> some View {
        Button {
            var picks = store.data.dailyPicks ?? [:]
            picks[ctx.clock.todayKey] = pick.id
            withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.55)) {
                store.data.dailyPicks = picks
                flipped = true
            }
        } label: {
            HStack(spacing: 14) {
                Image(systemName: "envelope.fill")
                    .font(.system(size: 28))
                    .foregroundStyle(Theme.brass)
                    .frame(width: 44)
                VStack(alignment: .leading, spacing: 3) {
                    Text("Something new for today").font(.serif(.title3)).foregroundStyle(Theme.ink)
                    Text("Tap to reveal. A fresh pick every morning, picked for you.")
                        .font(.footnote).foregroundStyle(Theme.inkSoft)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
            }
            .padding(16)
            .frame(maxWidth: .infinity, minHeight: 88, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 14).fill(Theme.brassWash))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Today's pick is ready")
        .accessibilityHint("Reveals a place picked for you today")
    }

    private func revealed(_ pick: Place, _ ctx: Ctx) -> some View {
        let planned = store.data.plan.contains { $0.day == ctx.clock.todayKey && $0.placeId == pick.id }
        let walk = Geo.walkMinutes(Geo.metres(ctx.home.lat, ctx.home.lon, pick.lat, pick.lon))
        let why = pick.buzz ?? ctx.recommender()?.recommend(from: [pick], context: .forYou, limit: 1).first?.reason
        return VStack(alignment: .leading, spacing: 10) {
            Button { openPlace(pick) } label: {
                VStack(alignment: .leading, spacing: 4) {
                    Text(pick.name).font(.serif(.title2, weight: .semibold)).foregroundStyle(Theme.ink)
                        .fixedSize(horizontal: false, vertical: true)
                    Text([ctx.areaName(pick), "\(walk) min walk", pick.free ? "Free" : nil].compactMap { $0 }.joined(separator: " · "))
                        .font(.footnote).foregroundStyle(Theme.inkSoft)
                    if let why {
                        Text(why.prefix(1).uppercased() + why.dropFirst())
                            .font(.subheadline).foregroundStyle(Theme.ink)
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(.top, 2)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityHint("Opens the place")
            HStack(spacing: 10) {
                Button {
                    guard !planned else { return }
                    let m = ctx.clock.minuteOfDay
                    let start = max(9 * 60, min(21 * 60, ((m + 45) / 30) * 30))
                    store.addPlan(PlanItem(day: ctx.clock.todayKey, start: start, end: start + 90, kind: .place, title: pick.name, placeId: pick.id, areaName: ctx.areaName(pick), note: "Today's pick"))
                } label: {
                    Label(planned ? "In today's plan" : "Add to today", systemImage: planned ? "checkmark" : "plus")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(InkButtonStyle(filled: !planned))
                Button { store.toggleSave(pick, cityId: ctx.city?.id ?? "") } label: {
                    Label(store.isSaved(pick.id) ? "Saved" : "Save", systemImage: store.isSaved(pick.id) ? "bookmark.fill" : "bookmark")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(InkButtonStyle(filled: false))
            }
            Text("A new pick unlocks tomorrow morning.")
                .font(.caption).foregroundStyle(Theme.inkSoft)
        }
    }

    /// Steady for the whole day: the same seed gives the same pick until midnight.
    static func choose(_ ctx: Ctx) -> Place? {
        guard let rec = ctx.recommender(), let city = ctx.city else { return nil }
        let been = Set(ctx.store.data.visits.map(\.placeId))
        let before = Set((ctx.store.data.dailyPicks ?? [:]).values)
        let pool = city.places.filter { !been.contains($0.id) && !before.contains($0.id) && $0.category != .shops }
        let top = rec.recommend(from: pool, context: .forYou, limit: 12).map(\.place)
        let loved = top.filter(\.loved)
        let list = loved.count >= 3 ? loved : top
        guard !list.isEmpty else { return nil }
        let seed = ctx.clock.todayKey.unicodeScalars.reduce(0) { ($0 &* 31 &+ Int($1.value)) & 0xFFFFFF }
        return list[seed % list.count]
    }
}
