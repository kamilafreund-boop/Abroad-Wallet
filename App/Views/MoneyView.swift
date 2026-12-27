import SwiftUI

struct MoneyView: View {
    @Environment(AppStore.self) private var store
    @Environment(CityStore.self) private var cities
    @State private var showLog = false
    @State private var showTreat = false
    @State private var showSetup = false
    @State private var showJarGoal = false
    @State private var explain = false
    @State private var showConverter = false
    @State private var showData = false

    var body: some View {
        let ctx = Ctx(store, cities)
        let b = ctx.budget
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                if !b.isSet {
                    SectionBlock(kicker: "Money", title: "Set your budget") {
                        Text("Enter your total budget and semester dates to get a weekly figure.").font(.subheadline).foregroundStyle(Theme.inkSoft)
                        Button { showSetup = true } label: { Text("Set up").frame(maxWidth: .infinity) }.buttonStyle(InkButtonStyle())
                    }
                } else {
                    thisWeek(ctx, b)
                    Hairline()
                    if b.lastWeekMovable { leftover(ctx, b); Hairline() }
                    breakdown(ctx, b)
                    Hairline()
                    recent(ctx, b)
                    Hairline()
                    jar(ctx, b)
                    Hairline()
                    semester(ctx, b)
                    Hairline()
                    howItWorks(ctx, b)
                    Hairline()
                }
                GroupMoneyCard()
                currencyRow(ctx)
                Hairline()
                VStack(alignment: .leading, spacing: 0) {
                    link("Currency converter", icon: "arrow.left.arrow.right.circle") { showConverter = true }
                    Hairline()
                    link("Budget, dates and currency", icon: "slider.horizontal.3") { showSetup = true }
                    Hairline()
                    link("Export and back up", icon: "square.and.arrow.up") { showData = true }
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 30)
            }
        }
        .scrollIndicators(.hidden)
        .safeAreaInset(edge: .bottom) {
            if b.isSet {
                Button { showLog = true } label: {
                    Label("Log an expense", systemImage: "plus").frame(maxWidth: .infinity)
                }
                .buttonStyle(InkButtonStyle())
                .padding(.horizontal, 20)
                .padding(.vertical, 10)
                .background(Theme.paper.opacity(0.97))
                .overlay(alignment: .top) { Hairline() }
            }
        }
        .sheet(isPresented: $showLog) { LogExpenseSheet(prefill: nil) }
        .sheet(isPresented: $showTreat) { LogExpenseSheet(prefill: .init(fromJar: true)) }
        .sheet(isPresented: $showSetup) { BudgetSetupSheet() }
        .sheet(isPresented: $showJarGoal) { JarGoalSheet() }
        .sheet(isPresented: $showConverter) { ConverterSheet().presentationDetents([.medium, .large]) }
        .sheet(isPresented: $showData) { DataSheet() }
    }

    private func link(_ title: String, icon: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack { Image(systemName: icon).frame(width: 24); Text(title); Spacer(); Image(systemName: "chevron.right").font(.caption) }
                .font(.subheadline).foregroundStyle(Theme.ink).frame(minHeight: 48).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    // MARK: This week

    private func thisWeek(_ ctx: Ctx, _ b: BudgetSnapshot) -> some View {
        let w = b.week
        let range = w.map { "\(ctx.clock.format($0.start, "EEEdMMM")) – \(ctx.clock.format(ctx.clock.addDays(-1, to: $0.end), "EEEdMMM"))" } ?? ""
        return VStack(alignment: .leading, spacing: 10) {
            Kicker("Week \(b.weekNumber) · \(range)")
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(ctx.money(abs(b.left)))
                    .font(.custom(BrandFont.medium, size: 52, relativeTo: .largeTitle))
                    .monospacedDigit()
                    .foregroundStyle(b.left < 0 ? Theme.rose : Theme.ink)
                    .minimumScaleFactor(0.6)
                    .lineLimit(1)
                    .background { GuillocheRosette(size: 120) }
                Text(b.left < 0 ? "over this week" : "left this week").font(.subheadline).foregroundStyle(Theme.inkSoft)
            }
            .accessibilityElement(children: .combine)
            Text(dailyLine(ctx, b)).font(.subheadline).foregroundStyle(Theme.ink)
            paceBar(ctx, b)
            HStack(spacing: 6) {
                Image(systemName: b.pace.isWarning ? "exclamationmark.circle" : "circle.lefthalf.filled")
                Text(paceLine(ctx, b))
            }
            .font(.footnote)
            .foregroundStyle(b.pace.isWarning ? Theme.rose : Theme.inkSoft)
        }
        .padding(20)
    }

    private func dailyLine(_ ctx: Ctx, _ b: BudgetSnapshot) -> String {
        if case .before(let d) = b.phase { return "Your semester starts in \(d) day\(d == 1 ? "" : "s"). First week: \(ctx.money(b.allowance))." }
        if b.phase == .after { return "The semester's over. Everything left is yours to keep." }
        if b.left <= 0 { return "This week's figure is used up. It'll be spread thinly over the weeks ahead, not dumped on next week." }
        let days = b.daysLeftInWeek
        return "\(ctx.money(b.daily)) a day for the \(days == 1 ? "rest of today" : "next \(days) days") · \(ctx.money(b.allowance)) this week"
    }

    private func paceLine(_ ctx: Ctx, _ b: BudgetSnapshot) -> String {
        switch b.pace {
        case .bitFast, .fast: return "\(b.pace.label): about \(ctx.money(b.paceDelta)) ahead of an even pace."
        case .under: return "\(b.pace.label): \(ctx.money(-b.paceDelta)) to spare against an even pace."
        default: return b.pace.label
        }
    }

    private func paceBar(_ ctx: Ctx, _ b: BudgetSnapshot) -> some View {
        GeometryReader { geo in
            let w = geo.size.width
            let total = max(b.allowance, 1)
            let spent = min(1, b.spentThisWeek / total)
            let expected = min(1, b.expectedByNow / total)
            ZStack(alignment: .leading) {
                Rectangle().fill(Theme.rule).frame(height: 3)
                Rectangle().fill(b.pace.isWarning ? Theme.rose : Theme.ink).frame(width: w * spent, height: 3)
                Rectangle().fill(Theme.accentFill).frame(width: 1.5, height: 12).offset(x: w * expected - 0.75)
            }
            .frame(height: 12)
        }
        .frame(height: 12)
        .accessibilityElement()
        .accessibilityLabel("Spent \(ctx.money(b.spentThisWeek)) of \(ctx.money(b.allowance)) this week. An even pace by today would be \(ctx.money(b.expectedByNow)).")
    }

    // MARK: Leftover → jar

    private func leftover(_ ctx: Ctx, _ b: BudgetSnapshot) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Kicker("Last week", color: Theme.accent)
            Text("You came in \(ctx.money(b.lastWeekLeftover)) under.").font(.serif(.title3)).foregroundStyle(Theme.ink)
            Text("Move it into the treat jar for something memorable, or leave it in the pot and it's spread across the weeks ahead.")
                .font(.footnote).foregroundStyle(Theme.inkSoft).fixedSize(horizontal: false, vertical: true)
            HStack {
                Button("Move to the jar") { store.moveToJar(amount: b.lastWeekLeftover, weekIndex: b.lastWeek?.index) }
                    .buttonStyle(InkButtonStyle())
                Button("Leave it in the pot") {
                    store.data.jar.deposits.append(JarDeposit(date: Date(), amount: 0, weekIndex: b.lastWeek?.index, note: "Left in the pot"))
                }
                .buttonStyle(QuietButtonStyle(tint: Theme.inkSoft))
            }
        }
        .padding(20)
        .background(Theme.roseWash.opacity(0.5))
    }

    // MARK: Breakdown

    private func breakdown(_ ctx: Ctx, _ b: BudgetSnapshot) -> some View {
        let maxV = b.byCategory.first?.1 ?? 1
        return SectionBlock(kicker: "This week by category") {
            if b.byCategory.isEmpty {
                Text("Nothing logged this week yet.").font(.subheadline).foregroundStyle(Theme.inkSoft)
            }
            VStack(spacing: 10) {
                ForEach(b.byCategory, id: \.0) { cat, v in
                    HStack(spacing: 10) {
                        Image(systemName: cat.icon).font(.footnote).foregroundStyle(Theme.inkSoft).frame(width: 20)
                        Text(cat.title).font(.footnote).foregroundStyle(Theme.ink).frame(width: 110, alignment: .leading)
                        GeometryReader { g in
                            Rectangle().fill(Theme.ink.opacity(0.75)).frame(width: max(2, g.size.width * v / maxV), height: 6)
                                .frame(maxHeight: .infinity, alignment: .center)
                        }
                        .frame(height: 14)
                        Text(ctx.money(v)).font(.footnote.monospacedDigit()).foregroundStyle(Theme.ink).frame(minWidth: 56, alignment: .trailing)
                    }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("\(cat.title): \(ctx.money(v))")
                }
            }
        }
    }

    // MARK: Recent

    private func recent(_ ctx: Ctx, _ b: BudgetSnapshot) -> some View {
        let list = store.data.expenses.sorted { $0.date > $1.date }.prefix(12)
        return SectionBlock(kicker: "Recent") {
            if list.isEmpty { Text("No expenses yet.").font(.subheadline).foregroundStyle(Theme.inkSoft) }
            VStack(spacing: 0) {
                ForEach(Array(list)) { e in
                    HStack(spacing: 12) {
                        Image(systemName: e.fromJar ? "gift" : e.category.icon).font(.footnote).foregroundStyle(e.fromJar ? Theme.accent : Theme.inkSoft).frame(width: 22)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(e.placeName ?? (e.note.isEmpty ? e.category.title : e.note)).font(.subheadline).foregroundStyle(Theme.ink).lineLimit(1)
                            // the category only goes on the second line when the first line isn't already it
                            let titled = e.placeName == nil && e.note.isEmpty
                            Text([ctx.clock.format(e.date, "EEEdMMM"), e.fromJar ? "From the treat jar" : (titled ? nil : e.category.title)].compactMap { $0 }.joined(separator: " · "))
                                .font(.caption).foregroundStyle(Theme.inkSoft)
                        }
                        Spacer()
                        Text(ctx.money(e.amount, exact: true)).font(.subheadline.monospacedDigit()).foregroundStyle(Theme.ink)
                        Menu {
                            Button("Delete", role: .destructive) { store.deleteExpense(e.id) }
                        } label: {
                            Image(systemName: "ellipsis").foregroundStyle(Theme.inkFaint).frame(width: 36, height: 44)
                        }
                        .accessibilityLabel("Options for this expense")
                    }
                    .frame(minHeight: 50)
                    Hairline()
                }
            }
        }
    }

    // MARK: Treat jar

    private func jar(_ ctx: Ctx, _ b: BudgetSnapshot) -> some View {
        let goal = store.data.jar.goal
        let progress = goal > 0 ? min(1, b.jarBalance / goal) : 0
        return SectionBlock(kicker: "Treat jar", title: ctx.money(b.jarBalance)) {
            Text("Money you didn't spend, kept for something worth remembering. Treats paid from the jar never touch your weekly figure.")
                .font(.footnote).foregroundStyle(Theme.inkSoft).fixedSize(horizontal: false, vertical: true)
            if goal > 0 {
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text(store.data.jar.goalLabel).font(.subheadline).foregroundStyle(Theme.ink)
                        Spacer()
                        Text("\(ctx.money(b.jarBalance)) of \(ctx.money(goal))").font(.footnote.monospacedDigit()).foregroundStyle(Theme.inkSoft)
                    }
                    GeometryReader { g in
                        ZStack(alignment: .leading) {
                            Rectangle().fill(Theme.rule).frame(height: 3)
                            Rectangle().fill(Theme.accentFill).frame(width: g.size.width * progress, height: 3)
                        }
                    }
                    .frame(height: 3)
                    .accessibilityHidden(true)
                }
            }
            HStack {
                Button("Spend from the jar") { showTreat = true }.buttonStyle(InkButtonStyle(filled: false, tint: Theme.accent))
                    .disabled(b.jarBalance <= 0)
                Button(goal > 0 ? "Change goal" : "Set a goal") { showJarGoal = true }.buttonStyle(QuietButtonStyle())
            }
            let deposits = store.data.jar.deposits.filter { $0.amount > 0 }.sorted { $0.date > $1.date }.prefix(4)
            if !deposits.isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    ForEach(Array(deposits)) { d in
                        HStack {
                            Text(d.note.isEmpty ? "Deposit" : d.note).font(.caption)
                            Spacer()
                            Text("+\(ctx.money(d.amount, exact: true))").font(.caption.monospacedDigit())
                        }
                        .foregroundStyle(Theme.inkSoft)
                    }
                }
            }
        }
    }

    // MARK: How the weekly figure works

    private func howItWorks(_ ctx: Ctx, _ b: BudgetSnapshot) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Button { explain.toggle() } label: {
                HStack {
                    Kicker("How this week's figure works")
                    Spacer()
                    Image(systemName: explain ? "chevron.up" : "chevron.down").font(.caption).foregroundStyle(Theme.inkSoft)
                }
                .frame(minHeight: 44).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            if explain, let e = b.explanation {
                VStack(alignment: .leading, spacing: 6) {
                    line("Total budget", ctx.money(e.budget))
                    line("Spent before this week", "− " + ctx.money(e.spentBefore))
                    line("Moved to the jar before this week", "− " + ctx.money(e.jarBefore))
                    Hairline()
                    line("Left in the pot", ctx.money(e.pot), bold: true)
                    line("Days left in the semester", "\(e.daysLeft)")
                    line("Per day", ctx.money(e.perDay))
                    line("× days this week", "\(e.daysThisWeek)")
                    Hairline()
                    line("This week's figure", ctx.money(e.allowance), bold: true)
                }
                .font(.footnote.monospacedDigit())
                Text("It's set when the week starts (Monday, or your first day if the semester starts mid-week) and doesn't move during the week. Anything spent before your first day comes out of the pot, not out of week 1. Spend less and the weeks ahead rise a little; spend more and they shrink a little, spread evenly rather than all at once. Moving a leftover to the treat jar takes it out of the pot, and treats paid from the jar never count against a week.")
                    .font(.footnote).foregroundStyle(Theme.inkSoft).fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 10)
    }

    private func line(_ a: String, _ b: String, bold: Bool = false) -> some View {
        HStack { Text(a).foregroundStyle(Theme.inkSoft); Spacer(); Text(b).foregroundStyle(Theme.ink).fontWeight(bold ? .semibold : .regular) }
    }

    // MARK: Semester overview

    private func semester(_ ctx: Ctx, _ b: BudgetSnapshot) -> some View {
        SectionBlock(kicker: "The whole semester") {
            VStack(spacing: 6) {
                line("Budget", ctx.money(store.data.settings.totalBudget))
                line("Spent so far", ctx.money(b.spentTotal))
                line("In the treat jar", ctx.money(b.jarBalance))
                line("Still in the pot", ctx.money(b.potRemaining), bold: true)
                line("Weeks", "\(b.weekCount)")
            }
            .font(.footnote.monospacedDigit())
        }
    }

    // MARK: Currency toggle

    private func currencyRow(_ ctx: Ctx) -> some View {
        let s = store.data.settings
        return VStack(alignment: .leading, spacing: 6) {
            if ctx.money.local != s.homeCurrency {
                Toggle(isOn: Binding(get: { store.data.settings.showHome }, set: { store.data.settings.showHome = $0 })) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Show amounts in \(s.homeCurrency)").font(.subheadline)
                        Text("1 \(ctx.money.local) ≈ \(String(format: "%.3f", ctx.money.rate)) \(s.homeCurrency) · \(s.customRate == nil ? "approximate reference rate (\(cities.index?.fxDate ?? ""))" : "your rate")")
                            .font(.caption).foregroundStyle(Theme.inkSoft)
                    }
                }
                .tint(Theme.accentFill)
            } else {
                Text("Amounts are in \(ctx.money.local).").font(.footnote).foregroundStyle(Theme.inkSoft)
            }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 12)
    }
}

