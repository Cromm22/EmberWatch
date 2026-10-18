import Foundation
import SwiftUI
import CloudKit
import UserNotifications

// SecTask entitlement APIs exist on iOS (linked via Security.framework) but are
// omitted from the public SDK headers. Declare the subset we need so we can
// detect a stripped CloudKit entitlement before CKContainer.default() traps.
private typealias EmberSecTask = OpaquePointer
@_silgen_name("SecTaskCreateFromSelf")
private func EmberSecTaskCreateFromSelf(_ allocator: CFAllocator?) -> EmberSecTask?
@_silgen_name("SecTaskCopyValueForEntitlement")
private func EmberSecTaskCopyValueForEntitlement(
    _ task: EmberSecTask?,
    _ entitlement: CFString,
    _ error: UnsafeMutablePointer<Unmanaged<CFError>?>?
) -> CFTypeRef?

/// Friend model for local display
struct Friend: Identifiable, Codable {
    let id: String // friendId (same as their friendCode)
    var name: String
    var avatarId: String
    var weeklyXP: Int
    var totalXP: Int
    var level: Int
    var lastUpdated: Date
    /// Optional Phase 2 field. Missing on older CloudKit / cached rows.
    var build: String?
    /// Optional Phase 3 field. Species only — stage is derived from level.
    var companion: String?
    var isCurrentUser: Bool
    /// Real name the friend set in Profile (published as `realName`).
    var realName: String? = nil
    /// Hero name (the profile `displayName`), shown as a secondary line.
    var heroName: String? = nil

    private enum CodingKeys: String, CodingKey {
        case id, name, avatarId, weeklyXP, totalXP, level, lastUpdated, build, companion, isCurrentUser, realName, heroName
    }

    init(
        id: String,
        name: String,
        avatarId: String,
        weeklyXP: Int,
        totalXP: Int,
        level: Int,
        lastUpdated: Date,
        build: String? = nil,
        companion: String? = nil,
        isCurrentUser: Bool = false
    ) {
        self.id = id
        self.name = name
        self.avatarId = avatarId
        self.weeklyXP = weeklyXP
        self.totalXP = totalXP
        self.level = level
        self.lastUpdated = lastUpdated
        self.build = build
        self.companion = companion
        self.isCurrentUser = isCurrentUser
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(String.self, forKey: .id)
        name = try container.decode(String.self, forKey: .name)
        avatarId = try container.decode(String.self, forKey: .avatarId)
        weeklyXP = try container.decode(Int.self, forKey: .weeklyXP)
        totalXP = try container.decode(Int.self, forKey: .totalXP)
        level = try container.decode(Int.self, forKey: .level)
        lastUpdated = try container.decode(Date.self, forKey: .lastUpdated)
        build = try container.decodeIfPresent(String.self, forKey: .build)
        companion = try container.decodeIfPresent(String.self, forKey: .companion)
        isCurrentUser = try container.decodeIfPresent(Bool.self, forKey: .isCurrentUser) ?? false
        realName = try container.decodeIfPresent(String.self, forKey: .realName)
        heroName = try container.decodeIfPresent(String.self, forKey: .heroName)
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id, forKey: .id)
        try container.encode(name, forKey: .name)
        try container.encode(avatarId, forKey: .avatarId)
        try container.encode(weeklyXP, forKey: .weeklyXP)
        try container.encode(totalXP, forKey: .totalXP)
        try container.encode(level, forKey: .level)
        try container.encode(lastUpdated, forKey: .lastUpdated)
        try container.encodeIfPresent(build, forKey: .build)
        try container.encodeIfPresent(companion, forKey: .companion)
        try container.encode(isCurrentUser, forKey: .isCurrentUser)
        try container.encodeIfPresent(realName, forKey: .realName)
        try container.encodeIfPresent(heroName, forKey: .heroName)
    }
}

/// CloudKit-based friends system with invite codes.
/// Safe without CloudKit entitlements: never calls CKContainer APIs unless
/// the process is signed with iCloud CloudKit services.
@MainActor
final class FriendsManager: ObservableObject {
    // MARK: - Published State
    
    @Published private(set) var myFriendCode: String = ""
    @Published private(set) var friends: [Friend] = []
    @Published private(set) var isCloudKitAvailable: Bool = false
    @Published private(set) var cloudKitError: String?
    @Published var addFriendSheet: Bool = false
    @Published var toast: String?
    /// Meals friends shared with me that I have not added or dismissed yet.
    @Published private(set) var incomingMeals: [IncomingSharedMeal] = []
    
