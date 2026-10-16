import SwiftUI
import CloudKit

// MARK: - Event model

struct AnalyticsEvent: Codable, Hashable {
    var t: Date
    /// "screen" (with dwell seconds in `d`) or "tap".
    var k: String
    var n: String
    var d: Double?
}

/// In-house engagement analytics. Events are batched on device and uploaded to the
/// CloudKit public DB as `UserProfile` records whose `friendCode` is `qfa:yyyy-MM-dd`
/// (reuses the existing queryable index; no dashboard schema change needed).
@MainActor
final class AnalyticsService: ObservableObject {
    static let shared = AnalyticsService()

    /// iCloud user record names allowed to see the dashboard (Chris).
    static let adminUserRecordNames: Set<String> = [
        "_f1c73e4bccb6031706fde157aa3da784" // Chris
    ]

    @Published private(set) var isAdmin = false
    private(set) var userRecordName: String?

    private var database: CKDatabase?
    private var events: [AnalyticsEvent] = []
    private var stack: [(name: String, start: Date)] = []
    private var isUploading = false

    private let eventsKey = "analytics.pendingEvents"
    private let anonKey = "analytics.anonId"

    let anonId: String

    private init() {
        if let id = UserDefaults.standard.string(forKey: anonKey) {
            anonId = id
        } else {
            let id = UUID().uuidString
            UserDefaults.standard.set(id, forKey: anonKey)
            anonId = id
        }
        if let data = UserDefaults.standard.data(forKey: eventsKey),
           let saved = try? JSONDecoder().decode([AnalyticsEvent].self, from: data) {
            events = saved
        }
    }

    // MARK: Static helpers (safe to call from any view action)

    nonisolated static func track(_ name: String, opensScreen: Bool = false) {
        Task { @MainActor in
            shared.tap(name)
            if opensScreen { shared.beginScreen(name) }
        }
    }

    nonisolated static func endScreen(_ name: String) {
        Task { @MainActor in shared.endScreen(name) }
    }

    // MARK: Configuration

    func configure(container: CKContainer, database: CKDatabase) async {
        self.database = database
        do {
            let id = try await container.userRecordID()
            userRecordName = id.recordName
            isAdmin = Self.adminUserRecordNames.contains(id.recordName)
            print("QFAnalytics: iCloud user = \(id.recordName) admin=\(isAdmin)")
        } catch {
            print("QFAnalytics: userRecordID failed: \(error)")
        }
        await upload()
    }

    // MARK: Recording

    func tap(_ name: String) {
        append(AnalyticsEvent(t: Date(), k: "tap", n: name, d: nil))
    }

    /// Replaces the whole screen stack with a tab.
    func setTab(_ name: String) {
        closeTop()
        stack = [(name, Date())]
    }

    func beginScreen(_ name: String) {
        closeTop()
        stack.append((name, Date()))
    }

    func endScreen(_ name: String) {
        guard let idx = stack.lastIndex(where: { $0.name == name }) else { return }
        if idx == stack.count - 1 { closeTop() }
        stack.remove(at: idx)
        if !stack.isEmpty { stack[stack.count - 1].start = Date() }
    }

    func didEnterBackground() {
        closeTop()
        persist()
        Task { await upload() }
    }

    func didBecomeActive() {
        if !stack.isEmpty { stack[stack.count - 1].start = Date() }
    }

    private func closeTop() {
        guard let top = stack.last else { return }
        let dwell = Date().timeIntervalSince(top.start)
        if dwell >= 0.5 {
            append(AnalyticsEvent(t: top.start, k: "screen", n: top.name, d: (dwell * 10).rounded() / 10))
        }
        stack[stack.count - 1].start = Date()
    }

    private func append(_ e: AnalyticsEvent) {
        events.append(e)
        if events.count > 2000 { events.removeFirst(events.count - 2000) }
        persist()
        if events.count >= 60 { Task { await upload() } }
    }

    private func persist() {
        if let data = try? JSONEncoder().encode(events) {
            UserDefaults.standard.set(data, forKey: eventsKey)
        }
    }

    static func dayCode(_ date: Date) -> String {
        let f = DateFormatter()
        f.calendar = Calendar(identifier: .gregorian)
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd"
        return "qfa:" + f.string(from: date)
    }

    private var profileName: String {
        let real = (UserDefaults.standard.string(forKey: "profile.realName") ?? "").trimmingCharacters(in: .whitespaces)
        if !real.isEmpty { return real }
        return UserDefaults.standard.string(forKey: "emberName") ?? "Unknown"
    }

    /// Uploads pending events grouped by day. Failed groups stay queued.
    func upload() async {
        guard let database, !isUploading, !events.isEmpty else { return }
        isUploading = true
        defer { isUploading = false }
        let batch = events
        let groups = Dictionary(grouping: batch) { Self.dayCode($0.t) }
        var uploaded = Set<AnalyticsEvent>()
        for (code, group) in groups {
            guard let data = try? JSONEncoder().encode(group),
                  let json = String(data: data, encoding: .utf8) else { continue }
            let record = CKRecord(recordType: "UserProfile")
            record["friendCode"] = code as CKRecordValue
            record["displayName"] = profileName as CKRecordValue
            record["anaUser"] = anonId as CKRecordValue
            record["anaPayload"] = json as CKRecordValue
            do {
                _ = try await database.save(record)
                group.forEach { uploaded.insert($0) }
            } catch {
                print("QFAnalytics: upload failed: \(error)")
            }
        }
        events.removeAll { uploaded.contains($0) }
        persist()
    }

    // MARK: Dashboard fetch

    struct UserBatch {
        let user: String
        let name: String
        let events: [AnalyticsEvent]
    }

