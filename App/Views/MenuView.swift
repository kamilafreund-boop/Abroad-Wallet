import SwiftUI

// The Menu (top bar): every feature in the app by name, searchable, one tap from where it lives.

/// Somewhere on the Plan tab the page can scroll to, from the Menu or a shortcut.
enum PlanAnchor: String {
    case timeline, planMyDay, now, slowDay, firsts, weekends
    /// These sit behind "More ideas", so it has to open first.
    var isExtra: Bool { self != .planMyDay && self != .timeline }
}

/// Carries a jump from the Menu to the Plan tab, which clears it once it has scrolled.
@Observable @MainActor
final class Navigator {
    static let shared = Navigator()
    var planAnchor: PlanAnchor?
}

/// Pages the Menu opens on top of the current tab.
enum MenuPage: String, Identifiable {
    case trips, quests, bingo, events, newMemory, recap, logExpense, budget, converter, settings, quiz
    var id: String { rawValue }

    @MainActor @ViewBuilder var page: some View {
        switch self {
        case .trips: TripsView()
        case .quests: QuestsSheet()
        case .bingo: BingoSheet()
        case .events: EventsSheet()
        case .newMemory: JournalEditor(draft: JournalDraft())
        case .recap: RecapView()
        case .logExpense: LogExpenseSheet(prefill: nil)
        case .budget: BudgetSetupSheet()
        case .converter: ConverterSheet().presentationDetents([.medium, .large])
        case .settings: SettingsView()
        case .quiz: QuizView()
        }
    }
}

enum MenuTarget {
    case plan(PlanAnchor)
    case explore(DiscoverSegment)
    case lists(ListsSegment)
    case tab(AppTab)
    case page(MenuPage)
}

struct MenuItem: Identifiable {
    let title: String
    let detail: String
    let icon: String
    let target: MenuTarget
    /// Other words someone might type for it.
    var words = ""
    var id: String { title }

    func matches(_ query: String) -> Bool {
        let q = query.trimmingCharacters(in: .whitespaces)
        return q.isEmpty || "\(title) \(detail) \(words)".localizedStandardContains(q)
    }
}

struct MenuSection: Identifiable {
    let title: String
    let items: [MenuItem]
    var id: String { title }

