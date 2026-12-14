import SwiftUI

struct PlaceDetailView: View {
    let place: Place
    @Environment(AppStore.self) private var store
    @Environment(CityStore.self) private var cities
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @State private var showWent = false
    @State private var showWeek = false
    @State private var showLog = false
    @State private var showReport = false
    @State private var showMemory = false

    var body: some View {
        let ctx = Ctx(store, cities)
        let group = store.data.settings.groupMode
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                HStack {
                    Spacer()
                    Button { dismiss() } label: {
                        Image(systemName: "xmark").font(.system(size: 15, weight: .medium)).foregroundStyle(Theme.inkSoft).frame(width: 44, height: 44)
                    }
                    .buttonStyle(.plain).accessibilityLabel("Close")
                }
                .padding(.trailing, 8)
                HStack(alignment: .top, spacing: 16) {
                    CategoryTile(category: place.category, size: 60)
                    VStack(alignment: .leading, spacing: 6) {
                        Kicker(place.category.title, color: place.category.color)
                        Text(place.name).font(.serif(.title, weight: .medium)).foregroundStyle(Theme.ink)
                            .fixedSize(horizontal: false, vertical: true)
                        if let local = place.localName {
                            // what the sign over the door says
                            Text(local).font(.serif(.title3)).foregroundStyle(Theme.inkSoft)
                                .fixedSize(horizontal: false, vertical: true)
                                .accessibilityLabel("Local name: \(local)")
                        }
                        Text([place.kind.prefix(1).uppercased() + place.kind.dropFirst(), ctx.areaName(place), Geo.walkLabel(ctx.walk(place)) + " from \(ctx.homeName)"]
                            .compactMap { $0 }.joined(separator: " · "))
                            .font(.subheadline).foregroundStyle(Theme.inkSoft)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .padding(.horizontal, 20)

                badges.padding(.horizontal, 20).padding(.top, 12)

                actions(ctx).padding(.horizontal, 20).padding(.vertical, 18)
                Hairline()

                facts(ctx, group: group).padding(20)
                Hairline()

                if let city = ctx.city, !Deals.forPlace(place, city: city).isEmpty {
                    if let why = place.buzz, let label = place.buzzLabel {
                        VStack(alignment: .leading, spacing: 6) {
                            Kicker(label)
                            Text(why).font(.subheadline).foregroundStyle(Theme.ink).fixedSize(horizontal: false, vertical: true)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 20).padding(.top, 20)
                    }
                    PlaceDealsBlock(place: place, ctx: ctx).padding(20)
                    Hairline()
                }

                visitsBlock(ctx).padding(20)
                Hairline()

                secondary(ctx).padding(.horizontal, 20).padding(.vertical, 10)
                Hairline()
                VStack(alignment: .leading, spacing: 4) {
                    OSMCredit()
                    Link("View on OpenStreetMap", destination: URL(string: "https://www.openstreetmap.org/\(place.osmPath)")!)
                        .font(.caption).foregroundStyle(Theme.accent).frame(minHeight: 32)
                }
                .padding(.horizontal, 20).padding(.bottom, 30)
            }
        }
        .paperBackground()
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .sheet(isPresented: $showWent) { IWentSheet(place: place) }
        .sheet(isPresented: $showWeek) { AddToWeekSheet(place: place) }
        .sheet(isPresented: $showLog) { LogExpenseSheet(prefill: .init(place: place, amount: group ? place.spend : place.spend)) }
        .sheet(isPresented: $showReport) { ReportSheet(place: place) }
        .sheet(isPresented: $showMemory) { JournalEditor(draft: JournalDraft(placeId: place.id, placeName: place.name)) }
    }

    @ViewBuilder private var badges: some View {
        let spot = store.isYourSpot(place.id)
        if place.wellKnown || spot || place.lateNight || place.vegetarian || place.stepFree {
            FlowLayout(spacing: 6) {
                if spot { Badge(text: "Your spot", icon: "star.fill") }
                if place.wellKnown { Badge(text: "Well known", tint: Theme.inkSoft) }
                if place.lateNight { Badge(text: "Open late", icon: "moon", tint: Theme.inkSoft) }
                if place.vegOnly { Badge(text: "Vegetarian", icon: "leaf", tint: Theme.positive) }
                else if place.vegetarian { Badge(text: "Veggie options", icon: "leaf", tint: Theme.positive) }
                if place.stepFree { Badge(text: "Step-free", icon: "figure.roll", tint: Theme.inkSoft) }
                if place.groupFriendly { Badge(text: "Good for groups", icon: "person.3", tint: Theme.inkSoft) }
            }
        }
    }

