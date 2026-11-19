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
}