    static let all: [MenuSection] = [
        MenuSection(title: "Plan", items: [
            MenuItem(title: "Plan my day", detail: "Morning to night, within your money", icon: "wand.and.stars", target: .plan(.planMyDay), words: "itinerary schedule today"),
            MenuItem(title: "Plan a trip", detail: "Where, when, budget and where to sleep", icon: "suitcase.rolling", target: .page(.trips), words: "travel weekend hotel hostel booking stay city"),
            MenuItem(title: "What's good right now", detail: "Open now and within today's money", icon: "clock", target: .plan(.now), words: "tonight ideas"),
            MenuItem(title: "A slow day", detail: "A café, a wander and a sunset", icon: "cup.and.saucer", target: .plan(.slowDay), words: "relax rest"),
            MenuItem(title: "Program events", detail: "Orientation, dinners and trips you add", icon: "calendar", target: .page(.events), words: "class university school"),
            MenuItem(title: "Weekends left", detail: "And the trips you've saved", icon: "calendar.badge.clock", target: .plan(.weekends)),
        ]),
        MenuSection(title: "Explore", items: [
            MenuItem(title: "For you", detail: "Places matched to your taste", icon: "heart.text.square", target: .explore(.forYou), words: "recommendations suggestions"),
            MenuItem(title: "Browse everything", detail: "By kind, price and neighbourhood", icon: "square.grid.2x2", target: .explore(.browse), words: "food coffee restaurants museums shops free cheap"),
            MenuItem(title: "Student favourites", detail: "Where students abroad end up", icon: "graduationcap", target: .explore(.loved), words: "tiktok instagram popular favorites viral"),
            MenuItem(title: "Going out", detail: "Bars, clubs, rooftops and live music", icon: "moon.stars", target: .explore(.goingOut), words: "nightlife party drinks pubs"),
            MenuItem(title: "The scene", detail: "The places everyone's heard of", icon: "sparkles", target: .explore(.scene), words: "brunch rooftops famous"),
            MenuItem(title: "Neighbourhood map", detail: "What each area is like", icon: "map", target: .explore(.map), words: "areas vibe neighborhood"),
            MenuItem(title: "Free & deals", detail: "Student discounts and free days", icon: "tag", target: .explore(.deals), words: "discount cheap offers"),
        ]),
        MenuSection(title: "Your semester", items: [
            MenuItem(title: "Saved places", detail: "Everywhere you want to go", icon: "bookmark", target: .lists(.want), words: "want list wishlist"),
            MenuItem(title: "Places you've been", detail: "Your ratings and your spots", icon: "checkmark.circle", target: .lists(.been), words: "visited rated"),
            MenuItem(title: "Journal", detail: "Your memories and photos", icon: "book", target: .lists(.journal), words: "diary"),
            MenuItem(title: "New memory", detail: "Keep a line and a photo", icon: "square.and.pencil", target: .page(.newMemory), words: "journal diary add"),
            MenuItem(title: "Neighbourhoods explored", detail: "The map you've filled in", icon: "figure.walk", target: .lists(.explored), words: "neighborhoods progress"),
            MenuItem(title: "Quests & streak", detail: "Three small dares a week", icon: "flame", target: .page(.quests), words: "challenges"),
            MenuItem(title: "Bingo & badges", detail: "Your city's card", icon: "square.grid.3x3", target: .page(.bingo), words: "achievements"),
            MenuItem(title: "Firsts", detail: "The small milestones of a new city", icon: "flag", target: .plan(.firsts), words: "milestones before you leave"),
            MenuItem(title: "My semester recap", detail: "A card to share", icon: "rectangle.portrait.on.rectangle.portrait", target: .page(.recap), words: "summary wrapped"),
        ]),
        MenuSection(title: "Money", items: [
            MenuItem(title: "Log an expense", detail: "What it cost, in a few taps", icon: "plus.circle", target: .page(.logExpense), words: "spend add spending"),
            MenuItem(title: "This week's money", detail: "What's left, pace and treat jar", icon: "chart.bar", target: .tab(.money), words: "budget savings breakdown"),
            MenuItem(title: "Currency converter", detail: "Quick sums at the till", icon: "arrow.left.arrow.right.circle", target: .page(.converter), words: "exchange rate euro dollar pound"),
            MenuItem(title: "Budget and dates", detail: "Total, semester dates and currency", icon: "slider.horizontal.3", target: .page(.budget), words: "setup"),
        ]),
        MenuSection(title: "Friends and settings", items: [
            MenuItem(title: "Groups", detail: "Plan and split costs with friends", icon: "person.2", target: .tab(.groups), words: "share owe invite"),
            MenuItem(title: "Taste quiz", detail: "Teach it what you like", icon: "slider.horizontal.below.square.filled.and.square", target: .page(.quiz), words: "preferences profile"),
            MenuItem(title: "Settings", detail: "City, look, reminders, account and backup", icon: "gearshape", target: .page(.settings), words: "dark mode text size change city export restore privacy sign in"),
        ]),
    ]
}

struct MenuSheet: View {
    var onPick: (MenuTarget) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""

    private var sections: [MenuSection] {
        MenuSection.all.compactMap { s in
            let items = s.items.filter { $0.matches(query) }
            return items.isEmpty ? nil : MenuSection(title: s.title, items: items)
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            SheetHeader(kicker: "Menu", title: "Everything in the app") { dismiss() }
            HStack(spacing: 10) {
                Image(systemName: "magnifyingglass").foregroundStyle(Theme.inkSoft).accessibilityHidden(true)
                TextField("Find a feature", text: $query)
                    .font(.subheadline)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .submitLabel(.search)
                if !query.isEmpty {
                    Button { query = "" } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(Theme.inkFaint) }
                        .buttonStyle(.plain).frame(width: 44, height: 44).accessibilityLabel("Clear search")
                }
            }
            .padding(.horizontal, 20)
            .frame(minHeight: 50)
            Hairline()
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    if sections.isEmpty {
                        EmptyNote(title: "No feature called “\(query)”.", detail: "Looking for a place? Search in Explore.")
                    }
                    ForEach(sections) { s in
                        Kicker(s.title).padding(.top, 24).padding(.bottom, 4).accessibilityAddTraits(.isHeader)
                        ForEach(s.items) { row($0) }
                    }
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 30)
            }
            .scrollDismissesKeyboard(.immediately)
        }
        .paperBackground()
    }

    private func row(_ item: MenuItem) -> some View {
        Button { onPick(item.target) } label: {
            HStack(spacing: 14) {
                Image(systemName: item.icon).font(.system(size: 17)).foregroundStyle(Theme.accent).frame(width: 28)
                VStack(alignment: .leading, spacing: 1) {
                    Text(item.title).font(.system(.body, weight: .medium)).foregroundStyle(Theme.ink)
                    Text(item.detail).font(.footnote).foregroundStyle(Theme.inkSoft)
                }
                .multilineTextAlignment(.leading)
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").font(.caption).foregroundStyle(Theme.inkFaint)
            }
            .padding(.vertical, 6)
            .frame(minHeight: 54)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .overlay(alignment: .bottom) { Hairline() }
    }
}
