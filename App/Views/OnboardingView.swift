import SwiftUI

/// Who you are, your city and part of town, the budget and dates, then the taste quiz, now or later, so the first
/// suggestions can already fit. Everything else (planning a day, friends) waits on Plan in the Get started card. Someone who'd rather look first can open an example semester.
struct OnboardingView: View {
    @Environment(AppStore.self) private var store
    @Environment(CityStore.self) private var cities
    @Environment(\.dynamicTypeSize) private var typeSize
    /// Room the welcome words need at this text size; the picture takes what's left.
    @ScaledMetric(relativeTo: .body) private var wordsRoom: CGFloat = 250
    @State private var step = 0
    @State private var cityId: String?
    @State private var start = Date()
    @State private var end = Calendar.current.date(byAdding: .weekOfYear, value: 16, to: Date()) ?? Date()
    @State private var budget = ""
    @FocusState private var typingBudget: Bool
    @State private var home = Locale.current.currency?.identifier ?? "USD"
    @State private var budgetInHome = true
    @State private var showRestore = false
    /// Looking around an example semester: only the city is asked for.
    @State private var example = false

    @State private var me = MyProfile()
    /// Their part of town, and which city it's in: picking another city leaves it behind.
    @State private var livesIn: HomePick?

    /// The quiz is the last step, unless it was already taken while looking around the example.
    private var steps: Int { store.data.profile == nil ? 4 : 3 }

    var body: some View {
        VStack(spacing: 0) {
            if step > 0, step < 4 {
                HStack {
                    Button { step = example ? 0 : step - 1 } label: {
                        Image(systemName: "chevron.left").font(.system(size: 16, weight: .medium)).foregroundStyle(Theme.inkSoft).frame(width: 44, height: 44)
                    }
                    .accessibilityLabel("Back")
                    Spacer()
                    Text(example ? "Example semester" : "Step \(step) of \(steps)").font(.jost(.subheadline, .regular)).foregroundStyle(Theme.inkSoft)
                    Spacer()
                    Color.clear.frame(width: 44, height: 44)
                }
                .padding(.horizontal, 8)
                GeometryReader { g in
                    Rectangle().fill(Theme.accentFill).frame(width: g.size.width * (example ? 1 : CGFloat(step) / CGFloat(steps)), height: 2)
                }
                .frame(height: 2)
                .accessibilityHidden(true)
                .background(Theme.rule)
            }
            switch step {
            case 0: welcome
            case 1: profileStep
            case 2: CityPicker(selected: $cityId, confirmTitle: example ? "Open the example" : "Continue", showsPicture: true,
                               livesIn: example ? nil : $livesIn) {
                if example { openExample() } else { step = 3 }
            }
            case 3: budgetStep
            default:
                // no way back once the app was closed: the budget is saved, and Settings can change it
                QuizView(setup: .init(title: "Step 4 of 4", back: budget.isEmpty ? nil : { step = 3 }, done: { store.ownSetupDone() }))
            }
        }
        .paperBackground()
        .onAppear {
            if !FX.homeCurrencies.contains(home) { home = "USD" }
            if store.quizLeftInSetup { step = 4; return }
            // done looking at the example: its city is filled in, and the rest is theirs to say
            if store.settingUpOwn, step == 0 {
                cityId = store.data.settings.cityId
                home = store.data.settings.homeCurrency
                me = store.data.me ?? MyProfile()
                step = me.isSet ? 2 : 1
            }
        }
        .sheet(isPresented: $showRestore) {
            RestoreSheet().presentationDetents([.height(400), .large]).paperBackground()
        }
    }

    // MARK: Welcome