    // MARK: - Private State
    
    /// Nil when the binary lacks CloudKit entitlement (device Personal Team builds).
    private let container: CKContainer?
    private let publicDB: CKDatabase?
    private var myRecordID: CKRecord.ID?
    
    private var friendIds: Set<String> {
        didSet {
            UserDefaults.standard.set(Array(friendIds), forKey: Keys.friendIds)
        }
    }
    
    private enum Keys {
        static let myFriendCode = "friendsManager.myFriendCode"
        static let friendIds = "friendsManager.friendIds"
    }
    
    private enum RecordType {
        static let profile = "UserProfile"
        static let friendship = "Friendship"
        static let challenge = "Challenge"
    }
    
    // MARK: - Init
    
    init() {
        // CKContainer init can trap when CloudKit entitlement is missing or when
        // the specified container doesn't exist. Gate creation on the signed
        // entitlement so Personal Team / HealthKit-only device builds still launch.
        let entitled = Self.hasCloudKitEntitlement()
        
        // Initialize stored properties first
        let savedIds = UserDefaults.standard.stringArray(forKey: Keys.friendIds) ?? []
        self.friendIds = Set(savedIds)
        
        if entitled {
            // Use explicit container identifier matching EmberWatch.entitlements.
            // CKContainer.default() fails when custom container is specified.
            // Container creation is synchronous but may fail if not provisioned.
            let ck = CKContainer(identifier: "iCloud.com.ember.watch")
            self.container = ck
            self.publicDB = ck.publicCloudDatabase
        } else {
            self.container = nil
            self.publicDB = nil
        }
        
        // Load saved friend code or generate new
        if let saved = UserDefaults.standard.string(forKey: Keys.myFriendCode), !saved.isEmpty {
            self.myFriendCode = saved
        } else {
            let code = Self.generateFriendCode()
            self.myFriendCode = code
            UserDefaults.standard.set(code, forKey: Keys.myFriendCode)
        }
        
        // Load cached friends from UserDefaults
        loadCachedFriends()
        
        if !entitled {
            isCloudKitAvailable = false
            cloudKitError = "iCloud unavailable on this build"
        }
    }
    
