import SwiftUI

/// Under 60 seconds: pick a city, set the budget and dates, optionally take the quiz.
struct OnboardingView: View {
    @Environment(AppStore.self) private var store
    @Environment(CityStore.self) private var cities
    @State private var step = 0
    @State private var cityId: String?
    @State private var start = Date()
    @State private var end = Calendar.current.date(byAdding: .weekOfYear, value: 16, to: Date()) ?? Date()
    @State private var budget = ""
    @State private var home = Locale.current.currency?.identifier ?? "USD"
    @State private var budgetInHome = true
    @State private var showRestore = false

    var body: some View {
        VStack(spacing: 0) {
            if step > 0 && step < 3 {
                HStack {
                    Button { step -= 1 } label: {
                        Image(systemName: "chevron.left").font(.system(size: 16, weight: .medium)).foregroundStyle(Theme.inkSoft).frame(width: 44, height: 44)
                    }
                    .accessibilityLabel("Back")
                    Spacer()
                    Text("\(step) of 3").font(.caption).foregroundStyle(Theme.inkSoft)
                    Spacer()
                    Color.clear.frame(width: 44, height: 44)
                }
                .padding(.horizontal, 8)
                GeometryReader { g in
                    Rectangle().fill(Theme.accentFill).frame(width: g.size.width * CGFloat(step) / 3, height: 1.5)
                }
                .frame(height: 1.5)
                .background(Theme.rule)
            }
            switch step {
            case 0: welcome
            case 1: CityPicker(selected: $cityId) { step = 2 }
            case 2: budgetStep
            default: quizOffer
            }
        }
        .paperBackground()
        .onAppear {
            if !FX.homeCurrencies.contains(home) { home = "USD" }
        }
        .sheet(isPresented: $showRestore) {
            RestoreSheet().presentationDetents([.height(400), .large]).paperBackground()
        }
    }

    // MARK: Welcome

    private var welcome: some View {
        VStack(alignment: .leading, spacing: 0) {
            Spacer(minLength: 8)
            // shrinks to whatever room the small phones leave; the words always come first
            InkArt(name: "art-welcome")
                .frame(maxWidth: .infinity, maxHeight: 230, alignment: .leading)
                .padding(.bottom, 20)
            Kicker("Semester Wallet", color: Theme.accent)
            Text("Make the most of your semester, not just your money.")
                .font(.custom(BrandFont.medium, size: 38, relativeTo: .largeTitle))
                .foregroundStyle(Theme.ink)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 12)
            Hairline().padding(.vertical, 24)
            VStack(alignment: .leading, spacing: 14) {
                point("tab-plan", "A plan for today, a slow day when you need one, and what's worth going to tonight.")
                point("tab-discover", "The places that make a city worth living in, including the ones everyone talks about.")
                point("tab-money", "A weekly figure that's honest, and a treat jar for what you don't spend.")
                point("lock", "Everything stays on this phone, or in your own iCloud if you sign in. No tracking.")
            }
            Spacer()
            Button { step = 1 } label: { Text("Begin").frame(maxWidth: .infinity) }
                .buttonStyle(InkButtonStyle())
            Button { showRestore = true } label: {
                Text("Used it on another phone? Bring your semester back").font(.footnote).frame(maxWidth: .infinity)
            }
            .buttonStyle(QuietButtonStyle())
            .padding(.top, 10)
            Text("Places © OpenStreetMap contributors")
                .font(.caption2).foregroundStyle(Theme.inkFaint).frame(maxWidth: .infinity).padding(.top, 12)
        }
        .padding(28)
    }

    private func point(_ icon: String, _ text: String) -> some View {
        HStack(alignment: .top, spacing: 14) {
            // the app's own line icons where there is one (they match the tab bar), a system symbol otherwise
            Group {
                if InkArt.exists(icon) {
                    Image(icon).resizable().renderingMode(.template).scaledToFit().frame(width: 18, height: 18)
                } else {
                    Image(systemName: icon).font(.system(size: 16))
                }
            }
            .foregroundStyle(Theme.accent).frame(width: 22).accessibilityHidden(true)
            Text(text).font(.subheadline).foregroundStyle(Theme.ink).fixedSize(horizontal: false, vertical: true)
        }
    }

    // MARK: Budget & dates

    private var budgetStep: some View {
        let entry = cityId.flatMap { cities.entry($0) }
        let local = entry?.currency ?? "EUR"
        let rate = FX.referenceRate(local: local, home: home, perEur: cities.index?.fxPerEur ?? [:])
        let total: Double? = parseAmount(budget).map { budgetInHome && home != local ? $0 / max(rate, 0.000001) : $0 }
        let days = max(1, (Calendar.current.dateComponents([.day], from: start, to: end).day ?? 0) + 1)
        return ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                VStack(alignment: .leading, spacing: 6) {
                    Kicker(entry?.name ?? "Your semester")
                    Text("Budget and dates").font(.serif(.largeTitle)).foregroundStyle(Theme.ink)
                }
                VStack(spacing: 0) {
                    DatePicker("Semester starts", selection: $start, displayedComponents: .date).frame(minHeight: 50)
                    Hairline()
                    DatePicker("Semester ends", selection: $end, in: start..., displayedComponents: .date).frame(minHeight: 50)
                    Hairline()
                    HStack {
                        Text("Home currency")
                        Spacer()
                        Picker("Home currency", selection: $home) {
                            ForEach(FX.homeCurrencies, id: \.self) { Text($0).tag($0) }
                        }
                        .labelsHidden()
                    }
                    .frame(minHeight: 50)
                    Hairline()
                }
                VStack(alignment: .leading, spacing: 8) {
                    Kicker("Total budget for the semester")
                    HStack(alignment: .firstTextBaseline) {
                        TextField("0", text: $budget)
                            .font(.custom(BrandFont.medium, size: 40, relativeTo: .largeTitle))
                            .keyboardType(.decimalPad)
                        if home != local {
                            Picker("", selection: $budgetInHome) {
                                Text(home).tag(true)
                                Text(local).tag(false)
                            }
                            .pickerStyle(.segmented)
                            .frame(width: 120)
                        } else {
                            Text(local).foregroundStyle(Theme.inkSoft)
                        }
                    }
                    .overlay(alignment: .bottom) { Hairline() }
                    Text("What you'll spend while you're there: food, going out, transport, trips. Leave out rent if it's already paid.")
                        .font(.footnote).foregroundStyle(Theme.inkSoft)
                    if let total, total > 0 {
                        let perDay = total / Double(days)
                        Text("That's about \(MoneyFormat.string((perDay * 7).rounded(), code: local)) a week, \(MoneyFormat.string(perDay.rounded(), code: local)) a day, over \(days) days.")
                            .font(.subheadline).foregroundStyle(Theme.ink)
                        if home != local {
                            Text("Converted at an approximate reference rate. You can set your own later.").font(.caption).foregroundStyle(Theme.inkSoft)
                        }
                    }
                }
                Button {
                    guard let cityId, let city = cities.entry(cityId) else { return }
                    let clock = CityClock(tz: TimeZone(identifier: city.tz) ?? .current)
                    var s = store.data.settings
                    s.cityId = cityId
                    s.startDay = clock.dayKey(start)
                    s.endDay = clock.dayKey(max(start, end))
                    s.totalBudget = ((total ?? 0) * 100).rounded() / 100
                    s.homeCurrency = home
                    store.data.settings = s
                    step = 3
                } label: { Text("Continue").frame(maxWidth: .infinity) }
                .buttonStyle(InkButtonStyle())
                .disabled((total ?? 0) <= 0)
                .opacity((total ?? 0) <= 0 ? 0.5 : 1)
            }
            .padding(24)
        }
        .scrollDismissesKeyboard(.interactively)
    }

    // MARK: Quiz offer

    @ViewBuilder
    private var quizOffer: some View {
        QuizView(isOnboarding: true) { finish() }
    }

    private func finish() {
        store.data.settings.onboarded = true
        store.loadSampleWhenReady = true
    }
}