    /// One picture, one line, one button. The picture is the brand's banknote: the engraved rosette with the
    /// figure that matters inside it, over an engraved city. Everything else waits until it's useful.
    private var welcome: some View {
        GeometryReader { geo in
            ScrollView {
                VStack(spacing: 0) {
                    Kicker("Semester Wallet", color: Theme.accent)
                        .padding(.top, 16)
                    if typeSize.isAccessibilitySize {
                        // at the largest text sizes the words get the room
                        BanknoteRosette(open: true).frame(width: 120, height: 120).padding(.vertical, 20)
                    } else {
                        Spacer(minLength: 12)
                        WelcomeBanknote(width: geo.size.width, height: max(150, min(geo.size.height * 0.59, geo.size.height - wordsRoom)))
                        Spacer(minLength: 16)
                    }
                    VStack(spacing: 12) {
                        Text("Spend your semester well.")
                            .font(.custom(BrandFont.medium, size: 36, relativeTo: .largeTitle))
                            .tracking(-0.6)
                            .lineSpacing(-8)
                            .accessibilityAddTraits(.isHeader)
                        Text("Know what you can spend each week, and find the best of your city to spend it on.")
                            .font(.jost(.body, .regular))
                    }
                    .foregroundStyle(Theme.ink)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 28)
                    if typeSize.isAccessibilitySize { otherWaysIn.padding(.top, 24) }
                }
                .frame(maxWidth: .infinity, minHeight: geo.size.height)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
        // the button never scrolls away, whatever the text size
        .safeAreaInset(edge: .bottom, spacing: 0) {
            VStack(spacing: 4) {
                Button { example = false; step = 1 } label: {
                    Text("Set up my semester")
                        .font(.jost(.body, .medium))
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: .infinity, minHeight: 56)
                }
                .buttonStyle(InkButtonStyle())
                if !typeSize.isAccessibilitySize { otherWaysIn }
            }
            .padding(.horizontal, 28)
            .padding(.top, 20)
            .padding(.bottom, 8)
            .background(Theme.paper)
        }
    }

    private var otherWaysIn: some View {
        VStack(spacing: 0) {
            Text("Four quick steps. Private, with no account.")
                .font(.jost(.subheadline, .regular)).foregroundStyle(Theme.inkSoft)
                .multilineTextAlignment(.center)
                .padding(.vertical, 8)
            Button { example = true; step = 2 } label: {
                Text("Look around an example first").font(.jost(.body, .medium)).frame(maxWidth: .infinity)
            }
            .buttonStyle(QuietButtonStyle())
            Button { showRestore = true } label: {
                Text("Bring back a saved semester").font(.jost(.body, .regular)).frame(maxWidth: .infinity)
            }
            .buttonStyle(QuietButtonStyle())
        }
    }

    // MARK: You