    /// True when the running binary includes CloudKit in icloud-services.
    /// Must be checked before any CKContainer call — missing entitlement traps.
    private static func hasCloudKitEntitlement() -> Bool {
        guard let task = EmberSecTaskCreateFromSelf(nil) else { return false }
        var error: Unmanaged<CFError>?
        guard let value = EmberSecTaskCopyValueForEntitlement(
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
    
    // MARK: - Setup
    
    /// Check CloudKit availability and publish profile
    func setupCloudKit() async {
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
                
                // TODO: When profile settings UI exists, call updateMyContactInfo here
                // to publish user's email/phone for Contacts-based friend discovery.
                // For now, Contacts matching stays no-op until email/phone are set via
                // a future profile settings screen.
                // Example: await updateMyContactInfo(email: userEmail, phone: userPhone)
                
            case .noAccount:
                isCloudKitAvailable = false
                cloudKitError = "Sign in to iCloud in Settings to add friends"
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
            
            if status == .available {
                await publishMyProfile()
                await fetchFriends()
                await fetchIncomingMeals()
                await cleanupMyStaleChallenges()
                if let publicDB {
                    await AnalyticsService.shared.configure(container: container, database: publicDB)
                }
            }
        } catch {
            isCloudKitAvailable = false
            cloudKitError = "CloudKit error: \(error.localizedDescription)"
        }
    }
    
    /// Update my profile when name/avatar/XP/level/build changes.
    /// `build` is optional so older clients and CloudKit schemas stay compatible.
    func updateMyProfile(name: String, avatarId: String, totalXP: Int, level: Int, build: String? = nil, companion: String? = nil) async {
        guard isCloudKitAvailable, publicDB != nil else { return }
        await publishMyProfile(name: name, avatarId: avatarId, totalXP: totalXP, level: level, build: build, companion: companion)
    }
    
    /// Update my email/phone for contact lookup (enables Contacts-based friend discovery).
    ///
    /// Call this when the user sets their email/phone in profile settings (future feature).
    /// Without email/phone on UserProfile, Contacts-based Add Friend will show "not found"
    /// for all contacts. Invite code flow works independently without these fields.
    ///
    /// - Parameters:
    ///   - email: User's email address (will be lowercased and indexed)
    ///   - phone: User's phone number (digits-only, will be normalized and indexed)
    func updateMyContactInfo(email: String?, phone: String?) async {
        guard isCloudKitAvailable, let publicDB else { return }
        
        // Find existing profile
        let predicate = NSPredicate(format: "friendCode == %@", myFriendCode)
        let query = CKQuery(recordType: RecordType.profile, predicate: predicate)
        
        do {
            let (matchResults, _) = try await publicDB.records(matching: query)
            
            if let (_, existingResult) = matchResults.first,
               let record = try? existingResult.get() {
                if let email = email, !email.isEmpty {
                    record["email"] = email.lowercased() as CKRecordValue
                }
                if let phone = phone, !phone.isEmpty {
                    // Normalize phone: remove non-digits
                    let normalized = phone.components(separatedBy: CharacterSet.decimalDigits.inverted).joined()
                    record["phone"] = normalized as CKRecordValue
                }
                _ = try await publicDB.save(record)
            }
        } catch {
            print("FriendsManager: Failed to update contact info: \(error)")
        }
    }
    
    // MARK: - Add Friend
    
    /// Look up friend by email or phone and add if found
    func addFriend(email: String? = nil, phone: String? = nil) async throws -> Friend {
        guard isCloudKitAvailable, let publicDB else {
            throw FriendError.icloudUnavailable
        }
        
        var predicate: NSPredicate?
        
        if let email = email, !email.isEmpty {
            let normalized = email.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
            predicate = NSPredicate(format: "email == %@", normalized)
        } else if let phone = phone, !phone.isEmpty {
            let normalized = phone.components(separatedBy: CharacterSet.decimalDigits.inverted).joined()
            predicate = NSPredicate(format: "phone == %@", normalized)
        } else {
            throw FriendError.invalidCode
        }
        
        guard let predicate else {
            throw FriendError.invalidCode
        }
        
        let query = CKQuery(recordType: RecordType.profile, predicate: predicate)
        
        do {
            let (matchResults, _) = try await publicDB.records(matching: query, desiredKeys: ["friendCode", "displayName", "avatarId", "totalXP", "level", "weeklyXP", "build", "companion", "realName"])
            
            guard let (recordID, result) = matchResults.first else {
                throw FriendError.notFound
            }
            
            let record = try result.get()
            guard let friendCode = record["friendCode"] as? String else {
                throw FriendError.notFound
            }
            
            guard friendCode != myFriendCode else {
                throw FriendError.cannotAddSelf
            }
            
            guard !friendIds.contains(friendCode) else {
                throw FriendError.alreadyFriends
            }
            
            // Add friendship
            friendIds.insert(friendCode)
            
            // Cache friend locally
            var friend = Friend(
                id: friendCode,
                name: record["displayName"] as? String ?? "Unknown",
                avatarId: record["avatarId"] as? String ?? "classic",
                weeklyXP: record["weeklyXP"] as? Int ?? 0,
                totalXP: record["totalXP"] as? Int ?? 0,
                level: record["level"] as? Int ?? 1,
                lastUpdated: Date(),
                build: record["build"] as? String,
                companion: record["companion"] as? String
            )
            friend = applyNames(friend, record: record)
            
            if !friends.contains(where: { $0.id == friend.id }) {
                friends.append(friend)
                saveCachedFriends()
            }
            
            // Create bidirectional friendship record in CloudKit
            await createFriendship(friendRecordID: recordID)
            
            return friend
        } catch let error as FriendError {
            throw error
        } catch {
            if (error as? CKError)?.code == .networkFailure || (error as? CKError)?.code == .networkUnavailable {
                throw FriendError.networkError
            }
            throw FriendError.notFound
        }
    }
    
    /// Look up friend by code and add if found
    func addFriend(code: String) async throws {
        guard isCloudKitAvailable, let publicDB else {
            throw FriendError.icloudUnavailable
        }
        
        let trimmed = code.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        
        guard !trimmed.isEmpty else {
            throw FriendError.invalidCode
        }
        
        guard trimmed != myFriendCode else {
            throw FriendError.cannotAddSelf
        }
        
        guard !friendIds.contains(trimmed) else {
            throw FriendError.alreadyFriends
        }
        
        // Look up friend's profile in CloudKit
        let predicate = NSPredicate(format: "friendCode == %@", trimmed)
        let query = CKQuery(recordType: RecordType.profile, predicate: predicate)
        
        do {
            let (matchResults, _) = try await publicDB.records(matching: query, desiredKeys: ["friendCode", "displayName", "avatarId", "totalXP", "level", "weeklyXP", "build", "companion", "realName"])
            
            guard let (recordID, result) = matchResults.first else {
                throw FriendError.notFound
            }
            
            let record = try result.get()
            
            // Create friendship
            friendIds.insert(trimmed)
            
            // Cache friend locally
            var friend = Friend(
                id: trimmed,
                name: record["displayName"] as? String ?? "Unknown",
                avatarId: record["avatarId"] as? String ?? "classic",
                weeklyXP: record["weeklyXP"] as? Int ?? 0,
                totalXP: record["totalXP"] as? Int ?? 0,
                level: record["level"] as? Int ?? 1,
                lastUpdated: Date(),
                build: record["build"] as? String,
                companion: record["companion"] as? String
            )
            friend = applyNames(friend, record: record)
            
            if !friends.contains(where: { $0.id == friend.id }) {
                friends.append(friend)
                saveCachedFriends()
            }
            
            // Create bidirectional friendship record in CloudKit
            await createFriendship(friendRecordID: recordID)
            
            showToast("Added \(friend.name)!")
        } catch let error as FriendError {
            throw error
        } catch {
            if (error as? CKError)?.code == .networkFailure || (error as? CKError)?.code == .networkUnavailable {
                throw FriendError.networkError
            }
            throw FriendError.notFound
        }
    }
    
    // MARK: - Refresh
    
    /// Fetch all friends' latest profiles
    func fetchFriends() async {
        guard isCloudKitAvailable, let publicDB, !friendIds.isEmpty else { return }
        
        let predicate = NSPredicate(format: "friendCode IN %@", Array(friendIds))
        let query = CKQuery(recordType: RecordType.profile, predicate: predicate)
        
        do {
            let (matchResults, _) = try await publicDB.records(matching: query, desiredKeys: ["friendCode", "displayName", "avatarId", "totalXP", "level", "weeklyXP", "build", "companion", "realName"])
            
            var updated: [Friend] = []
            for (_, result) in matchResults {
                guard let record = try? result.get() else { continue }
                guard let code = record["friendCode"] as? String else { continue }
                
                var friend = Friend(
                    id: code,
                    name: record["displayName"] as? String ?? "Unknown",
                    avatarId: record["avatarId"] as? String ?? "classic",
                    weeklyXP: record["weeklyXP"] as? Int ?? 0,
                    totalXP: record["totalXP"] as? Int ?? 0,
                    level: record["level"] as? Int ?? 1,
                    lastUpdated: Date(),
                    build: record["build"] as? String,
                    companion: record["companion"] as? String
                )
                friend = applyNames(friend, record: record)
                updated.append(friend)
            }
            
            friends = updated
            saveCachedFriends()
        } catch {
            print("FriendsManager: Failed to fetch friends: \(error)")
        }
    }
    
    // MARK: - Private CloudKit
    
    private func publishMyProfile(name: String? = nil, avatarId: String? = nil, totalXP: Int? = nil, level: Int? = nil, build: String? = nil, companion: String? = nil) async {
        guard let publicDB else { return }
        
        // Get current values from UserDefaults if not provided
        let displayName = name ?? UserDefaults.standard.string(forKey: "emberName") ?? "Unknown"
        let realName = (UserDefaults.standard.string(forKey: Self.realNameKey) ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let avatar = avatarId ?? UserDefaults.standard.string(forKey: "selectedAvatarId") ?? "classic"
        // nil = progress not known by this caller; never default over saved values.
        let xpArg = totalXP
        let lvlArg = level
        let buildRaw = build ?? UserDefaults.standard.string(forKey: "characterManager.build")
        let companionRaw = companion ?? UserDefaults.standard.string(forKey: "companionManager.species")
        
        // Try to find existing profile
        let predicate = NSPredicate(format: "friendCode == %@", myFriendCode)
        let query = CKQuery(recordType: RecordType.profile, predicate: predicate)
        
        do {
            let (matchResults, _) = try await publicDB.records(matching: query)
            
            let record: CKRecord
            if let (existingID, existingResult) = matchResults.first,
               let existingRecord = try? existingResult.get() {
                record = existingRecord
                myRecordID = existingID
            } else {
                // Create new profile
                record = CKRecord(recordType: RecordType.profile)
                record["friendCode"] = myFriendCode as CKRecordValue
            }
            
            record["displayName"] = displayName as CKRecordValue
            record["avatarId"] = avatar as CKRecordValue
            let existingXP = record["totalXP"] as? Int ?? 0
            let existingLevel = record["level"] as? Int ?? 1
            var xp = xpArg ?? existingXP
            var lvl = lvlArg ?? existingLevel
            // Guard: a fresh/defaults value (Lv1, 0 XP) must not overwrite higher saved progress.
            if xp == 0 && lvl <= 1 && (existingXP > 0 || existingLevel > 1) {
                xp = existingXP
                lvl = existingLevel
            }
            record["totalXP"] = xp as CKRecordValue
            record["level"] = lvl as CKRecordValue
            record["weeklyXP"] = 0 as CKRecordValue  // Keep for backward compat, but unused
            record["updatedAt"] = Date() as CKRecordValue
            
            // Core fields first so a missing Phase 2 `build` schema cannot break sync.
            let savedRecord = try await publicDB.save(record)
            myRecordID = savedRecord.recordID
            
            if let buildRaw, !buildRaw.isEmpty {
                savedRecord["build"] = buildRaw as CKRecordValue
                if let withBuild = try? await publicDB.save(savedRecord) {
                    myRecordID = withBuild.recordID
                }
            }

            // Separate save so a schema hiccup on the new field can't break core sync.
            if (savedRecord["realName"] as? String ?? "") != realName {
                savedRecord["realName"] = realName as CKRecordValue
                if let withName = try? await publicDB.save(savedRecord) {
                    myRecordID = withName.recordID
                }
            }

            if let companionRaw, !companionRaw.isEmpty {
                savedRecord["companion"] = companionRaw as CKRecordValue
                if let withCompanion = try? await publicDB.save(savedRecord) {
                    myRecordID = withCompanion.recordID
                }
            }
            
            print("FriendsManager: Published profile for \(myFriendCode) - Lv\(lvl), \(xp) XP")
        } catch {
            print("FriendsManager: Failed to publish profile: \(error)")
        }
    }
    
    private func createFriendship(friendRecordID: CKRecord.ID) async {
        guard let publicDB, let myID = myRecordID else { return }
        
        let friendship = CKRecord(recordType: RecordType.friendship)
        friendship["user1"] = CKRecord.Reference(recordID: myID, action: .none)
        friendship["user2"] = CKRecord.Reference(recordID: friendRecordID, action: .none)
        friendship["createdAt"] = Date() as CKRecordValue
        
        do {
            _ = try await publicDB.save(friendship)
            print("FriendsManager: Created friendship")
        } catch {
            print("FriendsManager: Failed to create friendship: \(error)")
        }
    }
    
    // MARK: - Cache
    
    private func saveCachedFriends() {
        if let data = try? JSONEncoder().encode(friends) {
            UserDefaults.standard.set(data, forKey: "friendsManager.cachedFriends")
        }
    }
    
    private func loadCachedFriends() {
        guard let data = UserDefaults.standard.data(forKey: "friendsManager.cachedFriends"),
              let cached = try? JSONDecoder().decode([Friend].self, from: data) else {
            return
        }
        self.friends = cached
    }
    
    // MARK: - Challenges
    
    /// Send a challenge to a friend (creates CloudKit Challenge record)
    func sendChallenge(to friendId: String) async -> Bool {
        guard isCloudKitAvailable, let publicDB, let myID = myRecordID else {
            return false
        }
        
        // Find friend's record
        let predicate = NSPredicate(format: "friendCode == %@", friendId)
        let query = CKQuery(recordType: RecordType.profile, predicate: predicate)
        
        do {
            let (matchResults, _) = try await publicDB.records(matching: query)
            guard let (friendRecordID, _) = matchResults.first else {
                print("FriendsManager: Friend record not found for challenge")
                return false
            }
            
            // Create challenge record
            let challenge = CKRecord(recordType: RecordType.challenge)
            challenge["challenger"] = CKRecord.Reference(recordID: myID, action: .none)
            challenge["challenged"] = CKRecord.Reference(recordID: friendRecordID, action: .none)
            challenge["challengerCode"] = myFriendCode as CKRecordValue
            challenge["challengedCode"] = friendId as CKRecordValue
            challenge["createdAt"] = Date() as CKRecordValue
            challenge["status"] = "pending" as CKRecordValue
            
            _ = try await publicDB.save(challenge)
            print("FriendsManager: Challenge sent to \(friendId)")
            return true
        } catch {
            print("FriendsManager: Failed to send challenge: \(error)")
            return false
        }
    }
    
    /// Fetch pending challenges sent to me
    func fetchReceivedChallenges() async -> [(challengeId: CKRecord.ID, fromCode: String, fromName: String, date: Date)] {
        guard isCloudKitAvailable, let publicDB, let myID = myRecordID else {
            return []
        }
        
        let challengedRef = CKRecord.Reference(recordID: myID, action: .none)
        let predicate = NSPredicate(format: "challenged == %@ AND status == %@", challengedRef, "pending")
        let query = CKQuery(recordType: RecordType.challenge, predicate: predicate)
        
        do {
            let (matchResults, _) = try await publicDB.records(matching: query)
            var challenges: [(CKRecord.ID, String, String, Date)] = []
            
            for (recordID, result) in matchResults {
                guard let record = try? result.get() else { continue }
                guard let fromCode = record["challengerCode"] as? String else { continue }
                let date = record["createdAt"] as? Date ?? Date()
                // Hide accepted/dismissed and stale (older than 7 days) challenges.
                if handledChallengeIds.contains(recordID.recordName) || date < Date().addingTimeInterval(-Self.challengeMaxAge) {
                    continue
                }
                
                // Look up challenger's name
                let namePredicate = NSPredicate(format: "friendCode == %@", fromCode)
                let nameQuery = CKQuery(recordType: RecordType.profile, predicate: namePredicate)
                let (nameResults, _) = try await publicDB.records(matching: nameQuery, desiredKeys: ["displayName", "realName"])
                
                let nameRecord = try? nameResults.first?.1.get()
                let name = friends.first(where: { $0.id == fromCode })?.name
                    ?? (nameRecord?["realName"] as? String).flatMap { $0.isEmpty ? nil : $0 }
                    ?? (nameRecord?["displayName"] as? String) ?? "Unknown"
                challenges.append((recordID, fromCode, name, date))
            }
            
            // One card per challenger (newest), so repeats don't pile up.
            var seen = Set<String>()
            return challenges
                .sorted { $0.3 > $1.3 }
                .filter { seen.insert($0.1).inserted }
        } catch {
            print("FriendsManager: Failed to fetch challenges: \(error)")
            return []
        }
    }
    
    /// Accept a challenge (marks it completed)
    func acceptChallenge(_ challengeId: CKRecord.ID) async -> Bool {
        // Hide locally right away: only the challenger can edit the record in the public DB.
        markChallengeHandled(challengeId.recordName)
        guard isCloudKitAvailable, let publicDB else {
            return true
        }
        
        do {
            let record = try await publicDB.record(for: challengeId)
            record["status"] = "completed" as CKRecordValue
            record["completedAt"] = Date() as CKRecordValue
            _ = try await publicDB.save(record)
            print("FriendsManager: Challenge accepted")
            return true
        } catch {
            print("FriendsManager: Failed to accept challenge on server (hidden locally): \(error)")
            return true
        }
    }
    
    // MARK: - Helpers
    
    private static func generateFriendCode() -> String {
        // Generate 8-char readable code (no ambiguous chars: 0O, 1Il, etc)
        let chars = "23456789ABCDEFGHJKLMNPQRSTUVWXYZ"
        var code = ""
        for _ in 0..<8 {
            code.append(chars.randomElement()!)
        }
        return code
    }
    
    private func showToast(_ message: String) {
        toast = message
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) { [weak self] in
            if self?.toast == message {
                self?.toast = nil
            }
        }
    }
}

// MARK: - Errors

enum FriendError: LocalizedError {
    case invalidCode
    case cannotAddSelf
    case alreadyFriends
    case notFound
    case networkError
    case icloudUnavailable
    
