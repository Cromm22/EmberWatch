import SwiftUI
import UIKit

struct ContentView: View {
    @EnvironmentObject var healthKitManager: HealthKitManager
    @EnvironmentObject var foodDataManager: FoodDataManager
    @EnvironmentObject var calorieGoalManager: CalorieGoalManager
    @EnvironmentObject var waterManager: WaterManager
    @EnvironmentObject var avatarManager: AvatarManager
    @EnvironmentObject var levelManager: LevelManager
    @EnvironmentObject var sparksManager: SparksManager
    @EnvironmentObject var feedbackManager: FeedbackManager
    @EnvironmentObject var friendsManager: FriendsManager
    @EnvironmentObject var emberTalkManager: EmberTalkManager
    @EnvironmentObject var workoutGoalManager: WorkoutGoalManager
    @EnvironmentObject var characterManager: CharacterManager
    @EnvironmentObject var companionManager: CompanionManager
    @EnvironmentObject var weightManager: WeightManager
    @Environment(\.scenePhase) private var scenePhase
    @State private var selectedTab = 0
    @StateObject private var router = TevleRouter()
    @ObservedObject private var companionCenter = CompanionCenter.shared
    @ObservedObject private var celebrations = CelebrationCoordinator.shared
    private static let analyticsTabNames: [Int: String] = [0: "Today", 1: "Food", 2: "Progress", 3: "Ember"]
    @State private var showLevelUpCelebration = false
    @State private var celebrationLevel: Int = 0
    @State private var showEvolutionCelebration = false
    @State private var evolutionStage: CompanionStage = .baby
    @State private var isKeyboardVisible = false
    