    /// The profile friends see in groups. Nobody has to: without a name it's simply skipped.
    private var profileStep: some View {
        ScrollViewReader { page in ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                VStack(alignment: .leading, spacing: 8) {
                    Kicker("Your profile")
                    Text("Who's going?")
                        .font(.serif(.largeTitle)).tracking(-0.5).foregroundStyle(Theme.ink)
                        .accessibilityAddTraits(.isHeader)
                    Text("Only friends you share a group with see this.")
                        .font(.jost(.body, .regular)).foregroundStyle(Theme.inkSoft)
                        .fixedSize(horizontal: false, vertical: true)
                }
                ProfileFields(draft: $me) { id in withAnimation(.calm) { page.scrollTo(id, anchor: .top) } }
            }
            .padding(.horizontal, 28)
            .padding(.vertical, 20)
        } }
        .scrollDismissesKeyboard(.interactively)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            Button { step = 2 } label: {
                Text(me.isSet ? "Continue" : "Skip for now").font(.jost(.body, .medium)).frame(maxWidth: .infinity, minHeight: 56)
            }
            .buttonStyle(InkButtonStyle(filled: me.isSet))
            .padding(.horizontal, 28)
            .padding(.vertical, 12)
            .background(Theme.paper)
            .overlay(alignment: .top) { Hairline() }
        }
    }

    // MARK: Budget & dates

    private var budgetStep: some View {
        let entry = cityId.flatMap { cities.entry($0) }
        let local = entry?.currency ?? "EUR"
        let rate = FX.referenceRate(local: local, home: home, perEur: cities.index?.fxPerEur ?? [:])
        let total: Double? = parseAmount(budget).map { budgetInHome && home != local ? $0 / max(rate, 0.000001) : $0 }
        let days = max(1, (Calendar.current.dateComponents([.day], from: start, to: end).day ?? 0) + 1)
        let ready = (total ?? 0) > 0
        let perDay = (total ?? 0) / Double(days)
        let week = MoneyFormat.string((perDay * 7).rounded(), code: local)
        return ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                VStack(alignment: .leading, spacing: 8) {
                    Kicker(entry?.name ?? "Your semester")
                    Text("What can you spend?")
                        .font(.serif(.largeTitle)).tracking(-0.5).foregroundStyle(Theme.ink)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityAddTraits(.isHeader)
                    Text("For the whole semester, not counting rent you've already paid.")
                        .font(.jost(.body, .regular)).foregroundStyle(Theme.inkSoft)
                        .fixedSize(horizontal: false, vertical: true)
                }
                VStack(alignment: .leading, spacing: 12) {
                    HStack(alignment: .center, spacing: 12) {
                        TextField("0", text: $budget)
                            .font(.custom(BrandFont.medium, size: 44, relativeTo: .largeTitle))
                            .foregroundStyle(Theme.ink)
                            .keyboardType(.decimalPad)
                            .focused($typingBudget)
                            .accessibilityLabel("Total budget for the semester, in \(budgetInHome ? home : local)")
                        if home != local {
                            Picker("Budget currency", selection: $budgetInHome) {
                                Text(home).tag(true)
                                Text(local).tag(false)
                            }
                            .pickerStyle(.segmented)
                            .labelsHidden()
                            .frame(width: 128)
                        } else {
                            Text(local).font(.jost(.title3, .regular)).foregroundStyle(Theme.inkSoft)
                        }
                    }
                    .padding(.bottom, 6)
                    .overlay(alignment: .bottom) { Rectangle().fill(Theme.accent).frame(height: 1.5).accessibilityHidden(true) }
                    if !ready, let entry {
                        let guess = startingBudget(entry, days: days)
                        Button {
                            budgetInHome = home == local
                            budget = String(Int(guess))
                        } label: {
                            Text("Not sure? Start with \(MoneyFormat.string(guess, code: local))")
                                .font(.jost(.body, .medium)).multilineTextAlignment(.center).frame(maxWidth: .infinity)
                        }
                        .buttonStyle(InkButtonStyle(filled: false))
                        .padding(.top, 4)
                        .accessibilityHint("A rough figure for \(entry.name). You can change it any time.")
                    }
                }
                // before the picture: the dates change the weekly figure, so they have to be seen
                VStack(spacing: 0) {
                    DatePicker("Semester starts", selection: $start, displayedComponents: .date).frame(minHeight: 50)
                    Hairline()
                    DatePicker("Semester ends", selection: $end, in: start..., displayedComponents: .date).frame(minHeight: 50)
                    Hairline()
                }
                .font(.jost(.body, .regular))
                .foregroundStyle(Theme.ink)
                // what it comes to: the first useful thing the app tells you
                VStack(spacing: 14) {
                    if !typeSize.isAccessibilitySize {
                        RosetteFigure(title: ready ? week : MoneyFormat.string(0, code: local), caption: "a week", side: 176, faint: !ready)
                    }
                    if ready {
                        Text("About \(week) a week, or \(MoneyFormat.string(perDay.rounded(), code: local)) a day, for \(days) days.")
                            .font(.jost(.body, .regular)).foregroundStyle(Theme.ink)
                        if home != local, budgetInHome {
                            Text("Converted at an approximate rate.")
                                .font(.jost(.subheadline, .regular)).foregroundStyle(Theme.inkSoft)
                        }
                    }
                }
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity)
                VStack(spacing: 0) {
                    Hairline()
                    HStack {
                        Text("Home currency")
                        Spacer()
                        Picker("Home currency", selection: $home) {
                            ForEach(FX.homeCurrencies, id: \.self) { Text($0).tag($0) }
                        }
                        .labelsHidden()
                    }
                    .frame(minHeight: 56)
                    Hairline()
                }
                .font(.jost(.body, .regular))
                .foregroundStyle(Theme.ink)
            }
            .padding(.horizontal, 28)
            .padding(.vertical, 20)
        }
        .scrollDismissesKeyboard(.interactively)
        // always in reach, above the keyboard too
        .safeAreaInset(edge: .bottom, spacing: 0) {
            VStack(spacing: 10) {
                // the keyboard covers the picture, so the figure comes along while they type
                if typingBudget, ready, !typeSize.isAccessibilitySize {
                    Text("That's \(week) a week").font(.jost(.body, .medium)).monospacedDigit().foregroundStyle(Theme.ink)
                }
                Button { openOwn(total ?? 0) } label: {
                    Text(steps == 4 ? "Continue" : "Open my semester").font(.jost(.body, .medium)).frame(maxWidth: .infinity, minHeight: 56)
                }
                .buttonStyle(InkButtonStyle())
                .disabled(!ready)
            }
            .padding(.horizontal, 28)
            .padding(.vertical, 12)
            .background(Theme.paper)
            .overlay(alignment: .top) { Hairline() }
        }
    }

    private func openOwn(_ total: Double) {
        guard let cityId, let city = cities.entry(cityId) else { return }
        let clock = CityClock(tz: TimeZone(identifier: city.tz) ?? .current)
        // someone who added things of their own while looking around keeps them, in the new city's currency
        if let old = store.data.settings.cityId, old != cityId {
            store.moveCity(to: cityId, from: cities.entry(old), to: city, perEur: cities.index?.fxPerEur ?? [:])
        }
        var s = store.data.settings
        s.cityId = cityId
        s.startDay = clock.dayKey(start)
        s.endDay = clock.dayKey(max(start, end))
        s.totalBudget = (total * 100).rounded() / 100
        s.homeCurrency = home
        if let livesIn, livesIn.cityId == cityId {
            s.homeArea = livesIn.area
            s.homeAt = livesIn.at
        }
        s.onboarded = true
        let quizNext = store.data.profile == nil
        if quizNext { store.quizLeftInSetup = true }
        store.data.settings = s
        if me.isSet {
            store.data.me = me.trimmed
            Groups.shared.profileChanged()
        }
        if quizNext { step = 4 } else { store.ownSetupDone() }
    }

    // MARK: The example, and a first guess at a budget

    /// About €120 a week at average-city prices, scaled by the city's cost level: only somewhere to start from.
    private func startingBudget(_ city: CityEntry, days: Int) -> Double {
        let raw = 120 * city.cost * (cities.index?.fxPerEur[city.currency] ?? 1) * Double(days) / 7
        guard raw > 0 else { return 0 }
        let step = pow(10, floor(log10(raw)) - 1)
        return max(1, (raw / step).rounded() * step)
    }

    /// A made-up semester three weeks in, so there's something on every page. Clearly labelled, and gone in one tap.
    private func openExample() {
        guard let cityId, let city = cities.entry(cityId) else { return }
        let clock = CityClock(tz: TimeZone(identifier: city.tz) ?? .current)
        let from = clock.addDays(-21, to: clock.now)
        var s = store.data.settings
        s.cityId = cityId
        s.startDay = clock.dayKey(from)
        s.endDay = clock.dayKey(clock.addDays(16 * 7 - 1, to: from))
        s.totalBudget = startingBudget(city, days: 16 * 7)
        s.homeCurrency = home
        s.onboarded = true
        store.data.settings = s
        store.openExample()
    }
}

