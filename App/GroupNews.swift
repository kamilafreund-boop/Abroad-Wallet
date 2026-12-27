import Foundation

// What friends changed in a group, in words: worked out on this phone by comparing its copy with iCloud's.

struct GroupNews: Codable, Hashable, Identifiable {
    var id = UUID()
    var date: Date
    var text: String
    /// Worth showing in the group, but not worth a notification (a vote, a new name).
    var quiet = false
    var seen = false

    /// How many are kept per group.
    static let limit = 20

    /// What other people did between two copies of a group. Your own changes are never news.
    static func changes(from old: [String: GroupItem], to group: GroupState, me: String?, now: Date = Date()) -> [GroupNews] {
        var out: [(order: Int, news: GroupNews)] = []
        func add(_ order: Int, _ text: String, quiet: Bool = false) {
            out.append((order, GroupNews(date: now, text: text, quiet: quiet)))
        }
        func read<T: Decodable>(_ item: GroupItem?, _ type: T.Type) -> T? {
            item.flatMap { try? JSONDecoder.groups.decode(T.self, from: $0.json) }
        }
        func who(_ id: String) -> String { group.member(id)?.name ?? "Someone" }

        for (key, item) in group.items.sorted(by: { $0.key < $1.key }) where old[key] != item {
            let before = old[key]
            switch item.kind {
            case .member:
                guard let m = read(item, GroupMember.self), m.id != me else { continue }
                let was = read(before, GroupMember.self)
                if m.left == true {
                    if was?.left != true { add(0, "\(m.name) left the group") }
                } else if was == nil || was?.left == true {
                    add(0, "\(m.name) joined the group")
                } else if let was, was.name != m.name {
                    add(0, "\(was.name) is now \(m.name)", quiet: true)
                }
            case .plan:
                guard let p = read(item, GroupPlan.self), p.by != me else { continue }
                let what = p.wander ? "a wander\(p.areaName.map { " in \($0)" } ?? "")" : p.title
                add(1, "\(who(p.by)) \(before == nil ? "added" : "changed") \(what), \(when(p))")
            case .cost:
                guard let c = read(item, GroupCost.self), c.by != me else { continue }
                let amount = MoneyFormat.string(c.amount, code: c.currency, exact: true)
                if c.payment {
                    let to = c.split.first.map { $0 == me ? "you" : who($0) } ?? "someone"
                    let from = c.paidBy == me ? "you" : who(c.paidBy)
                    add(2, c.by == c.paidBy ? "\(from) paid \(to) \(amount) back" : "\(who(c.by)) recorded that \(from) paid \(to) \(amount) back")
                } else {
                    var text = "\(who(c.by)) \(before == nil ? "added" : "changed") \(c.title), \(amount)"
                    if let me, c.paidBy != me, c.split.contains(me) {
                        text += ". Your share is " + MoneyFormat.string(c.amount / Double(c.split.count), code: c.currency, exact: true)
                    }
                    add(2, text)
                }
            case .place:
                guard before == nil, let p = read(item, GroupPlace.self), p.by != me else { continue }
                add(3, "\(who(p.by)) added \(p.name) to the list")
            case .vote:
                guard before == nil, let v = read(item, GroupVote.self), v.member != me,
                      let place = read(group.items["place-" + v.placeId], GroupPlace.self),
                      // listing a place votes for it too: that's one thing, not two
                      !(place.by == v.member && old["place-" + v.placeId] == nil) else { continue }
                add(4, "\(who(v.member)) wants to go to \(place.name)", quiet: true)
            case .info:
                guard let name = read(item, GroupInfo.self)?.name, let was = read(before, GroupInfo.self)?.name, name != was else { continue }
                add(0, "The group is now called \(name)", quiet: true)
            }
        }
        // a plan someone took off again: worth knowing before you turn up for it
        for (key, item) in old.sorted(by: { $0.key < $1.key }) where item.kind == .plan && group.items[key] == nil {
            guard let p = read(item, GroupPlan.self) else { continue }
            add(1, "\(p.wander ? "The wander" : p.title) on \(day(p.day)) was taken off the plan")
        }
        return out.enumerated().sorted { ($0.element.order, $0.offset) < ($1.element.order, $1.offset) }.map(\.element.news)
    }

    private static func when(_ p: GroupPlan) -> String {
        "\(day(p.day)) at \(String(format: "%02d:%02d", (p.start / 60) % 24, p.start % 60))"
    }

    /// "2027-01-08" as "Fri 8 Jan".
    private static func day(_ key: String) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = TimeZone(identifier: "UTC")
        f.dateFormat = "yyyy-MM-dd"
        guard let d = f.date(from: key) else { return key }
        f.locale = .current
        f.setLocalizedDateFormatFromTemplate("EEEdMMM")
        return f.string(from: d)
    }
}