    private func actions(_ ctx: Ctx) -> some View {
        HStack(spacing: 10) {
            Button {
                let q = (place.localName ?? place.name).addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? ""
                if let url = URL(string: "https://www.google.com/maps/search/?api=1&query=\(q)%20\(place.lat),\(place.lon)") { openURL(url) }
            } label: {
                VStack(spacing: 4) { Image(systemName: "map"); Text("Google Maps").font(.caption2) }.frame(maxWidth: .infinity)
            }
            .buttonStyle(InkButtonStyle(filled: false))
            Button { showWent = true } label: {
                VStack(spacing: 4) { Image(systemName: "checkmark"); Text("I went").font(.caption2) }.frame(maxWidth: .infinity)
            }
            .buttonStyle(InkButtonStyle())
            Button { showWeek = true } label: {
                VStack(spacing: 4) { Image(systemName: "calendar.badge.plus"); Text("My week").font(.caption2) }.frame(maxWidth: .infinity)
            }
            .buttonStyle(InkButtonStyle(filled: false))
        }
    }

    private func facts(_ ctx: Ctx, group: Bool) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 4) {
                Kicker("Estimated spend")
                if place.free {
                    Text("Free").font(.serif(.title2)).foregroundStyle(Theme.ink)
                } else {
                    Text(group ? "≈ \(ctx.money(place.spend)) each" : "≈ \(ctx.money(place.spend)) a head")
                        .font(.serif(.title2)).foregroundStyle(Theme.ink)
                    if group {
                        Text("About \(ctx.money(place.spend * 6)) for six people").font(.subheadline).foregroundStyle(Theme.ink)
                    }
                    if let band = ctx.bandText(place) {
                        Text(band).font(.footnote).foregroundStyle(Theme.inkSoft)
                    }
                    if ctx.budget.isSet, let perDay = ctx.budget.explanation?.perDay, perDay > 0 {
                        Text(String(format: "Roughly %.1f days of your budget", place.spend / perDay))
                            .font(.footnote).foregroundStyle(Theme.inkSoft)
                    }
                    Text("An estimate from typical prices for this kind of place in \(ctx.city?.name ?? "this city"), not a listed price.")
                        .font(.caption).foregroundStyle(Theme.inkFaint).fixedSize(horizontal: false, vertical: true)
                }
                if ctx.money.showHome == false && ctx.money.local != ctx.money.home && !place.free {
                    Text("≈ \(ctx.money.homeString(place.spend)) at the reference rate").font(.caption).foregroundStyle(Theme.inkSoft)
                }
            }
            VStack(alignment: .leading, spacing: 6) {
                Kicker("Opening hours")
                let state = ctx.openState(place)
                Text(Hours.label(state)).font(.subheadline.weight(.medium))
                    .foregroundStyle(state.isOpen ? Theme.positive : Theme.ink)
                if let week = place.week {
                    VStack(alignment: .leading, spacing: 2) {
                        ForEach(Hours.weekSummary(week), id: \.0) { d, t in
                            HStack { Text(d).frame(width: 40, alignment: .leading); Text(t) }
                                .font(.footnote.monospacedDigit()).foregroundStyle(Theme.inkSoft)
                        }
                    }
                } else if let raw = place.hours {
                    Text(raw).font(.footnote).foregroundStyle(Theme.inkSoft)
                    Text("As listed on OpenStreetMap; check before you go.").font(.caption).foregroundStyle(Theme.inkFaint)
                } else {
                    Text("Not listed on OpenStreetMap yet.").font(.footnote).foregroundStyle(Theme.inkSoft)
                }
                Text("Times are \(ctx.city?.name ?? "local") time.").font(.caption).foregroundStyle(Theme.inkFaint)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func visitsBlock(_ ctx: Ctx) -> some View {
        let visits = store.visits(for: place.id).sorted { $0.date > $1.date }
        let good = store.goodVisits(place.id)
        return VStack(alignment: .leading, spacing: 8) {
            Kicker("Your visits")
            if visits.isEmpty {
                Text("Not yet. Three good visits make it ★ Your spot.").font(.subheadline).foregroundStyle(Theme.inkSoft)
            } else {
                HStack(spacing: 10) {
                    ProgressDots(filled: good)
                    Text(good >= 3 ? "★ Your spot" : "\(3 - good) more good visit\(3 - good == 1 ? "" : "s") to make it yours")
                        .font(.subheadline).foregroundStyle(good >= 3 ? Theme.accent : Theme.ink)
                }
                ForEach(visits.prefix(5)) { v in
                    HStack {
                        Image(systemName: v.rating.icon).foregroundStyle(Theme.inkSoft).frame(width: 20)
                        Text(v.rating.title).font(.footnote)
                        Spacer()
                        Text(ctx.clock.format(v.date, "EEEdMMM")).font(.footnote).foregroundStyle(Theme.inkSoft)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func secondary(_ ctx: Ctx) -> some View {
        let saved = store.isSaved(place.id)
        return VStack(spacing: 0) {
            row(saved ? "Saved for later" : "Save for later", icon: saved ? "bookmark.fill" : "bookmark") { store.toggleSave(place, cityId: store.cityId) }
            Hairline()
            row("Log what I spent", icon: "plus.circle") { showLog = true }
            Hairline()
            if !Groups.shared.groups.isEmpty {
                Menu {
                    ForEach(Groups.shared.sorted) { g in
                        let listed = Groups.shared.isListed(place.id, in: g.zone)
                        Button {
                            if listed { Groups.shared.removePlace(place.id, from: g.zone) } else { Groups.shared.addPlace(place, cityId: store.cityId, to: g.zone) }
                            store.moment = Moment(kicker: g.name, title: listed ? "Taken off the group's list." : "\(place.name) is on the group's list.")
                        } label: { Label(g.name, systemImage: listed ? "checkmark" : "person.2") }
                    }
                } label: {
                    HStack { Image(systemName: "person.2").frame(width: 24); Text("Add to a group's list"); Spacer() }
                        .font(.subheadline).foregroundStyle(Theme.ink).frame(minHeight: 48).contentShape(Rectangle())
                }
                Hairline()
            }
            row("Save a memory here", icon: "text.book.closed") { showMemory = true }
            Hairline()
            ShareLink(item: SharePayload.list(ctx: ctx, name: place.name, places: [place]).shareText) {
                HStack { Image(systemName: "square.and.arrow.up").frame(width: 24); Text("Share this place"); Spacer() }
                    .font(.subheadline).foregroundStyle(Theme.ink).frame(minHeight: 48)
            }
            Hairline()
            if store.data.skipped[place.id] != nil {
                row("Show it in suggestions again", icon: "arrow.uturn.backward") { store.unskip(place.id) }
            } else {
                row("Not for me", icon: "hand.thumbsdown") { store.skip(place); dismiss() }
            }
            Hairline()
            row("This place closed / wrong info", icon: "exclamationmark.bubble", tint: Theme.inkSoft) { showReport = true }
        }
    }

    private func row(_ title: String, icon: String, tint: Color = Theme.ink, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack { Image(systemName: icon).frame(width: 24); Text(title); Spacer() }
                .font(.subheadline).foregroundStyle(tint).frame(minHeight: 48).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

// MARK: - I went

struct IWentSheet: View {
    let place: Place
    @Environment(AppStore.self) private var store
    @Environment(CityStore.self) private var cities
    @Environment(\.dismiss) private var dismiss
    @State private var rating: Rating?
    @State private var date = Date()
    @State private var logSpend = true
    @State private var amount = ""
    @State private var addMemory = false

    var body: some View {
        let ctx = Ctx(store, cities)
        VStack(alignment: .leading, spacing: 0) {
            SheetHeader(kicker: "I went", title: place.name) { dismiss() }
            VStack(alignment: .leading, spacing: 18) {
                Text("How was it?").font(.serif(.title3)).foregroundStyle(Theme.ink)
                HStack(spacing: 10) {
                    ForEach(Rating.allCases, id: \.self) { r in
                        Button { rating = r } label: {
                            VStack(spacing: 6) {
                                Image(systemName: r.icon).symbolVariant(rating == r ? .fill : .none).font(.title3)
                                Text(r.title).font(.footnote.weight(.medium))
                            }
                            .frame(maxWidth: .infinity, minHeight: 70)
                            .foregroundStyle(rating == r ? Theme.paper : Theme.ink)
                            .background(RoundedRectangle(cornerRadius: 2).fill(rating == r ? Theme.ink : Color.clear))
                            .overlay(RoundedRectangle(cornerRadius: 2).strokeBorder(Theme.ruleStrong, lineWidth: 0.75))
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(rating == r ? .isSelected : [])
                    }
                }
                DatePicker("When", selection: $date, in: ...Date(), displayedComponents: [.date])
                Toggle(isOn: $logSpend) { Text("Log what I spent") }.tint(Theme.accentFill)
                if logSpend {
                    HStack {
                        Text(ctx.currency).font(.subheadline).foregroundStyle(Theme.inkSoft)
                        TextField("Amount", text: $amount).keyboardType(.decimalPad).font(.serif(.title2))
                    }
                    .padding(.vertical, 6)
                    .overlay(alignment: .bottom) { Hairline() }
                    Text("Pre-filled with the estimate (\(ctx.money.localString(place.spend))). Change it to what you really paid.")
                        .font(.caption).foregroundStyle(Theme.inkSoft)
                }
                Toggle(isOn: $addMemory) { Text("Add a memory") }.tint(Theme.accentFill)
                Button {
                    guard let rating else { return }
                    store.recordVisit(place, cityId: store.cityId, rating: rating, date: date, areaCount: ctx.city?.areas.count ?? 0)
                    if logSpend, let a = parseAmount(amount), a > 0 {
                        store.addExpense(Expense(date: date, amount: a, category: place.category.spendCategory, placeId: place.id, placeName: place.name))
                    }
                    if addMemory {
                        pendingMemory = true
                    } else {
                        dismiss()
                    }
                } label: { Text("Save").frame(maxWidth: .infinity) }
                .buttonStyle(InkButtonStyle())
                .disabled(rating == nil)
                .opacity(rating == nil ? 0.5 : 1)
            }
            .padding(20)
            Spacer()
        }
        .paperBackground()
        .onAppear { if amount.isEmpty && place.spend > 0 { amount = String(format: place.spend < 20 ? "%.2f" : "%.0f", place.spend) } else if place.free { logSpend = false } }
        .sheet(isPresented: $pendingMemory, onDismiss: { dismiss() }) {
            JournalEditor(draft: JournalDraft(placeId: place.id, placeName: place.name))
        }
    }
    @State private var pendingMemory = false
}

// MARK: - + My week

struct AddToWeekSheet: View {
    let place: Place
    @Environment(AppStore.self) private var store
    @Environment(CityStore.self) private var cities
    @Environment(\.dismiss) private var dismiss
    @State private var day: String = ""
    @State private var target: String?
    @State private var slot = 3

    private let slots: [(String, Int)] = [("Morning", 10 * 60), ("Lunch", 13 * 60 + 30), ("Afternoon", 16 * 60), ("Evening", 20 * 60 + 30), ("Late", 23 * 60 + 30)]

    var body: some View {
        let ctx = Ctx(store, cities)
        let keys = (0..<10).map { ctx.clock.addDays($0, toKey: ctx.clock.todayKey) }
        VStack(alignment: .leading, spacing: 0) {
            SheetHeader(kicker: "+ My week", title: place.name) { dismiss() }
            VStack(alignment: .leading, spacing: 16) {
                PlanTargetPicker(target: $target)
                Kicker("Which day")
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(keys, id: \.self) { k in
                            let d = ctx.clock.date(fromKey: k) ?? Date()
                            Chip(title: k == ctx.clock.todayKey ? "Today" : ctx.clock.format(d, "EEEd"), selected: day == k) { day = k }
                        }
                    }
                }
                Kicker("When")
                FlowLayout(spacing: 8) {
                    ForEach(slots.indices, id: \.self) { i in
                        Chip(title: "\(slots[i].0) · \(hhmm(slots[i].1))", selected: slot == i) { slot = i }
                    }
                }
                if place.week != nil {
                    Text(hoursHint(ctx)).font(.caption).foregroundStyle(Theme.inkSoft)
                }
                Button {
                    let s = slots[slot].1
                    let d = day.isEmpty ? ctx.clock.todayKey : day
                    if let target, let me = Groups.shared.me {
                        Groups.shared.addPlan(GroupPlan(day: d, start: s, end: s + 90, title: place.name, placeId: place.id, areaName: ctx.areaName(place),
                                                        cityId: store.cityId, by: me), to: target)
                        store.moment = Moment(kicker: "+ Our week", title: "\(place.name) is on \(Groups.shared.group(target)?.name ?? "the group")'s plan.")
                    } else {
                        store.addPlan(PlanItem(day: d, start: s, end: s + 90, kind: .place, title: place.name, placeId: place.id, areaName: ctx.areaName(place)))
                        store.moment = Moment(kicker: "+ My week", title: "\(place.name) is on your plan.")
                    }
                    dismiss()
                } label: { Text(target == nil ? "Add to my week" : "Add to the group's week").frame(maxWidth: .infinity) }
                .buttonStyle(InkButtonStyle())
            }
            .padding(20)
            Spacer()
        }
        .paperBackground()
        // The group picker adds a row, which no longer fits a half-height sheet on a small phone.
        .presentationDetents(Groups.shared.groups.isEmpty ? [.medium] : [.large])
        .onAppear {
            if day.isEmpty { day = ctx.clock.todayKey }
            switch place.category {
            case .coffee, .sweet: slot = 0
            case .culture, .shops, .outdoors: slot = 2
            case .clubs: slot = 4
            default: slot = 3
            }
        }
    }

    private func hoursHint(_ ctx: Ctx) -> String {
        guard let d = ctx.clock.date(fromKey: day.isEmpty ? ctx.clock.todayKey : day), let week = place.week else { return "" }
        let wd = ctx.clock.weekdayIndex(d)
        let ivs = week.filter { $0.count == 3 && $0[0] == wd }
        if ivs.isEmpty { return "Listed as closed that day." }
        return "Open that day: " + ivs.map { "\(hhmm($0[1]))–\(hhmm($0[2]))" }.joined(separator: ", ")
    }
}

// MARK: - Data quality loop: notes saved locally, exportable as fixes for OpenStreetMap

struct ReportSheet: View {
    let place: Place
    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var kind: FixKind = .closed
    @State private var note = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            SheetHeader(kicker: "Help fix the map", title: place.name) { dismiss() }
            VStack(alignment: .leading, spacing: 16) {
                Picker("What's wrong", selection: $kind) {
                    Text("It closed").tag(FixKind.closed)
                    Text("Wrong info").tag(FixKind.wrongInfo)
                }
                .pickerStyle(.segmented)
                TextField("What did you notice? (optional)", text: $note, axis: .vertical)
                    .lineLimit(3...6).padding(.vertical, 8).overlay(alignment: .bottom) { Hairline() }
                Text("Your note is just for you until you export it: from Settings › Data you can export all your notes as a list of fixes to make on OpenStreetMap.")
                    .font(.caption).foregroundStyle(Theme.inkSoft)
                Button {
                    store.data.fixes.append(FixNote(placeId: place.id, osmPath: place.osmPath, placeName: place.name, cityId: store.cityId, kind: kind, note: note, date: Date()))
                    if kind == .closed { store.skip(place) }
                    store.moment = Moment(kicker: "Noted", title: "Thanks. It's in your list of map fixes.")
                    dismiss()
                } label: { Text("Save note").frame(maxWidth: .infinity) }
                .buttonStyle(InkButtonStyle())
            }
            .padding(20)
            Spacer()
        }
        .paperBackground()
        .presentationDetents([.medium])
    }
}