/// The first few things worth doing, on Plan until they're done or put away.
struct StartCard: View {
    @Environment(AppStore.self) private var store
    @AppStorage(AppStore.startCardKey) private var show = false
    @AppStorage("root.tab") private var tabRaw = AppTab.plan.rawValue
    @State private var showQuiz = false

    var body: some View {
        let planned = store.data.plan.contains { !$0.sample }
        let quiz = store.data.profile != nil
        let friends = !Groups.shared.groups.isEmpty
        if show, !store.data.hasSample, !(planned && quiz && friends) {
            VStack(alignment: .leading, spacing: 0) {
                HStack {
                    Kicker("Get started")
                    Spacer()
                    Button { withAnimation(.calm) { show = false } } label: {
                        Image(systemName: "xmark").font(.footnote).foregroundStyle(Theme.inkSoft).frame(width: 44, height: 44)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Hide Get started")
                }
                row("Plan today", "A whole day that fits your money, in one tap", done: planned) { Navigator.shared.planAnchor = .planMyDay }
                Hairline()
                row("Say what you like", "A three-minute quiz, for better suggestions", done: quiz) { showQuiz = true }
                Hairline()
                row("Bring your friends", "Plan together and split costs", done: friends) { tabRaw = AppTab.groups.rawValue }
                Hairline()
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 8)
            .sheet(isPresented: $showQuiz) { QuizView() }
        }
    }

    private func row(_ title: String, _ detail: String, done: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Image(systemName: done ? "checkmark.circle.fill" : "circle").font(.system(size: 20))
                    .foregroundStyle(done ? Theme.accent : Theme.ruleStrong)
                VStack(alignment: .leading, spacing: 1) {
                    Text(title).font(.body).foregroundStyle(done ? Theme.inkSoft : Theme.ink)
                    if !done { Text(detail).font(.footnote).foregroundStyle(Theme.inkSoft) }
                }
                .multilineTextAlignment(.leading)
                Spacer(minLength: 4)
                if !done { Image(systemName: "chevron.right").font(.caption).foregroundStyle(Theme.inkSoft) }
            }
            .frame(minHeight: 56)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(done)
        .accessibilityValue(done ? "Done" : "")
    }
}

// MARK: - City picker (also used from Settings)

/// One field: type a city or country and the matches drop down beneath it, best first.
/// Cities with place data can be picked; the ones still being built are listed as coming soon.
struct CityPicker: View {
    @Binding var selected: String?
    var confirmTitle = "Continue"
    /// Setting up: the picked city is printed in the brand's rosette, over its drawing where there is one.
    var showsPicture = false
    /// Setting up: also asks which part of town they live in.
    var livesIn: Binding<HomePick?>? = nil
    var onPick: () -> Void
    @Environment(CityStore.self) private var cities
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var query = ""
    @State private var open = false
    @State private var showRequest = false
    @State private var showAreas = false
    @FocusState private var focused: Bool

