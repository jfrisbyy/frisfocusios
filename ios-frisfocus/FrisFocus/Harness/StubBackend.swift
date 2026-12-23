//
//  StubBackend.swift
//  FrisFocus
//
//  DEBUG ONLY. A deterministic, in-process stand-in for every server the
//  app talks to: Supabase PostgREST (tables + RPCs), Storage, Edge
//  Functions, and Rork Auth. Installed by `TestHarness` for UI tests and
//  unit tests, so no test ever reaches a real network.
//
//  PostgREST is modelled as in-memory JSON tables with the subset of the
//  query language the app actually uses: eq/neq/gt/gte/lt/lte/like/ilike/
//  in/is/cs, `not.`, nested or()/and(), order, limit/offset, single
//  object responses, inserts, upserts (on_conflict), updates and deletes.
//  It applies no row-level security: database rules are proven by the SQL
//  tests in backend/tests/sql, not here.
//

#if DEBUG
import Foundation

/// One request the app made, for tests to inspect.
struct StubRequestRecord: Sendable {
    let method: String
    let host: String
    let path: String
    let query: [String: String]
    let body: Data?
    let headers: [String: String]

    var bodyJSON: Any? { body.flatMap { try? JSONSerialization.jsonObject(with: $0) } }
}

/// A canned reply.
struct StubResponse: Sendable {
    var status: Int
    var body: Data
    var headers: [String: String] = ["Content-Type": "application/json"]

    static func json(_ object: Any, status: Int = 200) -> StubResponse {
        let data = (try? JSONSerialization.data(withJSONObject: object, options: [.fragmentsAllowed])) ?? Data("null".utf8)
        return StubResponse(status: status, body: data)
    }

    static func empty(_ status: Int = 204) -> StubResponse {
        StubResponse(status: status, body: Data())
    }

    static func error(_ message: String, status: Int = 400, code: String = "STUB") -> StubResponse {
        .json(["message": message, "code": code, "details": NSNull(), "hint": NSNull()], status: status)
    }
}

/// The fake servers' state. Thread-safe; every access goes through `lock`.
final class StubBackend: @unchecked Sendable {
    static let shared = StubBackend()

    static let supabaseHost = "supabase.stub.frisfocus.test"
    static let authHost = "auth.stub.frisfocus.test"
    static var supabaseURL: String { "https://\(supabaseHost)" }
    static var authURL: String { "https://\(authHost)" }

    typealias JSONRow = [String: Any]
    /// (args, caller user id, backend) -> reply
    typealias RPCHandler = (_ args: [String: Any], _ userId: String?, _ backend: StubBackend) -> StubResponse
    typealias FunctionHandler = (_ body: Any?, _ userId: String?, _ backend: StubBackend) -> StubResponse
    typealias RouteHandler = (_ request: StubRequestRecord, _ backend: StubBackend) -> StubResponse?

    private let lock = NSRecursiveLock()
    private var tables: [String: [JSONRow]] = [:]
    private var blobs: [String: Data] = [:]
    private var rpcs: [String: RPCHandler] = [:]
    private var functions: [String: FunctionHandler] = [:]
    private var routes: [RouteHandler] = []
    /// Row-level read rules a scenario opts into (the stub has no RLS):
    /// a GET on `table` only returns rows the rule allows for the caller.
    private var readPolicies: [String: (JSONRow, String?) -> Bool] = [:]
    private var log: [StubRequestRecord] = []
    /// Tables/functions forced to fail, for error-state tests.
    private var failing: Set<String> = []
    /// Seconds to hold a reply, keyed by table / rpc / function name (or "*").
    private var delays: [String: TimeInterval] = [:]
    /// When true, every request fails as if the phone were offline.
    private var offline = false
    /// Where the state persists between launches of one UI test.
    var persistenceURL: URL?

    // MARK: - Seeding and inspection

    func reset() {
        lock.withLock {
            tables = [:]; blobs = [:]; log = []; failing = []; offline = false
            rpcs = [:]; functions = [:]; routes = []; delays = [:]; readPolicies = [:]
        }
        persist()
    }