// MARK: - City picker (also used from Settings)

/// One field: type a city or country and the matches drop down beneath it, best first.
/// Cities with place data can be picked; the ones still being built are listed as coming soon.
struct CityPicker: View {
    @Binding var selected: String?
    var confirmTitle = "Continue"
    var onPick: () -> Void
    @Environment(CityStore.self) private var cities
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var query = ""
    @State private var open = false
    @State private var showRequest = false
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
            VStack(alignment: .leading, spacing: 6) {
                Kicker("Where are you spending the semester?")
                Text("Pick your city").font(.serif(.largeTitle)).foregroundStyle(Theme.ink)
            }
            .padding(.horizontal, 24).padding(.top, 16).padding(.bottom, 20)

            VStack(spacing: 0) {
                field
                if open {
                    Hairline()
                    dropdown(results)
                }
            }
            .background(Theme.paperRaised)
            .overlay(Rectangle().strokeBorder(open ? Theme.ink.opacity(0.55) : Theme.ruleStrong, lineWidth: 1))
            .padding(.horizontal, 24)
            .padding(.bottom, open ? 12 : 0)

            if !open {
                if let c = chosen {
                    Text("\(c.country) · \(c.places.formatted()) places · \(c.areas) neighbourhoods")
                        .font(.footnote).foregroundStyle(Theme.inkSoft)
                        .padding(.horizontal, 24).padding(.top, 10)
                }
                Button { showRequest = true } label: {
                    Label("Don't see your city? Request it", systemImage: "plus.circle").font(.subheadline)
                }
                .buttonStyle(QuietButtonStyle())
                .padding(.horizontal, 24).padding(.top, 8)
                Spacer(minLength: 0)
                Button { onPick() } label: { Text(confirmTitle).frame(maxWidth: .infinity) }
                    .buttonStyle(InkButtonStyle())
                    .disabled(chosen == nil)
                    .opacity(chosen == nil ? 0.5 : 1)
                    .padding(24)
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
    }

    // MARK: The field

    private var field: some View {
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass").font(.system(size: 15)).foregroundStyle(Theme.inkSoft)
                .accessibilityHidden(true)
            TextField("Type a city or country", text: $query)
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
