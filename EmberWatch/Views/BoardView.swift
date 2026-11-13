import SwiftUI
import CloudKit

struct BoardEntry: Identifiable {
    let id: String
    let name: String
    let level: Int
    let xp: Int
    let isCurrentUser: Bool
    var buildName: String? = nil
    var companionSpecies: CompanionSpecies? = nil
}

struct BoardView: View {
    @EnvironmentObject var levelManager: LevelManager
    @EnvironmentObject var sparksManager: SparksManager
    @EnvironmentObject var friendsManager: FriendsManager
    @EnvironmentObject var avatarManager: AvatarManager
    @EnvironmentObject var characterManager: CharacterManager
    @EnvironmentObject var companionManager: CompanionManager
    
    @State private var showAddFriend = false
    @State private var showProfileSettings = false
    @State private var showCharacterSheet = false
    @State private var showLookAndShop = false
    @State private var receivedChallenges: [(challengeId: CKRecord.ID, fromCode: String, fromName: String, date: Date)] = []
    
    private var allEntries: [BoardEntry] {
        var entries: [BoardEntry] = []
        
        // Current user
        let userName = !myRealName.isEmpty ? myRealName : (avatarManager.emberName.isEmpty ? "You" : avatarManager.emberName)
        entries.append(BoardEntry(
            id: "you",
            name: userName,
            level: levelManager.level,
            xp: levelManager.totalXP,
            isCurrentUser: true,
            buildName: characterManager.selectedBuild?.uppercaseName,
            companionSpecies: companionManager.selectedSpecies
        ))
        
        // Real friends
        for friend in friendsManager.friends {
            entries.append(BoardEntry(
                id: friend.id,
                name: friend.name,
                level: friend.level,
                xp: friend.totalXP,
                isCurrentUser: false,
                buildName: BuildKind.parse(friend.build)?.uppercaseName,
                companionSpecies: CompanionSpecies.parse(friend.companion)
            ))
        }
        
        return entries
    }
    
    @AppStorage("profile.realName") private var myRealName: String = ""
    @State private var realNameDraft: String = ""

