import Foundation
import SwiftUI
import CloudKit

// SecTask entitlement APIs exist on iOS but are omitted from public SDK headers.
// Mirror FriendsManager: detect a stripped CloudKit entitlement before CKContainer traps.
private typealias FeedbackSecTask = OpaquePointer
@_silgen_name("SecTaskCreateFromSelf")
private func FeedbackSecTaskCreateFromSelf(_ allocator: CFAllocator?) -> FeedbackSecTask?
@_silgen_name("SecTaskCopyValueForEntitlement")
private func FeedbackSecTaskCopyValueForEntitlement(
    _ task: FeedbackSecTask?,
    _ entitlement: CFString,
    _ error: UnsafeMutablePointer<Unmanaged<CFError>?>?
) -> CFTypeRef?

struct FeedbackEntry: Identifiable, Codable, Equatable {
    let id: UUID
    let text: String
    let createdAt: Date
    
    init(id: UUID = UUID(), text: String, createdAt: Date = Date()) {
        self.id = id
        self.text = text
        self.createdAt = createdAt
    }
}

/// Shared, cross-user feedback row from the CloudKit public database.
struct SharedFeedbackItem: Identifiable, Equatable, Sendable {
    let id: String
    var text: String
    var normalizedText: String
    var upvotes: Int
    var createdAt: Date
    var authorID: String
}

/// Keyword ranking for live "Similar feedback" suggestions.
enum FeedbackMatching: Sendable {
    static let stopwords: Set<String> = [
        "the", "and", "for", "are", "but", "not", "you", "all", "can",
        "had", "her", "was", "one", "our", "out", "has", "have", "been",
        "some", "them", "than", "that", "this", "with", "from", "your",
        "what", "when", "where", "which", "will", "would", "there",
        "their", "about", "into", "just", "like", "also", "more",
        "very", "too", "any"
    ]
    
    static func tokens(in text: String) -> Set<String> {
        let parts = text.lowercased().split { character in
            !character.isLetter && !character.isNumber
        }
        var result: Set<String> = []
        for part in parts {
            let token = String(part)
            if token.count >= 3 && !stopwords.contains(token) {
                result.insert(token)
            }
        }
        return result
    }
    
    static func ranked(query: String, items: [SharedFeedbackItem]) -> [SharedFeedbackItem] {
        let queryTokens = tokens(in: query)
        guard !queryTokens.isEmpty else { return [] }
        
        var scored: [(SharedFeedbackItem, Int)] = []
        scored.reserveCapacity(items.count)
        for item in items {
            let haystack = item.normalizedText.isEmpty ? item.text : item.normalizedText
            let itemTokens = tokens(in: haystack)
            let matchCount = queryTokens.intersection(itemTokens).count
            if matchCount > 0 {
                scored.append((item, matchCount))
            }
        }
        
        scored.sort { lhs, rhs in
            if lhs.1 != rhs.1 { return lhs.1 > rhs.1 }
            if lhs.0.upvotes != rhs.0.upvotes { return lhs.0.upvotes > rhs.0.upvotes }
            return lhs.0.createdAt > rhs.0.createdAt
        }
        return scored.map { pair in pair.0 }
    }
}

private enum FeedbackCloudError: Error {
    case upvoteRetriesExhausted
}

/// CKRecord / CKDatabase are not Sendable; this box lets modify-record callbacks hop safely.
private final class FeedbackModifyRelay: @unchecked Sendable {
    private let database: CKDatabase
    private let records: [CKRecord]
    
    init(database: CKDatabase, records: [CKRecord]) {
        self.database = database
        self.records = records
    }
    
    func saveIfServerUnchanged() async throws {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            let operation = CKModifyRecordsOperation(recordsToSave: records, recordIDsToDelete: nil)
            operation.savePolicy = .ifServerRecordUnchanged
            operation.qualityOfService = .userInitiated
            operation.modifyRecordsResultBlock = { result in
                switch result {
                case .success:
                    continuation.resume(returning: ())
                case .failure(let error):
                    continuation.resume(throwing: error)
                }
            }
            database.add(operation)
        }
    }
}

