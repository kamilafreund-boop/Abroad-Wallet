import CloudKit
import SwiftUI
import UIKit
import UserNotifications

// Groups: friends who plan days, split costs and pick places together.
//
// A group is a record zone in its maker's private iCloud database, shared with a zone-wide CKShare. Its
// invite link lets anyone who opens it join (with their own iCloud), and members then find it in their
// shared database. There's no server of ours: iCloud holds it, and the fields are encrypted on the phone so
// only the group's members can read them. Each phone keeps a copy (groups.json) so groups open offline;
// what changes while offline goes up at the next sync. Every piece of a group (its name, each member, plan,
// cost, listed place and vote) is one record, so two people adding things at once never overwrite each other.

// MARK: - Your profile

struct MyProfile: Codable, Hashable {
    var name = ""
    var university = ""
    var home = ""
    /// A small square JPEG.
    var photo: Data?

    var isSet: Bool { !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    var line: String { profileLine(university, home) }
    /// As saved: no stray spaces around what was typed.
    var trimmed: MyProfile {
        var p = self
        p.name = p.name.trimmingCharacters(in: .whitespacesAndNewlines)
        p.university = p.university.trimmingCharacters(in: .whitespacesAndNewlines)
        p.home = p.home.trimmingCharacters(in: .whitespacesAndNewlines)
        return p
    }

    /// A square crop, small enough to send to a group.
    static func squarePhoto(_ image: UIImage, side: CGFloat = 320) -> Data? {
        let s = min(image.size.width, image.size.height)
        guard s > 0 else { return nil }
        let scale = side / s
        let size = CGSize(width: image.size.width * scale, height: image.size.height * scale)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let out = UIGraphicsImageRenderer(size: CGSize(width: side, height: side), format: format).image { _ in
            image.draw(in: CGRect(x: (side - size.width) / 2, y: (side - size.height) / 2, width: size.width, height: size.height))
        }
        return out.jpegData(compressionQuality: 0.72)
    }
}

func profileLine(_ university: String, _ home: String) -> String {
    [university, home].map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }.joined(separator: " · ")
}

func initials(_ name: String) -> String {
    let s = name.split(separator: " ").prefix(2).compactMap { $0.first.map(String.init) }.joined().uppercased()
    return s.isEmpty ? "?" : s
}

// MARK: - What a group holds

enum GroupKind: String, Codable { case info, member, plan, cost, place, vote }

struct GroupInfo: Codable, Hashable {
    var name: String
    var cityId: String?
    var created: Date
}

struct GroupMember: Codable, Hashable, Identifiable {
    var id: String            // the person's iCloud user id for this app
    var name: String
    var university = ""
    var home = ""
    var photo: Data?
    var joined = Date()
    /// Kept after someone leaves, so the costs they were part of still show their name.
    var left: Bool?
    var line: String { profileLine(university, home) }
}

struct GroupPlan: Codable, Hashable, Identifiable {
    var id = UUID().uuidString
    var day: String           // yyyy-MM-dd in the city's time zone
    var start: Int
    var end: Int
    var title: String
    var placeId: String?
    var areaName: String?
    var cityId: String?
    var wander = false
    var by: String
}

struct GroupCost: Codable, Hashable, Identifiable {
    var id = UUID().uuidString
    var title: String
    var amount: Double
    var currency: String
    var paidBy: String
    /// Who it's split between, equally. For a payment (settling up), the one person who was paid.
    var split: [String]
    var date: Date
    var by: String
    var payment = false
}

struct GroupPlace: Codable, Hashable, Identifiable {
    var placeId: String
    var cityId: String
    var name: String
    var by: String
    var added: Date
    var id: String { placeId }
}

struct GroupVote: Codable, Hashable {
    var placeId: String
    var member: String
}

/// One payment that squares people up.
struct Transfer: Hashable, Identifiable {
    var from: String
    var to: String
    var amount: Double
    var currency: String
    var id: String { "\(from)>\(to)>\(currency)" }
}

struct GroupItem: Codable, Hashable {
    var kind: GroupKind
    var json: Data
}

