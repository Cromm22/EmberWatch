import SwiftUI
import UIKit

struct ShareView: View {
    @EnvironmentObject var healthKitManager: HealthKitManager
    @EnvironmentObject var foodDataManager: FoodDataManager
    @EnvironmentObject var calorieGoalManager: CalorieGoalManager
    @EnvironmentObject var avatarManager: AvatarManager
    @EnvironmentObject var levelManager: LevelManager
    @EnvironmentObject var friendsManager: FriendsManager
    @EnvironmentObject var sparksManager: SparksManager
    @EnvironmentObject var companionManager: CompanionManager
    @EnvironmentObject var characterManager: CharacterManager
    
    @State private var challengeToast: String?
    @State private var friendCodeInput = ""
    @State private var addStatus: (ok: Bool, text: String)?
    @State private var isAddingFriend = false
    
    var body: some View {
        NavigationView {
            ZStack {
                EmberColors.dusk
                    .ignoresSafeArea()
                
                ScrollView {
                    VStack(spacing: 20) {
                        shareCardPreview
                        
                        friendCodeSection
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 8)
                    .padding(.bottom, 16)
                }
                
                if let challengeToast {
                    VStack {
                        Spacer()
                        Text(challengeToast)
                            .font(.subheadline.weight(.semibold))
                            .foregroundColor(EmberColors.ink)
                            .padding(.horizontal, 16)
                            .padding(.vertical, 10)
                            .background(Capsule().fill(EmberColors.gold))
                            .padding(.bottom, 24)
                    }
                    .transition(.opacity)
                }
            }
            .navigationTitle("Share")
            .navigationBarTitleDisplayMode(.inline)
            .toolbarColorScheme(.light, for: .navigationBar)
            .toolbarBackground(EmberColors.dusk, for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
        }
        .navigationViewStyle(.stack)
    }
    
    private var shareCardPreview: some View {
        ShareCard(
            level: levelManager.level,
            xp: levelManager.totalXP,
            goal: Int(calorieGoalManager.dailyCalorieGoal),
            burned: Int(healthKitManager.totalCaloriesBurned),
            eaten: Int(foodDataManager.totalCaloriesConsumed),
            remaining: Int(calorieGoalManager.calculateRemainingCalories(
                burned: healthKitManager.totalCaloriesBurned,
                consumed: foodDataManager.totalCaloriesConsumed
            )),
            avatarStyle: avatarManager.selectedStyle,
            companionSpecies: companionManager.selectedSpecies,
            companionStage: companionManager.stage(forLevel: levelManager.level),
            companionTier: companionManager.tier(forLevel: levelManager.level),
            heroImageName: characterManager.selectedBuild?.heroImageName,
            heroAccessibilityName: characterManager.selectedBuild?.displayName ?? "Hero"
        )
    }
    
    private var friendCodeSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Your friend code")
                .font(.headline)
                .foregroundColor(EmberColors.cream)
            HStack(spacing: 10) {
                Text(friendsManager.myFriendCode.isEmpty ? "…" : friendsManager.myFriendCode)
                    .font(.system(size: 26, weight: .bold, design: .monospaced))
                    .foregroundColor(EmberColors.ember)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .textSelection(.enabled)
                Spacer()
                Button {
                    UIPasteboard.general.string = friendsManager.myFriendCode
                    AnalyticsService.track("Share.copyFriendCode")
                    flash("Code copied")
                } label: {
                    Label("Copy", systemImage: "doc.on.doc")
                        .font(.subheadline.weight(.semibold))
                        .lineLimit(1)
                        .fixedSize()
                }
                .buttonStyle(.bordered)
                .tint(EmberColors.ember)
                ShareLink(item: "Add me on EmberWatch! My friend code is \(friendsManager.myFriendCode)") {
                    Image(systemName: "square.and.arrow.up")
                        .font(.subheadline.weight(.semibold))
                }
                .buttonStyle(.bordered)
                .tint(EmberColors.ember)
                .simultaneousGesture(TapGesture().onEnded { AnalyticsService.track("Share.shareFriendCode") })
                .accessibilityLabel("Share friend code")
            }
            .padding()
            .background(RoundedRectangle(cornerRadius: 14).fill(EmberColors.lightPlum))

            Text("Add a friend")
                .font(.headline)
                .foregroundColor(EmberColors.cream)
            VStack(alignment: .leading, spacing: 10) {
                TextField("Enter friend code", text: $friendCodeInput)
                    .textInputAutocapitalization(.characters)
                    .autocorrectionDisabled()
                    .font(.system(.body, design: .monospaced))
                    .padding(12)
                    .background(RoundedRectangle(cornerRadius: 12).fill(EmberColors.dusk))
                    .onChange(of: friendCodeInput) { _, _ in addStatus = nil }
                Button(action: addFriendByCode) {
                    HStack {
                        if isAddingFriend { ProgressView().tint(.white) }
                        Text("Add Friend").font(.headline)
                    }
                    .foregroundColor(.white)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
                    .background(RoundedRectangle(cornerRadius: 12).fill(EmberColors.ember.opacity(canAdd ? 1 : 0.4)))
                }
                .disabled(!canAdd)
                if let addStatus {
                    Label(addStatus.text, systemImage: addStatus.ok ? "checkmark.circle.fill" : "exclamationmark.circle.fill")
                        .font(.subheadline.weight(.semibold))
                        .foregroundColor(addStatus.ok ? .green : .red)
                }
            }
            .padding()
            .background(RoundedRectangle(cornerRadius: 14).fill(EmberColors.lightPlum))
        }
    }

    private var canAdd: Bool {
        !isAddingFriend && !friendCodeInput.trimmingCharacters(in: .whitespaces).isEmpty
    }

    private func addFriendByCode() {
        let code = friendCodeInput
        isAddingFriend = true
        addStatus = nil
        AnalyticsService.track("Share.addFriend")
        Task {
            do {
                try await friendsManager.addFriend(code: code)
                await MainActor.run {
                    isAddingFriend = false
                    addStatus = (true, "Friend added!")
                    friendCodeInput = ""
                }
            } catch {
                await MainActor.run {
                    isAddingFriend = false
                    addStatus = (false, error.localizedDescription)
                }
            }
        }
    }

    private func flash(_ text: String) {
        withAnimation { challengeToast = text }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.6) {
            withAnimation { if challengeToast == text { challengeToast = nil } }
        }
    }
    
    private func shareCard() {
        let renderer = ImageRenderer(content: shareCardPreview.frame(width: 375))
        renderer.scale = 3.0
        
        if let image = renderer.uiImage {
            let activityVC = UIActivityViewController(
                activityItems: [image, "Check out my EmberWatch progress! 🔥"],
                applicationActivities: nil
            )
            
            if let windowScene = UIApplication.shared.connectedScenes.first as? UIWindowScene,
               let rootViewController = windowScene.windows.first?.rootViewController {
                rootViewController.present(activityVC, animated: true)
            }
        }
    }
}