    /// Light prompt so friends see a real name instead of the hero name.
    private var realNamePromptCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("What should friends call you?")
                .font(.headline)
                .foregroundColor(EmberColors.cream)
            Text("Friends see your real name instead of your hero's name.")
                .font(.caption)
                .foregroundColor(EmberColors.cream.opacity(0.6))
            HStack {
                TextField("Your name", text: $realNameDraft)
                    .textInputAutocapitalization(.words)
                    .padding(10)
                    .background(RoundedRectangle(cornerRadius: 10).fill(EmberColors.dusk))
                    .foregroundColor(EmberColors.cream)
                Button("Save") {
                    let name = realNameDraft.trimmingCharacters(in: .whitespacesAndNewlines)
                    guard !name.isEmpty else { return }
                    Task { await friendsManager.setMyRealName(name) }
                }
                .font(.subheadline.weight(.semibold))
                .foregroundColor(EmberColors.ember)
                .disabled(realNameDraft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
        .padding(14)
        .background(RoundedRectangle(cornerRadius: 12).fill(EmberColors.lightPlum))
    }

    private var rankedBoard: [BoardEntry] {
        allEntries.sorted { lhs, rhs in
            if lhs.level != rhs.level { return lhs.level > rhs.level }
            return lhs.xp > rhs.xp
        }
    }
    
    private var userRank: Int {
        (rankedBoard.firstIndex(where: \.isCurrentUser) ?? 0) + 1
    }
    
    var body: some View {
        NavigationView {
            ZStack {
                EmberColors.dusk
                    .ignoresSafeArea()
                
                ScrollView {
                    VStack(spacing: 16) {
                        if let error = friendsManager.cloudKitError {
                            HStack(spacing: 8) {
                                Image(systemName: "exclamationmark.icloud.fill")
                                    .foregroundColor(EmberColors.ember)
                                Text(error)
                                    .font(.subheadline)
                                    .foregroundColor(EmberColors.cream)
                                Spacer()
                            }
                            .padding(12)
                            .background(
                                RoundedRectangle(cornerRadius: 12)
                                    .fill(EmberColors.lightPlum)
                            )
                        }
                        
                        if !receivedChallenges.isEmpty {
                            challengesCard
                        }
                        
                        if myRealName.isEmpty {
                            realNamePromptCard
                        }

                        WeeklyProgressView(isPresented: .constant(false), embedded: true)

                        weeklyBoardCard
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 8)
                    .padding(.bottom, 16)
                }
                .refreshable {
                    await friendsManager.fetchFriends()
                    receivedChallenges = await friendsManager.fetchReceivedChallenges()
                }
            }
            .navigationTitle("Progress")
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Menu {
                        Button { showCharacterSheet = true; AnalyticsService.track("Board.characterSheet", opensScreen: true) } label: {
                            Label("Hero & Stats", systemImage: "shield.lefthalf.filled")
                        }
                        Button { showLookAndShop = true; AnalyticsService.track("Board.lookAndShop", opensScreen: true) } label: {
                            Label("Shop", systemImage: "bag.fill")
                        }
                    } label: {
                        Image(systemName: "shield.lefthalf.filled")
                            .foregroundColor(EmberColors.ember)
                    }
                    .accessibilityLabel("Hero and shop")
                }
            }
            .sheet(isPresented: $showCharacterSheet, onDismiss: { AnalyticsService.endScreen("Board.characterSheet") }) {
                CharacterSheetView(isPresented: $showCharacterSheet)
                    .environmentObject(characterManager)
                    .environmentObject(levelManager)
                    .environmentObject(avatarManager)
                    .environmentObject(companionManager)
                    .environmentObject(sparksManager)
            }
            .sheet(isPresented: $showLookAndShop, onDismiss: { AnalyticsService.endScreen("Board.lookAndShop") }) {
                AvatarPickerView()
                    .environmentObject(avatarManager)
                    .environmentObject(levelManager)
                    .environmentObject(sparksManager)
                    .environmentObject(companionManager)
                    .environmentObject(characterManager)
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbarColorScheme(.light, for: .navigationBar)
            .toolbarBackground(EmberColors.dusk, for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
            .onAppear {
                syncBoardRankAndSparks()
                Task {
                    receivedChallenges = await friendsManager.fetchReceivedChallenges()
                }
            }
            .onChange(of: levelManager.level) { _, _ in
                syncBoardRankAndSparks()
            }
            .onChange(of: levelManager.totalXP) { _, _ in
                syncBoardRankAndSparks()
            }
        }
        .navigationViewStyle(.stack)
    }
    
    private func syncBoardRankAndSparks() {
        levelManager.updateBoardRank(userRank)
        _ = sparksManager.earnBoardFirstIfEligible(rank: userRank)
    }
    
    private var myFriendCodeCard: some View {
        VStack(spacing: 12) {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text("My Friend Code")
                        .font(.caption)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                        .foregroundColor(EmberColors.cream.opacity(0.7))
                    
                    Text(friendsManager.myFriendCode)
                        .font(.system(size: 28, weight: .bold, design: .monospaced))
                        .foregroundColor(EmberColors.ember)
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                }
                
                Spacer()
                
                HStack(spacing: 8) {
                    Button {
                        showProfileSettings = true; AnalyticsService.track("Board.profileSettings", opensScreen: true)
                    } label: {
                        Image(systemName: "person.crop.circle")
                            .font(.title3)
                            .foregroundColor(EmberColors.ember)
                            .padding(10)
                            .background(Circle().fill(EmberColors.dusk))
                    }
                    .accessibilityLabel("Edit profile")
                    
                    Button {
                        UIPasteboard.general.string = friendsManager.myFriendCode
                        friendsManager.toast = "Code copied!"
                        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
                            friendsManager.toast = nil
                        }
                    } label: {
                        Image(systemName: "doc.on.doc.fill")
                            .font(.title3)
                            .foregroundColor(EmberColors.ember)
                            .padding(10)
                            .background(Circle().fill(EmberColors.dusk))
                    }
                    
                    Button {
                        shareCode()
                    } label: {
                        Image(systemName: "square.and.arrow.up")
                            .font(.title3)
                            .foregroundColor(EmberColors.ember)
                            .padding(10)
                            .background(Circle().fill(EmberColors.dusk))
                    }
                }
            }
            