    private struct Match: Identifiable {
        let id: String
        let name: String
        let detail: String
        let ready: Bool
    }

    private var chosen: CityEntry? { selected.flatMap { cities.entry($0) } }
    private var trimmed: String { query.trimmingCharacters(in: .whitespaces) }

    var body: some View {
        let results = matches()
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 8) {
                Kicker("Your city")
                Text("Pick your city")
                    .font(.serif(.largeTitle)).tracking(-0.5).foregroundStyle(Theme.ink)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
            }
            .padding(.horizontal, 28).padding(.top, 24).padding(.bottom, 20)

            VStack(spacing: 0) {
                field
                if open {
                    Hairline()
                    dropdown(results)
                }
            }
            .background(Theme.paperRaised)
            .overlay(Rectangle().strokeBorder(open ? Theme.ink.opacity(0.55) : Theme.ruleStrong, lineWidth: 1))
            .padding(.horizontal, 28)
            .padding(.bottom, open ? 12 : 0)

            if !open {
                if let c = chosen {
                    Text("\(c.country) · \(c.places.formatted()) places · \(c.areas) neighbourhoods")
                        .font(.jost(.subheadline, .regular)).foregroundStyle(Theme.inkSoft)
                        .padding(.horizontal, 28).padding(.top, 12)
                }
                if let livesIn, let c = chosen {
                    areaRow(c, livesIn.wrappedValue)
                        .padding(.horizontal, 28).padding(.top, 24)
                } else {
                    Button { showRequest = true } label: {
                        Label("Don't see your city? Request it", systemImage: "plus.circle").font(.jost(.body, .regular))
                    }
                    .buttonStyle(QuietButtonStyle())
                    .padding(.horizontal, 28).padding(.top, 8)
                }
                Spacer(minLength: 0)
                if showsPicture, let c = chosen, !typeSize.isAccessibilitySize {
                    picture(c).frame(maxWidth: .infinity)
                    Spacer(minLength: 0)
                }
                Button { onPick() } label: {
                    Text(confirmTitle).font(.jost(.body, .medium)).frame(maxWidth: .infinity, minHeight: 56)
                }
                .buttonStyle(InkButtonStyle())
                .disabled(chosen == nil)
                .padding(.horizontal, 28).padding(.vertical, 20)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        // a tap anywhere outside the field and its list closes the list
        .background(Color.clear.contentShape(Rectangle()).onTapGesture { close() })
        .calmAnimation(open, reduce: reduceMotion)
        .onChange(of: focused) { _, isFocused in
            if isFocused { open = true } else { settleOnExactMatch() }
        }
        .onChange(of: query) { _, q in
            // editing the name of a picked city un-picks it
            if let c = chosen, q != c.name { selected = nil }
        }
        .task {
            if let c = chosen { query = c.name; return }
            // first visit: straight to typing
            try? await Task.sleep(for: .milliseconds(350))
            focused = true
        }
        .sheet(isPresented: $showRequest) { RequestCitySheet(initial: trimmed) }
        .sheet(isPresented: $showAreas) {
            if let c = chosen, let livesIn { AreaPicker(city: c, picked: livesIn) }
        }
    }

