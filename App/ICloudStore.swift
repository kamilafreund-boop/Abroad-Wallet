import Foundation
import UIKit
import CloudKit

/// A signed-in semester, whichever way the person signed in: one record in their private iCloud database, in
/// fields CloudKit encrypts on the phone with keys from their iCloud Keychain, so only their own devices can read
/// them. Each journal photo is a record of its own. Each account has a zone of its own, so deleting the account is
/// deleting the zone.
@MainActor
final class ICloudStore {
    static let containerID = "iCloud.app.semesterwallet"
    private let zone: CKRecordZone.ID
    private var semesterID: CKRecord.ID { CKRecord.ID(recordName: "semester", zoneID: zone) }
    private static let deleted = "The copy in iCloud was deleted, so this phone stopped syncing. Your semester is still here; sign in again to upload it."

    private let container = CKContainer(identifier: ICloudStore.containerID)

    init(zoneName: String) {
        zone = CKRecordZone.ID(zoneName: zoneName, ownerName: CKCurrentUserDefaultName)
    }
    private var db: CKDatabase { container.privateCloudDatabase }
    /// The iCloud account, checked once for each time this store is made.
    private var owner: String?
    /// The stored record as last fetched or saved, so a save only lands if nobody saved since.
    private var record: CKRecord?

    func prepare(knownOwner: String?) async throws -> String {
        switch try await ck({ try await self.container.accountStatus() }) {
        case .available: break
        case .noAccount: throw SyncError.problem("Sign in to iCloud in the Settings app to sync.")
        case .restricted: throw SyncError.problem("iCloud is restricted on this phone, so it can't sync.")
        default: throw SyncError.problem("iCloud isn't available right now. It'll try again.")
        }
        if let owner { return owner }
        let id = try await ck { try await self.container.userRecordID().recordName }
        if let knownOwner, knownOwner != id {
            throw SyncError.signedOut("This phone is now signed in to a different iCloud account, so it stopped syncing. Sign in again to sync with that account.")
        }
        owner = id
        return id
    }

    func fetch(syncedBefore: Bool) async throws -> RemoteSemester? {
        let rec: CKRecord
        do {
            rec = try await db.record(for: semesterID)
        } catch let e as CKError where e.code == .unknownItem {
            record = nil
            return nil
        } catch let e as CKError where e.code == .zoneNotFound || e.code == .userDeletedZone {
            // deleted from another phone or from iOS Settings: don't quietly upload it all again
            if e.code == .userDeletedZone || syncedBefore { throw SyncError.signedOut(Self.deleted) }
            _ = try await ck { try await self.db.save(CKRecordZone(zoneID: zone)) }
            record = nil
            return nil
        } catch let e as CKError {
            throw Self.map(e)
        }
        record = rec
        guard let packed = rec.encryptedValues["data"] as? Data,
              let json = try? (packed as NSData).decompressed(using: .lzfse) as Data else {
            throw SyncError.problem("The copy in iCloud couldn't be read.")
        }
        return RemoteSemester(json: json, changedAt: rec.encryptedValues["changedAt"] as? Date ?? .distantPast,
                              tag: rec.recordChangeTag ?? "")
    }

    /// Saves over the copy with `tag` (nil: there is none yet), only if nobody saved since, and returns the new tag.
    func push(_ json: Data, changedAt: Date, over tag: String?) async throws -> String {
        let rec: CKRecord
        if let tag {
            guard let known = record, known.recordChangeTag == tag else { throw SyncError.conflict }
            rec = known
        } else {
            rec = CKRecord(recordType: "Semester", recordID: semesterID)
        }
        rec.encryptedValues["data"] = try (json as NSData).compressed(using: .lzfse) as Data
        rec.encryptedValues["changedAt"] = changedAt
        rec["format"] = "json-lzfse-1"
        let saved: CKRecord = try await ck {
            let (results, _) = try await self.db.modifyRecords(saving: [rec], deleting: [], savePolicy: .ifServerRecordUnchanged)
            guard let result = results[rec.recordID] else { throw SyncError.problem("Couldn't save to iCloud.") }
            return try result.get()
        }
        record = saved
        return saved.recordChangeTag ?? ""
    }