            Button {
                showAddFriend = true; AnalyticsService.track("Board.addFriend", opensScreen: true)
            } label: {
                HStack {
                    Image(systemName: "person.badge.plus")
                    Text("Add Friend")
                        .font(.headline)
                }
                .foregroundColor(EmberColors.cream)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 12)
                .background(
                    RoundedRectangle(cornerRadius: 12)
                        .fill(EmberColors.ember)
                )
            }
        }
        .padding()
        .background(
            RoundedRectangle(cornerRadius: 16)
                .fill(EmberColors.lightPlum)
        )
        .sheet(isPresented: $showAddFriend, onDismiss: { AnalyticsService.endScreen("Board.addFriend") }) {
            AddFriendView()
                .environmentObject(friendsManager)
        }
        .sheet(isPresented: $showProfileSettings, onDismiss: { AnalyticsService.endScreen("Board.profileSettings") }) {
            ProfileSettingsView(isPresented: $showProfileSettings)
                .environmentObject(friendsManager)
                .environmentObject(characterManager)
                .environmentObject(companionManager)
                .environmentObject(avatarManager)
                .environmentObject(levelManager)
        }
        .overlay(alignment: .top) {
            if let toast = friendsManager.toast {
                Text(toast)
                    .font(.subheadline.weight(.semibold))
                    .foregroundColor(EmberColors.ink)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 8)
                    .background(Capsule().fill(EmberColors.gold))
                    .offset(y: -40)
                    .transition(.opacity)
            }
        }
    }
    
    private func shareCode() {
        let message = "Add me on EmberWatch! My friend code is \(friendsManager.myFriendCode)"
        let activityVC = UIActivityViewController(
            activityItems: [message],
            applicationActivities: nil
        )
        
        if let windowScene = UIApplication.shared.connectedScenes.first as? UIWindowScene,
           let rootViewController = windowScene.windows.first?.rootViewController {
            rootViewController.present(activityVC, animated: true)
        }
    }
    
    private var challengesCard: some View {
        VStack(spacing: 12) {
            HStack {
                Text("Challenges")
                    .font(.headline)
                    .foregroundColor(EmberColors.cream)
                Spacer()
            }
            
            ForEach(receivedChallenges, id: \.challengeId) { challenge in
                HStack(spacing: 12) {
                    Image(systemName: "bolt.circle.fill")
                        .font(.title2)
                        .foregroundColor(EmberColors.ember)
                    
                    VStack(alignment: .leading, spacing: 2) {
                        Text("\(challenge.fromName) challenged you!")
                            .font(.subheadline.weight(.semibold))
                            .foregroundColor(EmberColors.cream)
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                        Text(timeAgo(challenge.date))
                            .font(.caption)
                            .foregroundColor(EmberColors.cream.opacity(0.6))
                    }
                    
                    Spacer()
                    
                    Button {
                        Task {
                            let accepted = await friendsManager.acceptChallenge(challenge.challengeId)
                            if accepted {
                                _ = sparksManager.earnChallenge(friendId: challenge.fromCode)
                                receivedChallenges = await friendsManager.fetchReceivedChallenges()
                            }
                        }
                    } label: {
                        Text("Accept")
                            .font(.caption.weight(.semibold))
                            .lineLimit(1)
                            .fixedSize()
                            .foregroundColor(EmberColors.ink)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6)
                            .background(
                                Capsule()
                                    .fill(EmberColors.ember)
                            )
                    }
                }
                .padding(12)
                .background(
                    RoundedRectangle(cornerRadius: 12)
                        .fill(EmberColors.dusk.opacity(0.5))
                )
            }
        }
        .padding()
        .background(
            RoundedRectangle(cornerRadius: 16)
                .fill(EmberColors.lightPlum)
        )
    }
    
    private func timeAgo(_ date: Date) -> String {
        let seconds = Date().timeIntervalSince(date)
        if seconds < 60 {
            return "Just now"
        } else if seconds < 3600 {
            let minutes = Int(seconds / 60)
            return "\(minutes)m ago"
        } else if seconds < 86400 {
            let hours = Int(seconds / 3600)
            return "\(hours)h ago"
        } else {
            let days = Int(seconds / 86400)
            return "\(days)d ago"
        }
    }
    
    private var weeklyBoardCard: some View {
        VStack(spacing: 0) {
            Text("This Week")
                .font(.headline)
                .foregroundColor(EmberColors.cream)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding()
            
            if friendsManager.friends.isEmpty {
                VStack(spacing: 16) {
                    Image(systemName: "person.2.slash")
                        .font(.system(size: 40))
                        .foregroundColor(EmberColors.cream.opacity(0.3))
                    
                    Text(friendsManager.isCloudKitAvailable ? "No friends yet" : "Friends need iCloud")
                        .font(.headline)
                        .foregroundColor(EmberColors.cream)
                    
                    Text(
                        friendsManager.isCloudKitAvailable
                            ? "Share your code or add a friend to start competing"
                            : (friendsManager.cloudKitError ?? "iCloud unavailable — local friend code still works for sharing")
                    )
                        .font(.subheadline)
                        .foregroundColor(EmberColors.cream.opacity(0.6))
                        .multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 40)
                .padding(.horizontal)
            } else {
                ForEach(Array(rankedBoard.enumerated()), id: \.element.id) { index, entry in
                    LeaderboardRow(
                        rank: index + 1,
                        name: entry.name,
                        level: entry.level,
                        xp: entry.xp,
                        isCurrentUser: entry.isCurrentUser,
                        buildName: entry.buildName,
                        companionSpecies: entry.companionSpecies,
                        onChallenge: {
                            AnalyticsService.track("Board.challenge")
                            Task {
                                let sent = await friendsManager.sendChallenge(to: entry.id)
                                if sent {
                                    _ = sparksManager.earnChallenge(friendId: entry.id)
                                }
                            }
                        }
                    )
                    
                    if index < rankedBoard.count - 1 {
                        Divider()
                            .background(EmberColors.cream.opacity(0.1))
                            .padding(.horizontal)
                    }
                }
            }
        }
        .background(
            RoundedRectangle(cornerRadius: 16)
                .fill(EmberColors.lightPlum)
        )
    }
}