    func fetch(days: Int) async throws -> [UserBatch] {
        guard let database else { throw FriendError.icloudUnavailable }
        await upload()
        let today = Date()
        let codes = (0..<days).compactMap { Calendar.current.date(byAdding: .day, value: -$0, to: today) }.map(Self.dayCode)
        let query = CKQuery(recordType: "UserProfile", predicate: NSPredicate(format: "friendCode IN %@", codes))
        let keys = ["displayName", "anaUser", "anaPayload"]
        var out: [UserBatch] = []
        func consume(_ results: [(CKRecord.ID, Result<CKRecord, Error>)]) {
            for (_, r) in results {
                guard let rec = try? r.get(),
                      let json = rec["anaPayload"] as? String,
                      let data = json.data(using: .utf8),
                      let evs = try? JSONDecoder().decode([AnalyticsEvent].self, from: data) else { continue }
                out.append(UserBatch(user: rec["anaUser"] as? String ?? "?", name: rec["displayName"] as? String ?? "Unknown", events: evs))
            }
        }
        var (results, cursor) = try await database.records(matching: query, desiredKeys: keys, resultsLimit: 200)
        consume(results)
        var pages = 0
        while let c = cursor, pages < 50 {
            (results, cursor) = try await database.records(continuingMatchFrom: c, desiredKeys: keys, resultsLimit: 200)
            consume(results)
            pages += 1
        }
        return out
    }
}

// MARK: - Dashboard

struct AnalyticsDashboardView: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var service = AnalyticsService.shared
    @State private var days = 7
    @State private var batches: [AnalyticsService.UserBatch] = []
    @State private var loading = false
    @State private var error: String?

    private var cutoff: Date { Calendar.current.date(byAdding: .day, value: -days, to: Date()) ?? Date() }

    private var all: [(user: String, name: String, e: AnalyticsEvent)] {
        batches.flatMap { b in b.events.filter { $0.t >= cutoff }.map { (b.user, b.name, $0) } }
    }

    private var screenTime: [(String, Double, Int)] {
        var t: [String: (Double, Int)] = [:]
        for x in all where x.e.k == "screen" {
            let cur = t[x.e.n] ?? (0, 0)
            t[x.e.n] = (cur.0 + (x.e.d ?? 0), cur.1 + 1)
        }
        return t.map { ($0.key, $0.value.0, $0.value.1) }.sorted { $0.1 > $1.1 }
    }

    private var topTaps: [(String, Int)] {
        var c: [String: Int] = [:]
        for x in all where x.e.k == "tap" { c[x.e.n, default: 0] += 1 }
        return c.map { ($0.key, $0.value) }.sorted { $0.1 > $1.1 }
    }

    private var dau: [(Date, Int)] {
        var d: [Date: Set<String>] = [:]
        for x in all { d[Calendar.current.startOfDay(for: x.e.t), default: []].insert(x.user) }
        return d.map { ($0.key, $0.value.count) }.sorted { $0.0 > $1.0 }
    }

    private var perUser: [(String, Double, Int, Date)] {
        var u: [String: (name: String, time: Double, taps: Int, last: Date)] = [:]
        for x in all {
            var cur = u[x.user] ?? (x.name, 0, 0, .distantPast)
            cur.name = x.name
            if x.e.k == "screen" { cur.time += x.e.d ?? 0 } else { cur.taps += 1 }
            cur.last = max(cur.last, x.e.t)
            u[x.user] = cur
        }
        return u.values.map { ($0.name, $0.time, $0.taps, $0.last) }.sorted { $0.1 > $1.1 }
    }

    var body: some View {
        NavigationView {
            List {
                Picker("Range", selection: $days) {
                    Text("7 days").tag(7)
                    Text("30 days").tag(30)
                }
                .pickerStyle(.segmented)
                if loading { HStack { Spacer(); ProgressView(); Spacer() } }
                if let error { Text(error).foregroundColor(.red) }
                Section("Daily active users") {
                    if dau.isEmpty { Text("No data yet").foregroundColor(.secondary) }
                    ForEach(dau, id: \.0) { row in
                        HStack { Text(row.0.formatted(date: .abbreviated, time: .omitted)); Spacer(); Text("\(row.1)") }
                    }
                }
                Section("Time per screen") {
                    ForEach(screenTime, id: \.0) { row in
                        HStack {
                            Text(row.0)
                            Spacer()
                            Text("\(Self.duration(row.1)) · \(row.2) visits").foregroundColor(.secondary)
                        }
                    }
                }
                Section("Top taps") {
                    ForEach(topTaps.prefix(25), id: \.0) { row in
                        HStack { Text(row.0); Spacer(); Text("\(row.1)").foregroundColor(.secondary) }
                    }
                }
                Section("Per user") {
                    ForEach(perUser, id: \.0) { row in
                        VStack(alignment: .leading, spacing: 2) {
                            Text(row.0).font(.headline)
                            Text("\(Self.duration(row.1)) in app · \(row.2) taps · last \(row.3.formatted(.relative(presentation: .named)))")
                                .font(.caption).foregroundColor(.secondary)
                        }
                    }
                }
            }
            .navigationTitle("Analytics")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Done") { dismiss() } } }
            .refreshable { await load() }
            .task(id: days) { await load() }
        }
    }

    private func load() async {
        guard service.isAdmin else { return }
        loading = true
        error = nil
        do { batches = try await service.fetch(days: days) } catch { self.error = "Couldn't load: \(error.localizedDescription)" }
        loading = false
    }

    static func duration(_ s: Double) -> String {
        let m = Int(s) / 60
        if m >= 60 { return "\(m / 60)h \(m % 60)m" }
        if m > 0 { return "\(m)m \(Int(s) % 60)s" }
        return "\(Int(s))s"
    }
}
