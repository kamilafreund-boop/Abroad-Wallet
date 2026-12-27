import SwiftUI

/// Fifteen questions, about three minutes. Designed to reveal real habits, not just preferences;
/// many take up to three answers, because most people are more than one thing.
struct QuizView: View {
    /// The last step of setting up: now or later, and either way it ends by opening the semester.
    struct Setup {
        let title: String
        var back: (() -> Void)?
        let done: () -> Void
    }
    var setup: Setup?
    @Environment(AppStore.self) private var store
    @Environment(CityStore.self) private var cities
    @Environment(\.dismiss) private var dismiss
    @State private var q = -1
    @State private var p = TasteProfile()
    /// questions answered this time; a defaulted answer isn't shown as chosen until it is
    @State private var answered: Set<Int> = []
    @State private var retaking = false

    private let count = 15

    var body: some View {
        let currency = cities.entry(store.cityId)?.currency ?? "EUR"
        let cost = (cities.entry(store.cityId)?.cost ?? 1) * (cities.index?.fxPerEur[currency] ?? 1)
        VStack(alignment: .leading, spacing: 0) {
            if q >= 0 && q < count {
                HStack {
                    Button { q -= 1 } label: {
                        Image(systemName: "chevron.left").foregroundStyle(Theme.inkSoft).frame(width: 44, height: 44)
                    }
                    .accessibilityLabel("Previous question")
                    Spacer()
                    Kicker("\(q + 1) of \(count)")
                    Spacer()
                    Button("Skip") { advance() }.buttonStyle(QuietButtonStyle(tint: Theme.inkSoft)).padding(.trailing, 12)
                }
                .padding(.horizontal, 8)
                GeometryReader { g in Rectangle().fill(Theme.accentFill).frame(width: g.size.width * CGFloat(q + 1) / CGFloat(count), height: 1.5) }
                    .frame(height: 1.5).background(Theme.rule)
            }
            if let setup, q < 0 || q >= count {
                HStack {
                    if let back = q < 0 ? setup.back : { q = count - 1 } {
                        Button(action: back) {
                            Image(systemName: "chevron.left").font(.system(size: 16, weight: .medium)).foregroundStyle(Theme.inkSoft).frame(width: 44, height: 44)
                        }
                        .accessibilityLabel("Back")
                    } else {
                        Color.clear.frame(width: 44, height: 44)
                    }
                    Spacer()
                    Text(setup.title).font(.jost(.subheadline, .regular)).foregroundStyle(Theme.inkSoft)
                    Spacer()
                    Color.clear.frame(width: 44, height: 44)
                }
                .padding(.horizontal, 8)
                Rectangle().fill(Theme.accentFill).frame(height: 2).accessibilityHidden(true)
            }
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    switch q {
                    case -1: intro
                    case 0: multi("Your best weeks have a lot of…", hint: "Pick up to three", options: BestWeek.allCases, title: { $0.title }, detail: { $0.detail }, selection: $p.bestWeeks)
                    case 1: single("Who are you usually out with?", options: Company.allCases, title: { $0.title }, value: p.company) { p.company = $0 }
                    case 2: single("How many nights a week do you go out?", options: [0, 1, 2, 3, 4], title: { ["Rarely, if ever", "One", "Two", "Three", "Four or more"][$0] }, value: p.nightsOut) { p.nightsOut = $0 }
                    case 3: multi("When you do go out, it's for…", hint: "Pick up to three", options: BarVibe.allCases, title: { $0.title }, detail: { _ in nil }, selection: list(\.barVibes))
                    case 4: single("On a free day, you're up…", options: WakeTime.allCases, title: { $0.title }, value: p.wake) { p.wake = $0 }
                    case 5: multi("A free morning is for…", hint: "Pick up to three", options: Morning.allCases, title: { $0.title }, detail: { _ in nil }, selection: firstOf(\.mornings, primary: \.morning))
                    case 6: multi("A free afternoon is for…", hint: "Pick up to three", options: Afternoon.allCases, title: { $0.title }, detail: { _ in nil }, selection: firstOf(\.afternoons, primary: \.afternoon))
                    case 7: multi("When you eat out, you go for…", hint: "Pick up to three", options: Eating.allCases, title: { $0.title }, detail: { _ in nil }, selection: firstOf(\.eatings, primary: \.eating))
                    case 8: multi("Food you'd cross town for", hint: "Pick up to three", options: Cuisine.allCases, title: { $0.title }, detail: { _ in nil }, selection: list(\.cuisines))
                    case 9: single("What does dinner out usually cost you?", options: [1, 2, 3, 4], title: { priceLabel($0, eur: [12, 25, 45, 80], code: currency, scale: cost) }, value: p.dinnerLevel) { p.dinnerLevel = $0 }
                    case 10: single("And a night out, all in?", options: [1, 2, 3, 4], title: { priceLabel($0, eur: [15, 35, 60, 100], code: currency, scale: cost) }, value: p.nightLevel) { p.nightLevel = $0 }
                    case 11: single("How do you get around?", options: Getting.allCases, title: { $0.title }, value: p.getting) { p.getting = $0 }
                    case 12: single("Tourist spots?", options: Touristy.allCases, title: { $0.title }, value: p.touristy) { p.touristy = $0 }
                    case 13: multi("What do you want more of?", hint: "Pick up to three", options: WantMore.allCases, title: { $0.title }, detail: { _ in nil }, selection: $p.wantMore)
                    case 14: needs
                    default: result(currency)
                    }
                }
                .padding(24)
                // each question replaces the last outright: no cross-fade, nothing left behind
                .id(q)
                .transition(.identity)
            }
            // always in reach, however long the list; one-answer questions move on by themselves
            .safeAreaInset(edge: .bottom, spacing: 0) {
                if [0, 3, 5, 6, 7, 8, 13, 14].contains(q) {
                    Button { advance() } label: {
                        Text(q == count - 1 ? "See my profile" : "Next").font(.jost(.body, .medium)).frame(maxWidth: .infinity, minHeight: 56)
                    }
                    .buttonStyle(InkButtonStyle())
                    .padding(.horizontal, 24).padding(.vertical, 12)
                    .background(Theme.paper)
                    .overlay(alignment: .top) { Hairline() }
                }
            }
        }
        .paperBackground()
        .onAppear { if let existing = store.data.profile { p = existing; retaking = true } }
    }

    private func advance() { withAnimation(nil) { q += 1 } }

    /// A binding to one of the profile's optional lists (empty when never answered).
    private func list<T>(_ path: WritableKeyPath<TasteProfile, [T]?>) -> Binding<[T]> {
        Binding(get: { p[keyPath: path] ?? [] }, set: { p[keyPath: path] = $0 })
    }

    /// A multi-answer list whose first pick also becomes the single answer older code reads.
    private func firstOf<T>(_ path: WritableKeyPath<TasteProfile, [T]?>, primary: WritableKeyPath<TasteProfile, T>) -> Binding<[T]> {
        Binding(get: { p[keyPath: path] ?? (retaking ? [p[keyPath: primary]] : []) },
                set: { new in
                    p[keyPath: path] = new
                    if let first = new.first { p[keyPath: primary] = first }
                })
    }

    private func priceLabel(_ level: Int, eur: [Double], code: String, scale: Double) -> String {
        let tier = MoneyFormat.tierTitle(level, code: code)
        let lo = level == 1 ? 0 : eur[level - 2]
        let hi = eur[level - 1]
        func m(_ v: Double) -> String { MoneyFormat.string((v * scale / 5).rounded() * 5, code: code) }
        switch level {
        case 1: return "\(tier) · under \(m(hi))"
        case 4: return "\(tier) · \(m(lo)) and up"
        default: return "\(tier) · \(m(lo))–\(m(hi))"
        }
    }

    private var intro: some View {
        VStack(alignment: .leading, spacing: 18) {
            Kicker("Taste quiz", color: Theme.accent)
            Text(setup == nil ? "Fifteen quick questions about how you actually spend your time." : "Now, what do you like?")
                .font(.custom(BrandFont.medium, size: 32, relativeTo: .largeTitle)).foregroundStyle(Theme.ink).fixedSize(horizontal: false, vertical: true)
            Text(setup == nil
                 ? "About three minutes. Pick more than one answer where it fits; the more honest you are, the better your first suggestions. After that the app learns from what you rate, save, skip, finish and spend. All of it stays on this phone."
                 : "Fifteen quick questions, about three minutes. Your answers shape your first suggestions. After that, the app learns from what you save, rate and skip.")
                .font(.subheadline).foregroundStyle(Theme.inkSoft).fixedSize(horizontal: false, vertical: true)
            Button { q = 0 } label: { Text("Start the quiz").frame(maxWidth: .infinity) }
                .buttonStyle(InkButtonStyle())
            if let setup {
                Button { setup.done() } label: { Text("Do it later").frame(maxWidth: .infinity) }
                    .buttonStyle(InkButtonStyle(filled: false))
                Text("It'll be waiting under Get started on Plan, and in the menu.")
                    .font(.footnote).foregroundStyle(Theme.inkSoft).fixedSize(horizontal: false, vertical: true)
            } else {
                Button {
                    dismiss()
                } label: { Text("Not now").frame(maxWidth: .infinity) }
                .buttonStyle(QuietButtonStyle(tint: Theme.inkSoft))
            }
        }
        .padding(.top, 40)
    }

    private func question(_ text: String, hint: String? = nil) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(text).font(.serif(.title)).foregroundStyle(Theme.ink).fixedSize(horizontal: false, vertical: true)
            if let hint { Text(hint).font(.footnote).foregroundStyle(Theme.inkSoft) }
        }
        .padding(.top, 20).padding(.bottom, 18)
    }

    private func optionRow(_ title: String, detail: String?, selected: Bool, multi: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 14) {
                Image(systemName: selected ? (multi ? "checkmark.square.fill" : "largecircle.fill.circle") : (multi ? "square" : "circle"))
                    .font(.system(size: 20)).foregroundStyle(selected ? Theme.accent : Theme.ruleStrong)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.body).foregroundStyle(Theme.ink)
                    if let detail { Text(detail).font(.caption).foregroundStyle(Theme.inkSoft) }
                }
                Spacer()
            }
            .frame(minHeight: 54)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func single<T: Hashable>(_ text: String, options: [T], title: @escaping (T) -> String, value: T?, set: @escaping (T) -> Void) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            question(text)
            ForEach(options, id: \.self) { o in
                optionRow(title(o), detail: nil, selected: o == value && (retaking || answered.contains(q)), multi: false) {
                    set(o)
                    answered.insert(q)
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.18) { advance() }
                }
                Hairline()
            }
        }
    }

    private func multi<T: Hashable>(_ text: String, hint: String, options: [T], title: @escaping (T) -> String, detail: @escaping (T) -> String?, selection: Binding<[T]>, max: Int = 3) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            question(text, hint: hint)
            ForEach(options, id: \.self) { o in
                let on = selection.wrappedValue.contains(o)
                optionRow(title(o), detail: detail(o), selected: on, multi: true) {
                    if on { selection.wrappedValue.removeAll { $0 == o } }
                    else {
                        selection.wrappedValue.append(o)
                        if selection.wrappedValue.count > max { selection.wrappedValue.removeFirst() }
                    }
                }
                Hairline()
            }
        }
    }

    private var needs: some View {
        VStack(alignment: .leading, spacing: 0) {
            question("Anything we should know?", hint: "Optional, and only used on this phone.")
            ForEach(Diet.allCases) { d in
                optionRow(d.title, detail: nil, selected: p.diet == d, multi: false) { p.diet = d }
                Hairline()
            }
            Toggle(isOn: $p.stepFree) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("I need step-free access").font(.body).foregroundStyle(Theme.ink)
                    Text("Favours places mapped as wheelchair accessible.").font(.caption).foregroundStyle(Theme.inkSoft)
                }
            }
            .tint(Theme.accentFill)
            .frame(minHeight: 60)
        }
    }

    /// A second line for the profile card built from the newer answers.
    private var details: String {
        var bits: [String] = []
        if let v = p.barVibes, !v.isEmpty { bits.append("Nights: " + v.prefix(2).map { $0.title.lowercased() }.joined(separator: ", ")) }
        if let c = p.cuisines, !c.isEmpty { bits.append("Food: " + c.prefix(2).map { $0.title.lowercased() }.joined(separator: ", ")) }
        if let w = p.wake { bits.append("Up \(w.title.lowercased())") }
        if let t = p.touristy, t != .mix { bits.append(t == .avoid ? "Off the tourist trail" : "Loves the classics") }
        return bits.joined(separator: " · ")
    }

    private func result(_ currency: String) -> some View {
        VStack(alignment: .leading, spacing: 18) {
            Kicker("Your profile", color: Theme.accent)
            Text(p.summary(currency: currency)).font(.custom(BrandFont.medium, size: 30, relativeTo: .largeTitle)).foregroundStyle(Theme.ink)
                .fixedSize(horizontal: false, vertical: true)
            if !details.isEmpty { Text(details).font(.subheadline).foregroundStyle(Theme.ink).fixedSize(horizontal: false, vertical: true) }
            Text("This is just the starting point. Every rating, save, skip, finished plan and expense makes the suggestions better, all on this phone. You can retake the quiz any time from Settings.")
                .font(.subheadline).foregroundStyle(Theme.inkSoft).fixedSize(horizontal: false, vertical: true)
            Button {
                if let setup {
                    // every question skipped says nothing about them, so it isn't kept as if it did
                    if p != TasteProfile() || !answered.isEmpty { store.data.profile = p }
                    setup.done()
                } else {
                    store.data.profile = p
                    dismiss()
                }
            } label: { Text(setup == nil ? "Save" : "Open my semester").frame(maxWidth: .infinity) }
            .buttonStyle(InkButtonStyle())
            Button("Retake") { q = 0 }.buttonStyle(QuietButtonStyle())
        }
        .padding(.top, 30)
    }
}