struct GroupRef: Identifiable, Hashable {
    let zone: String
    var id: String { zone }
}

extension JSONEncoder {
    static let groups: JSONEncoder = {
        let e = JSONEncoder()
        e.dateEncodingStrategy = .iso8601
        e.outputFormatting = .sortedKeys
        return e
    }()
}

extension JSONDecoder {
    static let groups: JSONDecoder = {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .iso8601
        return d
    }()
}

struct GroupState: Codable, Identifiable, Hashable {
    var zone: String
    /// The zone's owner: CKCurrentUserDefaultName for a group made with this iCloud account.
    var owner: String
    var items: [String: GroupItem] = [:]
    var pendingSave: Set<String> = []
    var pendingDelete: Set<String> = []
    /// Seen on iCloud at least once: if it disappears after that, it was deleted or left.
    var onServer = false
    /// iCloud's copy has been read at least once, so what differs next time is news.
    var read: Bool?
    /// What friends did lately, newest first.
    var news: [GroupNews]?

    var id: String { zone }
    var unseen: Int { (news ?? []).filter { !$0.seen }.count }
    var mine: Bool { owner == CKCurrentUserDefaultName }
    var zoneID: CKRecordZone.ID { CKRecordZone.ID(zoneName: zone, ownerName: owner) }
    var key: String { Groups.key(zoneID) }

    private func all<T: Decodable>(_ kind: GroupKind, _ type: T.Type) -> [T] {
        items.values.filter { $0.kind == kind }.compactMap { try? JSONDecoder.groups.decode(T.self, from: $0.json) }
    }

    var info: GroupInfo? { items["info"].flatMap { try? JSONDecoder.groups.decode(GroupInfo.self, from: $0.json) } }
    var name: String { info?.name ?? "New group" }
    /// Everyone who's been in it, including people who left.
    var everyone: [GroupMember] { all(.member, GroupMember.self).sorted { $0.joined < $1.joined } }
    var members: [GroupMember] { everyone.filter { $0.left != true } }
    var plans: [GroupPlan] { all(.plan, GroupPlan.self).sorted { ($0.day, $0.start) < ($1.day, $1.start) } }
    var costs: [GroupCost] { all(.cost, GroupCost.self).sorted { $0.date > $1.date } }
    var places: [GroupPlace] { all(.place, GroupPlace.self) }
    var votes: [GroupVote] { all(.vote, GroupVote.self) }

    /// The member who made the group (a zone's owner name is their user id).
    func maker(me: String?) -> String? { mine ? me : owner }
    func member(_ id: String) -> GroupMember? { everyone.first { $0.id == id } }
    func name(of id: String, me: String?) -> String { id == me ? "You" : member(id)?.name ?? "Someone" }
    func votes(for placeId: String) -> [GroupVote] { votes.filter { $0.placeId == placeId } }

    /// Each person's position per currency: positive is owed money, negative owes.
    func net() -> [String: [String: Double]] {
        var out: [String: [String: Double]] = [:]
        for c in costs where !c.split.isEmpty && c.amount > 0 {
            out[c.currency, default: [:]][c.paidBy, default: 0] += c.amount
            let share = c.amount / Double(c.split.count)
            for m in c.split { out[c.currency, default: [:]][m, default: 0] -= share }
        }
        return out
    }

    /// Your overall position, in the currency where it's largest: negative means you owe. Nil when you're square.
    func myNet(_ me: String?) -> (Double, String)? {
        guard let me else { return nil }
        let mine = net().compactMap { cur, byMember in byMember[me].map { (($0 * 100).rounded() / 100, cur) } }.filter { abs($0.0) >= 0.01 }
        return mine.max { abs($0.0) < abs($1.0) }
    }

