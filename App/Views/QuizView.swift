import SwiftUI

/// About ten questions, under two minutes. Designed to reveal real habits, not just preferences.
struct QuizView: View {
    var isOnboarding = false
    var onDone: (() -> Void)? = nil
    @Environment(AppStore.self) private var store
    @Environment(CityStore.self) private var cities
    @Environment(\.dismiss) private var dismiss
    @State private var q = -1
    @State private var p = TasteProfile()
    /// questions answered this time; a defaulted answer isn't shown as chosen until it is
    @State private var answered: Set<Int> = []
    @State private var retaking = false

    private let count = 10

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
                GeometryReader { g in Rectangle().fill(Theme.brassFill).frame(width: g.size.width * CGFloat(q + 1) / CGFloat(count), height: 1.5) }
                    .frame(height: 1.5).background(Theme.rule)
            }
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    switch q {
                    case -1: intro
                    case 0: multi("Your best weeks have a lot of…", hint: "Pick up to two", options: BestWeek.allCases, title: { $0.title }, detail: { $0.detail }, selection: $p.bestWeeks)
                    case 1: single("Who are you usually out with?", options: Company.allCases, title: { $0.title }, value: p.company) { p.company = $0 }
                    case 2: single("How many nights a week do you go out?", options: [0, 1, 2, 3], title: { ["Rarely, if ever", "One", "Two", "Three or more"][$0] }, value: p.nightsOut) { p.nightsOut = $0 }
                    case 3: single("A free morning is for…", options: Morning.allCases, title: { $0.title }, value: p.morning) { p.morning = $0 }
                    case 4: single("A free afternoon is for…", options: Afternoon.allCases, title: { $0.title }, value: p.afternoon) { p.afternoon = $0 }
                    case 5: single("When you eat out, you go for…", options: Eating.allCases, title: { $0.title }, value: p.eating) { p.eating = $0 }
                    case 6: single("What does dinner out usually cost you?", options: [1, 2, 3, 4], title: { priceLabel($0, eur: [12, 25, 45, 80], code: currency, scale: cost) }, value: p.dinnerLevel) { p.dinnerLevel = $0 }
                    case 7: single("And a night out, all in?", options: [1, 2, 3, 4], title: { priceLabel($0, eur: [15, 35, 60, 100], code: currency, scale: cost) }, value: p.nightLevel) { p.nightLevel = $0 }
                    case 8: multi("What do you want more of?", hint: "Pick up to two", options: WantMore.allCases, title: { $0.title }, detail: { _ in nil }, selection: $p.wantMore)
                    case 9: needs
                    default: result(currency)
                    }
                }
                .padding(24)
                // each question replaces the last outright: no cross-fade, nothing left behind
                .id(q)
                .transition(.identity)
            }
        }
        .paperBackground()
        .onAppear { if let existing = store.data.profile { p = existing; retaking = true } }
    }

    private func advance() { withAnimation(nil) { q += 1 } }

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
            Kicker("Taste quiz", color: Theme.brass)
            Text("Ten quick questions about how you actually spend your time.")
                .font(.system(size: 32, design: .serif)).foregroundStyle(Theme.ink).fixedSize(horizontal: false, vertical: true)
            Text("Under two minutes. Your answers set the starting point; after that the app learns from what you rate, save, skip and spend. All of it stays on this phone.")
                .font(.subheadline).foregroundStyle(Theme.inkSoft).fixedSize(horizontal: false, vertical: true)
            Button { q = 0 } label: { Text("Start the quiz").frame(maxWidth: .infinity) }
                .buttonStyle(InkButtonStyle())
            Button {
                if isOnboarding { onDone?() } else { dismiss() }
            } label: { Text(isOnboarding ? "Skip for now" : "Not now").frame(maxWidth: .infinity) }
            .buttonStyle(QuietButtonStyle(tint: Theme.inkSoft))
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
                    .font(.system(size: 20)).foregroundStyle(selected ? Theme.brass : Theme.ruleStrong)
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

    private func single<T: Hashable>(_ text: String, options: [T], title: @escaping (T) -> String, value: T, set: @escaping (T) -> Void) -> some View {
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

    private func multi<T: Hashable>(_ text: String, hint: String, options: [T], title: @escaping (T) -> String, detail: @escaping (T) -> String?, selection: Binding<[T]>) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            question(text, hint: hint)
            ForEach(options, id: \.self) { o in
                let on = selection.wrappedValue.contains(o)
                optionRow(title(o), detail: detail(o), selected: on, multi: true) {
                    if on { selection.wrappedValue.removeAll { $0 == o } }
                    else {
                        selection.wrappedValue.append(o)
                        if selection.wrappedValue.count > 2 { selection.wrappedValue.removeFirst() }
                    }
                }
                Hairline()
            }
            Button { advance() } label: { Text("Next").frame(maxWidth: .infinity) }
                .buttonStyle(InkButtonStyle()).padding(.top, 20)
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
                    Text("I need step-free access")
                    Text("Favours places mapped as wheelchair accessible.").font(.caption).foregroundStyle(Theme.inkSoft)
                }
            }
            .tint(Theme.brassFill)
            .frame(minHeight: 60)
            Button { advance() } label: { Text("See my profile").frame(maxWidth: .infinity) }
                .buttonStyle(InkButtonStyle()).padding(.top, 20)
        }
    }

    private func result(_ currency: String) -> some View {
        VStack(alignment: .leading, spacing: 18) {
            Kicker("Your profile", color: Theme.brass)
            Text(p.summary(currency: currency)).font(.system(size: 30, design: .serif)).foregroundStyle(Theme.ink)
                .fixedSize(horizontal: false, vertical: true)
            Text("This is just the starting point. Every rating, save, skip and expense makes the suggestions better, all on this phone. You can retake the quiz any time from Discover.")
                .font(.subheadline).foregroundStyle(Theme.inkSoft).fixedSize(horizontal: false, vertical: true)
            Button {
                store.data.profile = p
                if isOnboarding { onDone?() } else { dismiss() }
            } label: { Text(isOnboarding ? "Open my semester" : "Save").frame(maxWidth: .infinity) }
            .buttonStyle(InkButtonStyle())
            Button("Retake") { q = 0 }.buttonStyle(QuietButtonStyle())
        }
        .padding(.top, 30)
    }
}