    private func areaRow(_ c: CityEntry, _ pick: HomePick?) -> some View {
        let area = pick?.cityId == c.id ? pick?.name : nil
        return VStack(alignment: .leading, spacing: 8) {
            Kicker("Where you live")
            Button { showAreas = true } label: {
                HStack(spacing: 10) {
                    Image(systemName: "house").font(.system(size: 15)).foregroundStyle(Theme.inkSoft).accessibilityHidden(true)
                    Text(area ?? "Which part of town?").font(.serif(.title3)).foregroundStyle(area == nil ? Theme.inkSoft : Theme.ink)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 4)
                    Image(systemName: "chevron.right").font(.system(size: 14, weight: .medium)).foregroundStyle(Theme.inkSoft).accessibilityHidden(true)
                }
                .padding(.horizontal, 14)
                .frame(minHeight: 54)
                .background(Theme.paperRaised)
                .overlay(Rectangle().strokeBorder(Theme.ruleStrong, lineWidth: 1))
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(area.map { "You live in \($0). Change" } ?? "Which part of town do you live in?")
            Text(area == nil ? "Walking times start here. Not sure yet? Add it later." : "Walking times start here.")
                .font(.jost(.subheadline, .regular)).foregroundStyle(Theme.inkSoft)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    /// Only where there's room for it; the line under the field already says everything it does.
    private func picture(_ c: CityEntry) -> some View {
        let cover = "cover-\(c.id)"
        let area = livesIn?.wrappedValue
        let caption = area?.cityId == c.id ? area?.name ?? c.country : c.country
        return ViewThatFits(in: .vertical) {
            VStack(spacing: -34) {
                RosetteFigure(title: c.name, caption: caption, side: 230)
                if InkArt.exists(cover) { InkArt(name: cover).frame(height: 118) }
            }
            VStack(spacing: -26) {
                RosetteFigure(title: c.name, caption: caption, side: 176)
                if InkArt.exists(cover) { InkArt(name: cover).frame(height: 90) }
            }
            RosetteFigure(title: c.name, caption: caption, side: 150)
            Color.clear.frame(height: 0)
        }
        .id(c.id)
        .transition(.opacity)
    }

    // MARK: The field

    private var field: some View {
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass").font(.system(size: 15)).foregroundStyle(Theme.inkSoft)
                .accessibilityHidden(true)
            TextField("City", text: $query, prompt: Text("Type a city or country").font(.jost(.title3, .light)).foregroundStyle(Theme.inkSoft))
                .font(.serif(.title3))
                .foregroundStyle(Theme.ink)
                .focused($focused)
                .autocorrectionDisabled()
                .textInputAutocapitalization(.words)
                .submitLabel(.done)
                .onSubmit { if let first = matches().first(where: \.ready) { pick(first) } }
                .accessibilityLabel("City")
                .accessibilityHint("Type to search. Matching cities appear below.")
            if !query.isEmpty {
                Button {
                    query = ""
                    focused = true
                } label: {
                    Image(systemName: "xmark.circle.fill").font(.system(size: 16)).foregroundStyle(Theme.inkFaint)
                        .frame(width: 32, height: 44)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Clear")
            }
            Button {
                if open { close() } else { open = true }
            } label: {
                Image(systemName: "chevron.down")
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(Theme.inkSoft)
                    .rotationEffect(.degrees(open ? 180 : 0))
                    .frame(width: 32, height: 44)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(open ? "Hide the list of cities" : "Show all cities")
        }
        .padding(.leading, 14).padding(.trailing, 6)
        .frame(minHeight: 54)
        .contentShape(Rectangle())
        .onTapGesture { focused = true }
    }

    // MARK: The list

    @ViewBuilder
    private func dropdown(_ results: [Match]) -> some View {
        if results.isEmpty {
            VStack(alignment: .leading, spacing: 2) {
                Text("No city called \u{201C}\(trimmed)\u{201D} yet.").font(.serif(.body)).foregroundStyle(Theme.ink)
                Button { showRequest = true } label: {
                    Label("Request it", systemImage: "plus.circle").font(.subheadline)
                }
                .buttonStyle(QuietButtonStyle())
            }
            .padding(.horizontal, 14).padding(.top, 12).padding(.bottom, 4)
            .frame(maxWidth: .infinity, alignment: .leading)
        } else {
            // as tall as its rows, until it reaches the keyboard; then it scrolls
            ViewThatFits(in: .vertical) {
                rows(results)
                ScrollView { rows(results) }
                    .scrollDismissesKeyboard(.immediately)
            }
        }
    }

    private func rows(_ results: [Match]) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(results.enumerated()), id: \.element.id) { i, m in
                if !m.ready && (i == 0 || results[i - 1].ready) {
                    if i > 0 { Hairline() }
                    Kicker("Coming soon").padding(.horizontal, 14).padding(.top, 14).padding(.bottom, 2)
                } else if i > 0 {
                    Hairline().padding(.leading, 14)
                }
                if m.ready {
                    Button { pick(m) } label: { row(m) }
                        .buttonStyle(.plain)
                        .accessibilityLabel("\(m.name), \(m.detail)")
                        .accessibilityAddTraits(selected == m.id ? .isSelected : [])
                } else {
                    row(m)
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel("\(m.name), \(m.detail), place data coming soon")
                }
            }
        }
        .padding(.bottom, 4)
    }

