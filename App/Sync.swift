import Foundation
import SwiftUI
import UIKit
import CloudKit
import AuthenticationServices

// MARK: - Accounts and sync
//
// An account is Sign in with Apple or Sign in with Google (GoogleAuth); there is no server of ours. Signed in
// either way, the semester (AppData) and the journal photos sync through the person's own private iCloud
// database (ICloudStore), in a zone for that account, encrypted on the phone. Two phones that changed things apart are merged item by item against the version both last saw
// (JSONMerge), so neither loses anything. What a phone learned from location, and what it may ask iOS for, stays
// on that phone.

enum SyncProvider: String, Codable {
    case apple, google
    var label: String { self == .apple ? "Apple" : "Google" }
}

struct SyncAccount: Codable, Equatable {
    var provider: SyncProvider
    var id: String
    var name: String?
}

/// Why a sync stopped, in words a person can act on. Each store turns its own errors into these.
enum SyncError: Error {
    /// Another phone saved in between: fetch again and merge.
    case conflict
    case offline
    case problem(String)
    /// The account can't be used any more: stop syncing, and say why.
    case signedOut(String)
}

/// The semester as a store holds it.
struct RemoteSemester {
    var json: Data
    var changedAt: Date
    /// Changes whenever the stored semester does.
    var tag: String
}

@MainActor
@Observable
final class Sync {
    static let shared = Sync()

    enum Status: Equatable {
        case off, idle, syncing, offline
        case problem(String)
    }

    private(set) var status: Status = .off
    private(set) var account: SyncAccount? = Sync.savedAccount()
    private(set) var lastSync: Date? = UserDefaults.standard.object(forKey: Keys.last) as? Date
    /// Why syncing stopped by itself (the copy was deleted, another iCloud account), shown until the next sign-in.
    private(set) var notice: String?
    /// Signed in during onboarding, and there was no semester to bring back.
    private(set) var nothingToRestore = false

    var isSignedIn: Bool { account != nil }

    /// Kept on each phone: places noticed from location, and switches that ask iOS for a permission.
    private static let deviceOnly: [[String]] = [
        ["detectedVisits"], ["settings", "learnFromPlaces"], ["settings", "useCalendar"], ["settings", "reminders"],
    ]

    private enum Keys {
        static let account = "sync.account", last = "sync.last", tag = "sync.tag", owner = "sync.owner"
        static let photos = "sync.photos", changedAt = "sync.localChangedAt", appleNames = "sync.appleNames"
    }

    /// Only used inside a sync, never shown.
    private enum Stop: Error { case superseded }

    @ObservationIgnored private weak var store: AppStore?
    @ObservationIgnored private var running = false
    @ObservationIgnored private var again = false
    @ObservationIgnored private var applying = false
    /// Counts the person's own edits, so a sync never replaces one made while it was waiting on the network.
    @ObservationIgnored private var edits = 0
    @ObservationIgnored private var generation = 0
    @ObservationIgnored private var debounce: Task<Void, Never>?
    @ObservationIgnored private var _backend: ICloudStore?
    private var backend: ICloudStore? {
        guard let account else { return nil }
        if let b = _backend { return b }
        // only made once someone signs in; a Google account's semester has a zone of its own, so the two never mix
        let b = ICloudStore(zoneName: account.provider == .apple ? "Semester" : "Semester-google-" + account.id)
        _backend = b
        return b
    }
    private var defaults: UserDefaults { .standard }

