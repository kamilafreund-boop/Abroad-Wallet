import Foundation

// How the weekly figure works (shown to the user in plain words on the Money tab):
//
//   pot          = total budget − everything spent before this week − everything moved to the jar before this week
//   per day      = pot ÷ days left in the semester from the start of this week
//   this week    = per day × days of the semester that fall in this week
//
// Weeks run Monday to Sunday, with the first and last cut to the semester's dates.
// The figure is set when the week starts and does not move during the week. Spending less than the
// figure leaves more in the pot, so later weeks rise a little; spending more shrinks later
// weeks a little, spread evenly. Moving last week's leftover to the treat jar takes it out
// of the pot. Treats paid from the jar never count against any week, so the jar can never
// distort the weekly figure.

enum Pace: Equatable {
    case notStarted, under, onPace, bitFast, fast, over

    var label: String {
        switch self {
        case .notStarted: return "Nothing spent yet this week"
        case .under: return "Comfortably under pace"
        case .onPace: return "On pace"
        case .bitFast: return "A bit fast this week"
        case .fast: return "Well ahead of pace this week"
        case .over: return "Past this week's figure"
        }
    }

    var isWarning: Bool { self == .fast || self == .over }
}

enum SemesterPhase: Equatable {
    case notSet
    case before(daysUntil: Int)
    case during
    case after
}

struct BudgetWeek: Hashable {
    let index: Int
    let start: Date      // Monday 00:00 (city time)
    let end: Date        // next Monday 00:00
    let days: Int        // days of this week inside the semester
}

struct BudgetExplanation {
    let budget: Double
    let spentBefore: Double
    let jarBefore: Double
    let pot: Double
    let daysLeft: Int
    let perDay: Double
    let daysThisWeek: Int
    let allowance: Double
}

struct BudgetSnapshot {
    var phase: SemesterPhase = .notSet
    var weekNumber = 0
    var weekCount = 0
    var week: BudgetWeek?
    var allowance = 0.0
    var spentThisWeek = 0.0
    var left = 0.0
    var daily = 0.0
    var leftToday = 0.0
    var spentToday = 0.0
    var daysLeftInWeek = 0
    var pace: Pace = .notStarted
    var paceDelta = 0.0
    var expectedByNow = 0.0
    var potRemaining = 0.0
    var spentTotal = 0.0
    var daysLeftInSemester = 0
    var jarBalance = 0.0
    var jarDeposited = 0.0
    var jarSpent = 0.0
    var lastWeek: BudgetWeek?
    var lastWeekLeftover = 0.0
    var lastWeekMovable = false
    var weekendsLeft = 0
    var byCategory: [(SpendCategory, Double)] = []
    var explanation: BudgetExplanation?

    var isSet: Bool { phase != .notSet }
    var weekLine: String {
        guard weekCount > 0 else { return "Set your semester dates" }
        switch phase {
        case .before(let d): return d == 1 ? "Starts tomorrow · \(weekCount) weeks" : "Starts in \(d) days · \(weekCount) weeks"
        case .after: return "Semester complete · \(weekCount) weeks"
        default:
            let w = weekendsLeft == 1 ? "1 weekend left" : "\(weekendsLeft) weekends left"
            return "Week \(weekNumber) of \(weekCount) · \(w)"
        }
    }
}

struct BudgetEngine {
    let settings: Settings
    let expenses: [Expense]
    let jar: TreatJar
    let clock: CityClock

    var start: Date? { clock.date(fromKey: settings.startDay) }
    var endInclusive: Date? { clock.date(fromKey: settings.endDay) }
    var endExclusive: Date? { endInclusive.map { clock.addDays(1, to: $0) } }

    var weeks: [BudgetWeek] {
        guard let s = start, let e = endExclusive, s < e else { return [] }
        var out: [BudgetWeek] = []
        var ws = clock.weekStart(s)
        var i = 0
        while ws < e && i < 200 {
            let we = clock.addDays(7, to: ws)
            // the first and last weeks are cut to the semester's own dates: spending before the
            // start comes out of the overall pot, never out of week 1
            let a = max(ws, s), b = min(we, e)
            out.append(BudgetWeek(index: i, start: a, end: b, days: overlapDays(a, b)))
            ws = we
            i += 1
        }
        return out
    }

    func overlapDays(_ a: Date, _ b: Date) -> Int {
        guard let s = start, let e = endExclusive else { return 0 }
        let lo = max(a, s), hi = min(b, e)
        return hi > lo ? clock.days(from: lo, to: hi) : 0
    }

    func spent(from a: Date, to b: Date) -> Double {
        expenses.lazy.filter { !$0.fromJar && $0.date >= a && $0.date < b }.reduce(0) { $0 + $1.amount }
    }

    func spentBefore(_ d: Date) -> Double {
        expenses.lazy.filter { !$0.fromJar && $0.date < d }.reduce(0) { $0 + $1.amount }
    }

    func depositsBefore(_ d: Date) -> Double {
        jar.deposits.lazy.filter { $0.date < d }.reduce(0) { $0 + $1.amount }
    }