    func rows(_ table: String) -> [JSONRow] { lock.withLock { tables[table] ?? [] } }

    func insert(_ table: String, _ newRows: [JSONRow]) {
        lock.withLock {
            var t = tables[table] ?? []
            for r in newRows { t.append(withDefaults(r)) }
            tables[table] = t
        }
        persist()
    }

    func setRows(_ table: String, _ newRows: [JSONRow]) {
        lock.withLock { tables[table] = newRows.map(withDefaults) }
        persist()
    }

    func putBlob(_ bucket: String, _ path: String, _ data: Data) {
        lock.withLock { blobs["\(bucket)/\(path)"] = data }
    }

    func blob(_ bucket: String, _ path: String) -> Data? { lock.withLock { blobs["\(bucket)/\(path)"] } }
    func blobPaths(_ bucket: String) -> [String] {
        lock.withLock { blobs.keys.filter { $0.hasPrefix("\(bucket)/") }.map { String($0.dropFirst(bucket.count + 1)) }.sorted() }
    }

    func onRPC(_ name: String, _ handler: @escaping RPCHandler) { lock.withLock { rpcs[name] = handler } }
    func onFunction(_ name: String, _ handler: @escaping FunctionHandler) { lock.withLock { functions[name] = handler } }
    /// A catch-all route checked before the built-in servers (for auth
    /// endpoints and odd cases). The most recently added route is asked
    /// first, so a test can override a scenario's default.
    func onRoute(_ handler: @escaping RouteHandler) { lock.withLock { routes.insert(handler, at: 0) } }
    /// Mirror one table's SELECT policy: `allow(row, callerId)`.
    func readPolicy(_ table: String, _ allow: @escaping (JSONRow, String?) -> Bool) { lock.withLock { readPolicies[table] = allow } }

    /// Make every request touching `name` (a table, rpc or function) fail with a 500.
    func fail(_ name: String) { lock.withLock { _ = failing.insert(name) } }
    func unfail(_ name: String) { lock.withLock { _ = failing.remove(name) } }
    /// Posted (with `["offline": Bool]`) whenever the offline switch moves,
    /// so the connectivity indicator follows the stub like it would a radio.
    static let offlineDidChange = Notification.Name("StubBackend.offlineDidChange")
    func setOffline(_ value: Bool) {
        let changed = lock.withLock { () -> Bool in
            defer { offline = value }
            return offline != value
        }
        if changed {
            NotificationCenter.default.post(name: Self.offlineDidChange, object: nil, userInfo: ["offline": value])
        }
    }
    /// Hold replies for `name` (table, rpc or function; "*" for all) so
    /// in-between states like "Checking…" are observable. Storage
    /// uploads into a bucket are named `"storage:<bucket>"`.
    func delay(_ name: String, seconds: TimeInterval) { lock.withLock { delays[name] = seconds } }

    func delay(for request: URLRequest) -> TimeInterval {
        guard let path = request.url?.path else { return 0 }
        let parts = path.split(separator: "/").map(String.init)
        let name = parts.last ?? ""
        // A Storage object path ends in a file name, so its bucket
        // ("/storage/v1/object/<bucket>/…") can be delayed by name too.
        let bucket = path.hasPrefix("/storage/v1/object/") && parts.count > 4 ? parts[3] : nil
        return lock.withLock { delays[name] ?? bucket.flatMap { delays["storage:\($0)"] } ?? delays["*"] ?? 0 }
    }
    var isOffline: Bool { lock.withLock { offline } }

    var requests: [StubRequestRecord] { lock.withLock { log } }
    func clearRequests() { lock.withLock { log = [] } }

    // MARK: - Persistence (survives a relaunch inside one UI test)

    private struct Snapshot: Codable {
        var tables: Data
        var blobs: [String: Data]
    }

    func persist() {
        guard let url = persistenceURL else { return }
        let snap: Snapshot? = lock.withLock {
            guard let t = try? JSONSerialization.data(withJSONObject: tables) else { return nil }
            return Snapshot(tables: t, blobs: blobs)
        }
        guard let snap, let data = try? JSONEncoder().encode(snap) else { return }
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? data.write(to: url, options: .atomic)
    }