    var errorDescription: String? {
        switch self {
        case .invalidCode:
            return "Please enter a friend code"
        case .cannotAddSelf:
            return "You can't add yourself"
        case .alreadyFriends:
            return "Already friends"
        case .notFound:
            return "Friend code not found"
        case .networkError:
            return "Network error. Try again."
        case .icloudUnavailable:
            return "iCloud unavailable"
        }
    }
}

// MARK: - Challenge housekeeping

extension FriendsManager {
    static let challengeMaxAge: TimeInterval = 7 * 24 * 3600
    private static let handledChallengesKey = "friendsManager.handledChallenges"

    var handledChallengeIds: Set<String> {
        Set(UserDefaults.standard.stringArray(forKey: Self.handledChallengesKey) ?? [])
    }

    func markChallengeHandled(_ recordName: String) {
        var ids = handledChallengeIds
        ids.insert(recordName)
        UserDefaults.standard.set(Array(ids), forKey: Self.handledChallengesKey)
    }

    /// Deletes pending Challenge records *I created* that are older than 7 days.
    /// Only the creator can delete in the public DB; failures are ignored.
    func cleanupMyStaleChallenges() async {
        guard isCloudKitAvailable, let publicDB, let myID = myRecordID else { return }
        let ref = CKRecord.Reference(recordID: myID, action: .none)
        let query = CKQuery(recordType: "Challenge", predicate: NSPredicate(format: "challenger == %@", ref))
        do {
            let (results, _) = try await publicDB.records(matching: query, desiredKeys: ["createdAt", "status"], resultsLimit: 200)
            let cutoff = Date().addingTimeInterval(-Self.challengeMaxAge)
            let stale = results.compactMap { id, r -> CKRecord.ID? in
                guard let rec = try? r.get() else { return nil }
                let created = rec["createdAt"] as? Date ?? rec.creationDate ?? Date()
                let status = rec["status"] as? String ?? "pending"
                return (status == "pending" && created < cutoff) ? id : nil
            }
            guard !stale.isEmpty else { return }
            let (_, deleteResults) = try await publicDB.modifyRecords(saving: [], deleting: stale)
            let deleted = deleteResults.values.filter { (try? $0.get()) != nil }.count
            print("FriendsManager: deleted \(deleted) of \(stale.count) stale challenges I sent")
        } catch {
            print("FriendsManager: stale challenge cleanup skipped: \(error)")
        }
    }
}

// MARK: - Real names

extension FriendsManager {
    /// UserDefaults key for my real name (set in Profile / Quests prompt).
    static let realNameKey = "profile.realName"
    private static let contactNamesKey = "friendsManager.contactNames"

