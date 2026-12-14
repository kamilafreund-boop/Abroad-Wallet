import Foundation

/// Three-way merge of two versions of the semester, as JSON, against the version both last agreed on.
///
/// Works on the JSON rather than on AppData, so a field added to the app later merges without code here:
/// - objects merge key by key;
/// - lists of items with an "id" (or a "placeId") merge item by item, and lists of names or of small
///   records (mood check-ins) merge as sets: what either side added is kept, what either side removed goes;
/// - an item edited on one side and deleted on the other is kept, so nothing typed is lost;
/// - when both sides changed the same value, `preferLocal` decides (the more recent change).
enum JSONMerge {
    static func merge(base: Any?, local: Any, remote: Any, preferLocal: Bool) -> Any {
        if equal(local, remote) { return local }
        if let base {
            if equal(local, base) { return remote }
            if equal(remote, base) { return local }
        }
        switch (local, remote) {
        case let (l as [String: Any], r as [String: Any]):
            let b = base as? [String: Any]
            var out: [String: Any] = [:]
            for k in Set(l.keys).union(r.keys).union(b?.keys ?? [String: Any]().keys) {
                if let v = pick(base: b?[k], local: l[k], remote: r[k], preferLocal) { out[k] = v }
            }
            return out
        case let (l as [Any], r as [Any]):
            let b = base as? [Any] ?? []
            guard let key = identity(for: [l, r, b]) else { return preferLocal ? local : remote }
            let bi = index(b, key), li = index(l, key), ri = index(r, key)
            var out: [Any] = []
            var seen = Set<String>()
            // the stored copy's order first, then what only this phone has, in its order
            for x in r + l {
                guard let id = key(x), seen.insert(id).inserted else { continue }
                if let v = pick(base: bi[id], local: li[id], remote: ri[id], preferLocal) { out.append(v) }
            }
            return out
        default:
            return preferLocal ? local : remote
        }
    }

    /// One key or item: present on both sides, on one (added there, or deleted on the other), or on neither.
    private static func pick(base: Any?, local: Any?, remote: Any?, _ preferLocal: Bool) -> Any? {
        switch (local, remote) {
        case let (l?, r?):
            return merge(base: base, local: l, remote: r, preferLocal: preferLocal)
        case let (l?, nil):
            // gone from the stored copy: deleted there if this phone hadn't changed it since
            if let base, equal(base, l) { return nil }
            return l
        case let (nil, r?):
            if let base, equal(base, r) { return nil }
            return r
        default:
            return nil
        }
    }

    /// How to tell a list's items apart, or nil when the list is one value (numbers, or duplicates).
    private static func identity(for lists: [[Any]]) -> ((Any) -> String?)? {
        let all = lists.flatMap { $0 }
        let candidates: [(Any) -> String?]
        if all.allSatisfy({ $0 is String }) {
            candidates = [{ $0 as? String }]
        } else if all.allSatisfy({ $0 is [String: Any] }) {
            candidates = [
                { ($0 as? [String: Any])?["id"] as? String },
                { ($0 as? [String: Any])?["placeId"] as? String },
                { canonical($0) },
            ]
        } else {
            return nil
        }
        for key in candidates {
            let unique = lists.allSatisfy { list in
                let ids = list.compactMap(key)
                return ids.count == list.count && Set(ids).count == ids.count
            }
            if unique { return key }
        }
        return nil
    }

    private static func index(_ list: [Any], _ key: (Any) -> String?) -> [String: Any] {
        var out: [String: Any] = [:]
        for x in list { if let k = key(x) { out[k] = x } }
        return out
    }

    static func equal(_ a: Any, _ b: Any) -> Bool { (a as AnyObject).isEqual(b) }

    static func canonical(_ value: Any) -> String? {
        guard let data = try? JSONSerialization.data(withJSONObject: [value], options: [.sortedKeys]) else { return nil }
        return String(data: data, encoding: .utf8)
    }
}