    /// The photo functions each return the names they dealt with.
    func upload(photos: [(name: String, jpeg: Data)]) async throws -> Set<String> {
        let records = photos.map { photo -> CKRecord in
            let r = CKRecord(recordType: "Photo", recordID: CKRecord.ID(recordName: photo.name, zoneID: zone))
            r.encryptedValues["jpeg"] = Self.fitted(photo.jpeg)
            return r
        }
        let (saved, _) = try await ck {
            try await self.db.modifyRecords(saving: records, deleting: [], savePolicy: .allKeys, atomically: false)
        }
        return Set(saved.compactMap { id, result in
            if case .success = result { return id.recordName }
            return nil
        })
    }

    func delete(photos: Set<String>) async throws -> Set<String> {
        let ids = photos.map { CKRecord.ID(recordName: $0, zoneID: zone) }
        let (_, deleted) = try await ck {
            try await self.db.modifyRecords(saving: [], deleting: ids, savePolicy: .allKeys, atomically: false)
        }
        return Set(deleted.compactMap { id, result in
            switch result {
            case .success: return id.recordName
            case .failure(let e): return (e as? CKError)?.code == .unknownItem ? id.recordName : nil
            }
        })
    }

    func download(photos: Set<String>) async throws -> [String: Data] {
        let results = try await ck { try await self.db.records(for: photos.map { CKRecord.ID(recordName: $0, zoneID: zone) }) }
        var out: [String: Data] = [:]
        for (id, result) in results {
            if case .success(let r) = result, let jpeg = r.encryptedValues["jpeg"] as? Data { out[id.recordName] = jpeg }
        }
        return out
    }

    func deleteEverything() async throws {
        do {
            _ = try await db.deleteRecordZone(withID: zone)
        } catch let e as CKError where e.code == .zoneNotFound || e.code == .userDeletedZone {
            // already gone
        } catch let e as CKError {
            throw Self.map(e)
        }
        record = nil
    }

    // MARK: helpers

    /// Runs a CloudKit call, turning its errors into ones a person can act on.
    private func ck<T>(_ body: () async throws -> T) async throws -> T {
        do {
            return try await body()
        } catch let e as CKError {
            throw Self.map(e)
        }
    }

    private static func map(_ e: CKError) -> Error {
        switch e.code {
        case .serverRecordChanged: return SyncError.conflict
        case .networkUnavailable, .networkFailure, .serviceUnavailable, .requestRateLimited, .zoneBusy: return SyncError.offline
        case .notAuthenticated: return SyncError.problem("Sign in to iCloud in the Settings app to sync.")
        case .quotaExceeded: return SyncError.problem("Your iCloud storage is full, so syncing is paused.")
        case .badContainer, .missingEntitlement, .permissionFailure: return SyncError.problem("iCloud sync isn't set up in this copy of the app.")
        case .userDeletedZone: return SyncError.signedOut(deleted)
        default: return e
        }
    }

    /// A record holds at most 1 MB: a photo bigger than that is sent smaller (the phone keeps its own copy).
    private static func fitted(_ jpeg: Data) -> Data {
        guard jpeg.count > 900_000, let image = UIImage(data: jpeg) else { return jpeg }
        for (side, quality) in [(1600.0, 0.6), (1200.0, 0.6), (1000.0, 0.5)] {
            let scale = min(1, side / max(image.size.width, image.size.height))
            let size = CGSize(width: (image.size.width * scale).rounded(), height: (image.size.height * scale).rounded())
            let format = UIGraphicsImageRendererFormat()
            format.scale = 1
            let resized = UIGraphicsImageRenderer(size: size, format: format).image { _ in image.draw(in: CGRect(origin: .zero, size: size)) }
            if let d = resized.jpegData(compressionQuality: quality), d.count <= 900_000 { return d }
        }
        return jpeg
    }
}