// MARK: - Log an expense (fast)

struct ExpensePrefill {
    var place: Place? = nil
    var amount: Double? = nil
    var fromJar = false
}

struct LogExpenseSheet: View {
    let prefill: ExpensePrefill?
    @Environment(AppStore.self) private var store
    @Environment(CityStore.self) private var cities
    @Environment(\.dismiss) private var dismiss
    @State private var amount = ""
    @State private var category: SpendCategory = .eatingOut
    @State private var note = ""
    @State private var date = Date()
    @State private var fromJar = false
    @State private var inHome = false
    @FocusState private var focused: Bool

    var body: some View {
        let ctx = Ctx(store, cities)
        let code = inHome ? store.data.settings.homeCurrency : ctx.money.local
        VStack(alignment: .leading, spacing: 0) {
            SheetHeader(kicker: fromJar ? "Treat from the jar" : "Log an expense", title: prefill?.place?.name ?? (fromJar ? "Something memorable" : "What did it cost?")) { dismiss() }
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Button { if ctx.money.local != store.data.settings.homeCurrency { inHome.toggle() } } label: {
                            Text(MoneyFormat.symbol(code))
                                .font(.serif(.title)).foregroundStyle(Theme.inkSoft).frame(minWidth: 44, minHeight: 44)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Currency: \(code). Double-tap to switch.")
                        TextField("0", text: $amount)
                            .font(.custom(BrandFont.medium, size: 44, relativeTo: .largeTitle))
                            .keyboardType(.decimalPad)
                            .focused($focused)
                    }
                    .overlay(alignment: .bottom) { Hairline() }
                    if inHome, let a = parseAmount(amount) {
                        Text("≈ \(ctx.money.localString(a / max(ctx.money.rate, 0.000001))) at your rate").font(.caption).foregroundStyle(Theme.inkSoft)
                    }
                    if prefill?.place != nil {
                        Text("Pre-filled from the estimate. Change it to what you really paid.").font(.caption).foregroundStyle(Theme.inkSoft)
                    }
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 100), spacing: 8)], spacing: 8) {
                        ForEach(SpendCategory.allCases) { c in
                            Button { category = c } label: {
                                VStack(spacing: 4) {
                                    Image(systemName: c.icon).font(.body)
                                    Text(c.title).font(.caption2).lineLimit(1).minimumScaleFactor(0.8)
                                }
                                .frame(maxWidth: .infinity, minHeight: 56)
                                .foregroundStyle(category == c ? Theme.paper : Theme.ink)
                                .background(RoundedRectangle(cornerRadius: 2).fill(category == c ? Theme.ink : Color.clear))
                                .overlay(RoundedRectangle(cornerRadius: 2).strokeBorder(Theme.rule, lineWidth: 0.75))
                            }
                            .buttonStyle(.plain)
                            .accessibilityAddTraits(category == c ? .isSelected : [])
                        }
                    }
                    TextField("Note (optional)", text: $note).padding(.vertical, 8).overlay(alignment: .bottom) { Hairline() }
                    DatePicker("Date", selection: $date, displayedComponents: [.date, .hourAndMinute])
                    if ctx.budget.jarBalance > 0 || fromJar {
                        Toggle(isOn: $fromJar) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Pay from the treat jar")
                                Text("Jar: \(ctx.money(ctx.budget.jarBalance)). Doesn't touch this week's figure.").font(.caption).foregroundStyle(Theme.inkSoft)
                            }
                        }
                        .tint(Theme.accentFill)
                    }
                    Button {
                        guard var a = parseAmount(amount), a > 0 else { return }
                        if inHome { a = a / max(ctx.money.rate, 0.000001) }
                        store.addExpense(Expense(date: date, amount: (a * 100).rounded() / 100, category: category, note: note, placeId: prefill?.place?.id, placeName: prefill?.place?.name, fromJar: fromJar))
                        dismiss()
                    } label: { Text("Save").frame(maxWidth: .infinity) }
                    .buttonStyle(InkButtonStyle())
                    .disabled((parseAmount(amount) ?? 0) <= 0)
                    .opacity((parseAmount(amount) ?? 0) <= 0 ? 0.5 : 1)
                }
                .padding(20)
            }
        }
        .paperBackground()
        .presentationDetents([.large])
        .onAppear {
            if let p = prefill {
                if let pl = p.place { category = pl.category.spendCategory }
                if let a = p.amount, a > 0 { amount = String(format: a < 20 ? "%.2f" : "%.0f", a) }
                fromJar = p.fromJar
                if p.fromJar { category = .eatingOut }
            }
            focused = true
        }
    }
}