    /// Returns true when a saved state was found and loaded.
    @discardableResult
    func restore() -> Bool {
        guard let url = persistenceURL, let data = try? Data(contentsOf: url),
              let snap = try? JSONDecoder().decode(Snapshot.self, from: data),
              let t = try? JSONSerialization.jsonObject(with: snap.tables) as? [String: [JSONRow]] else { return false }
        lock.withLock { tables = t; blobs = snap.blobs }
        return true
    }

    // MARK: - Request handling

    func handle(_ request: URLRequest) -> StubResponse {
        guard let url = request.url, let comps = URLComponents(url: url, resolvingAgainstBaseURL: false) else {
            return .error("bad url", status: 400)
        }
        var query: [String: String] = [:]
        var orderedQuery: [(String, String)] = []
        for item in comps.queryItems ?? [] {
            query[item.name] = item.value ?? ""
            orderedQuery.append((item.name, item.value ?? ""))
        }
        let record = StubRequestRecord(
            method: request.httpMethod ?? "GET",
            host: comps.host ?? "",
            path: comps.path,
            query: query,
            body: request.httpBody ?? request.httpBodyStream.flatMap(Self.readStream),
            headers: request.allHTTPHeaderFields ?? [:]
        )
        let (handlers, isOffline) = lock.withLock { () -> ([RouteHandler], Bool) in
            log.append(record)
            return (routes, offline)
        }
        if isOffline { return StubResponse(status: -1, body: Data()) }
        for h in handlers { if let r = h(record, self) { return r } }

        let userId = Self.userId(fromAuthorization: record.headers["Authorization"] ?? record.headers["authorization"])
        let path = record.path
        if path.hasPrefix("/rest/v1/rpc/") {
            let name = String(path.dropFirst("/rest/v1/rpc/".count))
            if isFailing(name) { return .error("stubbed failure", status: 500) }
            let args = (record.bodyJSON as? [String: Any]) ?? [:]
            guard let handler = lock.withLock({ rpcs[name] }) else { return .json([]) }
            return handler(args, userId, self)
        }
        if path.hasPrefix("/rest/v1/") {
            let table = String(path.dropFirst("/rest/v1/".count))
            if isFailing(table) { return .error("stubbed failure", status: 500) }
            return handleTable(table, record: record, ordered: orderedQuery)
        }
        if path.hasPrefix("/functions/v1/") {
            let name = String(path.dropFirst("/functions/v1/".count))
            if isFailing(name) { return .error("stubbed failure", status: 500) }
            guard let handler = lock.withLock({ functions[name] }) else { return .json([:]) }
            return handler(record.bodyJSON, userId, self)
        }
        if path.hasPrefix("/storage/v1/") {
            return handleStorage(record)
        }
        return .error("no stub for \(record.method) \(record.host)\(path)", status: 404)
    }

    private func isFailing(_ name: String) -> Bool { lock.withLock { failing.contains(name) } }

    private static func readStream(_ stream: InputStream) -> Data {
        stream.open(); defer { stream.close() }
        var data = Data()
        var buf = [UInt8](repeating: 0, count: 16 * 1024)
        while stream.hasBytesAvailable {
            let n = stream.read(&buf, maxLength: buf.count)
            if n <= 0 { break }
            data.append(buf, count: n)
        }
        return data
    }

