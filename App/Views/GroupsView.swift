import ContactsUI
import MapKit
import MessageUI
import PhotosUI
import SwiftUI

// Your profile (from your picture in the top bar) and the Groups tab: groups, a group's page, costs, invites.

// MARK: - Pictures of people

struct Avatar: View {
    var name: String
    var photo: Data?
    var size: CGFloat = 40

    var body: some View {
        Group {
            if let photo, let image = UIImage(data: photo) {
                Image(uiImage: image).resizable().scaledToFill()
            } else if name.trimmingCharacters(in: .whitespaces).isEmpty {
                Image(systemName: "person.fill")
                    .font(.system(size: size * 0.42))
                    .foregroundStyle(Theme.rose)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Theme.roseWash)
            } else {
                Text(initials(name))
                    .font(.custom(BrandFont.medium, size: size * 0.36))
                    .foregroundStyle(Theme.rose)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Theme.roseWash)
            }
        }
        .frame(width: size, height: size)
        .clipShape(Circle())
        .overlay(Circle().strokeBorder(Theme.rule, lineWidth: 0.5))
        .accessibilityHidden(true)
    }
}

struct AvatarStack: View {
    let members: [GroupMember]
    var size: CGFloat = 30

    var body: some View {
        HStack(spacing: -size * 0.18) {
            ForEach(members.prefix(4)) { m in
                Avatar(name: m.name, photo: m.photo, size: size)
                    .overlay(Circle().strokeBorder(Theme.paper, lineWidth: 1.5))
            }
            if members.count > 4 {
                Text("+\(members.count - 4)")
                    .font(.system(size: size * 0.34, weight: .semibold))
                    .foregroundStyle(Theme.inkSoft)
                    .frame(width: size, height: size)
                    .background(Circle().fill(Theme.paperRaised))
            }
        }
        .accessibilityElement()
        .accessibilityLabel(members.map(\.name).joined(separator: ", "))
    }
}

// MARK: - You

/// Opened from your picture in the top bar: your profile, a way to your groups, and every setting.
struct YouView: View {
    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @AppStorage("root.tab") private var tabRaw = AppTab.plan.rawValue
    @State private var editing = false

    var body: some View {
        VStack(spacing: 0) {
            SheetHeader(kicker: "You", title: "Profile and settings") { dismiss() }
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    profile
                    Hairline()
                    row("Groups", detail: groupsLine, icon: "person.2") {
                        tabRaw = AppTab.groups.rawValue
                        dismiss()
                    }
                    Hairline()
                    SettingsView(embedded: true)
                }
                .padding(.bottom, 30)
            }
        }
        .paperBackground()
        .sheet(isPresented: $editing) { ProfileEditor() }
    }

    private var groupsLine: String {
        let n = Groups.shared.groups.count
        return n == 0 ? "Plan, split costs and pick places with friends" : "\(n) group\(n == 1 ? "" : "s"), in the Groups tab"
    }

    private var profile: some View {
        let me = store.data.me ?? MyProfile()
        return VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 14) {
                Avatar(name: me.name, photo: me.photo, size: 64)
                VStack(alignment: .leading, spacing: 3) {
                    Text(me.isSet ? me.name : "No profile yet").font(.serif(.title3, weight: .medium)).foregroundStyle(Theme.ink)
                    Text(me.line.isEmpty ? (me.isSet ? "Add your university and where you're from." : "Your name and photo, for the people in your groups.") : me.line)
                        .font(.footnote).foregroundStyle(Theme.inkSoft).fixedSize(horizontal: false, vertical: true)
                }
            }
            Button { editing = true } label: { Text(me.isSet ? "Edit profile" : "Make your profile").frame(maxWidth: .infinity) }
                .buttonStyle(InkButtonStyle(filled: !me.isSet))
            Text("Only people in your groups see your profile.").font(.caption).foregroundStyle(Theme.inkSoft)
        }
        .padding(20)
    }

    private func row(_ title: String, detail: String, icon: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack {
                Image(systemName: icon).frame(width: 24)
                VStack(alignment: .leading, spacing: 1) {
                    Text(title)
                    Text(detail).font(.caption).foregroundStyle(Theme.inkSoft)
                }
                Spacer()
                Image(systemName: "chevron.right").font(.caption)
            }
            .font(.subheadline).foregroundStyle(Theme.ink).frame(minHeight: 56).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .padding(.horizontal, 20)
    }
}

// MARK: - The Groups tab

struct GroupsTab: View {
    @Environment(AppStore.self) private var store
    @State private var path: [GroupRef] = []
    @State private var editing = false
    @State private var newGroupAfterProfile = false
    @State private var naming = false
    @State private var newName = ""
    @State private var problem: String?

    var body: some View {
        NavigationStack(path: $path) {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    groups
                    Hairline()
                    you
                }
                .padding(.bottom, 30)
            }
            .refreshable { await Groups.shared.sync() }
            .paperBackground()
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(for: GroupRef.self) { GroupView(zone: $0.zone) }
        }
        .sheet(isPresented: $editing, onDismiss: {
            if newGroupAfterProfile, store.data.me?.isSet == true { newName = ""; naming = true }
            newGroupAfterProfile = false
        }) { ProfileEditor() }
        .alert("Name your group", isPresented: $naming) {
            TextField("Flatmates, Porto weekend…", text: $newName)
            Button("Make it") { create() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Then invite friends from Contacts or with a link.")
        }
        .task {
            await Groups.shared.refreshAlerts()
            await Groups.shared.sync()
            await Groups.shared.watch()
        }
    }

    private var groups: some View {
        let all = Groups.shared.sorted
        return SectionBlock(kicker: "Groups", title: all.isEmpty ? "Plan with friends" : "Your groups") {
            if all.isEmpty {
                Text("Make a group for your flat, your course or a weekend away.")
                    .font(.subheadline).foregroundStyle(Theme.inkSoft).fixedSize(horizontal: false, vertical: true)
                VStack(alignment: .leading, spacing: 10) {
                    feature("calendar", "Plan days together", "Plans show up in everyone's day.")
                    feature("banknote", "Split costs", "See who owes whom, and settle up.")
                    feature("hand.thumbsup", "Pick places", "Share a list and vote on where to go.")
                }
                .padding(.vertical, 4)
            }
            GroupStatusNote()
            VStack(spacing: 0) {
                ForEach(all) { g in
                    NavigationLink(value: GroupRef(zone: g.zone)) { GroupRow(group: g) }.buttonStyle(.plain)
                    Hairline()
                }
            }
            if !all.isEmpty { GroupAlertsRow() }
            Button { startNew() } label: { Label("New group", systemImage: "plus").frame(maxWidth: .infinity) }
                .buttonStyle(InkButtonStyle(filled: all.isEmpty))
            if let problem { Text(problem).font(.caption).foregroundStyle(Theme.rose).fixedSize(horizontal: false, vertical: true) }
            Text("To join a friend's group, open the invite link they send you.").font(.caption).foregroundStyle(Theme.inkSoft)
        }
    }

    private func feature(_ icon: String, _ title: String, _ detail: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: icon).font(.body).foregroundStyle(Theme.accent).frame(width: 24)
            VStack(alignment: .leading, spacing: 1) {
                Text(title).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.ink)
                Text(detail).font(.footnote).foregroundStyle(Theme.inkSoft).fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    /// Who you are to your groups, with a way to change it.
    private var you: some View {
        let me = store.data.me ?? MyProfile()
        return Button { editing = true } label: {
            HStack(spacing: 12) {
                Avatar(name: me.name, photo: me.photo, size: 40)
                VStack(alignment: .leading, spacing: 2) {
                    Text(me.isSet ? "Friends see you as \(me.name)" : "No profile yet").font(.subheadline).foregroundStyle(Theme.ink)
                    Text(me.isSet ? (me.line.isEmpty ? "Add your university and where you're from" : me.line) : "Add your name and photo before you make a group")
                        .font(.caption).foregroundStyle(Theme.inkSoft).fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 4)
                Text(me.isSet ? "Edit" : "Make it").font(.subheadline.weight(.medium)).foregroundStyle(Theme.accent)
            }
            .frame(minHeight: 60)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .padding(.horizontal, 20)
        .padding(.vertical, 6)
    }

    private func startNew() {
        problem = nil
        if store.data.me?.isSet == true {
            newName = ""
            naming = true
        } else {
            newGroupAfterProfile = true
            editing = true
        }
    }

    private func create() {
        let name = newName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return }
        Task {
            do {
                let zone = try await Groups.shared.create(name: name, cityId: store.cityId)
                path.append(GroupRef(zone: zone))
            } catch Groups.GroupError.noICloud {
                problem = nil   // the note above already says so
            } catch {
                problem = (error as? LocalizedError)?.errorDescription ?? "Couldn't make the group. Check your connection and try again."
            }
        }
    }
}