    private var contactNames: [String: String] {
        get { UserDefaults.standard.dictionary(forKey: Self.contactNamesKey) as? [String: String] ?? [:] }
        set { UserDefaults.standard.set(newValue, forKey: Self.contactNamesKey) }
    }

    /// Display name priority: their published real name, then contact name, then hero name.
    fileprivate func applyNames(_ friend: Friend, record: CKRecord) -> Friend {
        var f = friend
        let hero = (record["displayName"] as? String) ?? friend.name
        let real = (record["realName"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)
        f.heroName = hero
        f.realName = (real?.isEmpty == false) ? real : nil
        f.name = f.realName ?? contactNames[friend.id] ?? hero
        return f
    }

    /// Remember the Contacts name for a friend added from Contacts.
    func setContactName(_ name: String, for friendId: String) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        var names = contactNames
        names[friendId] = trimmed
        contactNames = names
        if let i = friends.firstIndex(where: { $0.id == friendId }), friends[i].realName == nil {
            friends[i].name = trimmed
            saveCachedFriends()
        }
    }

    /// Save my real name locally and publish it to my friend profile.
    func setMyRealName(_ name: String) async {
        UserDefaults.standard.set(name.trimmingCharacters(in: .whitespacesAndNewlines), forKey: Self.realNameKey)
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        objectWillChange.send()
        guard isCloudKitAvailable, let publicDB else { return }
        do {
            let record: CKRecord
            if let myRecordID {
                record = try await publicDB.record(for: myRecordID)
            } else {
                let query = CKQuery(recordType: "UserProfile", predicate: NSPredicate(format: "friendCode == %@", myFriendCode))
                let (results, _) = try await publicDB.records(matching: query)
                guard let found = try results.first?.1.get() else { return }
                record = found
            }
            record["realName"] = trimmed as CKRecordValue
            let saved = try await publicDB.save(record)
            myRecordID = saved.recordID
        } catch {
            print("FriendsManager: setMyRealName failed: \(error)")
        }
    }
}

// MARK: - Meal sharing

extension FriendsManager {
    /// Shared meals ride on the `UserProfile` record type so they can use its existing
    /// queryable `friendCode` index (no dashboard schema change needed). Real profiles
    /// never use the `meal:` prefix, so friend lookups are unaffected. New fields are
    /// created just-in-time in the development environment.
    private static let mealCodePrefix = "meal:"
    private static let handledMealsKey = "mealShare.handledIds"
    private static let notifiedMealsKey = "mealShare.notifiedIds"