struct LeaderboardRow: View {
    let rank: Int
    let name: String
    let level: Int
    let xp: Int
    let isCurrentUser: Bool
    var buildName: String? = nil
    var companionSpecies: CompanionSpecies? = nil
    var onChallenge: (() -> Void)? = nil
    
    /// Soft teal that sits against dusk/plum without reading as medal bronze.
    private static let teal = Color(hex: "#5EC8C0")
    
    private var levelLine: String {
        if let buildName, !buildName.isEmpty {
            return "LVL \(level) · \(buildName)"
        }
        return "Level \(level)"
    }
    
    var body: some View {
        HStack(spacing: 12) {
            RankMark(rank: rank)

            if let companionSpecies {
                CompanionStageIcon(
                    species: companionSpecies,
                    stage: CompanionStage.current(forLevel: level),
                    size: 28
                )
            }
            
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 8) {
                    Text(name)
                        .font(.headline)
                        .foregroundColor(EmberColors.cream)
                    
                    if isCurrentUser {
                        Text("(You)")
                            .font(.caption)
                            .foregroundColor(EmberColors.ember)
                    }
                }
                
                HStack(spacing: 12) {
                    Text(levelLine)
                        .font(.subheadline)
                        .foregroundColor(EmberColors.cream.opacity(0.7))
                    
                    Label("\(xp) XP", systemImage: "star.fill")
                        .font(.subheadline)
                        .foregroundColor(EmberColors.cream.opacity(0.7))
                }
            }
            
            Spacer(minLength: 4)
            
            if !isCurrentUser {
                Button(action: { onChallenge?() }) {
                    HStack(spacing: 3) {
                        Image(systemName: "bolt.fill")
                            .font(.system(size: 8, weight: .bold))
                        Text("Challenge")
                            .font(.system(size: 10, weight: .semibold))
                    }
                    .foregroundColor(EmberColors.ink)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 3)
                    .background(
                        Capsule()
                            .fill(EmberColors.ember)
                    )
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .background(
            isCurrentUser ? EmberColors.dusk.opacity(0.5) : Color.clear
        )
    }
}

/// Ember-branded rank marks (no medals).
struct RankMark: View {
    let rank: Int
    
    private static let teal = Color(hex: "#5EC8C0")
    
    var body: some View {
        ZStack {
            Circle()
                .fill(backgroundFill)
                .frame(width: 32, height: 32)
            
            Circle()
                .strokeBorder(accent.opacity(rank <= 3 ? 0.55 : 0.25), lineWidth: 1)
                .frame(width: 32, height: 32)
            
            Group {
                switch rank {
                case 1:
                    Image(systemName: "flame.fill")
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(accent)
                case 2:
                    Image(systemName: "sparkles")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(accent)
                case 3:
                    Image(systemName: "drop.fill")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(accent)
                default:
                    Text("\(rank)")
                        .font(.system(size: 13, weight: .bold, design: .rounded))
                        .foregroundColor(EmberColors.cream.opacity(0.75))
                }
            }
        }
        .frame(width: 36, height: 36)
        .accessibilityLabel("Rank \(rank)")
    }
    
    private var accent: Color {
        switch rank {
        case 1: return EmberColors.ember
        case 2: return EmberColors.gold
        case 3: return Self.teal
        default: return EmberColors.cream.opacity(0.7)
        }
    }
    
    private var backgroundFill: Color {
        switch rank {
        case 1: return EmberColors.ember.opacity(0.22)
        case 2: return EmberColors.gold.opacity(0.16)
        case 3: return Self.teal.opacity(0.16)
        default: return EmberColors.dusk.opacity(0.55)
        }
    }
}