/// Turning on notifications for what friends add, asked for only once there's a group.
struct GroupAlertsRow: View {
    var body: some View {
        switch Groups.shared.alerts {
        case .unknown:
            EmptyView()
        case .ask:
            HStack(spacing: 12) {
                Image(systemName: "bell").foregroundStyle(Theme.accent).frame(width: 24)
                Text("Hear about it when friends add plans or costs").font(.subheadline).foregroundStyle(Theme.ink)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 4)
                Button("Turn on") { Task { await Groups.shared.setAlerts(true) } }.buttonStyle(QuietButtonStyle())
            }
            .frame(minHeight: 52)
        case .on, .off:
            Toggle(isOn: Binding(get: { Groups.shared.alerts == .on }, set: { on in Task { await Groups.shared.setAlerts(on) } })) {
                Text("Notify me when friends add something").font(.subheadline).foregroundStyle(Theme.ink)
            }
            .tint(Theme.accentFill)
            .frame(minHeight: 52)
        case .blocked:
            Label("Notifications are off for Semester Wallet. Turn them on in the Settings app to hear when friends add something.", systemImage: "bell.slash")
                .font(.caption).foregroundStyle(Theme.inkSoft).fixedSize(horizontal: false, vertical: true)
        }
    }
}

struct GroupStatusNote: View {
    var body: some View {
        switch Groups.shared.status {
        case .noICloud:
            note("Groups share through iCloud. Sign in to iCloud in the Settings app to make or join one.", icon: "icloud.slash")
        case .offline:
            note("Offline. What you add is kept here and goes to the group when you're back online.", icon: "wifi.slash")
        case .problem(let text):
            note(text, icon: "exclamationmark.triangle")
        case .idle, .syncing:
            EmptyView()
        }
    }

    private func note(_ text: String, icon: String) -> some View {
        Label(text, systemImage: icon).font(.caption).foregroundStyle(Theme.inkSoft).fixedSize(horizontal: false, vertical: true)
    }
}

struct GroupRow: View {
    let group: GroupState

    var body: some View {
        HStack(spacing: 12) {
            AvatarStack(members: group.members, size: 30)
                .frame(width: 84, alignment: .leading)
            VStack(alignment: .leading, spacing: 2) {
                Text(group.name).font(.serif(.body, weight: .medium)).foregroundStyle(Theme.ink)
                Text(summary).font(.footnote).foregroundStyle(Theme.inkSoft)
                if group.unseen > 0, let latest = group.news?.first {
                    Text(latest.text).font(.footnote).foregroundStyle(Theme.accent).lineLimit(2)
                }
            }
            .padding(.vertical, 8)
            Spacer(minLength: 4)
            if group.unseen > 0 {
                Text("\(group.unseen) new").font(.caption.weight(.semibold)).foregroundStyle(Theme.paper)
                    .padding(.horizontal, 8).padding(.vertical, 3).background(Capsule().fill(Theme.accentFill))
            }
            Image(systemName: "chevron.right").font(.caption).foregroundStyle(Theme.inkSoft)
        }
        .frame(minHeight: 60)
        .contentShape(Rectangle())
    }

    private var summary: String {
        let me = Groups.shared.me
        let n = group.members.count
        var bits = ["\(n) \(n == 1 ? "person" : "people")"]
        if let (amount, currency) = group.myNet(me) {
            bits.append(amount < 0 ? "you owe \(MoneyFormat.string(-amount, code: currency, exact: true))"
                                   : "you're owed \(MoneyFormat.string(amount, code: currency, exact: true))")
        }
        if !group.onServer { bits.append("not synced yet") }
        return bits.joined(separator: " · ")
    }
}

// MARK: - Your profile

struct ProfileEditor: View {
    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var draft = MyProfile()

    var body: some View {
        VStack(spacing: 0) {
            SheetHeader(kicker: "Profile", title: "What your groups see") { dismiss() }
            ScrollViewReader { page in ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    ProfileFields(draft: $draft) { id in withAnimation(.calm) { page.scrollTo(id, anchor: .top) } }
                    Button { save() } label: { Text("Save").frame(maxWidth: .infinity) }
                        .buttonStyle(InkButtonStyle())
                        .disabled(!draft.isSet)
                    Text("Your profile goes only to the people in your groups, through iCloud. It's kept with your semester, so it comes with you to a new phone if you're signed in.")
                        .font(.caption).foregroundStyle(Theme.inkSoft).fixedSize(horizontal: false, vertical: true)
                }
                .padding(20)
            } }
        }
        .paperBackground()
        .onAppear { draft = store.data.me ?? MyProfile() }
    }

    private func save() {
        store.data.me = draft.trimmed
        Groups.shared.profileChanged()
        dismiss()
    }
}