    /// Who pays whom to square up, in as few payments as it takes (largest debts first).
    func settlements() -> [Transfer] {
        var out: [Transfer] = []
        for (currency, byMember) in net() {
            var owe = byMember.filter { $0.value < -0.005 }.map { (id: $0.key, left: -$0.value) }.sorted { $0.left > $1.left }
            var owed = byMember.filter { $0.value > 0.005 }.map { (id: $0.key, left: $0.value) }.sorted { $0.left > $1.left }
            var i = 0, j = 0
            while i < owe.count, j < owed.count {
                let x = min(owe[i].left, owed[j].left)
                let rounded = (x * 100).rounded() / 100
                if rounded >= 0.01 { out.append(Transfer(from: owe[i].id, to: owed[j].id, amount: rounded, currency: currency)) }
                owe[i].left -= x
                owed[j].left -= x
                if owe[i].left <= 0.005 { i += 1 }
                if owed[j].left <= 0.005 { j += 1 }
            }
        }
        return out.sorted { $0.amount > $1.amount }
    }
}

// MARK: - The store: this phone's copy, kept in step with iCloud

@MainActor
@Observable
final class Groups {
    static let shared = Groups()

    enum Status: Equatable {
        case idle, syncing, offline, noICloud
        case problem(String)
    }

    enum GroupError: LocalizedError {
        case noICloud, notReady, onlyMaker
        var errorDescription: String? {
            switch self {
            case .noICloud: return "Groups need iCloud. Sign in to iCloud in the Settings app first."
            case .notReady: return "The group isn't on iCloud yet. Check your connection and try again."
            case .onlyMaker: return "Only the person who made the group can create its invite link. Ask them to send it."
            }
        }
    }

    static let recordType = "GroupItem"
    static let zonePrefix = "Group-"

    private(set) var groups: [GroupState] = []
    /// This person's iCloud user id for the app, once known.
    private(set) var me: String?
    private(set) var status: Status = .idle
    private(set) var lastSync: Date?
    /// A group to show right away (one just joined).
    var presented: GroupRef?

    @ObservationIgnored private weak var store: AppStore?
    @ObservationIgnored private let container = CKContainer(identifier: ICloudStore.containerID)
    @ObservationIgnored private var current: Task<Void, Never>?
    @ObservationIgnored private var again = false
    @ObservationIgnored private var debounce: Task<Void, Never>?
    @ObservationIgnored private var observing = false
    @ObservationIgnored private var watched: [CKDatabase.Scope: CKServerChangeToken] = [:]

    /// Whether friends' changes may show as notifications on this phone.
    enum Alerts { case unknown, ask, on, off, blocked }
    private(set) var alerts: Alerts = .unknown

    init() { load() }

    nonisolated static func key(_ zone: CKRecordZone.ID) -> String { zone.ownerName + "|" + zone.zoneName }

