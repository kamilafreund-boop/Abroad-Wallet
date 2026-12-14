import SwiftUI

/// One tap from the top bar: "how much is that at home?" Uses the same rates as the rest of the
/// app (the user's own rate if they set one, otherwise the bundled reference rates).
struct ConverterSheet: View {
    @Environment(AppStore.self) private var store
    @Environment(CityStore.self) private var cities
    @Environment(\.dismiss) private var dismiss
    @State private var text = ""
    @State private var from: String = ""
    @State private var to: String = ""
    @FocusState private var focused: Bool

    private var perEur: [String: Double] { cities.index?.fxPerEur ?? [:] }

    private func rate(_ a: String, _ b: String) -> Double {
        let s = store.data.settings
        let local = cities.city?.currency ?? ""
        // the user's own rate applies to their city's currency and home currency, either way round
        if let custom = s.customRate, custom > 0 {
            if a == local && b == s.homeCurrency { return custom }
            if a == s.homeCurrency && b == local { return 1 / custom }
        }
        return FX.referenceRate(local: a, home: b, perEur: perEur)
    }

    private var currencies: [String] {
        let local = cities.city?.currency ?? "EUR"
        let home = store.data.settings.homeCurrency
        let rest = Set(perEur.keys).union(FX.homeCurrencies).subtracting([local, home]).sorted()
        return [local, home] + rest
    }

    var body: some View {
        let ctx = Ctx(store, cities)
        let amount = parseAmount(text) ?? 0
        let r = rate(from, to)
        VStack(alignment: .leading, spacing: 0) {
            SheetHeader(kicker: "Converter", title: "What's that at home?") { dismiss() }
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    HStack(alignment: .firstTextBaseline, spacing: 10) {
                        TextField("0", text: $text)
                            .keyboardType(.decimalPad)
                            .font(.serif(.largeTitle, weight: .medium))
                            .monospacedDigit()
                            .focused($focused)
                            .foregroundStyle(Theme.ink)
                        currencyMenu($from)
                    }
                    .padding(.vertical, 6)
                    .overlay(alignment: .bottom) { Hairline() }

                    Button {
                        let f = from
                        from = to
                        to = f
                    } label: {
                        Label("Swap", systemImage: "arrow.up.arrow.down").font(.footnote)
                    }
                    .buttonStyle(QuietButtonStyle())
                    .accessibilityLabel("Swap currencies")

                    HStack(alignment: .firstTextBaseline, spacing: 10) {
                        Text(MoneyFormat.string(amount * r, code: to, exact: true))
                            .font(.serif(.largeTitle, weight: .medium))
                            .monospacedDigit()
                            .foregroundStyle(Theme.accent)
                            .lineLimit(1)
                            .minimumScaleFactor(0.5)
                        Spacer()
                        currencyMenu($to)
                    }

                    Text("1 \(from) ≈ \(MoneyFormat.string(r, code: to, exact: true)) · \(rateNote)")
                        .font(.caption).foregroundStyle(Theme.inkSoft)

                    Kicker("Quick amounts")
                    FlowLayout(spacing: 8) {
                        ForEach(quickAmounts, id: \.self) { q in
                            Chip(title: "\(MoneyFormat.string(q, code: from)) → \(MoneyFormat.string(q * r, code: to))", selected: false) {
                                text = q.rounded() == q ? String(Int(q)) : String(q)
                            }
                        }
                    }
                    if ctx.budget.isSet {
                        Text("Left this week: \(ctx.money.localString(ctx.budget.left)) ≈ \(MoneyFormat.string(ctx.budget.left * rate(ctx.currency, store.data.settings.homeCurrency), code: store.data.settings.homeCurrency))")
                            .font(.footnote).foregroundStyle(Theme.inkSoft)
                    }
                }
                .padding(20)
            }
        }
        .paperBackground()
        .onAppear {
            if from.isEmpty { from = cities.city?.currency ?? "EUR" }
            if to.isEmpty { to = store.data.settings.homeCurrency }
            focused = true
        }
    }

    private var rateNote: String {
        if let c = store.data.settings.customRate, c > 0 { return "your own rate" }
        if let d = cities.index?.fxDate { return "reference rate from \(d), not a bank's" }
        return "reference rate"
    }

    /// Round numbers that make sense in the currency being converted from.
    private var quickAmounts: [Double] {
        let unit = (perEur[from] ?? 1)  // how many of this currency one euro buys
        let base: [Double] = [1, 5, 10, 20, 50, 100]
        let scale = pow(10, max(0, (log10(max(unit, 1))).rounded(.down)))
        return base.map { $0 * scale }
    }

    private func currencyMenu(_ value: Binding<String>) -> some View {
        Menu {
            ForEach(currencies, id: \.self) { c in
                Button(c) { value.wrappedValue = c }
            }
        } label: {
            HStack(spacing: 4) {
                Text(value.wrappedValue).font(.system(.headline, design: .monospaced))
                Image(systemName: "chevron.up.chevron.down").font(.caption2)
            }
            .foregroundStyle(Theme.ink)
            .padding(.horizontal, 10)
            .frame(minHeight: 36)
            .background(Capsule().strokeBorder(Theme.ruleStrong, lineWidth: 0.75))
        }
        .accessibilityLabel("Currency, \(value.wrappedValue)")
    }
}