/// Photo, name, university and home town: used in the profile page and while setting up.
struct ProfileFields: View {
    static let university = "profile.university"
    static let homeTown = "profile.homeTown"
    @Binding var draft: MyProfile
    /// The page scrolls this into view: the matches drop down where the keyboard would cover them.
    var reveal: (String) -> Void
    @State private var pick: PhotosPickerItem?

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(spacing: 16) {
                Avatar(name: draft.name, photo: draft.photo, size: 84)
                VStack(alignment: .leading, spacing: 0) {
                    PhotosPicker(selection: $pick, matching: .images) {
                        Text(draft.photo == nil ? "Add a photo" : "Change photo").font(.jost(.body, .medium))
                    }
                    .buttonStyle(QuietButtonStyle())
                    if draft.photo != nil {
                        Button("Remove photo") { draft.photo = nil; pick = nil }.buttonStyle(QuietButtonStyle(tint: Theme.inkSoft))
                    }
                }
            }
            field("Name", prompt: "What friends call you", text: $draft.name).textContentType(.givenName)
            SuggestField("University", prompt: "Your home university", kind: .university, text: $draft.university) { reveal(Self.university) }
                .id(Self.university)
            SuggestField("Home town", prompt: "Where you're from", kind: .town, text: $draft.home) { reveal(Self.homeTown) }
                .id(Self.homeTown)
        }
        .onChange(of: pick) { _, item in
            guard let item else { return }
            Task {
                if let data = try? await item.loadTransferable(type: Data.self), let image = UIImage(data: data) {
                    draft.photo = MyProfile.squarePhoto(image)
                }
            }
        }
    }

    private func field(_ label: String, prompt: String, text: Binding<String>) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Kicker(label)
            TextField(label, text: text, prompt: Text(prompt).font(.jost(.title3, .light)).foregroundStyle(Theme.inkSoft))
                .font(.serif(.title3))
                .foregroundStyle(Theme.ink)
                .autocorrectionDisabled()
                .textInputAutocapitalization(.words)
                .submitLabel(.done)
                .accessibilityLabel(label)
                .padding(.vertical, 8)
                .overlay(alignment: .bottom) { Hairline(color: Theme.ruleStrong) }
        }
    }
}

// MARK: - Home town and university, anywhere in the world

/// Real places that match what's typed, from Apple's map search: towns with their region and country
/// ("Lyon, France"), or universities. Only what's typed in the field is sent. Offline there are simply
/// no suggestions.
@Observable
final class ProfileSearch: NSObject, MKLocalSearchCompleterDelegate {
    enum Kind { case town, university }
    struct Match: Identifiable, Hashable {
        let name: String
        let rest: String
        /// What goes in the field: a town with its country, a university by name alone.
        let value: String
        var id: String { name + "|" + rest }
    }

    private(set) var matches: [Match] = []
    @ObservationIgnored private let kind: Kind
    @ObservationIgnored private let completer = MKLocalSearchCompleter()
    /// Universities are searched a second time with "university of" added, so "melbourne" is enough.
    @ObservationIgnored private let wider = MKLocalSearchCompleter()

    init(_ kind: Kind) {
        self.kind = kind
        super.init()
        for c in [completer, wider] {
            c.delegate = self
            c.region = MKCoordinateRegion(.world)
            switch kind {
            case .town:
                c.resultTypes = .address
                if #available(iOS 18.0, *) {
                    c.addressFilter = MKAddressFilter(including: [.locality, .administrativeArea, .country])
                }
            case .university:
                c.resultTypes = .pointOfInterest
                c.pointOfInterestFilter = MKPointOfInterestFilter(including: [.university])
            }
        }
    }

    func search(_ text: String) {
        let q = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard q.count >= 2 else { clear(); return }
        completer.queryFragment = q
        guard kind == .university else { return }
        if q.folded.contains("univ") { wider.queryFragment = "" } else { wider.queryFragment = "university of " + q }
    }

    func clear() {
        completer.cancel()
        wider.cancel()
        matches = []
    }

    func completerDidUpdateResults(_ completer: MKLocalSearchCompleter) { update() }
    func completer(_ completer: MKLocalSearchCompleter, didFailWithError error: Error) { update() }

    private func update() {
        let found: [Match]
        switch kind {
        case .town: found = Self.towns(completer.results.map { ($0.title, $0.subtitle) })
        case .university:
            let more = wider.queryFragment.isEmpty ? [] : wider.results
            found = Self.universities((completer.results + more).map { ($0.title, $0.subtitle) })
        }
        matches = Array(found.prefix(4))
    }

    static func towns(_ results: [(title: String, subtitle: String)]) -> [Match] {
        var seen = Set<String>()
        return results
            // iOS 17 can't ask for towns only: numbers mean an address, and a long second line a street in a town
            .filter { !$0.title.contains(where: \.isNumber) && $0.subtitle.filter { $0 == "," }.count < 2 }
            .map { r in
                let full = r.subtitle.isEmpty ? r.title : "\(r.title), \(r.subtitle)"
                let parts = full.components(separatedBy: ", ")
                return Match(name: parts[0], rest: parts.dropFirst().joined(separator: ", "), value: full)
            }
            .filter { seen.insert($0.value).inserted }
    }

    /// The universities themselves, without their law schools, libraries and second campuses.
    static func universities(_ results: [(title: String, subtitle: String)]) -> [Match] {
        // the same address can come back under its name in other languages: the English one wins
        var english: [String: String] = [:]
        for r in results where r.title.folded.contains("university") && english[r.subtitle] == nil { english[r.subtitle] = r.title }
        let all = results.map { r -> Match in
            let known = r.subtitle.contains(where: \.isNumber) ? english[r.subtitle] : nil
            var name = r.title.folded.contains("university") ? r.title : known ?? r.title
            // "… - Setagaya Campus" is the university, but "Wisconsin - Madison" keeps its city
            if let dash = name.range(of: " - "), isPart(String(name[dash.upperBound...])) { name = String(name[..<dash.lowerBound]) }
            return Match(name: name, rest: town(in: r.subtitle), value: name)
        }
        let names = Set(all.map(\.name.folded))
        var kept: [Match] = []
        for m in all {
            let n = m.name.folded
            if ["librar", "bibliot"].contains(where: n.contains) { continue }
            if names.contains(where: { n.hasPrefix($0 + " ") && isPart(String(n.dropFirst($0.count))) }) { continue }
            if kept.contains(where: { $0.name.folded == n && (m.rest.isEmpty || $0.rest.isEmpty || $0.rest == m.rest || (n.contains("universit") && country($0) == country(m))) }) { continue }
            kept.append(m)
        }
        return kept
    }

    private static func country(_ m: Match) -> String { m.rest.components(separatedBy: ", ").last ?? "" }

    private static func isPart(_ s: String) -> Bool {
        ["campus", "school", " hall", "facult", "facolt", "fakult", "department", "college of", "institut", "hospital", "museum", "centre", "center"]
            .contains(where: s.folded.contains)
    }

    /// "410 Westhampton Way, Richmond, VA 23173, United States" → "Richmond, VA, United States".
    /// A street on its own says nothing useful, so it's left out.
    private static func town(in address: String) -> String {
        var parts = address.components(separatedBy: ",").map { part in
            part.split(separator: " ").filter { !$0.contains(where: \.isNumber) && $0.lowercased() != "s/n" }.joined(separator: " ")
        }.filter { !$0.isEmpty }
        if parts.count > 2 { parts.removeFirst() }
        return parts.count < 2 ? "" : parts.suffix(3).joined(separator: ", ")
    }
}