    private static var baseURL: URL {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("SemesterWallet/Sync", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("base.json")
    }

    // MARK: lifecycle

    func connect(store: AppStore) async {
        let first = self.store == nil
        self.store = store
        store.onChange = { [weak self] in self?.localDidChange() }
        if first {
            NotificationCenter.default.addObserver(forName: .CKAccountChanged, object: nil, queue: .main) { [weak self] _ in
                Task { @MainActor in
                    guard let self, self.account != nil else { return }
                    self._backend = nil // checks which iCloud account this is again
                    await self.sync()
                }
            }
        }
        guard let account else { return }
        // someone can stop using their Apple Account with the app from iOS Settings
        if account.provider == .apple,
           let state = try? await ASAuthorizationAppleIDProvider().credentialState(forUserID: account.id),
           state == .revoked || state == .notFound {
            signOut()
            return
        }
        await sync()
    }

    func signedIn(_ credential: ASAuthorizationAppleIDCredential) async {
        // Apple shares the name only the first time someone signs in to the app, so this phone remembers it
        var names = defaults.dictionary(forKey: Keys.appleNames) as? [String: String] ?? [:]
        if let given = credential.fullName?.givenName, !given.isEmpty {
            names[credential.user] = given
            defaults.set(names, forKey: Keys.appleNames)
        }
        await begin(SyncAccount(provider: .apple, id: credential.user, name: names[credential.user]))
    }

    func signInWithGoogle(_ session: WebAuthenticationSession) async throws {
        let user = try await GoogleAuth.signIn(with: session)
        await begin(SyncAccount(provider: .google, id: user.id, name: user.givenName))
    }

    private func begin(_ new: SyncAccount) async {
        if let account, account.provider != new.provider || account.id != new.id { forget() }
        account = new
        defaults.set(try? JSONEncoder().encode(new), forKey: Keys.account)
        _backend = nil
        notice = nil
        nothingToRestore = false
        await sync()
    }

    /// Stops syncing on this phone. The semester stays here and in iCloud, and other phones keep syncing.
    func signOut(notice: String? = nil) {
        forget()
        self.notice = notice
    }

    private func forget() {
        generation += 1
        debounce?.cancel()
        account = nil
        _backend = nil
        lastSync = nil
        status = .off
        nothingToRestore = false
        for k in [Keys.account, Keys.last, Keys.tag, Keys.owner, Keys.photos] { defaults.removeObject(forKey: k) }
        try? FileManager.default.removeItem(at: Self.baseURL)
    }

    /// Deletes everything this account keeps in iCloud and signs out. Returns false if it couldn't.
    func deleteAccount() async -> Bool {
        guard let account, let backend else { return true }
        do {
            try await backend.deleteEverything()
        } catch SyncError.signedOut(let message) {
            signOut(notice: message)
            return false
        } catch {
            status = Self.status(for: error)
            return false
        }
        var names = defaults.dictionary(forKey: Keys.appleNames) as? [String: String] ?? [:]
        names[account.id] = nil
        defaults.set(names, forKey: Keys.appleNames)
        forget()
        notice = "Your account is deleted: the copy in iCloud is gone and this phone has stopped syncing. Your semester is still on this phone."
        return true
    }

    func localDidChange() {
        guard !applying else { return }
        edits += 1
        defaults.set(Date(), forKey: Keys.changedAt)
        guard isSignedIn else { return }
        debounce?.cancel()
        debounce = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 4_000_000_000)
            guard !Task.isCancelled else { return }
            await self?.sync()
        }
    }

    /// The app is going to the background: send what changed while iOS still lets it run.
    func syncBeforeSuspend() {
        guard isSignedIn else { return }
        debounce?.cancel()
        let task = UIApplication.shared.beginBackgroundTask(withName: "Sync semester")
        Task {
            await sync()
            if task != .invalid { UIApplication.shared.endBackgroundTask(task) }
        }
    }

    // MARK: syncing

    func sync() async {
        guard let backend, let store else { return }
        if running { again = true; return }
        running = true
        status = .syncing
        let gen = generation
        defer {
            running = false
            if again {
                again = false
                Task { await self.sync() }
            }
        }
        do {
            var attempt = 0
            while true {
                do {
                    try await syncOnce(backend, store, gen)
                    break
                } catch SyncError.conflict where attempt < 2 {
                    attempt += 1 // another phone saved in between, or the person edited: fetch and merge again
                }
            }
            guard gen == generation else { return }
            lastSync = Date()
            defaults.set(lastSync, forKey: Keys.last)
            status = .idle
        } catch Stop.superseded {
            return
        } catch SyncError.signedOut(let message) {
            if gen == generation { signOut(notice: message) }
        } catch {
            if gen == generation { status = Self.status(for: error) }
        }
    }

    private func syncOnce(_ backend: ICloudStore, _ store: AppStore, _ gen: Int) async throws {
        let editsAtStart = edits
        let owner = try await backend.prepare(knownOwner: defaults.string(forKey: Keys.owner))
        defaults.set(owner, forKey: Keys.owner)
        let localObj = try Self.syncedJSON(store.data)
        let localBytes = try Self.bytes(localObj)
        let baseBytes = try? Data(contentsOf: Self.baseURL)
        let baseObj = baseBytes.flatMap { try? JSONSerialization.jsonObject(with: $0) }
        let dirty = localBytes != baseBytes
        let localChanged = defaults.object(forKey: Keys.changedAt) as? Date ?? .distantPast

        guard let server = try await backend.fetch(syncedBefore: defaults.string(forKey: Keys.tag) != nil) else {
            // nothing stored yet: upload this phone's semester once there is one
            guard store.data.settings.onboarded else {
                nothingToRestore = true
                return
            }
            let tag = try await backend.push(localBytes, changedAt: localChanged, over: nil)
            try commit(base: localBytes, tag: tag, gen)
            try await syncPhotos(backend, store)
            return
        }

        if server.tag == defaults.string(forKey: Keys.tag), baseBytes != nil {
            // no other phone has saved since this one last synced
            if dirty && store.data.settings.onboarded {
                let tag = try await backend.push(localBytes, changedAt: localChanged, over: server.tag)
                try commit(base: localBytes, tag: tag, gen)
            }
            try await syncPhotos(backend, store)
            return
        }

        // another phone has saved since: bring its changes in
        let remoteObj = try Self.object(server.json)
        let remoteBytes = try Self.bytes(remoteObj)
        let result: [String: Any]
        if (baseBytes == nil && Self.isFresh(store.data)) || (baseBytes != nil && !dirty) {
            result = remoteObj // a new phone, or nothing changed here
        } else {
            let merged = JSONMerge.merge(base: baseObj, local: localObj, remote: remoteObj, preferLocal: localChanged > server.changedAt)
            result = merged as? [String: Any] ?? remoteObj
        }
        let resultBytes = try Self.bytes(result)
        let decoded = try Self.decode(result, keepingDeviceOnlyFrom: store.data) // checked before anything is written
        try await downloadPhotos(backend, for: decoded)
        guard gen == generation else { throw Stop.superseded }
        if resultBytes != localBytes {
            guard edits == editsAtStart else { throw SyncError.conflict } // merge again with what was just edited
            apply(decoded, to: store)
        }
        var tag = server.tag
        if resultBytes != remoteBytes {
            tag = try await backend.push(resultBytes, changedAt: max(localChanged, server.changedAt), over: server.tag)
        }
        try commit(base: resultBytes, tag: tag, gen)
        try await syncPhotos(backend, store)
    }

    private func commit(base: Data, tag: String, _ gen: Int) throws {
        guard gen == generation else { throw Stop.superseded }
        try base.write(to: Self.baseURL, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        defaults.set(tag, forKey: Keys.tag)
    }

    private func apply(_ data: AppData, to store: AppStore) {
        applying = true
        store.loadSampleWhenReady = false
        store.data = data
        applying = false
    }

    // MARK: photos

    private func syncPhotos(_ backend: ICloudStore, _ store: AppStore) async throws {
        let wanted = Set(store.data.journal.filter { !$0.sample }.compactMap(\.photo))
        var known = Set(defaults.stringArray(forKey: Keys.photos) ?? [])
        let upload = Array(wanted.subtracting(known))
        for start in stride(from: 0, to: upload.count, by: 6) {
            let batch = upload[start..<min(start + 6, upload.count)].compactMap { name in
                PhotoStore.rawData(name).map { (name: name, jpeg: $0) }
            }
            guard !batch.isEmpty else { continue }
            known.formUnion(try await backend.upload(photos: batch))
            defaults.set(Array(known), forKey: Keys.photos)
        }
        let gone = known.subtracting(wanted)
        if !gone.isEmpty { known.subtract(try await backend.delete(photos: gone)) }
        defaults.set(Array(known), forKey: Keys.photos)
    }

    private func downloadPhotos(_ backend: ICloudStore, for data: AppData) async throws {
        let missing = Set(data.journal.filter { !$0.sample }.compactMap(\.photo)).filter { PhotoStore.rawData($0) == nil }
        guard !missing.isEmpty else { return }
        var known = Set(defaults.stringArray(forKey: Keys.photos) ?? [])
        for (name, jpeg) in try await backend.download(photos: missing) {
            PhotoStore.writeRaw(jpeg, name: name)
            known.insert(name)
        }
        defaults.set(Array(known), forKey: Keys.photos)
    }

    // MARK: JSON

    private static func savedAccount() -> SyncAccount? {
        UserDefaults.standard.data(forKey: Keys.account).flatMap { try? JSONDecoder().decode(SyncAccount.self, from: $0) }
    }

    /// The semester as JSON, without what stays on this phone.
    private static func syncedJSON(_ data: AppData) throws -> [String: Any] {
        var obj = try fullJSON(data)
        for path in deviceOnly { set(&obj, path, nil) }
        return obj
    }

    private static func fullJSON(_ data: AppData) throws -> [String: Any] {
        try object(AppStore.encoder.encode(data))
    }

    private static func object(_ json: Data) throws -> [String: Any] {
        guard let obj = try JSONSerialization.jsonObject(with: json) as? [String: Any] else {
            throw SyncError.problem("The synced copy couldn't be read.")
        }
        return obj
    }

    private static func bytes(_ obj: [String: Any]) throws -> Data {
        try JSONSerialization.data(withJSONObject: obj, options: [.sortedKeys])
    }

    private static func decode(_ obj: [String: Any], keepingDeviceOnlyFrom current: AppData) throws -> AppData {
        var full = obj
        let here = try fullJSON(current)
        for path in deviceOnly { set(&full, path, get(here, path)) }
        return try AppStore.decoder.decode(AppData.self, from: JSONSerialization.data(withJSONObject: full))
    }

    private static func get(_ obj: [String: Any], _ path: [String]) -> Any? {
        guard let first = path.first else { return nil }
        if path.count == 1 { return obj[first] }
        guard let child = obj[first] as? [String: Any] else { return nil }
        return get(child, Array(path.dropFirst()))
    }

    private static func set(_ obj: inout [String: Any], _ path: [String], _ value: Any?) {
        guard let first = path.first else { return }
        if path.count == 1 { obj[first] = value; return }
        var child = obj[first] as? [String: Any] ?? [:]
        set(&child, Array(path.dropFirst()), value)
        obj[first] = child
    }

    /// Nothing of the person's own here yet (or only the sample semester): a new phone.
    private static func isFresh(_ d: AppData) -> Bool {
        !d.settings.onboarded || (d.expenses.allSatisfy(\.sample) && d.visits.allSatisfy(\.sample)
            && d.saved.allSatisfy(\.sample) && d.plan.allSatisfy(\.sample) && d.journal.allSatisfy(\.sample)
            && d.trips.isEmpty && d.events.isEmpty)
    }

    private static func status(for error: Error) -> Status {
        switch error {
        case SyncError.offline: return .offline
        case SyncError.problem(let message): return .problem(message)
        case SyncError.conflict: return .problem("Another phone is syncing at the same time. It'll try again.")
        case let e as URLError where [.notConnectedToInternet, .networkConnectionLost, .timedOut, .cannotFindHost,
                                      .cannotConnectToHost, .dnsLookupFailed, .dataNotAllowed,
                                      .internationalRoamingOff].contains(e.code):
            return .offline
        default: return .problem("Couldn't sync: \(error.localizedDescription)")
        }
    }
}