struct JarGoalSheet: View {
    @Environment(AppStore.self) private var store
    @Environment(CityStore.self) private var cities
    @Environment(\.dismiss) private var dismiss
    @State private var label = ""
    @State private var amount = ""

    var body: some View {
        let ctx = Ctx(store, cities)
        VStack(alignment: .leading, spacing: 0) {
            SheetHeader(kicker: "Treat jar", title: "What's it for?") { dismiss() }
            VStack(alignment: .leading, spacing: 16) {
                TextField("A tasting menu, a concert, a weekend away…", text: $label).font(.serif(.title3)).padding(.vertical, 8).overlay(alignment: .bottom) { Hairline() }
                HStack {
                    Text(ctx.money.local).foregroundStyle(Theme.inkSoft)
                    TextField("Goal", text: $amount).keyboardType(.decimalPad).font(.serif(.title2))
                }
                .padding(.vertical, 6).overlay(alignment: .bottom) { Hairline() }
                Button {
                    store.data.jar.goalLabel = label.isEmpty ? "Something memorable" : label
                    store.data.jar.goal = parseAmount(amount) ?? 0
                    dismiss()
                } label: { Text("Save").frame(maxWidth: .infinity) }
                .buttonStyle(InkButtonStyle())
            }
            .padding(20)
            Spacer()
        }
        .paperBackground()
        .presentationDetents([.medium])
        .onAppear {
            label = store.data.jar.goalLabel
            if store.data.jar.goal > 0 { amount = String(format: "%.0f", store.data.jar.goal) }
        }
    }
}