/// Stores feedback locally and optionally POSTs to the Ember routine webhook.
/// Shared rows live in the CloudKit public database (same container as FriendsManager).
/// To enable Chief-of-Staff relay: paste the “Ember app feedback” routine webhook URL into Info.plist key `EMBER_FEEDBACK_WEBHOOK_URL`.
@MainActor
final class FeedbackManager: ObservableObject {
    @Published private(set) var entries: [FeedbackEntry] = []
    @Published private(set) var catalog: [SharedFeedbackItem] = []
    @Published private(set) var votedIDs: Set<String> = []
    @Published private(set) var isCloudKitAvailable = false
    @Published private(set) var isLoadingShared = false
    @Published var lastSendSucceeded = false
    @Published var cloudKitError: String?
    
    private let container: CKContainer?
    private let publicDB: CKDatabase?
    private var inFlightUpvotes: Set<String> = []
    
    private enum Keys {
        static let entries = "emberFeedbackEntries"
        static let votedIDs = "emberFeedbackVotedIDs"
        static let friendCode = "friendsManager.myFriendCode"
        static let fallbackAuthor = "feedbackManager.authorID"
    }
    
    private enum RecordType {
        static let feedbackItem = "FeedbackItem"
        static let feedbackVote = "FeedbackVote"
    }
    
    private enum CloudKitLimits {
        static let catalogFetch = 200
        static let topDisplay = 10
        static let similarDisplay = 5
        static let upvoteRetries = 5
    }
    
    init() {
        let entitled = Self.hasCloudKitEntitlement()
        if entitled {
            let ck = CKContainer(identifier: "iCloud.com.ember.watch")
            self.container = ck
            self.publicDB = ck.publicCloudDatabase
        } else {
            self.container = nil
            self.publicDB = nil
            self.isCloudKitAvailable = false
            self.cloudKitError = "iCloud unavailable on this build"
        }
        
        loadEntries()
        loadVotedIDs()
    }
    
    var topFeedback: [SharedFeedbackItem] {
        Array(catalog.prefix(CloudKitLimits.topDisplay))
    }
    
    func hasVoted(_ id: String) -> Bool {
        votedIDs.contains(id)
    }
    