/// Type and the matches drop down beneath. Anything typed is kept, so nobody's stuck without a match.
private struct SuggestField: View {
    let label: String
    let prompt: String
    @Binding var text: String
    var onOpen: () -> Void
    @State private var search: ProfileSearch
    @State private var picked: String?
    @FocusState private var focused: Bool

    init(_ label: String, prompt: String, kind: ProfileSearch.Kind, text: Binding<String>, onOpen: @escaping () -> Void) {
        self.label = label
        self.prompt = prompt
        _text = text
        self.onOpen = onOpen
        _search = State(initialValue: ProfileSearch(kind))
    }

    var body: some View {
        let open = focused && text != picked && !search.matches.isEmpty
        VStack(alignment: .leading, spacing: 2) {
            Kicker(label)
            TextField(label, text: $text, prompt: Text(prompt).font(.jost(.title3, .light)).foregroundStyle(Theme.inkSoft))
                .font(.serif(.title3))
                .foregroundStyle(Theme.ink)
                .autocorrectionDisabled()
                .textInputAutocapitalization(.words)
                .submitLabel(.done)
                .focused($focused)
                .accessibilityLabel(label)
                .accessibilityHint("Type to search. Matches appear below.")
                .padding(.vertical, 8)
                .overlay(alignment: .bottom) { Hairline(color: open ? Theme.accent : Theme.ruleStrong) }
                .onSubmit { if open, let m = search.matches.first, m.name.folded.hasPrefix(text.folded) { pick(m) } }
            if open {
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(search.matches) { m in
                        Button { pick(m) } label: { row(m) }.buttonStyle(.plain)
                        if m != search.matches.last { Hairline().padding(.leading, 14) }
                    }
                }
                .background(Theme.paperRaised)
                .overlay(Rectangle().strokeBorder(Theme.ruleStrong, lineWidth: 1))
            }
        }
        .onChange(of: text) { _, now in
            if focused, now != picked { search.search(now) }
        }
        .onChange(of: focused) { _, on in if !on { search.clear() } }
        .onChange(of: search.matches) { _, now in if !now.isEmpty { onOpen() } }
    }

    private func row(_ m: ProfileSearch.Match) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(m.name).font(.jost(.body, .medium)).foregroundStyle(Theme.ink)
            if !m.rest.isEmpty { Text(m.rest).font(.jost(.subheadline, .regular)).foregroundStyle(Theme.inkSoft) }
        }
        .multilineTextAlignment(.leading)
        .padding(.horizontal, 14).padding(.vertical, 6)
        .frame(maxWidth: .infinity, minHeight: 52, alignment: .leading)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    private func pick(_ m: ProfileSearch.Match) {
        picked = m.value
        text = m.value
        focused = false
        search.clear()
    }
}

// MARK: - A group

struct GroupView: View {
    let zone: String
    @Environment(AppStore.self) private var store
    @Environment(CityStore.self) private var cities
    @Environment(\.openPlace) private var openPlace
    @Environment(\.dismiss) private var dismiss
    @AppStorage("group.tab") private var tab = 0
    @State private var addingPlan = false
    @State private var addingCost = false
    @State private var invite: Invite?
    @State private var inviting = false
    @State private var problem: String?
    @State private var confirmLeave = false
    @State private var settling: Transfer?
    @State private var renaming = false
    @State private var newName = ""
    @State private var editingProfile = false

    private struct Invite: Identifiable {
        let url: URL
        let text: String
        var id: String { url.absoluteString }
    }