// MARK: - Sign-in buttons

/// Sign in with Apple, and Sign in with Google when this copy of the app has a Google client ID.
struct SignInButtons: View {
    var body: some View {
        VStack(spacing: 10) {
            AppleSignInButton()
            GoogleSignInButton()
        }
    }
}

struct AppleSignInButton: View {
    @Environment(\.colorScheme) private var scheme
    @State private var error: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            SignInWithAppleButton(.signIn) { request in
                request.requestedScopes = [.fullName]
            } onCompletion: { result in
                switch result {
                case .success(let auth):
                    error = nil
                    if let credential = auth.credential as? ASAuthorizationAppleIDCredential {
                        Task { await Sync.shared.signedIn(credential) }
                    }
                case .failure(let e):
                    switch (e as? ASAuthorizationError)?.code {
                    case .canceled: break
                    // what iOS reports when the phone has no Apple Account and the person closes its prompt
                    case .unknown: error = "Sign in to your Apple Account in the Settings app first, then try again."
                    default: error = "Couldn't sign in with Apple. Try again in a moment."
                    }
                }
            }
            .signInWithAppleButtonStyle(scheme == .dark ? .white : .black)
            .id(scheme) // the style is fixed when the button is made
            .frame(height: 48)
            if let error {
                Text(error).font(.caption).foregroundStyle(Theme.oxblood).fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

/// Google's standard button: its "G" and wording, white with a grey edge (dark: near-black), the size of Apple's.
struct GoogleSignInButton: View {
    @Environment(\.webAuthenticationSession) private var webAuth
    @Environment(\.colorScheme) private var scheme
    @State private var error: String?
    @State private var working = false

    var body: some View {
        if GoogleAuth.isConfigured {
            VStack(alignment: .leading, spacing: 6) {
                Button(action: signIn) {
                    HStack(spacing: 10) {
                        Image("GoogleG").resizable().scaledToFit().frame(width: 18, height: 18)
                        Text("Sign in with Google").font(.system(size: 19, weight: .medium))
                    }
                    .foregroundStyle(dark ? Color(red: 0.890, green: 0.890, blue: 0.890) : Color(red: 0.122, green: 0.122, blue: 0.122))
                    .frame(maxWidth: .infinity, minHeight: 48)
                    .background(RoundedRectangle(cornerRadius: 6).fill(dark ? Color(red: 0.075, green: 0.075, blue: 0.078) : .white))
                    .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(dark ? Color(red: 0.557, green: 0.569, blue: 0.561) : Color(red: 0.455, green: 0.467, blue: 0.459)))
                    .opacity(working ? 0.6 : 1)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(working)
                if let error {
                    Text(error).font(.caption).foregroundStyle(Theme.oxblood).fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    private var dark: Bool { scheme == .dark }

    private func signIn() {
        working = true
        error = nil
        Task {
            defer { working = false }
            do {
                try await Sync.shared.signInWithGoogle(webAuth)
            } catch GoogleAuth.Failure.cancelled {
                // closed the sheet
            } catch {
                self.error = (error as? LocalizedError)?.errorDescription ?? "Couldn't sign in with Google. Try again in a moment."
            }
        }
    }
}

// MARK: - Settings › Account

struct AccountRows: View {
    @State private var confirmSignOut = false
    @State private var confirmDelete = false
    private var sync: Sync { Sync.shared }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let account = sync.account {
                HStack(alignment: .top) {
                    Image(systemName: "person.crop.circle").frame(width: 24)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(account.name.map { "Signed in with \(account.provider.label) as \($0)" } ?? "Signed in with \(account.provider.label)")
                        TimelineView(.periodic(from: .now, by: 30)) { _ in
                            Text(statusLine)
                                .font(.caption).foregroundStyle(isProblem ? Theme.oxblood : Theme.inkSoft)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    Spacer()
                    if sync.status == .syncing { ProgressView() }
                }
                .font(.subheadline).foregroundStyle(Theme.ink).padding(.vertical, 10)
                Hairline()
                button("Sync now", icon: "arrow.triangle.2.circlepath") { Task { await sync.sync() } }
                Hairline()
                button("Sign out", icon: "rectangle.portrait.and.arrow.right") { confirmSignOut = true }
                Hairline()
                button("Delete account", icon: "person.crop.circle.badge.xmark", tint: Theme.oxblood) { confirmDelete = true }
            } else {
                if let notice = sync.notice {
                    Text(notice).font(.caption).foregroundStyle(Theme.ink).fixedSize(horizontal: false, vertical: true).padding(.top, 8)
                }
                Text(GoogleAuth.isConfigured
                     ? "Sign in with Apple or Google to keep your semester across your phones. Either way it syncs through your own iCloud, encrypted on the phone so only your devices can read it, so use phones signed in to the same iCloud. Nothing comes to us."
                     : "Sign in to keep your semester across your phones. It syncs through your own iCloud, encrypted on the phone so only your devices can read it. No password, and nothing comes to us.")
                    .font(.caption).foregroundStyle(Theme.inkSoft).fixedSize(horizontal: false, vertical: true).padding(.vertical, 8)
                SignInButtons().padding(.bottom, 12)
            }
        }
        .confirmationDialog("Sign out?", isPresented: $confirmSignOut, titleVisibility: .visible) {
            Button("Sign out") { sync.signOut() }
        } message: {
            Text("Your semester stays on this phone and in iCloud. Sign in again any time to pick up syncing.")
        }
        .confirmationDialog("Delete your account?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Delete account", role: .destructive) { Task { _ = await sync.deleteAccount() } }
        } message: {
            Text(sync.account?.provider == .google
                 ? "This deletes the copy of your semester in iCloud and signs you out. What's on this phone stays. Sign out on your other phones too, or they'll keep their own copies. To take Semester Wallet off your Google Account as well, go to myaccount.google.com/connections."
                 : "This deletes the copy of your semester in iCloud and signs you out. What's on this phone stays. Sign out on your other phones too, or they'll keep their own copies. To remove the app from your Apple Account as well, tap your name in the Settings app, then Sign-In & Security › Sign in with Apple.")
        }
    }

    private var isProblem: Bool {
        if case .problem = sync.status { return true }
        return false
    }

    private var statusLine: String {
        switch sync.status {
        case .syncing: return "Syncing…"
        case .offline: return "Offline. It'll sync when you're back online."
        case .problem(let message): return message
        case .idle, .off:
            guard let last = sync.lastSync else { return "Not synced yet." }
            if Date().timeIntervalSince(last) < 60 { return "Synced with iCloud just now." }
            return "Synced with iCloud \(RelativeDateTimeFormatter().localizedString(for: last, relativeTo: Date()))."
        }
    }

    private func button(_ title: String, icon: String, tint: Color = Theme.ink, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack { Image(systemName: icon).frame(width: 24); Text(title); Spacer() }
                .font(.subheadline).foregroundStyle(tint).frame(minHeight: 48).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