    /// The `sub` of a bearer JWT, without verifying it (the stub trusts it).
    static func userId(fromAuthorization header: String?) -> String? {
        guard let header, header.hasPrefix("Bearer ") else { return nil }
        let parts = header.dropFirst(7).split(separator: ".")
        guard parts.count == 3 else { return nil }
        var b64 = String(parts[1]).replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
        while b64.count % 4 != 0 { b64.append("=") }
        guard let data = Data(base64Encoded: b64),
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }
        return obj["sub"] as? String
    }

    // MARK: PostgREST

    private func withDefaults(_ row: JSONRow) -> JSONRow {
        var r = row
        if r["id"] == nil { r["id"] = UUID().uuidString.lowercased() }
        if r["created_at"] == nil { r["created_at"] = Self.iso(Date()) }
        return r
    }

    static func iso(_ date: Date) -> String {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f.string(from: date)
    }

    private static let reserved: Set<String> = ["select", "order", "limit", "offset", "on_conflict", "columns"]

    private func handleTable(_ table: String, record: StubRequestRecord, ordered: [(String, String)]) -> StubResponse {
        let prefer = (record.headers["Prefer"] ?? record.headers["prefer"] ?? "").lowercased()
        let accept = (record.headers["Accept"] ?? record.headers["accept"] ?? "").lowercased()
        let wantsObject = accept.contains("vnd.pgrst.object")
        let returnRows = prefer.contains("return=representation")
        let filters = ordered.filter { !Self.reserved.contains($0.0) }

        func matches(_ row: JSONRow) -> Bool {
            filters.allSatisfy { key, value in
                if key == "or" { return Self.evalLogic(value, row: row, isOr: true) }
                if key == "and" { return Self.evalLogic(value, row: row, isOr: false) }
                return Self.evalFilter(column: key, expr: value, row: row)
            }
        }

        func reply(_ rows: [JSONRow], status: Int) -> StubResponse {
            if wantsObject {
                guard rows.count == 1 else {
                    return .error("JSON object requested, multiple (or no) rows returned", status: 406, code: "PGRST116")
                }
                return .json(rows[0], status: status)
            }
            var resp = StubResponse.json(rows, status: status)
            resp.headers["Content-Range"] = rows.isEmpty ? "*/0" : "0-\(rows.count - 1)/\(rows.count)"
            return resp
        }

        switch record.method {
        case "GET", "HEAD":
            let caller = Self.userId(fromAuthorization: record.headers["Authorization"] ?? record.headers["authorization"])
            var result = lock.withLock { () -> [JSONRow] in
                let policy = readPolicies[table]
                return (tables[table] ?? []).filter { matches($0) && (policy?($0, caller) ?? true) }
            }
            let total = result.count
            if let order = record.query["order"] { result = Self.sort(result, by: order) }
            let offset = Int(record.query["offset"] ?? "") ?? 0
            if offset > 0 { result = Array(result.dropFirst(offset)) }
            if let limit = Int(record.query["limit"] ?? "") { result = Array(result.prefix(limit)) }
            var resp = reply(result, status: 200)
            if prefer.contains("count=") {
                resp.headers["Content-Range"] = result.isEmpty ? "*/\(total)" : "\(offset)-\(offset + result.count - 1)/\(total)"
            }
            if record.method == "HEAD" { resp.body = Data() }
            return resp

        case "POST":
            let body = record.bodyJSON
            let incoming: [JSONRow] = (body as? [JSONRow]) ?? ((body as? JSONRow).map { [$0] } ?? [])
            let upsert = prefer.contains("resolution=merge-duplicates") || prefer.contains("resolution=ignore-duplicates")
            let ignore = prefer.contains("resolution=ignore-duplicates")
            let conflictCols = (record.query["on_conflict"] ?? "id").split(separator: ",").map(String.init)
            var written: [JSONRow] = []
            var conflict: String?
            lock.withLock {
                var t = tables[table] ?? []
                for raw in incoming {
                    let row = withDefaults(raw)
                    let keyCols = conflictCols.filter { raw[$0] != nil }
                    let idx = keyCols.isEmpty ? nil : t.firstIndex { existing in
                        keyCols.allSatisfy { Self.norm(Self.str(existing[$0])) == Self.norm(Self.str(row[$0])) }
                    }
                    if let idx {
                        if !upsert { conflict = "duplicate key value violates unique constraint"; break }
                        if ignore { continue }
                        var merged = t[idx]
                        for (k, v) in raw { merged[k] = v }
                        t[idx] = merged
                        written.append(merged)
                    } else {
                        t.append(row)
                        written.append(row)
                    }
                }
                if conflict == nil { tables[table] = t }
            }
            if let conflict { return .error(conflict, status: 409, code: "23505") }
            persist()
            return returnRows ? reply(written, status: 201) : .empty(201)

        case "PATCH":
            let patch = (record.bodyJSON as? JSONRow) ?? [:]
            var updated: [JSONRow] = []
            lock.withLock {
                var t = tables[table] ?? []
                for i in t.indices where matches(t[i]) {
                    for (k, v) in patch { t[i][k] = v }
                    updated.append(t[i])
                }
                tables[table] = t
            }
            persist()
            return returnRows ? reply(updated, status: 200) : .empty(204)

        case "DELETE":
            var removed: [JSONRow] = []
            lock.withLock {
                let t = tables[table] ?? []
                removed = t.filter(matches)
                tables[table] = t.filter { !matches($0) }
            }
            persist()
            return returnRows ? reply(removed, status: 200) : .empty(204)

        default:
            return .error("method not allowed", status: 405)
        }
    }

    /// Normalised string form of a JSON value, for comparisons.
    static func str(_ v: Any?) -> String? {
        switch v {
        case nil, is NSNull: return nil
        case let s as String: return s
        case let b as Bool: return b ? "true" : "false"
        case let n as NSNumber:
            if CFGetTypeID(n) == CFBooleanGetTypeID() { return n.boolValue ? "true" : "false" }
            return n.stringValue
        default:
            if let d = try? JSONSerialization.data(withJSONObject: v!), let s = String(data: d, encoding: .utf8) { return s }
            return "\(v!)"
        }
    }

    /// Postgres compares uuids case-insensitively; Swift encodes them upper-case.
    static func norm(_ s: String?) -> String? {
        guard let s else { return nil }
        if s.count == 36, UUID(uuidString: s) != nil { return s.lowercased() }
        return s
    }

    private static func compare(_ a: Any?, _ b: String) -> ComparisonResult? {
        guard let sa = str(a) else { return nil }
        if let da = Double(sa), let db = Double(b) { return da < db ? .orderedAscending : (da > db ? .orderedDescending : .orderedSame) }
        if let ta = parseDate(sa), let tb = parseDate(b) {
            return ta < tb ? .orderedAscending : (ta > tb ? .orderedDescending : .orderedSame)
        }
        return sa.compare(b)
    }

    static func parseDate(_ s: String) -> Date? {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let d = f.date(from: s) { return d }
        f.formatOptions = [.withInternetDateTime]
        if let d = f.date(from: s) { return d }
        f.formatOptions = [.withFullDate]
        return s.count == 10 ? f.date(from: s) : nil
    }

    private static func unquote(_ s: String) -> String {
        var t = s.trimmingCharacters(in: .whitespaces)
        if t.hasPrefix("\""), t.hasSuffix("\""), t.count >= 2 { t = String(t.dropFirst().dropLast()) }
        return t
    }

    /// Split on commas that are not inside parentheses or quotes.
    static func splitTopLevel(_ s: String) -> [String] {
        var parts: [String] = []; var depth = 0; var quoted = false; var cur = ""
        for ch in s {
            if ch == "\"" { quoted.toggle() }
            if !quoted {
                if ch == "(" { depth += 1 }
                if ch == ")" { depth -= 1 }
                if ch == "," && depth == 0 { parts.append(cur); cur = ""; continue }
            }
            cur.append(ch)
        }
        if !cur.isEmpty { parts.append(cur) }
        return parts
    }

    /// `(a.eq.1,and(b.gt.2,c.is.null))`
    static func evalLogic(_ expr: String, row: JSONRow, isOr: Bool) -> Bool {
        var inner = expr
        if inner.hasPrefix("("), inner.hasSuffix(")") { inner = String(inner.dropFirst().dropLast()) }
        let terms = splitTopLevel(inner).map { term -> Bool in
            if term.hasPrefix("and(") { return evalLogic(String(term.dropFirst(3)), row: row, isOr: false) }
            if term.hasPrefix("or(") { return evalLogic(String(term.dropFirst(2)), row: row, isOr: true) }
            if term.hasPrefix("not.and(") { return !evalLogic(String(term.dropFirst(7)), row: row, isOr: false) }
            if term.hasPrefix("not.or(") { return !evalLogic(String(term.dropFirst(6)), row: row, isOr: true) }
            guard let dot = term.firstIndex(of: ".") else { return false }
            return evalFilter(column: String(term[..<dot]), expr: String(term[term.index(after: dot)...]), row: row)
        }
        return isOr ? terms.contains(true) : !terms.contains(false)
    }

    /// `eq.5`, `not.is.null`, `in.(a,b)`
    static func evalFilter(column: String, expr: String, row: JSONRow) -> Bool {
        var e = expr
        var negate = false
        if e.hasPrefix("not.") { negate = true; e = String(e.dropFirst(4)) }
        guard let dot = e.firstIndex(of: ".") else { return false }
        let op = String(e[..<dot])
        let raw = String(e[e.index(after: dot)...])
        let value = row[column]
        let result: Bool
        switch op {
        case "eq": result = norm(str(value)) == norm(unquote(raw))
        case "neq": result = str(value) != nil && norm(str(value)) != norm(unquote(raw))
        case "gt": result = compare(value, unquote(raw)) == .orderedDescending
        case "gte": result = [.orderedDescending, .orderedSame].contains(compare(value, unquote(raw)))
        case "lt": result = compare(value, unquote(raw)) == .orderedAscending
        case "lte": result = [.orderedAscending, .orderedSame].contains(compare(value, unquote(raw)))
        case "is":
            switch raw {
            case "null": result = value == nil || value is NSNull
            case "true": result = str(value) == "true"
            case "false": result = str(value) == "false"
            default: result = false
            }
        case "in":
            var list = raw
            if list.hasPrefix("("), list.hasSuffix(")") { list = String(list.dropFirst().dropLast()) }
            let items = splitTopLevel(list).map { norm(unquote($0)) ?? "" }
            result = norm(str(value)).map(items.contains) ?? false
        case "like", "ilike":
            let pattern = unquote(raw).replacingOccurrences(of: "*", with: "%")
            result = str(value).map { likeMatch($0, pattern, caseInsensitive: op == "ilike") } ?? false
        case "cs":
            // array contains: cs.{a,b}
            let want = raw.trimmingCharacters(in: CharacterSet(charactersIn: "{}")).split(separator: ",").map { unquote(String($0)) }
            let have = (value as? [Any])?.compactMap { str($0) } ?? []
            result = want.allSatisfy(have.contains)
        default:
            result = false
        }
        return negate ? !result : result
    }

    private static func likeMatch(_ s: String, _ pattern: String, caseInsensitive: Bool) -> Bool {
        let escaped = NSRegularExpression.escapedPattern(for: pattern)
            .replacingOccurrences(of: "%", with: ".*").replacingOccurrences(of: "_", with: ".")
        let opts: NSRegularExpression.Options = caseInsensitive ? [.caseInsensitive, .dotMatchesLineSeparators] : [.dotMatchesLineSeparators]
        guard let re = try? NSRegularExpression(pattern: "^\(escaped)$", options: opts) else { return false }
        return re.firstMatch(in: s, range: NSRange(s.startIndex..., in: s)) != nil
    }

    private static func sort(_ rows: [JSONRow], by order: String) -> [JSONRow] {
        let keys = order.split(separator: ",").map { part -> (String, Bool) in
            let bits = part.split(separator: ".").map(String.init)
            return (bits[0], bits.dropFirst().contains("desc"))
        }
        return rows.sorted { a, b in
            for (col, desc) in keys {
                let va = str(a[col]), vb = str(b[col])
                if va == vb { continue }
                guard let va else { return !desc ? false : true }   // nulls last ascending
                guard let vb else { return !desc ? true : false }
                let c = compare(va, vb) ?? .orderedSame
                if c == .orderedSame { continue }
                return desc ? c == .orderedDescending : c == .orderedAscending
            }
            return false
        }
    }

    // MARK: Storage

    private func handleStorage(_ r: StubRequestRecord) -> StubResponse {
        let rest = String(r.path.dropFirst("/storage/v1/".count))
        if rest.hasPrefix("object/sign/") {
            let target = String(rest.dropFirst("object/sign/".count))
            if r.method == "GET" {
                // Fetching a signed URL.
                let (bucket, path) = Self.splitBucket(target)
                guard let data = blob(bucket, path) else { return .error("not found", status: 404) }
                return StubResponse(status: 200, body: data, headers: ["Content-Type": "application/octet-stream"])
            }
            if let body = r.bodyJSON as? [String: Any], let paths = body["paths"] as? [String] {
                let bucket = target
                return .json(paths.map { ["path": $0, "signedURL": "/object/sign/\(bucket)/\($0)?token=stub", "error": NSNull()] })
            }
            return .json(["signedURL": "/object/sign/\(target)?token=stub"])
        }
        if rest.hasPrefix("object/list/") {
            let bucket = String(rest.dropFirst("object/list/".count))
            let prefix = ((r.bodyJSON as? [String: Any])?["prefix"] as? String) ?? ""
            let names = blobPaths(bucket).filter { $0.hasPrefix(prefix) }
            return .json(names.map { ["name": String($0.dropFirst(prefix.isEmpty ? 0 : prefix.count + (prefix.hasSuffix("/") ? 0 : 1))), "id": UUID().uuidString] })
        }
        if rest.hasPrefix("object/public/") || rest.hasPrefix("object/authenticated/") {
            let target = rest.hasPrefix("object/public/") ? String(rest.dropFirst("object/public/".count)) : String(rest.dropFirst("object/authenticated/".count))
            let (bucket, path) = Self.splitBucket(target)
            guard let data = blob(bucket, path) else { return .error("not found", status: 404) }
            return StubResponse(status: 200, body: data, headers: ["Content-Type": "application/octet-stream"])
        }
        if rest.hasPrefix("object/") {
            let target = String(rest.dropFirst("object/".count))
            switch r.method {
            case "POST", "PUT":
                let (bucket, path) = Self.splitBucket(target)
                putBlob(bucket, path, r.body ?? Data())
                return .json(["Key": target, "Id": UUID().uuidString, "path": path])
            case "DELETE":
                let bucket = target
                let prefixes = ((r.bodyJSON as? [String: Any])?["prefixes"] as? [String]) ?? []
                lock.withLock { for p in prefixes { blobs.removeValue(forKey: "\(bucket)/\(p)") } }
                return .json(prefixes.map { ["name": $0] })
            case "GET":
                let (bucket, path) = Self.splitBucket(target)
                guard let data = blob(bucket, path) else { return .error("not found", status: 404) }
                return StubResponse(status: 200, body: data, headers: ["Content-Type": "application/octet-stream"])
            default:
                return .error("method not allowed", status: 405)
            }
        }
        return .error("no storage stub for \(rest)", status: 404)
    }

    private static func splitBucket(_ s: String) -> (String, String) {
        guard let slash = s.firstIndex(of: "/") else { return (s, "") }
        return (String(s[..<slash]), String(s[s.index(after: slash)...]))
    }
}

/// Answers every request for the stub hosts from `StubBackend.shared`.
final class StubURLProtocol: URLProtocol {
    override class func canInit(with request: URLRequest) -> Bool {
        guard let host = request.url?.host else { return false }
        return host.hasSuffix("stub.frisfocus.test")
    }

    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        let wait = StubBackend.shared.delay(for: request)
        guard wait > 0 else { return respond() }
        DispatchQueue.global().asyncAfter(deadline: .now() + wait) { [weak self] in self?.respond() }
    }

    private func respond() {
        let response = StubBackend.shared.handle(request)
        guard response.status >= 0 else {
            client?.urlProtocol(self, didFailWithError: URLError(.notConnectedToInternet))
            return
        }
        let http = HTTPURLResponse(url: request.url!, statusCode: response.status, httpVersion: "HTTP/1.1", headerFields: response.headers)!
        client?.urlProtocol(self, didReceive: http, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: response.body)
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}
}
#endif