    var myShareCode: String { myFriendCode }

    private var handledMealIds: Set<String> {
        get { Set(UserDefaults.standard.stringArray(forKey: Self.handledMealsKey) ?? []) }
        set { UserDefaults.standard.set(Array(newValue), forKey: Self.handledMealsKey) }
    }

    /// Sends one record per recipient. Returns number delivered; throws if none were.
    func shareMeal(_ payload: SharedMealPayload, to friendCodes: [String]) async throws -> Int {
        guard isCloudKitAvailable, let publicDB else { throw FriendError.icloudUnavailable }
        guard !myFriendCode.isEmpty else { throw FriendError.icloudUnavailable }
        let data = try JSONEncoder().encode(payload)
        guard let json = String(data: data, encoding: .utf8) else { throw FriendError.networkError }
        var sent = 0
        var lastError: Error?
        for code in friendCodes {
            let record = CKRecord(recordType: "UserProfile")
            record["friendCode"] = (Self.mealCodePrefix + code) as CKRecordValue
            record["displayName"] = payload.senderName as CKRecordValue
            record["mealFromCode"] = myFriendCode as CKRecordValue
            record["mealPayload"] = json as CKRecordValue
            record["mealCreatedAt"] = Date() as CKRecordValue
            do {
                _ = try await publicDB.save(record)
                sent += 1
            } catch {
                print("FriendsManager: shareMeal failed for \(code): \(error)")
                lastError = error
            }
        }
        if sent == 0 {
            if let ck = lastError as? CKError, ck.code == .networkFailure || ck.code == .networkUnavailable {
                throw FriendError.networkError
            }
            throw lastError ?? FriendError.networkError
        }
        return sent
    }