    func explanation(for w: BudgetWeek) -> BudgetExplanation {
        let spentB = spentBefore(w.start)
        let jarB = depositsBefore(w.start)
        let pot = settings.totalBudget - spentB - jarB
        let daysLeft = endExclusive.map { overlapDays(w.start, $0) } ?? 0
        let perDay = daysLeft > 0 ? max(0, pot) / Double(daysLeft) : 0
        return BudgetExplanation(budget: settings.totalBudget, spentBefore: spentB, jarBefore: jarB, pot: pot,
                                 daysLeft: daysLeft, perDay: perDay, daysThisWeek: w.days, allowance: perDay * Double(w.days))
    }

    func allowance(for w: BudgetWeek) -> Double { explanation(for: w).allowance }

    func snapshot() -> BudgetSnapshot {
        var s = BudgetSnapshot()
        let deposited = jar.deposits.reduce(0) { $0 + $1.amount }
        let jarSpent = expenses.filter(\.fromJar).reduce(0) { $0 + $1.amount }
        s.jarDeposited = deposited
        s.jarSpent = jarSpent
        s.jarBalance = deposited - jarSpent
        s.spentTotal = expenses.filter { !$0.fromJar }.reduce(0) { $0 + $1.amount }
        s.potRemaining = settings.totalBudget - s.spentTotal - deposited

        let ws = weeks
        guard let semStart = start, let semEnd = endExclusive, !ws.isEmpty, settings.totalBudget > 0 else { return s }
        s.weekCount = ws.count
        let now = clock.now
        let today = clock.startOfDay(now)
        let tomorrow = clock.addDays(1, to: today)

        let current: BudgetWeek
        if now < semStart {
            s.phase = .before(daysUntil: max(1, clock.days(from: today, to: semStart)))
            current = ws[0]
        } else if now >= semEnd {
            s.phase = .after
            current = ws[ws.count - 1]
        } else {
            s.phase = .during
            current = ws.first { now >= $0.start && now < $0.end } ?? ws[0]
        }
        s.week = current
        s.weekNumber = current.index + 1
        let exp = explanation(for: current)
        s.explanation = exp
        s.allowance = exp.allowance
        s.spentThisWeek = spent(from: current.start, to: current.end)
        s.left = s.allowance - s.spentThisWeek
        s.daysLeftInSemester = s.phase == .during ? overlapDays(today, semEnd) : (s.phase == .after ? 0 : overlapDays(semStart, semEnd))

        // days of this week still to come, including today
        let fromDay = max(today, max(current.start, semStart))
        s.daysLeftInWeek = max(1, overlapDays(fromDay, current.end))
        s.daily = max(0, s.left) / Double(s.daysLeftInWeek)

        // today's own figure: what was left at the start of today, spread over the rest of the week
        s.spentToday = spent(from: today, to: tomorrow)
        let spentBeforeToday = spent(from: current.start, to: today)
        let dailyAtStart = max(0, s.allowance - spentBeforeToday) / Double(s.daysLeftInWeek)
        s.leftToday = dailyAtStart - s.spentToday

        // pace through the week
        if s.phase == .during {
            let elapsed = max(1, overlapDays(max(current.start, semStart), tomorrow))
            s.expectedByNow = current.days > 0 ? s.allowance * Double(elapsed) / Double(current.days) : 0
            s.paceDelta = s.spentThisWeek - s.expectedByNow
            if s.spentThisWeek <= 0.01 { s.pace = .notStarted }
            else if s.spentThisWeek > s.allowance { s.pace = .over }
            else {
                let ratio = s.expectedByNow > 0 ? s.spentThisWeek / s.expectedByNow : 2
                s.pace = ratio <= 0.8 ? .under : ratio <= 1.1 ? .onPace : ratio <= 1.4 ? .bitFast : .fast
            }
        }

        // last week's leftover can be moved into the jar once, during the following week
        if current.index > 0 {
            let lw = ws[current.index - 1]
            s.lastWeek = lw
            s.lastWeekLeftover = allowance(for: lw) - spent(from: lw.start, to: lw.end)
            let alreadyMoved = jar.deposits.contains { $0.weekIndex == lw.index && !$0.sample }
            s.lastWeekMovable = s.lastWeekLeftover >= 1 && !alreadyMoved && s.phase != .before(daysUntil: 0)
        }

        // weekends not yet fully over
        var count = 0
        var d = clock.weekdayIndex(today) == 6 ? clock.addDays(-1, to: today) : today
        if d < semStart { d = semStart }
        while d < semEnd {
            if clock.weekdayIndex(d) == 5 { count += 1 }
            d = clock.addDays(1, to: d)
        }
        s.weekendsLeft = count

        // this week's breakdown by category
        var by: [SpendCategory: Double] = [:]
        for e in expenses where !e.fromJar && e.date >= current.start && e.date < current.end {
            by[e.category, default: 0] += e.amount
        }
        s.byCategory = by.sorted { $0.value > $1.value }.map { ($0.key, $0.value) }
        return s
    }
}