    var body: some View {
        let ctx = Ctx(store, cities)
        if let g = Groups.shared.group(zone) {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    header(g)
                    latest(g)
                    Picker("Show", selection: $tab) {
                        Text("Plans").tag(0)
                        Text("Costs").tag(1)
                        Text("Places").tag(2)
                        Text("People").tag(3)
                    }
                    .pickerStyle(.segmented)
                    .padding(.horizontal, 20)
                    .padding(.bottom, 12)
                    Hairline()
                    switch tab {
                    case 1: costs(ctx, g)
                    case 2: places(ctx, g)
                    case 3: people(g)
                    default: plans(ctx, g)
                    }
                }
                .padding(.bottom, 30)
            }
            .refreshable { await Groups.shared.sync() }
            .paperBackground()
            .navigationTitle(g.name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar(.visible, for: .navigationBar)
            // seen once it's been on screen a moment
            .task(id: g.unseen) {
                guard g.unseen > 0 else { return }
                try? await Task.sleep(nanoseconds: 3_000_000_000)
                if !Task.isCancelled { Groups.shared.markSeen(zone) }
            }
            .sheet(isPresented: $editingProfile) { ProfileEditor() }
            .sheet(isPresented: $addingPlan) { AddPlanSheet(day: ctx.clock.todayKey, group: zone).presentationDetents([.large]) }
            .sheet(isPresented: $addingCost) { GroupCostSheet(zone: zone) }
            .sheet(item: $invite) { ActivityView(items: [$0.text, $0.url]).presentationDetents([.medium, .large]) }
            .alert("Rename the group", isPresented: $renaming) {
                TextField("Name", text: $newName)
                Button("Save") {
                    let n = newName.trimmingCharacters(in: .whitespacesAndNewlines)
                    if !n.isEmpty { Groups.shared.rename(zone, to: n) }
                }
                Button("Cancel", role: .cancel) {}
            }
        } else {
            EmptyNote(title: "This group has ended.", detail: "It was deleted, or you left it.")
                .padding(20)
                .frame(maxHeight: .infinity, alignment: .top)
                .paperBackground()
        }
    }

    // MARK: what's new

    @ViewBuilder
    private func latest(_ g: GroupState) -> some View {
        let news = (g.news ?? []).prefix(3)
        if !news.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                Kicker("Latest")
                ForEach(news) { n in
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Circle().fill(n.seen ? Color.clear : Theme.accentFill).frame(width: 6, height: 6).accessibilityHidden(true)
                        Text(n.text).font(.subheadline).foregroundStyle(Theme.ink).fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 8)
                        Text(n.date, format: .relative(presentation: .named, unitsStyle: .narrow)).font(.caption).foregroundStyle(Theme.inkSoft)
                    }
                    .accessibilityElement(children: .combine)
                }
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 18)
        }
    }

    // MARK: header

    private func header(_ g: GroupState) -> some View {
        let n = g.members.count
        let waiting = g.pendingSave.count + g.pendingDelete.count
        return VStack(alignment: .leading, spacing: 12) {
            Kicker("Group · \(n) \(n == 1 ? "person" : "people")")
            Text(g.name).font(.serif(.title)).foregroundStyle(Theme.ink)
            HStack {
                AvatarStack(members: g.members, size: 34)
                Spacer()
                Menu {
                    Button { inviteFromContacts(g) } label: { Label("From Contacts", systemImage: "person.crop.circle.badge.plus") }
                    Button { inviteFriends(g) } label: { Label("Share the invite link", systemImage: "square.and.arrow.up") }
                } label: {
                    if inviting { ProgressView() } else { Label("Invite", systemImage: "person.badge.plus") }
                }
                .menuStyle(.button)
                .buttonStyle(InkButtonStyle(filled: n < 2))
                // The iCloud note just below says why.
                .disabled(inviting || Groups.shared.status == .noICloud)
                .accessibilityHint("Invite friends from Contacts, or share the invite link")
            }
            if let problem { Text(problem).font(.caption).foregroundStyle(Theme.rose).fixedSize(horizontal: false, vertical: true) }
            GroupStatusNote()
            if store.data.me?.isSet != true {
                Button { editingProfile = true } label: {
                    Label("Add your name so friends know it's you", systemImage: "person.crop.circle").font(.subheadline)
                }
                .buttonStyle(QuietButtonStyle())
            }
            if waiting > 0, Groups.shared.status != .syncing {
                Text("\(waiting) change\(waiting == 1 ? "" : "s") waiting to sync.").font(.caption).foregroundStyle(Theme.inkSoft)
            }
        }
        .padding(20)
    }

    private func inviteText(_ g: GroupState) -> String {
        "Join \(g.name) on Semester Wallet, to plan, split costs and pick places together:"
    }

    private func inviteFriends(_ g: GroupState) {
        problem = nil
        inviting = true
        Task {
            defer { inviting = false }
            do {
                let url = try await Groups.shared.inviteURL(zone)
                invite = Invite(url: url, text: inviteText(g))
            } catch {
                problem = (error as? LocalizedError)?.errorDescription ?? "Couldn't make the invite link. Check your connection and try again."
            }
        }
    }

    /// Pick friends in Apple's contact picker, then open a message to them with the invite link.
    private func inviteFromContacts(_ g: GroupState) {
        problem = nil
        if Groups.shared.status == .noICloud { return }
        let text = inviteText(g)
        let subject = "Join \(g.name)"
        ContactInviter.shared.pick { recipients in
            guard !recipients.isEmpty else { return }
            inviting = true
            Task {
                defer { inviting = false }
                do {
                    let url = try await Groups.shared.inviteURL(zone)
                    ContactInviter.shared.send(to: recipients, text: text, url: url, subject: subject) {
                        invite = Invite(url: url, text: text)
                    }
                } catch {
                    problem = (error as? LocalizedError)?.errorDescription ?? "Couldn't make the invite link. Check your connection and try again."
                }
            }
        }
    }

    // MARK: plans

    @ViewBuilder
    private func plans(_ ctx: Ctx, _ g: GroupState) -> some View {
        let today = ctx.clock.todayKey
        let upcoming = g.plans.filter { $0.day >= today }
        let days = Array(Set(upcoming.map(\.day))).sorted()
        VStack(alignment: .leading, spacing: 0) {
            if upcoming.isEmpty {
                EmptyNote(title: "Nothing planned together yet.", detail: "Add a dinner, a day out or a wander. Everyone in the group sees it in their Plan tab.")
            }
            ForEach(days, id: \.self) { day in
                Kicker(ctx.clock.dayTitle(day)).padding(.top, 16).padding(.bottom, 4)
                ForEach(upcoming.filter { $0.day == day }) { p in
                    planRow(ctx, g, p)
                    Hairline()
                }
            }
            Button { addingPlan = true } label: { Label("Add a plan", systemImage: "plus").frame(maxWidth: .infinity) }
                .buttonStyle(InkButtonStyle())
                .padding(.top, 16)
        }
        .padding(.horizontal, 20)
        .padding(.top, 6)
    }

    private func planRow(_ ctx: Ctx, _ g: GroupState, _ p: GroupPlan) -> some View {
        let place = p.placeId.flatMap { cities.places[$0] }
        let me = Groups.shared.me
        return HStack(alignment: .top, spacing: 10) {
            Text(hhmm(p.start))
                .font(.serif(.footnote).monospacedDigit())
                .foregroundStyle(Theme.inkSoft)
                .frame(width: 44, alignment: .leading)
                .padding(.top, 2)
            VStack(alignment: .leading, spacing: 2) {
                Text(p.wander ? "Wander · \(p.areaName ?? "somewhere new")" : p.title)
                    .font(.serif(.body, weight: .medium)).foregroundStyle(Theme.ink)
                Text(["Added by \(g.name(of: p.by, me: me))", p.wander ? nil : p.areaName].compactMap { $0 }.joined(separator: " · "))
                    .font(.footnote).foregroundStyle(Theme.inkSoft)
            }
            Spacer(minLength: 0)
            Menu {
                if let place { Button("Open place") { openPlace(place) } }
                Button("Remove from the group's plan", role: .destructive) { Groups.shared.removePlan(p.id, from: zone) }
            } label: {
                Image(systemName: "ellipsis").foregroundStyle(Theme.inkSoft).frame(width: 40, height: 40)
            }
            .accessibilityLabel("Options for \(p.title)")
        }
        .padding(.vertical, 8)
        .contentShape(Rectangle())
        .onTapGesture { if let place { openPlace(place) } }
    }

    // MARK: costs

    @ViewBuilder
    private func costs(_ ctx: Ctx, _ g: GroupState) -> some View {
        let me = Groups.shared.me
        let owed = g.settlements()
        VStack(alignment: .leading, spacing: 0) {
            SectionBlock(kicker: "Balances", title: owed.isEmpty ? "All square" : balanceTitle(g, me: me)) {
                if owed.isEmpty {
                    Text(g.costs.isEmpty ? "Add what someone paid for the group, and this works out who owes whom." : "Nobody owes anybody.")
                        .font(.subheadline).foregroundStyle(Theme.inkSoft)
                }
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(owed) { t in
                        HStack {
                            Text(line(t, g, me: me)).font(.subheadline).foregroundStyle(t.from == me || t.to == me ? Theme.ink : Theme.inkSoft)
                            Spacer()
                            if t.from == me || t.to == me {
                                Button(t.from == me ? "Settle up" : "Mark paid") { settling = t }
                                    .buttonStyle(QuietButtonStyle())
                                    .confirmationDialog(settleTitle(g), isPresented: Binding(get: { settling?.id == t.id }, set: { if !$0 { settling = nil } }), titleVisibility: .visible) {
                                        Button("Mark as paid") { settle(t) }
                                    } message: {
                                        Text("This records the payment in the group, so everyone's balance squares up.")
                                    }
                            }
                        }
                    }
                }
            }
            Hairline()
            VStack(alignment: .leading, spacing: 0) {
                ForEach(g.costs) { c in
                    costRow(g, c, me: me)
                    Hairline()
                }
                Button { addingCost = true } label: { Label("Add a cost", systemImage: "plus").frame(maxWidth: .infinity) }
                    .buttonStyle(InkButtonStyle())
                    .padding(.top, 16)
                Text("Costs are in \(ctx.currency), the city's currency. Each one can also go into your own budget.")
                    .font(.caption).foregroundStyle(Theme.inkSoft).padding(.top, 8)
            }
            .padding(.horizontal, 20)
        }
    }

    private func costRow(_ g: GroupState, _ c: GroupCost, me: String?) -> some View {
        let amount = MoneyFormat.string(c.amount, code: c.currency, exact: true)
        let detail: String = c.payment
            ? shortDate(c.date)
            : "Paid by \(g.name(of: c.paidBy, me: me)) · \(c.split.count == 1 ? "for \(g.name(of: c.split[0], me: me))" : "split \(c.split.count) ways") · \(shortDate(c.date))"
        return HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 2) {
                Text(c.payment ? "\(g.name(of: c.paidBy, me: me)) paid \(c.split.first == me ? "you" : g.name(of: c.split.first ?? "", me: me)) back" : c.title)
                    .font(.serif(.body, weight: .medium)).foregroundStyle(Theme.ink)
                Text(detail).font(.footnote).foregroundStyle(Theme.inkSoft)
            }
            Spacer()
            Text(amount).font(.system(.body).monospacedDigit()).foregroundStyle(c.payment ? Theme.inkSoft : Theme.ink)
            Menu {
                Button("Remove", role: .destructive) { Groups.shared.removeCost(c.id, from: zone) }
            } label: {
                Image(systemName: "ellipsis").foregroundStyle(Theme.inkSoft).frame(width: 36, height: 36)
            }
            .accessibilityLabel("Options for \(c.title)")
        }
        .padding(.vertical, 10)
    }

    private func shortDate(_ d: Date) -> String {
        d.formatted(.dateTime.day().month(.abbreviated))
    }

    private func balanceTitle(_ g: GroupState, me: String?) -> String {
        guard let (amount, currency) = g.myNet(me) else { return "You're square" }
        let text = MoneyFormat.string(abs(amount), code: currency, exact: true)
        return amount < 0 ? "You owe \(text)" : "You're owed \(text)"
    }

    private func line(_ t: Transfer, _ g: GroupState, me: String?) -> String {
        let amount = MoneyFormat.string(t.amount, code: t.currency, exact: true)
        if t.from == me { return "You owe \(g.name(of: t.to, me: me)) \(amount)" }
        if t.to == me { return "\(g.name(of: t.from, me: me)) owes you \(amount)" }
        return "\(g.name(of: t.from, me: me)) owes \(g.name(of: t.to, me: me)) \(amount)"
    }

    private func settleTitle(_ g: GroupState) -> String {
        guard let t = settling else { return "" }
        let me = Groups.shared.me
        let amount = MoneyFormat.string(t.amount, code: t.currency, exact: true)
        return t.from == me ? "Did you pay \(g.name(of: t.to, me: me)) \(amount)?" : "Did \(g.name(of: t.from, me: me)) pay you \(amount)?"
    }

    private func settle(_ t: Transfer) {
        guard let me = Groups.shared.me else { return }
        Groups.shared.addCost(GroupCost(title: "Paid back", amount: t.amount, currency: t.currency, paidBy: t.from, split: [t.to],
                                        date: Date(), by: me, payment: true), to: zone)
        settling = nil
    }

    // MARK: places

    @ViewBuilder
    private func places(_ ctx: Ctx, _ g: GroupState) -> some View {
        let list = g.places.sorted {
            let a = g.votes(for: $0.placeId).count, b = g.votes(for: $1.placeId).count
            if a != b { return a > b }
            return $0.added != $1.added ? $0.added < $1.added : $0.name < $1.name
        }
        VStack(alignment: .leading, spacing: 0) {
            if list.isEmpty {
                EmptyNote(title: "No places on the list yet.", detail: "On any place's page, tap Add to a group's list. Then everyone can vote on where to go.")
            } else {
                Text("Vote for the ones you'd go to. The most wanted come first.")
                    .font(.footnote).foregroundStyle(Theme.inkSoft).padding(.vertical, 12)
            }
            ForEach(list) { gp in
                HStack(spacing: 4) {
                    if let p = cities.places[gp.placeId] {
                        Button { openPlace(p) } label: { PlaceRow(place: p, ctx: ctx) }.buttonStyle(.plain)
                    } else {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(gp.name).font(.serif(.body, weight: .medium)).foregroundStyle(Theme.ink)
                            Text("In another city").font(.footnote).foregroundStyle(Theme.inkSoft)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.vertical, 12)
                    }
                    voteButton(g, gp)
                }
                .contextMenu {
                    Button("Remove from the list", role: .destructive) { Groups.shared.removePlace(gp.placeId, from: zone) }
                }
                Hairline()
            }
        }
        .padding(.horizontal, 20)
    }

    private func voteButton(_ g: GroupState, _ gp: GroupPlace) -> some View {
        let n = g.votes(for: gp.placeId).count
        let mine = Groups.shared.hasVoted(gp.placeId, in: zone)
        return Button { Groups.shared.vote(gp.placeId, in: zone, on: !mine) } label: {
            VStack(spacing: 2) {
                Image(systemName: mine ? "hand.thumbsup.fill" : "hand.thumbsup").font(.system(size: 16))
                Text("\(n)").font(.caption.monospacedDigit())
            }
            .foregroundStyle(mine ? Theme.accent : Theme.inkSoft)
            .frame(width: 44, height: 56)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(mine ? "Remove your vote for \(gp.name)" : "Vote for \(gp.name)")
        .accessibilityValue("\(n) vote\(n == 1 ? "" : "s")")
    }

    // MARK: people

    private func people(_ g: GroupState) -> some View {
        let me = Groups.shared.me
        let maker = g.maker(me: me)
        return VStack(alignment: .leading, spacing: 0) {
            ForEach(g.members) { m in
                HStack(spacing: 12) {
                    Avatar(name: m.name, photo: m.photo, size: 44)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(m.id == me ? "\(m.name) (you)" : m.name).font(.serif(.body, weight: .medium)).foregroundStyle(Theme.ink)
                        if !m.line.isEmpty { Text(m.line).font(.footnote).foregroundStyle(Theme.inkSoft) }
                    }
                    Spacer()
                    if m.id == maker { Badge(text: "Made it") }
                }
                .padding(.vertical, 10)
                Hairline()
            }
            if g.mine {
                Button { newName = g.name; renaming = true } label: { Label("Rename the group", systemImage: "pencil") }
                    .buttonStyle(QuietButtonStyle())
                    .padding(.top, 8)
            }
            Button(role: .destructive) { confirmLeave = true } label: {
                Label(g.mine ? "Delete the group" : "Leave the group", systemImage: g.mine ? "trash" : "rectangle.portrait.and.arrow.right")
            }
            .buttonStyle(QuietButtonStyle(tint: Theme.rose))
            .confirmationDialog(g.mine ? "Delete \(g.name) for everyone?" : "Leave \(g.name)?", isPresented: $confirmLeave, titleVisibility: .visible) {
                Button(g.mine ? "Delete the group" : "Leave the group", role: .destructive) { leave() }
            } message: {
                Text(g.mine ? "Its plans, costs and places go for everyone in it." : "You can come back with the invite link. Your name stays on the costs you were part of.")
            }
            Text("Anyone with the invite link can join, so send it only to friends.")
                .font(.caption).foregroundStyle(Theme.inkSoft).padding(.top, 4)
        }
        .padding(.horizontal, 20)
        .padding(.top, 6)
    }

    private func leave() {
        Task {
            do {
                try await Groups.shared.leave(zone)
                dismiss()
            } catch {
                problem = (error as? LocalizedError)?.errorDescription ?? "Couldn't reach iCloud. Try again when you're online."
            }
        }
    }
}