// MARK: - Budget, dates and currency

struct BudgetSetupSheet: View {
    @Environment(AppStore.self) private var store
    @Environment(CityStore.self) private var cities
    @Environment(\.dismiss) private var dismiss
    @State private var start = Date()
    @State private var end = Date()
    @State private var budget = ""
    @State private var home = "USD"
    @State private var budgetInHome = false
    @State private var rate = ""

    var body: some View {
        let ctx = Ctx(store, cities)
        let local = ctx.money.local
        let refRate = FX.referenceRate(local: local, home: home, perEur: cities.index?.fxPerEur ?? [:])
        VStack(alignment: .leading, spacing: 0) {
            SheetHeader(kicker: "Setup", title: "Budget and dates") { dismiss() }
            Form {
                Section("Semester") {
                    DatePicker("Starts", selection: $start, displayedComponents: .date)
                    DatePicker("Ends", selection: $end, in: start..., displayedComponents: .date)
                }
                Section {
                    HStack {
                        TextField("Total budget", text: $budget).keyboardType(.decimalPad)
                        Picker("", selection: $budgetInHome) {
                            Text(local).tag(false)
                            if home != local { Text(home).tag(true) }
                        }
                        .pickerStyle(.segmented).frame(width: 120)
                    }
                    if let preview = previewLine(ctx, refRate: refRate) { Text(preview).font(.footnote).foregroundStyle(Theme.inkSoft) }
                } header: { Text("Total budget for the semester") } footer: {
                    Text("Everything you'll spend in \(ctx.city?.name ?? "the city"): food, going out, transport, trips. Not rent, if that's already paid.")
                }
                Section {
                    Picker("Home currency", selection: $home) {
                        ForEach(FX.homeCurrencies, id: \.self) { Text($0).tag($0) }
                    }
                    if home != local {
                        HStack {
                            Text("1 \(local) =")
                            TextField(String(format: "%.4f", refRate), text: $rate).keyboardType(.decimalPad)
                            Text(home)
                        }
                    }
                } header: { Text("Currency") } footer: {
                    Text(home == local ? "" : "Leave the rate empty to use the approximate reference rate (\(cities.index?.fxDate ?? "")). Every conversion is labelled as approximate.")
                }
            }
            .scrollContentBackground(.hidden)
            Button {
                var s = store.data.settings
                let clock = ctx.clock
                s.startDay = clock.dayKey(start)
                s.endDay = clock.dayKey(max(end, start))
                if var b = parseAmount(budget) {
                    if budgetInHome {
                        let r = parseAmount(rate) ?? refRate
                        b = b / max(r, 0.000001)
                    }
                    s.totalBudget = (b * 100).rounded() / 100
                }
                s.homeCurrency = home
                s.customRate = parseAmount(rate)
                store.data.settings = s
                dismiss()
            } label: { Text("Save").frame(maxWidth: .infinity) }
            .buttonStyle(InkButtonStyle())
            .padding(20)
        }
        .paperBackground()
        .onAppear {
            let s = store.data.settings
            let clock = Ctx(store, cities).clock
            start = clock.date(fromKey: s.startDay) ?? Date()
            end = clock.date(fromKey: s.endDay) ?? clock.addDays(16 * 7, to: Date())
            if s.totalBudget > 0 { budget = String(format: "%.0f", s.totalBudget) }
            home = s.homeCurrency
            if let r = s.customRate { rate = String(r) }
        }
    }

    private func previewLine(_ ctx: Ctx, refRate: Double) -> String? {
        guard var b = parseAmount(budget), b > 0 else { return nil }
        if budgetInHome { b /= max(parseAmount(rate) ?? refRate, 0.000001) }
        let days = max(1, Calendar.current.dateComponents([.day], from: start, to: end).day ?? 0) + 1
        let perDay = b / Double(days)
        return "≈ \(ctx.money.localString(perDay * 7)) a week · \(ctx.money.localString(perDay)) a day over \(days) days"
    }
}