    private func row(_ m: Match) -> some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                highlighted(m.name)
                    .font(.serif(.body))
                    .foregroundStyle(m.ready ? Theme.ink : Theme.inkSoft)
                Text(m.detail).font(.caption).foregroundStyle(m.ready ? Theme.inkSoft : Theme.inkFaint)
            }
            Spacer(minLength: 8)
            if selected == m.id {
                Image(systemName: "checkmark").font(.system(size: 14, weight: .semibold)).foregroundStyle(Theme.accent)
            }
        }
        .padding(.horizontal, 14)
        .frame(minHeight: m.ready ? 54 : 46)
        .contentShape(Rectangle())
    }

    /// The typed letters in the city's name, set in bold ("dri" in Ma**dri**d).
    private func highlighted(_ name: String) -> Text {
        var a = AttributedString(name)
        if !trimmed.isEmpty, let r = a.range(of: trimmed, options: [.caseInsensitive, .diacriticInsensitive]) {
            a[r].font = .serif(.body, weight: .semibold)
        }
        return Text(a)
    }

    // MARK: Matching and picking

    /// Cities with data first; within each, name starts > a word starts > name contains > country.
    private func matches() -> [Match] {
        let q = trimmed.folded
        let ready = (cities.index?.cities ?? []).map {
            Match(id: $0.id, name: $0.name, detail: "\($0.country) · \($0.places.formatted()) places", ready: true)
        }
        let coming = (cities.index?.pending ?? []).map {
            Match(id: $0.id, name: $0.name, detail: $0.country, ready: false)
        }
        func rank(_ m: Match) -> Int? {
            if q.isEmpty { return 0 }
            let name = m.name.folded
            if name.hasPrefix(q) { return 0 }
            if name.split(whereSeparator: { $0 == " " || $0 == "-" }).contains(where: { $0.hasPrefix(q) }) { return 1 }
            if name.contains(q) { return 2 }
            if m.detail.folded.contains(q) { return 3 }
            return nil
        }
        // with nothing typed, keep the index's own order (the most-studied-in cities first)
        return (ready + coming).enumerated()
            .compactMap { i, m in rank(m).map { (m: m, rank: $0, order: i) } }
            .sorted { a, b in
                if a.m.ready != b.m.ready { return a.m.ready }
                if a.rank != b.rank { return a.rank < b.rank }
                return q.isEmpty ? a.order < b.order : a.m.name < b.m.name
            }
            .map(\.m)
    }

    private func pick(_ m: Match) {
        guard m.ready else { return }
        selected = m.id
        query = m.name
        focused = false
        open = false
    }

    private func close() {
        focused = false
        open = false
    }

    /// Typing a city's full name and putting the keyboard away counts as picking it.
    private func settleOnExactMatch() {
        guard chosen == nil, !trimmed.isEmpty,
              let m = matches().first(where: { $0.ready && $0.name.folded == trimmed.folded }) else { return }
        pick(m)
    }
}

/// A part of town someone said they live in.
struct HomePick: Equatable {
    let cityId: String
    let area: Int
    let name: String
    let at: [Double]
}

/// The city's neighbourhoods, A to Z, with a search. "Not sure yet" leaves it at the centre.
private struct AreaPicker: View {
    let city: CityEntry
    @Binding var picked: HomePick?
    @Environment(CityStore.self) private var cities
    @Environment(\.dismiss) private var dismiss
    @State private var areas: [HomePick] = []
    @State private var loaded = false
    @State private var query = ""