    /// Fetches pending shared meals addressed to me. Posts a local notification for new ones.
    func fetchIncomingMeals(notify: Bool = true) async {
        guard isCloudKitAvailable, let publicDB, !myFriendCode.isEmpty else { return }
        let predicate = NSPredicate(format: "friendCode == %@", Self.mealCodePrefix + myFriendCode)
        let query = CKQuery(recordType: "UserProfile", predicate: predicate)
        do {
            let (results, _) = try await publicDB.records(
                matching: query,
                desiredKeys: ["displayName", "mealFromCode", "mealPayload", "mealCreatedAt"],
                resultsLimit: 50
            )
            let handled = handledMealIds
            var meals: [IncomingSharedMeal] = []
            for (recordID, result) in results {
                guard let record = try? result.get(),
                      !handled.contains(recordID.recordName),
                      let json = record["mealPayload"] as? String,
                      let data = json.data(using: .utf8),
                      let payload = try? JSONDecoder().decode(SharedMealPayload.self, from: data) else { continue }
                let fromCode = record["mealFromCode"] as? String ?? ""
                var sender = payload.senderName.trimmingCharacters(in: .whitespacesAndNewlines)
                let senderFriend = friends.first(where: { $0.id == fromCode })
                if let real = senderFriend?.realName {
                    sender = real
                } else if sender.isEmpty {
                    sender = senderFriend?.name ?? "A friend"
                }
                meals.append(IncomingSharedMeal(
                    id: recordID.recordName,
                    fromCode: fromCode,
                    senderName: sender,
                    sentAt: record["mealCreatedAt"] as? Date ?? record.creationDate ?? Date(),
                    payload: payload
                ))
            }
            meals.sort { $0.sentAt > $1.sentAt }
            incomingMeals = meals
            if notify { postMealNotifications(for: meals) }
        } catch {
            // Before the first meal is ever shared the fields may not exist yet; treat as empty.
            print("FriendsManager: fetchIncomingMeals failed: \(error)")
        }
    }