    var sorted: [GroupState] { groups.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending } }
    func group(_ zone: String) -> GroupState? { groups.first { $0.zone == zone } }
    private var profile: MyProfile { store?.data.me ?? MyProfile() }

    // MARK: lifecycle

    func connect(store: AppStore) async {
        self.store = store
        if !observing {
            observing = true
            NotificationCenter.default.addObserver(forName: .CKAccountChanged, object: nil, queue: .main) { [weak self] _ in
                Task { @MainActor in self?.scheduleSync() }
            }
        }
        await syncIfUsed()
    }

    /// Called when the app comes to the front. Someone with no groups isn't sent to iCloud every time:
    /// a group they joined or made on another phone turns up when they open You, or once a day.
    func syncIfUsed() async {
        let stale = (lastSync ?? .distantPast) < Date().addingTimeInterval(-24 * 3600)
        if !groups.isEmpty || (me != nil && stale) { await sync() }
    }

    // MARK: editing (here first, then iCloud)

    @discardableResult
    func create(name: String, cityId: String?) async throws -> String {
        guard let me = try await ensureMe() else { throw GroupError.noICloud }
        let zone = Self.zonePrefix + UUID().uuidString
        groups.append(GroupState(zone: zone, owner: CKCurrentUserDefaultName))
        put(.info, "info", GroupInfo(name: name, cityId: cityId, created: Date()), in: zone)
        putMe(me, in: zone)
        return zone
    }

    func rename(_ zone: String, to name: String) {
        guard var info = group(zone)?.info else { return }
        info.name = name
        put(.info, "info", info, in: zone)
    }

    func addPlan(_ p: GroupPlan, to zone: String) { put(.plan, "plan-" + p.id, p, in: zone) }
    func removePlan(_ id: String, from zone: String) { remove("plan-" + id, in: zone) }
    func addCost(_ c: GroupCost, to zone: String) { put(.cost, "cost-" + c.id, c, in: zone) }
    func removeCost(_ id: String, from zone: String) { remove("cost-" + id, in: zone) }

    func addPlace(_ p: Place, cityId: String, to zone: String) {
        guard let me else { return }
        put(.place, "place-" + p.id, GroupPlace(placeId: p.id, cityId: cityId, name: p.name, by: me, added: Date()), in: zone)
        vote(p.id, in: zone, on: true)
    }

    func removePlace(_ placeId: String, from zone: String) {
        guard let g = group(zone) else { return }
        remove("place-" + placeId, in: zone)
        for v in g.votes(for: placeId) { remove("vote-\(placeId)-\(v.member)", in: zone) }
    }

    func vote(_ placeId: String, in zone: String, on: Bool) {
        guard let me else { return }
        let name = "vote-\(placeId)-\(me)"
        if on { put(.vote, name, GroupVote(placeId: placeId, member: me), in: zone) } else { remove(name, in: zone) }
    }

    func hasVoted(_ placeId: String, in zone: String) -> Bool {
        guard let me else { return false }
        return group(zone)?.items["vote-\(placeId)-\(me)"] != nil
    }

    /// Your profile changed: show the new one in every group.
    func profileChanged() {
        guard let me else { return }
        for g in groups { putMe(me, in: g.zone) }
    }

    func isListed(_ placeId: String, in zone: String) -> Bool { group(zone)?.items["place-" + placeId] != nil }

    private func putMe(_ me: String, in zone: String, left: Bool = false) {
        let p = profile
        let existing = group(zone)?.member(me)
        let name = p.name.trimmingCharacters(in: .whitespacesAndNewlines)
        let m = GroupMember(id: me, name: name.isEmpty ? "A friend" : name, university: p.university, home: p.home, photo: p.photo,
                            joined: existing?.joined ?? Date(), left: left ? true : nil)
        if existing != m { put(.member, "member-" + me, m, in: zone) }
    }

    private func put<T: Encodable>(_ kind: GroupKind, _ name: String, _ value: T, in zone: String) {
        guard let json = try? JSONEncoder.groups.encode(value) else { return }
        edit(zone) { g in
            g.items[name] = GroupItem(kind: kind, json: json)
            g.pendingSave.insert(name)
            g.pendingDelete.remove(name)
        }
    }

    private func remove(_ name: String, in zone: String) {
        edit(zone) { g in
            g.items[name] = nil
            g.pendingSave.remove(name)
            g.pendingDelete.insert(name)
        }
    }

    private func edit(_ zone: String, _ body: (inout GroupState) -> Void) {
        guard let i = groups.firstIndex(where: { $0.zone == zone }) else { return }
        body(&groups[i])
        persist()
        scheduleSync()
    }

    // MARK: inviting, joining, leaving

    /// The group's invite link: anyone who opens it with the app and iCloud joins.
    func inviteURL(_ zone: String) async throws -> URL {
        if group(zone)?.onServer != true { await sync() }
        guard let g = group(zone) else { throw GroupError.notReady }
        guard g.onServer else { throw GroupError.notReady }
        let db = g.mine ? container.privateCloudDatabase : container.sharedCloudDatabase
        let shareID = CKRecord.ID(recordName: CKRecordNameZoneWideShare, zoneID: g.zoneID)
        do {
            if let share = try await db.record(for: shareID) as? CKShare, let url = share.url { return url }
        } catch let e as CKError where e.code == .unknownItem {
            // no link yet
        }
        guard g.mine else { throw GroupError.onlyMaker }
        let share = CKShare(recordZoneID: g.zoneID)
        share[CKShare.SystemFieldKey.title] = g.name
        share.publicPermission = .readWrite
        let result = try await db.modifyRecords(saving: [share], deleting: [])
        if let saved = try result.saveResults[shareID]?.get() as? CKShare, let url = saved.url { return url }
        throw GroupError.notReady
    }

    /// Someone opened an invite link.
    func accept(_ metadata: CKShare.Metadata) async {
        guard metadata.containerIdentifier == ICloudStore.containerID else { return }
        let zoneID = metadata.share.recordID.zoneID
        let title = metadata.share[CKShare.SystemFieldKey.title] as? String ?? "the group"
        do {
            if metadata.participantRole != .owner {
                _ = try await container.accept(metadata)
            }
            guard let me = try await ensureMe() else { throw GroupError.noICloud }
            let owner = metadata.participantRole == .owner ? CKCurrentUserDefaultName : zoneID.ownerName
            let zone = zoneID.zoneName
            if !groups.contains(where: { $0.zone == zone }) {
                groups.append(GroupState(zone: zone, owner: owner))
                persist()
            }
            await sync()
            putMe(me, in: zone)
            presented = GroupRef(zone: zone)
            store?.moment = Moment(kicker: "Groups", title: "You're in \(title).")
        } catch {
            status = Self.status(for: error)
            store?.moment = Moment(kicker: "Groups", title: "Couldn't join \(title): \((error as? LocalizedError)?.errorDescription ?? "try the link again.")")
        }
    }

    /// Leave a group (or delete it, for the person who made it: it goes for everyone).
    func leave(_ zone: String) async throws {
        guard let g = group(zone) else { return }
        if g.onServer {
            do {
                if g.mine {
                    try await container.privateCloudDatabase.deleteRecordZone(withID: g.zoneID)
                } else {
                    // keep your name on the costs you're part of, then step out of the share
                    if let me { putMe(me, in: zone, left: true); await sync() }
                    try await container.sharedCloudDatabase.deleteRecordZone(withID: g.zoneID)
                }
            } catch let e as CKError where e.code == .zoneNotFound || e.code == .unknownItem || e.code == .userDeletedZone {
                // already gone
            }
        }
        groups.removeAll { $0.key == g.key }
        persist()
    }

    // MARK: sync

    func scheduleSync() {
        debounce?.cancel()
        debounce = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 1_200_000_000)
            guard !Task.isCancelled else { return }
            await self?.sync()
        }
    }

    /// Runs a sync, or waits for the one already running (and has it go round once more for what's new).
    func sync() async {
        if let current {
            again = true
            await current.value
            return
        }
        let task = Task { @MainActor in
            repeat {
                self.again = false
                await self.syncOnce()
            } while self.again
        }
        current = task
        await task.value
        current = nil
    }

    private func ensureMe() async throws -> String? {
        if let me { return me }
        guard try await container.accountStatus() == .available else { status = .noICloud; return nil }
        let id = try await container.userRecordID().recordName
        me = id
        persist()
        return id
    }

    private func syncOnce() async {
        do {
            guard try await container.accountStatus() == .available else { status = .noICloud; return }
            status = .syncing
            let id = try await container.userRecordID().recordName
            if let me, me != id { groups = [] }   // another iCloud account: its groups aren't this one's
            me = id

            // groups made on another of this person's phones, and groups they joined
            let owned = try await container.privateCloudDatabase.allRecordZones().map(\.zoneID).filter { $0.zoneName.hasPrefix(Self.zonePrefix) }
            let joined = try await container.sharedCloudDatabase.allRecordZones().map(\.zoneID).filter { $0.zoneName.hasPrefix(Self.zonePrefix) }
            let found = owned.map { CKRecordZone.ID(zoneName: $0.zoneName, ownerName: CKCurrentUserDefaultName) } + joined
            let there = Set(found.map(Self.key))
            for z in found where !groups.contains(where: { $0.key == Self.key(z) }) {
                groups.append(GroupState(zone: z.zoneName, owner: z.ownerName, onServer: true))
            }
            // gone from iCloud since last time: deleted by whoever made it, or left on another phone
            let gone = groups.filter { $0.onServer && !there.contains($0.key) }
            groups.removeAll { g in gone.contains { $0.key == g.key } }
            if let g = gone.first {
                store?.moment = Moment(kicker: "Groups", title: gone.count == 1 ? "\(g.name) has ended." : "\(gone.count) groups have ended.")
            }

            var firstError: Error?
            for key in groups.map(\.key) {
                // keep your profile current in each group
                // (woken by a push with no screen up, there's no profile to read: leave it as it is)
                if store != nil, let g = groups.first(where: { $0.key == key }), g.onServer || g.mine { putMeQuietly(id, in: g.zone) }
                do { try await syncGroup(key) } catch {
                    if let e = error as? CKError, [.zoneNotFound, .userDeletedZone].contains(e.code) {
                        groups.removeAll { $0.key == key }
                    } else if firstError == nil {
                        firstError = error
                    }
                }
            }
            persist()
            lastSync = Date()
            await subscribe(id)
            if let firstError { status = Self.status(for: firstError) } else { status = .idle }
        } catch {
            status = Self.status(for: error)
        }
    }

    /// Like putMe, without starting another sync (this one will send it).
    private func putMeQuietly(_ me: String, in zone: String) {
        let p = profile
        guard let i = groups.firstIndex(where: { $0.zone == zone }) else { return }
        let existing = groups[i].member(me)
        if existing?.left == true { return }
        let name = p.name.trimmingCharacters(in: .whitespacesAndNewlines)
        let m = GroupMember(id: me, name: name.isEmpty ? "A friend" : name, university: p.university, home: p.home, photo: p.photo,
                            joined: existing?.joined ?? Date())
        guard existing != m, let json = try? JSONEncoder.groups.encode(m) else { return }
        groups[i].items["member-" + me] = GroupItem(kind: .member, json: json)
        groups[i].pendingSave.insert("member-" + me)
    }

    private func syncGroup(_ key: String) async throws {
        guard let g = groups.first(where: { $0.key == key }) else { return }
        let db = g.mine ? container.privateCloudDatabase : container.sharedCloudDatabase
        if g.mine && !g.onServer {
            _ = try await db.save(CKRecordZone(zoneID: g.zoneID))
        }

        // send what changed here
        let saving: [CKRecord] = g.pendingSave.compactMap { name in
            guard let item = g.items[name] else { return nil }
            let r = CKRecord(recordType: Self.recordType, recordID: CKRecord.ID(recordName: name, zoneID: g.zoneID))
            r.encryptedValues["kind"] = item.kind.rawValue
            r.encryptedValues["data"] = item.json
            return r
        }
        let deleting = g.pendingDelete.map { CKRecord.ID(recordName: $0, zoneID: g.zoneID) }
        var sent = Set<String>(), deleted = Set<String>()
        if !saving.isEmpty || !deleting.isEmpty {
            let result = try await db.modifyRecords(saving: saving, deleting: deleting, savePolicy: .allKeys, atomically: false)
            for (id, r) in result.saveResults { if case .success = r { sent.insert(id.recordName) } }
            for (id, r) in result.deleteResults {
                switch r {
                case .success: deleted.insert(id.recordName)
                case .failure(let e as CKError) where e.code == .unknownItem: deleted.insert(id.recordName)
                default: break
                }
            }
        }

        // then take iCloud's copy of everything (groups are small)
        var fetched: [String: GroupItem] = [:]
        var token: CKServerChangeToken?
        var more = true
        while more {
            let r = try await db.recordZoneChanges(inZoneWith: g.zoneID, since: token)
            for (id, res) in r.modificationResultsByID {
                guard case .success(let m) = res, m.record.recordType == Self.recordType,
                      let kind = (m.record.encryptedValues["kind"] as? String).flatMap(GroupKind.init(rawValue:)),
                      let json = m.record.encryptedValues["data"] as? Data else { continue }
                fetched[id.recordName] = GroupItem(kind: kind, json: json)
            }
            token = r.changeToken
            more = r.moreComing
        }

        // merge with what's here now: anything changed while this was on its way stays pending
        guard let i = groups.firstIndex(where: { $0.key == key }) else { return }
        var now = groups[i]
        for name in sent where now.items[name] == g.items[name] { now.pendingSave.remove(name) }
        for name in deleted where now.items[name] == nil { now.pendingDelete.remove(name) }
        var items = fetched
        for name in now.pendingSave { items[name] = now.items[name] }
        for name in now.pendingDelete { items[name] = nil }
        let before = now.items
        now.items = items
        now.onServer = true
        let fresh = now.read == true ? GroupNews.changes(from: before, to: now, me: me) : []
        now.read = true
        if !fresh.isEmpty { now.news = Array((fresh + (now.news ?? [])).prefix(GroupNews.limit)) }
        groups[i] = now
        if !fresh.isEmpty { await announce(fresh, in: now) }
    }

    // MARK: live: hearing about friends' changes as they happen

    static let subscriptionIDs: [CKDatabase.Scope: String] = [.private: "groups-private", .shared: "groups-shared"]
    private static let subscribedKey = "groups.subscribedFor"
    private static let alertsKey = "groups.alerts"

    /// Asks iCloud to nudge this phone (silently) when something in a group changes. Once per iCloud account.
    private func subscribe(_ me: String) async {
        guard !groups.isEmpty else { return }
        UIApplication.shared.registerForRemoteNotifications()
        guard UserDefaults.standard.string(forKey: Self.subscribedKey) != me else { return }
        do {
            for db in [container.privateCloudDatabase, container.sharedCloudDatabase] {
                guard let id = Self.subscriptionIDs[db.databaseScope] else { continue }
                let sub = CKDatabaseSubscription(subscriptionID: id)
                sub.recordType = Self.recordType
                let info = CKSubscription.NotificationInfo()
                info.shouldSendContentAvailable = true
                sub.notificationInfo = info
                _ = try await db.save(sub)
            }
            UserDefaults.standard.set(me, forKey: Self.subscribedKey)
        } catch {
            // tried again at the next sync; until then groups refresh when the app is open
        }
    }

    /// While groups are on screen: a light check every few seconds, for when a nudge is late or never comes.
    func watch() async {
        while !Task.isCancelled {
            try? await Task.sleep(nanoseconds: 15_000_000_000)
            guard !Task.isCancelled else { return }
            if !groups.isEmpty, current == nil, status != .noICloud, await changedOnServer() { await sync() }
        }
    }

    /// Whether any group changed since the last look, without downloading any of them.
    private func changedOnServer() async -> Bool {
        var changed = false
        for db in [container.privateCloudDatabase, container.sharedCloudDatabase] {
            var token = watched[db.databaseScope]
            if token == nil { changed = true }
            do {
                var more = true
                while more {
                    let r = try await db.databaseChanges(since: token)
                    let zones = r.modifications.map(\.zoneID) + r.deletions.map(\.zoneID)
                    if zones.contains(where: { $0.zoneName.hasPrefix(Self.zonePrefix) }) { changed = true }
                    token = r.changeToken
                    more = r.moreComing
                }
                watched[db.databaseScope] = token
            } catch let e as CKError where e.code == .changeTokenExpired {
                watched[db.databaseScope] = nil
            } catch {
                return false   // offline or busy: the next look will do
            }
        }
        return changed
    }

    /// A line in the app when it's open, a notification when it isn't.
    private func announce(_ fresh: [GroupNews], in g: GroupState) async {
        let loud = fresh.filter { !$0.quiet }
        guard let first = loud.first else { return }
        if UIApplication.shared.applicationState == .active {
            store?.moment = Moment(kicker: g.name, title: loud.count == 1 ? first.text : "\(first.text), and \(loud.count - 1) more")
            return
        }
        await refreshAlerts()
        guard alerts == .on else { return }
        let content = UNMutableNotificationContent()
        content.title = g.name
        content.body = loud.prefix(3).map(\.text).joined(separator: "\n") + (loud.count > 3 ? "\nand \(loud.count - 3) more" : "")
        content.sound = .default
        content.threadIdentifier = g.zone
        content.userInfo = ["group": g.zone]
        try? await UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: "group-" + first.id.uuidString, content: content, trigger: nil))
    }

    /// Someone tapped a group's notification.
    func open(_ zone: String) {
        if group(zone) != nil { presented = GroupRef(zone: zone) }
    }

    var unseen: Int { groups.reduce(0) { $0 + $1.unseen } }

    func markSeen(_ zone: String) {
        guard let i = groups.firstIndex(where: { $0.zone == zone }), groups[i].unseen > 0, var news = groups[i].news else { return }
        for n in news.indices { news[n].seen = true }
        groups[i].news = news
        persist()
    }

    func refreshAlerts() async {
        switch await UNUserNotificationCenter.current().notificationSettings().authorizationStatus {
        case .notDetermined: alerts = .ask
        case .denied: alerts = .blocked
        default: alerts = (UserDefaults.standard.object(forKey: Self.alertsKey) as? Bool ?? true) ? .on : .off
        }
    }

    func setAlerts(_ on: Bool) async {
        UserDefaults.standard.set(on, forKey: Self.alertsKey)
        if on { _ = try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) }
        await refreshAlerts()
    }

    private static func status(for error: Error) -> Status {
        if let g = error as? GroupError, case .noICloud = g { return .noICloud }
        guard let e = error as? CKError else { return .problem("Something went wrong syncing groups.") }
        switch e.code {
        case .networkUnavailable, .networkFailure, .serviceUnavailable, .requestRateLimited, .zoneBusy: return .offline
        case .notAuthenticated: return .noICloud
        case .quotaExceeded: return .problem("The group maker's iCloud storage is full.")
        default: return .problem("Couldn't reach iCloud (\(e.code.rawValue)).")
        }
    }

    // MARK: this phone's copy

    private struct File: Codable {
        var me: String?
        var lastSync: Date?
        var groups: [GroupState]
    }

    private static var fileURL: URL {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("SemesterWallet", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("groups.json")
    }

    private func load() {
        guard let raw = try? Data(contentsOf: Self.fileURL), let f = try? JSONDecoder().decode(File.self, from: raw) else { return }
        me = f.me
        lastSync = f.lastSync
        groups = f.groups
    }

    private func persist() {
        let f = File(me: me, lastSync: lastSync, groups: groups)
        guard let raw = try? JSONEncoder().encode(f) else { return }
        try? raw.write(to: Self.fileURL, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
    }
}

// MARK: - Opening an invite link, and hearing from iCloud

final class AppDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    func application(_ application: UIApplication, didFinishLaunchingWithOptions options: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        UNUserNotificationCenter.current().delegate = self
        if !Groups.shared.groups.isEmpty { application.registerForRemoteNotifications() }
        return true
    }

    /// iCloud's silent nudge that a group changed, also when the app is in the background.
    func application(_ application: UIApplication, didReceiveRemoteNotification userInfo: [AnyHashable: Any],
                     fetchCompletionHandler done: @escaping (UIBackgroundFetchResult) -> Void) {
        guard let id = CKNotification(fromRemoteNotificationDictionary: userInfo)?.subscriptionID,
              Groups.subscriptionIDs.values.contains(id) else { return done(.noData) }
        Task { @MainActor in
            await Groups.shared.sync()
            done(.newData)
        }
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse,
                                withCompletionHandler done: @escaping () -> Void) {
        let zone = response.notification.request.content.userInfo["group"] as? String
        Task { @MainActor in
            if let zone { Groups.shared.open(zone) }
            done()
        }
    }

    func application(_ application: UIApplication, configurationForConnecting connectingSceneSession: UISceneSession,
                     options: UIScene.ConnectionOptions) -> UISceneConfiguration {
        let config = UISceneConfiguration(name: nil, sessionRole: connectingSceneSession.role)
        config.delegateClass = SceneDelegate.self
        return config
    }
}

final class SceneDelegate: NSObject, UIWindowSceneDelegate {
    func scene(_ scene: UIScene, willConnectTo session: UISceneSession, options connectionOptions: UIScene.ConnectionOptions) {
        if let metadata = connectionOptions.cloudKitShareMetadata {
            Task { @MainActor in await Groups.shared.accept(metadata) }
        }
    }

    func windowScene(_ windowScene: UIWindowScene, userDidAcceptCloudKitShareWith metadata: CKShare.Metadata) {
        Task { @MainActor in await Groups.shared.accept(metadata) }
    }
}