/// A group on its own, from Plan, Money or an invite link.
struct GroupSheet: View {
    let zone: String
    @Environment(\.dismiss) private var dismiss
    @State private var opened: PlaceRef?

    var body: some View {
        NavigationStack {
            GroupView(zone: zone)
                .toolbar {
                    ToolbarItem(placement: .topBarTrailing) { Button("Done") { dismiss() } }
                }
        }
        .task { await Groups.shared.watch() }
        .environment(\.openPlace, OpenPlaceAction { opened = PlaceRef(place: $0) })
        .sheet(item: $opened) { ref in
            PlaceDetailView(place: ref.place)
                .environment(\.openPlace, OpenPlaceAction { opened = PlaceRef(place: $0) })
                .presentationDragIndicator(.visible)
        }
    }
}

// MARK: - Adding a cost

struct GroupCostSheet: View {
    let zone: String
    @Environment(AppStore.self) private var store
    @Environment(CityStore.self) private var cities
    @Environment(\.dismiss) private var dismiss
    @State private var title = ""
    @State private var amountText = ""
    @State private var paidBy: String?
    @State private var split: Set<String> = []
    @State private var addToBudget = true
    @State private var category: SpendCategory = .eatingOut

    var body: some View {
        let ctx = Ctx(store, cities)
        let g = Groups.shared.group(zone)
        let members = g?.members ?? []
        let me = Groups.shared.me
        let amount = Self.parse(amountText)
        let each = split.isEmpty ? 0 : amount / Double(split.count)
        VStack(spacing: 0) {
            SheetHeader(kicker: g?.name ?? "Group", title: "Add a cost") { dismiss() }
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    TextField("What for? Dinner, tickets, a taxi…", text: $title)
                        .font(.serif(.title3)).padding(.vertical, 10).overlay(alignment: .bottom) { Hairline() }
                    HStack(alignment: .firstTextBaseline) {
                        TextField("0", text: $amountText)
                            .keyboardType(.decimalPad)
                            .font(.serif(.largeTitle, weight: .medium))
                        Text(ctx.currency).font(.headline).foregroundStyle(Theme.inkSoft)
                    }
                    .overlay(alignment: .bottom) { Hairline() }
                    Kicker("Paid by")
                    FlowLayout(spacing: 8) {
                        ForEach(members) { m in
                            Chip(title: m.id == me ? "You" : m.name, selected: (paidBy ?? me) == m.id) { paidBy = m.id }
                        }
                    }
                    Kicker("Split equally between")
                    FlowLayout(spacing: 8) {
                        ForEach(members) { m in
                            Chip(title: m.id == me ? "You" : m.name, selected: split.contains(m.id)) {
                                if split.contains(m.id) { split.remove(m.id) } else { split.insert(m.id) }
                            }
                        }
                    }
                    if amount > 0, !split.isEmpty {
                        Text("\(MoneyFormat.string(each, code: ctx.currency, exact: true)) each").font(.footnote).foregroundStyle(Theme.inkSoft)
                    }
                    if let me, split.contains(me) {
                        Toggle("Add my share to my budget", isOn: $addToBudget).font(.subheadline).tint(Theme.accent)
                        if addToBudget {
                            Picker("Category", selection: $category) {
                                ForEach(SpendCategory.allCases) { Text($0.title).tag($0) }
                            }
                            .pickerStyle(.menu)
                            .tint(Theme.ink)
                        }
                    }
                    Button { add(ctx, g: g, members: members, me: me, amount: amount, each: each) } label: { Text("Add to the group").frame(maxWidth: .infinity) }
                        .buttonStyle(InkButtonStyle())
                        .disabled(amount <= 0 || split.isEmpty || me == nil)
                }
                .padding(20)
            }
        }
        .paperBackground()
        .onAppear {
            if paidBy == nil { paidBy = me }
            if split.isEmpty { split = Set(members.map(\.id)) }
        }
    }

    static func parse(_ text: String) -> Double {
        Double(text.replacingOccurrences(of: ",", with: ".").trimmingCharacters(in: .whitespaces)) ?? 0
    }

    private func add(_ ctx: Ctx, g: GroupState?, members: [GroupMember], me: String?, amount: Double, each: Double) {
        guard let me, amount > 0, !split.isEmpty else { return }
        let what = title.trimmingCharacters(in: .whitespacesAndNewlines)
        let cost = GroupCost(title: what.isEmpty ? "Something for the group" : what, amount: (amount * 100).rounded() / 100, currency: ctx.currency,
                             paidBy: paidBy ?? me, split: members.map(\.id).filter { split.contains($0) }, date: Date(), by: me)
        Groups.shared.addCost(cost, to: zone)
        if addToBudget, split.contains(me) {
            store.addExpense(Expense(date: Date(), amount: (each * 100).rounded() / 100, category: category,
                                     note: [what.isEmpty ? nil : what, g?.name].compactMap { $0 }.joined(separator: " · ")))
        }
        dismiss()
    }
}