    func similarFeedback(for query: String) -> [SharedFeedbackItem] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.count >= 3 else { return [] }
        let ranked = FeedbackMatching.ranked(query: trimmed, items: catalog)
        return Array(ranked.prefix(CloudKitLimits.similarDisplay))
    }
    
    func submit(_ text: String) async -> Bool {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return false }
        
        let entry = FeedbackEntry(text: trimmed)
        entries.insert(entry, at: 0)
        persistEntries()
        
        await postToWebhookIfConfigured(entry)
        
        await setupCloudKit()
        if isCloudKitAvailable {
            await publishSharedItem(text: trimmed, createdAt: entry.createdAt)
        }
        
        lastSendSucceeded = true
        return true
    }
    
    func delete(_ entry: FeedbackEntry) {
        entries.removeAll { $0.id == entry.id }
        persistEntries()
    }
    
    func delete(at offsets: IndexSet) {
        let toRemove = offsets.map { entries[$0] }
        for entry in toRemove {
            entries.removeAll { $0.id == entry.id }
        }
        persistEntries()
    }
    
    func refreshSharedFeedback() async {
        isLoadingShared = true
        await setupCloudKit()
        if isCloudKitAvailable {
            await fetchCatalog()
        } else {
            catalog = []
        }
        isLoadingShared = false
    }
    
    func upvote(_ id: String) async {
        guard !votedIDs.contains(id), !inFlightUpvotes.contains(id) else { return }
        inFlightUpvotes.insert(id)
        withAnimation(.easeInOut(duration: 0.35)) {
            applyOptimisticUpvote(id)
        }
        
        if isCloudKitAvailable, publicDB != nil {
            await persistUpvote(id)
        }
        
        inFlightUpvotes.remove(id)
    }
    
    // MARK: - CloudKit setup
    
    private func setupCloudKit() async {
        guard let container else {
            isCloudKitAvailable = false
            if cloudKitError == nil {
                cloudKitError = "iCloud unavailable on this build"
            }
            return
        }
        
        do {
            let status = try await container.accountStatus()
            switch status {
            case .available:
                isCloudKitAvailable = true
                cloudKitError = nil
            case .noAccount:
                isCloudKitAvailable = false
                cloudKitError = "Sign in to iCloud in Settings to see shared feedback"
            case .restricted:
                isCloudKitAvailable = false
                cloudKitError = "iCloud access restricted"
            case .couldNotDetermine:
                isCloudKitAvailable = false
                cloudKitError = "Could not determine iCloud status"
            case .temporarilyUnavailable:
                isCloudKitAvailable = false
                cloudKitError = "iCloud temporarily unavailable"
            @unknown default:
                isCloudKitAvailable = false
                cloudKitError = "Unknown iCloud status"
            }
        } catch {
            isCloudKitAvailable = false
            cloudKitError = "CloudKit error: \(error.localizedDescription)"
        }
    }
    
    private static func hasCloudKitEntitlement() -> Bool {
        guard let task = FeedbackSecTaskCreateFromSelf(nil) else { return false }
        var error: Unmanaged<CFError>?
        guard let value = FeedbackSecTaskCopyValueForEntitlement(
            task,
            "com.apple.developer.icloud-services" as CFString,
            &error
        ) else {
            return false
        }
        let any = value as AnyObject
        if let services = any as? [String] {
            return services.contains("CloudKit")
        }
        if let service = any as? String {
            return service == "CloudKit"
        }
        return false
    }
    
    // MARK: - Fetch
    
    private func fetchCatalog() async {
        guard let publicDB else {
            catalog = []
            return
        }
        
        do {
            let snapshots = try await fetchItemRecords(database: publicDB, sorted: true)
            catalog = snapshots
            await mergeRemoteVotes(from: snapshots)
        } catch {
            do {
                let snapshots = try await fetchItemRecords(database: publicDB, sorted: false)
                catalog = Self.sortedItems(snapshots)
                await mergeRemoteVotes(from: snapshots)
            } catch {
                print("FeedbackManager: failed to fetch FeedbackItem: \(error)")
                catalog = []
            }
        }
    }
    
    private func fetchItemRecords(database: CKDatabase, sorted: Bool) async throws -> [SharedFeedbackItem] {
        let query = CKQuery(recordType: RecordType.feedbackItem, predicate: NSPredicate(value: true))
        if sorted {
            query.sortDescriptors = [
                NSSortDescriptor(key: "upvotes", ascending: false),
                NSSortDescriptor(key: "createdAt", ascending: false)
            ]
        }
        
        let (matchResults, _) = try await database.records(
            matching: query,
            desiredKeys: ["text", "normalizedText", "upvotes", "createdAt", "authorID"],
            resultsLimit: CloudKitLimits.catalogFetch
        )
        
        var items: [SharedFeedbackItem] = []
        items.reserveCapacity(matchResults.count)
        for (_, result) in matchResults {
            guard let record = try? result.get() else { continue }
            items.append(item(from: record))
        }
        if !sorted {
            return items
        }
        return Self.sortedItems(items)
    }
    
    private func mergeRemoteVotes(from items: [SharedFeedbackItem]) async {
        guard let publicDB, !items.isEmpty else { return }
        let authorID = currentAuthorID()
        var voteIDs: [CKRecord.ID] = []
        voteIDs.reserveCapacity(items.count)
        for item in items {
            let name = Self.voteRecordName(itemName: item.id, voterID: authorID)
            voteIDs.append(CKRecord.ID(recordName: name))
        }
        
        do {
            let results = try await publicDB.records(for: voteIDs)
            var next = votedIDs
            for item in items {
                let name = Self.voteRecordName(itemName: item.id, voterID: authorID)
                let recordID = CKRecord.ID(recordName: name)
                if let result = results[recordID], case .success = result {
                    next.insert(item.id)
                }
            }
            votedIDs = next
            persistVotedIDs()
        } catch {
            print("FeedbackManager: failed to fetch FeedbackVote: \(error)")
        }
    }
    
    private func refreshItem(_ id: String) async {
        guard let publicDB else { return }
        do {
            let record = try await publicDB.record(for: CKRecord.ID(recordName: id))
            let updated = item(from: record)
            if let index = catalog.firstIndex(where: { $0.id == id }) {
                catalog[index] = updated
            } else {
                catalog.append(updated)
            }
            sortCatalog()
        } catch {
            print("FeedbackManager: failed to refresh FeedbackItem \(id): \(error)")
        }
    }
    
    // MARK: - Publish & vote
    
    private func publishSharedItem(text: String, createdAt: Date) async {
        guard let publicDB else { return }
        let authorID = currentAuthorID()
        let normalized = text.lowercased()
        
        let record = CKRecord(recordType: RecordType.feedbackItem)
        record["text"] = text as CKRecordValue
        record["normalizedText"] = normalized as CKRecordValue
        record["upvotes"] = Int64(1) as CKRecordValue
        record["createdAt"] = createdAt as CKRecordValue
        record["authorID"] = authorID as CKRecordValue
        
        do {
            let saved = try await publicDB.save(record)
            let vote = makeVoteRecord(
                itemName: saved.recordID.recordName,
                voterID: authorID,
                itemRecordID: saved.recordID
            )
            do {
                _ = try await publicDB.save(vote)
            } catch {
                if !Self.isDuplicateVote(error) {
                    print("FeedbackManager: auto-vote save failed: \(error)")
                }
            }
            
            votedIDs.insert(saved.recordID.recordName)
            persistVotedIDs()
            
            let shared = SharedFeedbackItem(
                id: saved.recordID.recordName,
                text: text,
                normalizedText: normalized,
                upvotes: 1,
                createdAt: createdAt,
                authorID: authorID
            )
            if let index = catalog.firstIndex(where: { $0.id == shared.id }) {
                catalog[index] = shared
            } else {
                catalog.append(shared)
            }
            sortCatalog()
        } catch {
            print("FeedbackManager: failed to publish FeedbackItem: \(error)")
        }
    }
    
    private func persistUpvote(_ id: String) async {
        do {
            let created = try await saveVote(for: id)
            if created {
                try await incrementUpvotes(for: id)
            } else {
                await refreshItem(id)
            }
        } catch {
            print("FeedbackManager: upvote persist failed: \(error)")
            withAnimation(.easeInOut(duration: 0.25)) {
                revertOptimisticUpvote(id)
            }
        }
    }
    
    private func saveVote(for itemName: String) async throws -> Bool {
        guard let publicDB else { return false }
        let authorID = currentAuthorID()
        let vote = makeVoteRecord(
            itemName: itemName,
            voterID: authorID,
            itemRecordID: CKRecord.ID(recordName: itemName)
        )
        do {
            _ = try await publicDB.save(vote)
            return true
        } catch {
            if Self.isDuplicateVote(error) {
                return false
            }
            throw error
        }
    }
    
    private func incrementUpvotes(for itemName: String) async throws {
        guard let publicDB else { return }
        let recordID = CKRecord.ID(recordName: itemName)
        var attempt = 0
        while attempt < CloudKitLimits.upvoteRetries {
            attempt += 1
            let record = try await publicDB.record(for: recordID)
            let current = Self.intField(record, "upvotes")
            record["upvotes"] = Int64(current + 1) as CKRecordValue
            do {
                let relay = FeedbackModifyRelay(database: publicDB, records: [record])
                try await relay.saveIfServerUnchanged()
                if let index = catalog.firstIndex(where: { $0.id == itemName }) {
                    catalog[index].upvotes = current + 1
                    sortCatalog()
                }
                return
            } catch {
                if Self.isServerRecordChanged(error) {
                    continue
                }
                throw error
            }
        }
        throw FeedbackCloudError.upvoteRetriesExhausted
    }
    
    private func makeVoteRecord(itemName: String, voterID: String, itemRecordID: CKRecord.ID) -> CKRecord {
        let voteID = CKRecord.ID(recordName: Self.voteRecordName(itemName: itemName, voterID: voterID))
        let vote = CKRecord(recordType: RecordType.feedbackVote, recordID: voteID)
        vote["feedbackRef"] = CKRecord.Reference(recordID: itemRecordID, action: .none)
        vote["voterID"] = voterID as CKRecordValue
        return vote
    }
    
    private static func voteRecordName(itemName: String, voterID: String) -> String {
        "vote-\(itemName)-\(voterID)"
    }
    
    // MARK: - Optimistic list
    
    private func applyOptimisticUpvote(_ id: String) {
        votedIDs.insert(id)
        persistVotedIDs()
        if let index = catalog.firstIndex(where: { $0.id == id }) {
            catalog[index].upvotes += 1
            sortCatalog()
        }
    }
    
    private func revertOptimisticUpvote(_ id: String) {
        votedIDs.remove(id)
        persistVotedIDs()
        if let index = catalog.firstIndex(where: { $0.id == id }) {
            catalog[index].upvotes = max(0, catalog[index].upvotes - 1)
            sortCatalog()
        }
    }
    
    private func sortCatalog() {
        catalog = Self.sortedItems(catalog)
    }
    
    private static func sortedItems(_ items: [SharedFeedbackItem]) -> [SharedFeedbackItem] {
        items.sorted { lhs, rhs in
            if lhs.upvotes != rhs.upvotes { return lhs.upvotes > rhs.upvotes }
            return lhs.createdAt > rhs.createdAt
        }
    }
    
    // MARK: - Record helpers
    
    private func item(from record: CKRecord) -> SharedFeedbackItem {
        let text = record["text"] as? String ?? ""
        let normalized = (record["normalizedText"] as? String) ?? text.lowercased()
        let createdAt = record["createdAt"] as? Date ?? Date()
        let authorID = record["authorID"] as? String ?? ""
        return SharedFeedbackItem(
            id: record.recordID.recordName,
            text: text,
            normalizedText: normalized,
            upvotes: Self.intField(record, "upvotes"),
            createdAt: createdAt,
            authorID: authorID
        )
    }
    
    private static func intField(_ record: CKRecord, _ key: String) -> Int {
        if let number = record[key] as? Int {
            return number
        }
        if let number = record[key] as? Int64 {
            return Int(truncatingIfNeeded: number)
        }
        if let number = record[key] as? NSNumber {
            return number.intValue
        }
        return 0
    }
    
    private static func ckCodes(from error: Error) -> [CKError.Code] {
        guard let ckError = error as? CKError else { return [] }
        var codes: [CKError.Code] = [ckError.code]
        if ckError.code == .partialFailure, let nested = ckError.partialErrorsByItemID {
            for (_, inner) in nested {
                if let innerCK = inner as? CKError {
                    codes.append(innerCK.code)
                }
            }
        }
        return codes
    }
    
    private static func isServerRecordChanged(_ error: Error) -> Bool {
        ckCodes(from: error).contains(.serverRecordChanged)
    }
    
    private static func isDuplicateVote(_ error: Error) -> Bool {
        let codes = ckCodes(from: error)
        return codes.contains(.serverRecordChanged) || codes.contains(.constraintViolation)
    }
    
    private func currentAuthorID() -> String {
        if let code = UserDefaults.standard.string(forKey: Keys.friendCode), !code.isEmpty {
            return code
        }
        if let existing = UserDefaults.standard.string(forKey: Keys.fallbackAuthor), !existing.isEmpty {
            return existing
        }
        let generated = UUID().uuidString
        UserDefaults.standard.set(generated, forKey: Keys.fallbackAuthor)
        return generated
    }
    
    // MARK: - Local persistence
    
    private func loadEntries() {
        guard let data = UserDefaults.standard.data(forKey: Keys.entries) else {
            entries = []
            return
        }
        do {
            let decoded = try JSONDecoder().decode([FeedbackEntry].self, from: data)
            entries = decoded.sorted { $0.createdAt > $1.createdAt }
        } catch {
            print("FeedbackManager: failed to decode entries: \(error)")
            entries = []
        }
    }
    
    private func persistEntries() {
        do {
            let data = try JSONEncoder().encode(entries)
            UserDefaults.standard.set(data, forKey: Keys.entries)
        } catch {
            print("FeedbackManager: failed to encode entries: \(error)")
        }
    }
    
    private func loadVotedIDs() {
        let stored = UserDefaults.standard.stringArray(forKey: Keys.votedIDs) ?? []
        votedIDs = Set(stored)
    }
    
    private func persistVotedIDs() {
        UserDefaults.standard.set(Array(votedIDs), forKey: Keys.votedIDs)
    }
    
    // MARK: - Webhook (unchanged contract)
    
    private func webhookURL() -> URL? {
        guard let raw = Bundle.main.object(forInfoDictionaryKey: "EMBER_FEEDBACK_WEBHOOK_URL") as? String else {
            return nil
        }
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, let url = URL(string: trimmed) else { return nil }
        return url
    }
    
    private func postToWebhookIfConfigured(_ entry: FeedbackEntry) async {
        guard let url = webhookURL() else { return }
        
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        let payload: [String: String] = [
            "text": entry.text,
            "createdAt": formatter.string(from: entry.createdAt),
            "source": "EmberWatch"
        ]
        
        do {
            request.httpBody = try JSONSerialization.data(withJSONObject: payload)
            let (_, response) = try await URLSession.shared.data(for: request)
            if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
                print("FeedbackManager: webhook HTTP \(http.statusCode)")
            }
        } catch {
            // Local save already succeeded; network is best-effort.
            print("FeedbackManager: webhook post failed: \(error)")
        }
    }
}