    var body: some View {
        let q = query.trimmingCharacters(in: .whitespaces).folded
        let shown = q.isEmpty ? areas : areas.filter { $0.name.folded.contains(q) }
        VStack(alignment: .leading, spacing: 0) {
            SheetHeader(kicker: city.name, title: "Where do you live?") { dismiss() }
            HStack(spacing: 10) {
                Image(systemName: "magnifyingglass").font(.system(size: 15)).foregroundStyle(Theme.inkSoft).accessibilityHidden(true)
                TextField("Search parts of town", text: $query, prompt: Text("Search parts of town").font(.jost(.body, .light)).foregroundStyle(Theme.inkSoft))
                    .font(.serif(.body)).foregroundStyle(Theme.ink)
                    .autocorrectionDisabled()
                    .submitLabel(.done)
            }
            .padding(.horizontal, 14)
            .frame(minHeight: 50)
            .background(Theme.paperRaised)
            .overlay(Rectangle().strokeBorder(Theme.ruleStrong, lineWidth: 1))
            .padding(.horizontal, 20).padding(.vertical, 12)
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    if q.isEmpty {
                        row("Not sure yet", detail: "Walking times start from the centre", on: picked?.cityId != city.id) { picked = nil }
                    }
                    ForEach(shown, id: \.area) { a in
                        row(a.name, detail: nil, on: picked == a) { picked = a }
                    }
                    if loaded {
                        Text(shown.isEmpty ? "Not on the list. Pick the closest one you know." : "Can't find yours? Pick the closest one.")
                            .font(.jost(.subheadline, .regular)).foregroundStyle(Theme.inkSoft).padding(.vertical, 16)
                    } else {
                        ProgressView().frame(maxWidth: .infinity).padding(.vertical, 24)
                    }
                }
                .padding(.horizontal, 20)
            }
            .scrollDismissesKeyboard(.immediately)
        }
        .paperBackground()
        .presentationDetents([.large])
        .task {
            if let data = await cities.data(for: city.id) {
                areas = data.areas.enumerated()
                    .map { HomePick(cityId: city.id, area: $0.offset, name: $0.element.name, at: [$0.element.y, $0.element.x]) }
                    .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
            }
            loaded = true
        }
    }

    private func row(_ name: String, detail: String?, on: Bool, action: @escaping () -> Void) -> some View {
        Button { action(); dismiss() } label: {
            VStack(spacing: 0) {
                HStack {
                    VStack(alignment: .leading, spacing: 1) {
                        Text(name).font(.jost(.body, .regular)).foregroundStyle(Theme.ink)
                        if let detail { Text(detail).font(.jost(.subheadline, .regular)).foregroundStyle(Theme.inkSoft) }
                    }
                    .multilineTextAlignment(.leading)
                    Spacer(minLength: 8)
                    if on { Image(systemName: "checkmark").font(.system(size: 14, weight: .semibold)).foregroundStyle(Theme.accent) }
                }
                .frame(minHeight: 52)
                Hairline()
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

struct RequestCitySheet: View {
    var initial = ""
    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            SheetHeader(kicker: "Request a city", title: "Where should we add?") { dismiss() }
            VStack(alignment: .leading, spacing: 16) {
                TextField("City name", text: $name).font(.serif(.title3)).padding(.vertical, 8).overlay(alignment: .bottom) { Hairline() }
                Text("Your request is saved on this phone. Nothing is sent anywhere unless you choose to share it. Each city is built from OpenStreetMap by the app's open build script, so adding one is quick.")
                    .font(.footnote).foregroundStyle(Theme.inkSoft).fixedSize(horizontal: false, vertical: true)
                HStack {
                    Button("Save request") {
                        if !name.isEmpty { store.data.cityRequests.append(name) }
                        dismiss()
                    }
                    .buttonStyle(InkButtonStyle())
                    .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
                    ShareLink(item: "Please add \(name) to Semester Wallet's cities.") {
                        Label("Share request", systemImage: "square.and.arrow.up")
                    }
                    .buttonStyle(QuietButtonStyle())
                    .disabled(name.isEmpty)
                }
                if !store.data.cityRequests.isEmpty {
                    Text("Requested so far: " + store.data.cityRequests.joined(separator: ", ")).font(.caption).foregroundStyle(Theme.inkSoft)
                }
            }
            .padding(20)
            Spacer()
        }
        .paperBackground()
        .presentationDetents([.medium])
        .onAppear { name = initial }
    }
}

/// A new phone: bring the semester back from iCloud instead of setting it up again. Once it arrives the
/// semester is onboarded, so the app opens on it and this sheet goes with the onboarding.
private struct RestoreSheet: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let sync = Sync.shared
        VStack(alignment: .leading, spacing: 0) {
            SheetHeader(kicker: "Welcome back", title: "Bring your semester back") { dismiss() }
            VStack(alignment: .leading, spacing: 16) {
                Text(GoogleAuth.isConfigured
                     ? "Sign in the same way you did on your other phone, with Apple or Google, on a phone signed in to the same iCloud. Your semester comes back, photos included."
                     : "Sign in with the Apple Account you used on your other phone. Your semester comes back from your own iCloud, photos included.")
                    .font(.subheadline).foregroundStyle(Theme.inkSoft).fixedSize(horizontal: false, vertical: true)
                if !sync.isSignedIn {
                    if let notice = sync.notice {
                        Text(notice).font(.caption).foregroundStyle(Theme.ink).fixedSize(horizontal: false, vertical: true)
                    }
                    SignInButtons()
                } else if sync.status == .syncing {
                    HStack(spacing: 8) {
                        ProgressView()
                        Text("Looking for your semester in iCloud…")
                    }
                    .font(.subheadline).foregroundStyle(Theme.inkSoft)
                } else if sync.nothingToRestore {
                    Text("Signed in, but there's no semester for this account in iCloud yet. Set one up and it'll sync from here.")
                        .font(.subheadline).foregroundStyle(Theme.ink).fixedSize(horizontal: false, vertical: true)
                    Button("Set up a semester") { dismiss() }.buttonStyle(InkButtonStyle())
                } else if case .problem(let message) = sync.status {
                    Text(message).font(.subheadline).foregroundStyle(Theme.rose).fixedSize(horizontal: false, vertical: true)
                    Button("Try again") { Task { await sync.sync() } }.buttonStyle(QuietButtonStyle())
                }
                Spacer()
            }
            .padding(.horizontal, 20)
            .padding(.top, 12)
        }
    }
}