    /// Marks a shared meal as added or dismissed (stored on this device) and removes it from the inbox.
    func markMealHandled(_ id: String) {
        var handled = handledMealIds
        handled.insert(id)
        handledMealIds = handled
        incomingMeals.removeAll { $0.id == id }
    }

    private func postMealNotifications(for meals: [IncomingSharedMeal]) {
        var notified = Set(UserDefaults.standard.stringArray(forKey: Self.notifiedMealsKey) ?? [])
        let fresh = meals.filter { !notified.contains($0.id) }
        guard !fresh.isEmpty else { return }
        fresh.forEach { notified.insert($0.id) }
        UserDefaults.standard.set(Array(notified), forKey: Self.notifiedMealsKey)
        let center = UNUserNotificationCenter.current()
        center.requestAuthorization(options: [.alert, .sound, .badge]) { granted, _ in
            guard granted else { return }
            for meal in fresh {
                let content = UNMutableNotificationContent()
                content.title = "\(meal.senderName) shared \(meal.payload.mealName)"
                content.body = meal.payload.note.isEmpty
                    ? "Open Food to add it to your log."
                    : meal.payload.note
                content.sound = .default
                let request = UNNotificationRequest(identifier: "sharedMeal.\(meal.id)", content: content, trigger: nil)
                center.add(request)
            }
        }
    }
}
