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