// MARK: - In Money: who owes who

struct GroupMoneyCard: View {
    @State private var open: GroupRef?

    var body: some View {
        let groups = Groups.shared
        let me = groups.me
        let rows: [(group: GroupState, t: Transfer)] = groups.sorted.flatMap { g in
            g.settlements().filter { $0.from == me || $0.to == me }.map { (group: g, t: $0) }
        }
        VStack(spacing: 0) {
            if !rows.isEmpty {
                SectionBlock(kicker: "Groups", title: "Who owes who") {
                    ForEach(rows.indices, id: \.self) { i in
                        let r = rows[i]
                        let amount = MoneyFormat.string(r.t.amount, code: r.t.currency, exact: true)
                        Button { open = GroupRef(zone: r.group.zone) } label: {
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(r.t.from == me ? "You owe \(r.group.name(of: r.t.to, me: me)) \(amount)" : "\(r.group.name(of: r.t.from, me: me)) owes you \(amount)")
                                        .font(.subheadline).foregroundStyle(Theme.ink)
                                    Text(r.group.name).font(.caption).foregroundStyle(Theme.inkSoft)
                                }
                                Spacer()
                                Image(systemName: "chevron.right").font(.caption).foregroundStyle(Theme.inkSoft)
                            }
                            .frame(minHeight: 44)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
                Hairline()
            }
        }
        .sheet(item: $open) { GroupSheet(zone: $0.zone) }
    }
}

// MARK: - Choosing a group to add something to

/// "Just me" or one of your groups, for a plan.
struct PlanTargetPicker: View {
    @Binding var target: String?