struct ShareCard: View {
    let level: Int
    let xp: Int
    let goal: Int
    let burned: Int
    let eaten: Int
    let remaining: Int
    var avatarStyle: AvatarStyle = AvatarStyle.presets[0]
    var companionSpecies: CompanionSpecies? = nil
    var companionStage: CompanionStage = .baby
    var companionTier: ProgressionTier = .basic
    var heroImageName: String? = nil
    var heroAccessibilityName: String = "Hero"
    
    var body: some View {
        VStack(spacing: 24) {
            VStack(spacing: 12) {
                shareCompanion
                
                Text("Level \(level)")
                    .font(.system(size: 32, weight: .bold, design: .rounded))
                    .foregroundColor(EmberColors.cream)
                
                Text("\(xp) XP")
                    .font(.headline)
                    .foregroundColor(EmberColors.ember)
            }
            
            Divider()
                .background(EmberColors.cream.opacity(0.2))
            
            VStack(spacing: 16) {
                Text("Today's Stats")
                    .font(.headline)
                    .foregroundColor(EmberColors.cream.opacity(0.9))
                
                HStack(spacing: 20) {
                    ShareStatItem(icon: "target", label: "Goal", value: "\(goal)")
                    ShareStatItem(icon: "flame.fill", label: "Burned", value: "+\(burned)")
                    ShareStatItem(icon: "fork.knife", label: "Eaten", value: "-\(eaten)")
                }
                
                VStack(spacing: 8) {
                    Text("Remaining")
                        .font(.caption)
                        .foregroundColor(EmberColors.cream.opacity(0.7))
                    
                    HStack(alignment: .firstTextBaseline, spacing: 4) {
                        Text("\(remaining)")
                            .font(.system(size: 36, weight: .bold, design: .rounded))
                            .foregroundColor(remaining >= 0 ? EmberColors.ember : .orange)
                        
                        Text("cal")
                            .font(.subheadline)
                            .foregroundColor(EmberColors.cream.opacity(0.7))
                    }
                }
                .padding()
                .frame(maxWidth: .infinity)
                .background(
                    RoundedRectangle(cornerRadius: 12)
                        .fill(EmberColors.dusk)
                )
            }
            
            HStack {
                Image(systemName: "flame.fill")
                    .foregroundColor(EmberColors.ember)
                
                Text("EmberWatch")
                    .font(.headline)
                    .foregroundColor(EmberColors.cream)
            }
            .padding(.top, 8)
        }
        .padding(32)
        .background(
            RoundedRectangle(cornerRadius: 24)
                .fill(EmberColors.lightPlum)
        )
    }

    @ViewBuilder
    private var shareCompanion: some View {
        if let heroImageName {
            BuildHeroPortrait(
                imageName: heroImageName,
                width: 160,
                accessibilityName: heroAccessibilityName,
                animated: false
            )
        } else if let companionSpecies {
            CompanionAvatarView(
                species: companionSpecies,
                stage: companionStage,
                tier: companionTier,
                size: 160
            )
        } else {
            EmberFlameAvatar(level: level, size: 160, style: avatarStyle)
        }
    }
}

struct ShareStatItem: View {
    let icon: String
    let label: String
    let value: String
    
    var body: some View {
        VStack(spacing: 8) {
            Image(systemName: icon)
                .font(.title3)
                .foregroundColor(EmberColors.ember)
            
            Text(value)
                .font(.headline)
                .foregroundColor(EmberColors.cream)
            
            Text(label)
                .font(.caption)
                .foregroundColor(EmberColors.cream.opacity(0.7))
        }
        .frame(maxWidth: .infinity)
    }
}