    var body: some View {
        ZStack {
            mainTabs
        }
        .overlay {
            CompanionReactionOverlay(heroImage: characterManager.selectedBuild?.heroImageName ?? "EmberHero")
        }
        .sheet(isPresented: $companionCenter.showCheckIn) {
            CheckInView(embedded: false)
                .environmentObject(foodDataManager)
                .environmentObject(waterManager)
                .environmentObject(calorieGoalManager)
                .environmentObject(healthKitManager)
                .environmentObject(characterManager)
        }
        .environmentObject(router)
        .sheet(isPresented: $router.showLogSheet) {
            WeeklyHealthReviewView(
                onFood: {
                    router.showLogSheet = false
                    selectedTab = TevleTab.food.rawValue
                },
                onWater: {
                    presentAfterLogSheet { router.showWater = true }
                },
                onWorkout: {
                    presentAfterLogSheet { router.showWorkouts = true }
                },
                onWeight: {
                    presentAfterLogSheet { router.showWeight = true }
                },
                onEmber: {
                    router.showLogSheet = false
                    selectedTab = TevleTab.ember.rawValue
                }
            )
            .environmentObject(router)
        }
        .sheet(isPresented: $router.showSettings) {
            ProfileSettingsView()
                .environmentObject(friendsManager)
                .environmentObject(feedbackManager)
                .environmentObject(healthKitManager)
                .environmentObject(foodDataManager)
                .environmentObject(calorieGoalManager)
                .environmentObject(avatarManager)
                .environmentObject(levelManager)
                .environmentObject(sparksManager)
                .environmentObject(companionManager)
                .environmentObject(characterManager)
                .environmentObject(weightManager)
                .environmentObject(workoutGoalManager)
                .environmentObject(router)
        }
        .sheet(isPresented: $router.showNutrition) {
            NutritionView()
                .environmentObject(foodDataManager)
                .environmentObject(calorieGoalManager)
                .environmentObject(healthKitManager)
        }
        .sheet(isPresented: $router.showWorkouts) {
            WorkoutsView()
                .environmentObject(healthKitManager)
                .environmentObject(levelManager)
                .environmentObject(emberTalkManager)
        }
        .sheet(isPresented: $router.showWeeklyReview) {
            WeeklyReviewView()
                .environmentObject(foodDataManager)
                .environmentObject(calorieGoalManager)
                .environmentObject(healthKitManager)
                .environmentObject(waterManager)
                .environmentObject(weightManager)
        }
        .sheet(isPresented: $router.showGoals) {
            GoalsView(isPresented: $router.showGoals)
                .environmentObject(calorieGoalManager)
                .environmentObject(weightManager)
                .environmentObject(healthKitManager)
                .environmentObject(foodDataManager)
                .environmentObject(workoutGoalManager)
        }
        .sheet(isPresented: $router.showWater) {
            WaterLogView(isPresented: $router.showWater)
                .environmentObject(waterManager)
                .environmentObject(emberTalkManager)
        }
        .sheet(isPresented: $router.showWeight) {
            WeightSettingsView(isPresented: $router.showWeight)
                .environmentObject(weightManager)
        }
        .sheet(isPresented: $router.showHealthConnect) {
            HealthConnectView(showsDismissButton: true)
                .environmentObject(healthKitManager)
        }
        .fullScreenCover(isPresented: $router.showCelebration, onDismiss: {
            router.dismissCelebration()
        }) {
            CelebrationWinView(headline: router.celebrationHeadline, line: router.celebrationLine) {
                router.showCelebration = false
            }
        }
        .onChange(of: foodDataManager.todayFoodEntries.map(\.id)) { _, _ in
            syncCompanionVoice()
            companionCenter.foodChanged(foodDataManager.todayFoodEntries)
        }
        .onChange(of: waterManager.glassesLogged) { old, new in
            syncCompanionVoice()
            companionCenter.waterChanged(fromOz: Double(old) * WaterManager.ozPerGlass, toOz: Double(new) * WaterManager.ozPerGlass, goalOz: waterManager.goalOz)
        }
        .onChange(of: healthKitManager.workouts.map(\.id)) { _, _ in
            syncCompanionVoice()
            companionCenter.workoutsChanged(healthKitManager.workouts)
        }
        .onChange(of: levelManager.xpToast) { _, toast in
            // Logging reactions replace the old XP toast for the same event.
            if toast != nil, Date().timeIntervalSince(companionCenter.lastReactionAt) < 3 {
                levelManager.xpToast = nil
                CelebrationCoordinator.shared.end()
            }
        }
        .overlay(alignment: .bottom) {
            if showLevelUpCelebration {
                LevelUpCelebrationView(newLevel: celebrationLevel) {
                    showLevelUpCelebration = false
                    CelebrationCoordinator.shared.end()
                }
                .safeAreaPadding(.bottom)
                .padding(.bottom, TevleTabBarLayout.contentClearance)
                .transition(.move(edge: .bottom).combined(with: .opacity))
            } else if showEvolutionCelebration {
                EvolutionCelebrationView(
                    species: companionManager.resolvedSpecies,
                    stage: evolutionStage
                ) {
                    showEvolutionCelebration = false
                    companionManager.clearPendingEvolution()
                    CelebrationCoordinator.shared.end()
                }
                .safeAreaPadding(.bottom)
                .padding(.bottom, TevleTabBarLayout.contentClearance)
                .transition(.move(edge: .bottom).combined(with: .opacity))
            } else if let banner = levelManager.xpToast ?? sparksManager.toast,
                      celebrations.isShowing {
                CelebrationToastAnchor(sitsOutsideTabView: true) {
                    CelebrationToastCard(
                        accent: EmberColors.gold,
                        secondaryAccent: EmberColors.ember
                    ) {
                        Text(banner)
                            .font(.headline)
                            .foregroundColor(EmberColors.ink)
                            .multilineTextAlignment(.leading)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(.spring(response: 0.4, dampingFraction: 0.82), value: showLevelUpCelebration)
        .animation(.spring(response: 0.4, dampingFraction: 0.82), value: showEvolutionCelebration)
        .animation(.spring(response: 0.35, dampingFraction: 0.85), value: levelManager.xpToast)
        .animation(.spring(response: 0.35, dampingFraction: 0.85), value: sparksManager.toast)
        .onChange(of: levelManager.levelUpEvent) { _, newLevel in
            if let level = newLevel {
                celebrationLevel = level
                if CelebrationCoordinator.shared.begin() {
                    showLevelUpCelebration = true
                }
                if let stage = companionManager.checkEvolution(level: level) {
                    evolutionStage = stage
                    if CelebrationCoordinator.shared.begin() {
                        showEvolutionCelebration = true
                    }
                }
                // Clear the event after handling
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                    levelManager.levelUpEvent = nil
                }
            }
        }
        .onReceive(HeroNameStore.shared.$revision) { _ in
            mirrorActiveHeroName()
        }
        .onChange(of: characterManager.selectedBuild) { _, _ in
            mirrorActiveHeroName()
            syncCompanionSpeciesToBuild()
            publishProfile()
        }
        .onChange(of: companionManager.selectedSpecies) { _, _ in
            publishProfile()
        }
        .onChange(of: selectedTab) { old, tab in
            AnalyticsService.shared.setTab(Self.analyticsTabNames[tab] ?? "Tab\(tab)")
            if old == TevleTab.ember.rawValue {
                TevleKeyboard.dismiss()
            }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .background { AnalyticsService.shared.didEnterBackground() }
            if phase == .active { AnalyticsService.shared.didBecomeActive() }
        }
        .onChange(of: scenePhase) { _, phase in
            guard phase == .active else { return }
            healthKitManager.ensureAuthorization()
            _ = levelManager.checkDailyOpenReward()
            syncRPGProgress()
            publishProfile()
            Task { await friendsManager.fetchIncomingMeals() }
        }
        .onAppear {
            AnalyticsService.shared.setTab(Self.analyticsTabNames[selectedTab] ?? "Home")
            healthKitManager.ensureAuthorization()
            _ = levelManager.checkDailyOpenReward()
            syncRPGProgress()
            companionManager.grantFreeUnlocks(level: levelManager.level)
            companionManager.noteCurrentStageWithoutCelebrating(level: levelManager.level)
            HeroNameStore.shared.migrateIfNeeded(
                activeBuild: characterManager.selectedBuild,
                legacyName: avatarManager.emberName
            )
            syncCompanionSpeciesToBuild()
        }
    }

    private func presentAfterLogSheet(_ action: @escaping () -> Void) {
        router.showLogSheet = false
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35, execute: action)
    }

    private func syncCompanionVoice() {
        companionCenter.voice = CompanionVoice.from(characterManager.selectedBuild)
        companionCenter.heroName = characterManager.selectedBuild.map { HeroNameStore.shared.name(for: $0) } ?? "Orbit"
    }

    private func publishProfile() {
        Task {
            await friendsManager.updateMyProfile(
                name: avatarManager.emberName,
                avatarId: avatarManager.selectedAvatarId,
                totalXP: levelManager.totalXP,
                level: levelManager.level,
                build: characterManager.selectedBuild?.rawValue,
                companion: companionManager.selectedSpecies?.rawValue
            )
        }
    }
    
    private var mainTabs: some View {
        ZStack(alignment: .bottom) {
            TevlePalette.canvas.ignoresSafeArea()
            
            TabView(selection: $selectedTab) {
                HomeView(selectedTab: $selectedTab)
                    .tag(0)
                    .environmentObject(healthKitManager)
                    .environmentObject(foodDataManager)
                    .environmentObject(calorieGoalManager)
                    .environmentObject(waterManager)
                    .environmentObject(avatarManager)
                    .environmentObject(levelManager)
                    .environmentObject(sparksManager)
                    .environmentObject(emberTalkManager)
                    .environmentObject(workoutGoalManager)
                    .environmentObject(characterManager)
                    .environmentObject(companionManager)
                    .environmentObject(weightManager)
                    .environmentObject(router)
                    .toolbar(.hidden, for: .tabBar)
                
                AddFoodHubView()
                    .tag(1)
                    .environmentObject(foodDataManager)
                    .environmentObject(healthKitManager)
                    .environmentObject(calorieGoalManager)
                    .environmentObject(emberTalkManager)
                    .environmentObject(friendsManager)
                    .environmentObject(router)
                    .toolbar(.hidden, for: .tabBar)
                
                ProgressDashboardView()
                    .tag(2)
                    .environmentObject(foodDataManager)
                    .environmentObject(calorieGoalManager)
                    .environmentObject(healthKitManager)
                    .environmentObject(weightManager)
                    .environmentObject(levelManager)
                    .environmentObject(friendsManager)
                    .environmentObject(avatarManager)
                    .environmentObject(characterManager)
                    .environmentObject(companionManager)
                    .environmentObject(sparksManager)
                    .environmentObject(router)
                    .toolbar(.hidden, for: .tabBar)
                
                CheckInView(embedded: true, onClose: {
                    selectedTab = TevleTab.today.rawValue
                })
                    .tag(3)
                    .environmentObject(foodDataManager)
                    .environmentObject(waterManager)
                    .environmentObject(calorieGoalManager)
                    .environmentObject(healthKitManager)
                    .environmentObject(characterManager)
                    .toolbar(.hidden, for: .tabBar)
            }
            .tint(TevlePalette.sage)
            
            EmberTalkOverlay()
                .environmentObject(emberTalkManager)
                .frame(maxWidth: .infinity)
            
            TevleTabBar(
                selectedTab: $selectedTab,
                incomingFoodCount: friendsManager.incomingMeals.count,
                onLog: {
                    router.showLogSheet = true
                    AnalyticsService.track("Tab.log", opensScreen: true)
                }
            )
            .opacity(isKeyboardVisible ? 0 : 1)
            .allowsHitTesting(!isKeyboardVisible)
            .accessibilityHidden(isKeyboardVisible)
            .ignoresSafeArea(.keyboard, edges: .bottom)
        }
        .environment(\.tevleTabBarClearance, isKeyboardVisible ? 0 : TevleTabBarLayout.contentClearance)
        .onTevleKeyboardVisibility($isKeyboardVisible)
        .onAppear {
            UITabBar.appearance().isHidden = true
        }
    }

    private func syncRPGProgress() {
        levelManager.syncFromApp(
            food: foodDataManager,
            calories: calorieGoalManager,
            water: waterManager,
            health: healthKitManager,
            workoutGoal: workoutGoalManager
        )
        characterManager.syncFromApp(
            food: foodDataManager,
            calories: calorieGoalManager,
            water: waterManager,
            health: healthKitManager,
            workoutGoal: workoutGoalManager,
            level: levelManager.level
        )
    }

    /// Leaderboard / friends profile use emberName; keep it equal to the
    /// active hero's name.
    private func mirrorActiveHeroName() {
        // Wait for the one-time migration so the old name isn't overwritten.
        guard HeroNameStore.shared.hasMigrated,
              let build = characterManager.selectedBuild else { return }
        let name = HeroNameStore.shared.name(for: build)
        if avatarManager.emberName != name {
            avatarManager.emberName = name
        }
    }

    /// The chosen companion is the hero, so keep the companion species in
    /// step with it (Ember → Dragon, Nyx → Shadowcat, ...).
    private func syncCompanionSpeciesToBuild() {
        guard let build = characterManager.selectedBuild else { return }
        let species = CompanionSpecies.defaultPairing(for: build)
        if companionManager.selectedSpecies != species {
            companionManager.selectSpecies(species, level: max(1, levelManager.level))
        }
    }
}

struct EmberColors {
    // Warm cream canvas (Tevle mock)
    static let dusk = Color(hex: "#F6F0E6")
    static let dusk2 = Color(hex: "#EFE6D8")
    static let plum = Color(hex: "#F3EDE3")
    
    // Peach Ember accent + forest primary
    static let ember = Color(hex: "#E89A5C")
    static let emberAccent = Color(hex: "#E08A4F")
    static let gold = Color(hex: "#E8B86D")
    static let sage = Color(hex: "#2F4A3C")
    
    // Text on cream (legacy names kept)
    static let cream = Color(hex: "#2C2A26")
    static let creamAlt = Color(hex: "#3A3834")
    static let muted = Color(hex: "#8D877C")
    static let ink = Color(hex: "#FBF8F2")
    
    static let darkPlum = dusk
    static let flame = ember
    static let lightPlum = Color(hex: "#FBF7F1")
}

extension Color {
    init(hex: String) {
        let hex = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var int: UInt64 = 0
        Scanner(string: hex).scanHexInt64(&int)
        let a, r, g, b: UInt64
        switch hex.count {
        case 3:
            (a, r, g, b) = (255, (int >> 8) * 17, (int >> 4 & 0xF) * 17, (int & 0xF) * 17)
        case 6:
            (a, r, g, b) = (255, int >> 16, int >> 8 & 0xFF, int & 0xFF)
        case 8:
            (a, r, g, b) = (int >> 24, int >> 16 & 0xFF, int >> 8 & 0xFF, int & 0xFF)
        default:
            (a, r, g, b) = (255, 0, 0, 0)
        }
        self.init(
            .sRGB,
            red: Double(r) / 255,
            green: Double(g) / 255,
            blue: Double(b) / 255,
            opacity: Double(a) / 255
        )
    }
}