    var body: some View {
        let groups = Groups.shared.sorted
        if !groups.isEmpty {
            Menu {
                Button { target = nil } label: { Label("Just me", systemImage: target == nil ? "checkmark" : "person") }
                ForEach(groups) { g in
                    Button { target = g.zone } label: { Label(g.name, systemImage: target == g.zone ? "checkmark" : "person.2") }
                }
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: target == nil ? "person" : "person.2")
                    Text(target.flatMap { Groups.shared.group($0)?.name }.map { "With \($0)" } ?? "Just me")
                    Image(systemName: "chevron.up.chevron.down").font(.caption2)
                }
                .font(.subheadline.weight(.medium))
                .foregroundStyle(Theme.ink)
                .frame(minHeight: 44)
            }
            .accessibilityLabel("Who it's for")
        }
    }
}

// MARK: - Inviting from Contacts

/// Invites friends picked in Apple's contact picker. The picker runs outside the app, so it
/// needs no Contacts permission and the app only ever sees the people you pick. Their numbers
/// or emails go straight into a Messages (or Mail) draft that you send yourself; nothing is kept.
@MainActor
final class ContactInviter: NSObject, @preconcurrency CNContactPickerDelegate, @preconcurrency MFMessageComposeViewControllerDelegate, @preconcurrency MFMailComposeViewControllerDelegate {
    static let shared = ContactInviter()

    /// A phone number or an email address, the way Messages and Mail take them.
    struct Recipient: Hashable {
        let address: String
        let isEmail: Bool
    }

    private var picked: (([Recipient]) -> Void)?

    func pick(_ done: @escaping ([Recipient]) -> Void) {
        picked = done
        let picker = CNContactPickerViewController()
        picker.delegate = self
        picker.predicateForEnablingContact = NSPredicate(format: "phoneNumbers.@count > 0 OR emailAddresses.@count > 0")
        Self.present(picker)
    }

    func contactPicker(_ picker: CNContactPickerViewController, didSelect contacts: [CNContact]) {
        let recipients = contacts.compactMap(Self.recipient)
        let done = picked
        picked = nil
        done?(recipients)
    }

    func contactPickerDidCancel(_ picker: CNContactPickerViewController) {
        picked = nil
    }

    /// Opens a ready-to-send message. Messages takes numbers and emails alike (iMessage); Mail
    /// is the fallback when every pick has an email; otherwise `fallback` shows the share sheet.
    func send(to recipients: [Recipient], text: String, url: URL, subject: String, fallback: @escaping () -> Void) {
        let body = text + "\n" + url.absoluteString
        if MFMessageComposeViewController.canSendText() {
            let vc = MFMessageComposeViewController()
            vc.messageComposeDelegate = self
            vc.recipients = recipients.map(\.address)
            vc.body = body
            Self.present(vc)
        } else if MFMailComposeViewController.canSendMail(), recipients.allSatisfy(\.isEmail) {
            let vc = MFMailComposeViewController()
            vc.mailComposeDelegate = self
            vc.setToRecipients(recipients.map(\.address))
            vc.setSubject(subject)
            vc.setMessageBody(body, isHTML: false)
            Self.present(vc)
        } else {
            fallback()
        }
    }

    func messageComposeViewController(_ controller: MFMessageComposeViewController, didFinishWith result: MessageComposeResult) {
        controller.dismiss(animated: true)
    }

    func mailComposeController(_ controller: MFMailComposeViewController, didFinishWith result: MFMailComposeResult, error: Error?) {
        controller.dismiss(animated: true)
    }

    /// A contact's mobile number if it has one, then any number, then an email.
    private static func recipient(_ c: CNContact) -> Recipient? {
        let phones = c.isKeyAvailable(CNContactPhoneNumbersKey) ? c.phoneNumbers : []
        let mobile = phones.first { [CNLabelPhoneNumberMobile, CNLabelPhoneNumberiPhone].contains($0.label ?? "") } ?? phones.first
        if let number = mobile?.value.stringValue, !number.isEmpty { return Recipient(address: number, isEmail: false) }
        let emails = c.isKeyAvailable(CNContactEmailAddressesKey) ? c.emailAddresses : []
        if let email = emails.first?.value as String?, !email.isEmpty { return Recipient(address: email, isEmail: true) }
        return nil
    }

    /// Presents over whatever is on screen (the group page is itself in a sheet), waiting for
    /// the contact picker to finish closing first.
    private static func present(_ vc: UIViewController) {
        guard let top = topController() else { return }
        if let coordinator = top.transitionCoordinator {
            coordinator.animate(alongsideTransition: nil) { _ in topController()?.present(vc, animated: true) }
        } else {
            top.present(vc, animated: true)
        }
    }

    private static func topController() -> UIViewController? {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        let scene = scenes.first { $0.activationState == .foregroundActive } ?? scenes.first
        var vc = scene?.windows.first { $0.isKeyWindow }?.rootViewController
        while let next = vc?.presentedViewController, !next.isBeingDismissed { vc = next }
        return vc
    }
}
