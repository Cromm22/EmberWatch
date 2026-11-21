import SwiftUI
import UIKit

struct HomeView: View {
    @EnvironmentObject var healthKitManager: HealthKitManager
    @EnvironmentObject var foodDataManager: FoodDataManager
    @EnvironmentObject var calorieGoalManager: CalorieGoalManager
    @EnvironmentObject var waterManager: WaterManager
    @EnvironmentObject var avatarManager: AvatarManager
    @EnvironmentObject var levelManager: LevelManager
    @EnvironmentObject var sparksManager: SparksManager
    @EnvironmentObject var weightManager: WeightManager
    @EnvironmentObject var emberTalkManager: EmberTalkManager
    @EnvironmentObject var workoutGoalManager: WorkoutGoalManager
    @EnvironmentObject var characterManager: CharacterManager
    @EnvironmentObject var companionManager: CompanionManager
    @Binding var selectedTab: Int
    @State private var showingGoalSettings = false
    @State private var showingGoals = false
    @State private var showingCharacterSheet = false
    @State private var showingHeroDetail = false
    @State private var showingHeroPicker = false
    @State private var showingAvatarPicker = false
    @State private var showingWaterGoal = false
    @State private var showingWeightSettings = false
    @State private var showingWeeklyProgress = false
    @State private var showingHealthConnect = false
    @AppStorage("emberWatch.lastGreetingDate") private var lastGreetingDateString: String = ""
    @AppStorage(CompanionSettings.morningEnabled) private var morningGreetingEnabled = true
    @State private var greetingDismissed = UserDefaults.standard.bool(
        forKey: "companion.greetingDismissed.\(CompanionCenter.dayKey())"
    )
    
    // XP animation states
    @State private var xpBarScale: CGFloat = 1.0
    @State private var showXPGain: Bool = false
    @State private var xpGainAmount: Int = 0
    @State private var xpGainOffset: CGFloat = 0
    @State private var xpGainOpacity: Double = 0
    @State private var wavePhase: CGFloat = 0
    
    var remainingCalories: Double {
        calorieGoalManager.calculateRemainingCalories(
            burned: healthKitManager.totalCaloriesBurned,
            consumed: foodDataManager.totalCaloriesConsumed
        )
    }
    
    var body: some View {
        NavigationView {
            ZStack {
                EmberColors.dusk
                    .ignoresSafeArea()
                
                ScrollView {
                    VStack(spacing: 20) {
                        if morningGreetingEnabled && !greetingDismissed {
                            MorningGreetingView(dismissed: $greetingDismissed)
                        }

                        remainingCaloriesCard
                        
                        quickStatsCard // Macros
                        
                        if healthKitManager.authorizationStatus != .authorized {
                            healthConnectBanner
                        }
                        
                        weightCard
                        
                        HomeQuickActionRow(
                            onLogFood: { AnalyticsService.track("Home.quickLogFood"); selectedTab = 1 }, // Food diary tab
                            onLogWorkout: { AnalyticsService.track("Home.quickLogWorkout"); selectedTab = 2 }, // Workout tab
                            onProgress: { AnalyticsService.track("Home.weeklyProgress"); selectedTab = 3 }, // Progress tab
                            onGoals: { showingGoals = true; AnalyticsService.track("Home.goals", opensScreen: true) }
                        )
                        
                        waterCard
                        
                        dailySummaryCard
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 8)
                    .padding(.bottom, 16)
                }
            }
            .overlay(alignment: .bottom) {
                if let banner = levelManager.streakBanner
                    ?? levelManager.levelUpBanner {
                    CelebrationToastAnchor {
                        CelebrationToastCard(
                            accent: banner.contains("Crystal") ? EmberColors.ember : EmberColors.gold,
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
            .animation(.spring(response: 0.35, dampingFraction: 0.85), value: levelManager.streakBanner)
            .animation(.spring(response: 0.35, dampingFraction: 0.85), value: levelManager.levelUpBanner)
            .navigationTitle("")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar(.hidden, for: .navigationBar)
            .toolbarColorScheme(.light, for: .navigationBar)
            .toolbarBackground(EmberColors.dusk, for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
            .sheet(isPresented: $showingGoalSettings, onDismiss: { AnalyticsService.endScreen("Home.goalSettings") }) {
                GoalSettingsView(isPresented: $showingGoalSettings)
                    .environmentObject(calorieGoalManager)
            }
            .sheet(isPresented: $showingGoals, onDismiss: { AnalyticsService.endScreen("Home.goals") }) {
                GoalsView(isPresented: $showingGoals)
                    .environmentObject(calorieGoalManager)
                    .environmentObject(weightManager)
                    .environmentObject(healthKitManager)
                    .environmentObject(foodDataManager)
                    .environmentObject(workoutGoalManager)
                    .environmentObject(characterManager)
            }
            .sheet(isPresented: $showingHeroDetail, onDismiss: { AnalyticsService.endScreen("Home.heroDetail") }) {
                if let build = characterManager.selectedBuild {
                    HeroDetailSheet(build: build)
                        .environmentObject(characterManager)
                        .environmentObject(levelManager)
                }
            }
            .sheet(isPresented: $showingHeroPicker, onDismiss: { AnalyticsService.endScreen("Home.heroPicker") }) {
                BuildChoiceSheet(isPresented: $showingHeroPicker, allowsSkip: false)
                    .environmentObject(characterManager)
            }
            .sheet(isPresented: $showingCharacterSheet, onDismiss: { AnalyticsService.endScreen("Home.characterSheet") }) {
                CharacterSheetView(isPresented: $showingCharacterSheet)
                    .environmentObject(characterManager)
                    .environmentObject(levelManager)
                    .environmentObject(avatarManager)
                    .environmentObject(companionManager)
                    .environmentObject(sparksManager)
            }
            .sheet(isPresented: $showingAvatarPicker, onDismiss: { AnalyticsService.endScreen("Home.avatarPicker") }) {
                AvatarPickerView()
                    .environmentObject(avatarManager)
                    .environmentObject(levelManager)
                    .environmentObject(sparksManager)
                    .environmentObject(companionManager)
                    .environmentObject(characterManager)
            }
            .sheet(isPresented: $showingWaterGoal, onDismiss: { AnalyticsService.endScreen("Home.waterGoal") }) {
                WaterGoalSettingsView(isPresented: $showingWaterGoal)
                    .environmentObject(waterManager)
            }
            .sheet(isPresented: $showingWeightSettings, onDismiss: { AnalyticsService.endScreen("Home.weightSettings") }) {
                WeightSettingsView(isPresented: $showingWeightSettings)
                    .environmentObject(weightManager)
            }
            .sheet(isPresented: $showingWeeklyProgress, onDismiss: { AnalyticsService.endScreen("Home.weeklyProgress") }) {
                WeeklyProgressView(isPresented: $showingWeeklyProgress)
                    .environmentObject(weightManager)
                    .environmentObject(foodDataManager)
                    .environmentObject(calorieGoalManager)
                    .environmentObject(healthKitManager)
            }
            .sheet(isPresented: $showingHealthConnect, onDismiss: { AnalyticsService.endScreen("Home.healthConnect") }) {
                HealthConnectView(showsDismissButton: true)
                    .environmentObject(healthKitManager)
            }
            .onAppear {
                healthKitManager.fetchTodayWorkouts()
                foodDataManager.fetchTodayEntries()
                _ = levelManager.checkDailyOpenReward()
                syncRPGProgress()
                startWaveAnimation()
                checkAndShowDailyGreeting()
                greetingDismissed = UserDefaults.standard.bool(
                    forKey: "companion.greetingDismissed.\(CompanionCenter.dayKey())"
                )
            }
            .onChange(of: healthKitManager.totalCaloriesBurned) { _, _ in
                syncRPGProgress()
            }
            .onChange(of: healthKitManager.workouts.map(\.id)) { _, _ in
                syncRPGProgress()
            }
            .onChange(of: healthKitManager.exerciseMinutes) { _, _ in
                syncRPGProgress()
            }
            .onChange(of: foodDataManager.todayFoodEntries.map(\.id)) { _, _ in
                syncRPGProgress()
            }
            .onChange(of: foodDataManager.totalCaloriesConsumed) { _, _ in
                syncRPGProgress()
            }
            .onChange(of: waterManager.glassesLogged) { _, _ in
                syncRPGProgress()
            }
            .onChange(of: calorieGoalManager.dailyCalorieGoal) { _, _ in
                syncRPGProgress()
            }
            .onChange(of: calorieGoalManager.dailyProteinGoal) { _, _ in
                syncRPGProgress()
            }
            .onChange(of: workoutGoalManager.targetMinutes) { _, _ in
                syncRPGProgress()
            }
            .onChange(of: workoutGoalManager.isEnabled) { _, _ in
                syncRPGProgress()
            }
            .onChange(of: levelManager.xpGainEvent) { _, newValue in
                guard let event = newValue else { return }
                triggerXPGainAnimation(amount: event.amount)
            }
            .refreshable {
                healthKitManager.fetchTodayWorkouts()
                foodDataManager.fetchTodayEntries()
                _ = levelManager.checkDailyOpenReward()
                syncRPGProgress()
            }
        }
        .navigationViewStyle(.stack)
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
        companionManager.grantFreeUnlocks(level: levelManager.level)
    }
    
    private func triggerXPGainAnimation(amount: Int) {
        guard amount > 0 else { return }
        
        // Bar bulge animation
        withAnimation(.spring(response: 0.3, dampingFraction: 0.5)) {
            xpBarScale = 1.15
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
            withAnimation(.spring(response: 0.4, dampingFraction: 0.6)) {
                xpBarScale = 1.0
            }
        }
        
        // Floating +XP animation
        xpGainAmount = amount
        showXPGain = true
        xpGainOffset = 0
        xpGainOpacity = 1.0
        
        withAnimation(.easeOut(duration: 0.8)) {
            xpGainOffset = -40
            xpGainOpacity = 0
        }
        
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) {
            showXPGain = false
        }
    }
    
    private func startWaveAnimation() {
        withAnimation(.linear(duration: 2.0).repeatForever(autoreverses: false)) {
            wavePhase = 1.0
        }
    }
    
    private func checkAndShowDailyGreeting() {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())
        let todayString = ISO8601DateFormatter().string(from: today)
        
        if lastGreetingDateString != todayString {
            lastGreetingDateString = todayString
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                emberTalkManager.showGreeting()
            }
        }
    }
    
    @ViewBuilder
    private var homeCompanion: some View {
        let emberSize = emberSizeForLevel(levelManager.level)
        PlayerPortraitView(
            heroImageName: characterManager.selectedBuild?.heroImageName,
            heroAccessibilityName: characterManager.selectedBuild?.displayName ?? "Hero",
            size: emberSize,
            extraGlow: sparksManager.hasGlow,
            hasChosenCompanion: companionManager.hasChosenCompanion,
            species: companionManager.resolvedSpecies,
            stage: companionManager.stage(forLevel: levelManager.level),
            tier: companionManager.tier(forLevel: levelManager.level),
            equipped: companionManager.equippedMap(),
            effectId: companionManager.activeEffectId,
            prestigeSkinId: companionManager.activePrestigeSkinId,
            level: levelManager.level,
            style: avatarManager.selectedStyle
        )
    }

    private func emberSizeForLevel(_ level: Int) -> CGFloat {
        let minSize: CGFloat = 170
        let maxSize: CGFloat = 270
        let maxLevel = CGFloat(LevelManager.maxLevel)
        
        let clampedLevel = min(CGFloat(level), maxLevel)
        let progress = (clampedLevel - 1) / (maxLevel - 1)
        
        return minSize + (maxSize - minSize) * progress
    }
    
    private var healthConnectBanner: some View {
        Button {
            if healthKitManager.authorizationStatus == .denied {
                showingHealthConnect = true; AnalyticsService.track("Home.healthConnect", opensScreen: true)
            } else {
                healthKitManager.requestAuthorization()
            }
        } label: {
            HStack(alignment: .center, spacing: 12) {
                Image(systemName: "heart.circle.fill")
                    .font(.title2)
                    .foregroundColor(EmberColors.ember)
                
                VStack(alignment: .leading, spacing: 4) {
                    Text(healthKitManager.authorizationStatus == .denied
                         ? "Health access is off"
                         : "Connect Apple Health")
                        .font(.headline)
                        .foregroundColor(EmberColors.cream)
                    Text(healthKitManager.authorizationStatus == .denied
                         ? "Enable Workouts and Active Energy in Health so Move calories count."
                         : "Allow Health access to sync workouts and Move calories from your watch or tracker.")
                        .font(.caption)
                        .foregroundColor(EmberColors.cream.opacity(0.65))
                        .multilineTextAlignment(.leading)
                }
                
                Spacer(minLength: 8)
                
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundColor(EmberColors.cream.opacity(0.4))
            }
            .padding()
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 16)
                    .fill(EmberColors.lightPlum)
            )
        }
        .buttonStyle(.plain)
        .accessibilityHint("Connect Apple Health to include workouts from your watch or tracker")
    }
    
    private var emberAvatarCard: some View {
        let emberSize = emberSizeForLevel(levelManager.level)

        return VStack(spacing: 12) {
            homeCompanion
                .frame(width: emberSize)
                .fixedSize(horizontal: false, vertical: true)
                .animation(.spring(response: 0.6, dampingFraction: 0.7), value: levelManager.level)
                .contentShape(Rectangle())
                .onTapGesture {
                    // Animated heroes flex on tap; others open the shop as before.
                    if let hero = characterManager.selectedBuild?.heroImageName,
                       HeroSpineRig.rig(for: hero) != nil {
                        let tapClip = HeroSpineRig.standaloneHeroes.contains(hero)
                            ? (Bool.random() ? HeroAnimationCenter.flex : HeroAnimationCenter.celebrate)
                            : HeroAnimationCenter.flex
                        HeroAnimationCenter.play(tapClip)
                    } else {
                        showingAvatarPicker = true; AnalyticsService.track("Home.avatarPicker", opensScreen: true)
                    }
                }
                .contextMenu {
                    Button {
                        showingHeroPicker = true; AnalyticsService.track("Home.heroPicker", opensScreen: true)
                    } label: {
                        Label("Change Hero", systemImage: "arrow.triangle.2.circlepath")
                    }
                    if characterManager.selectedBuild != nil {
                        Button {
                            showingHeroDetail = true; AnalyticsService.track("Home.heroDetail", opensScreen: true)
                        } label: {
                            Label("Hero Details", systemImage: "info.circle")
                        }
                    }
                }
                .frame(maxWidth: .infinity)
            
            VStack(spacing: 10) {
                HStack(spacing: 6) {
                    if let emoteIcon = homeEmoteIcon {
                        Image(systemName: emoteIcon)
                            .font(.subheadline.weight(.semibold))
                            .foregroundColor(EmberColors.ember)
                    }
                }

                Button {
                    showingCharacterSheet = true; AnalyticsService.track("Home.characterSheet", opensScreen: true)
                } label: {
                    HomeXPProgressBar(
                        level: levelManager.level,
                        progressFraction: levelManager.progressFraction,
                        xpIntoLevel: levelManager.xpIntoLevel,
                        xpForNextLevel: levelManager.xpForNextLevel,
                        barScale: xpBarScale,
                        wavePhase: wavePhase,
                        showXPGain: showXPGain,
                        xpGainAmount: xpGainAmount,
                        xpGainOffset: xpGainOffset,
                        xpGainOpacity: xpGainOpacity
                    )
                }
                .buttonStyle(.plain)
                .contentShape(Rectangle())
                .accessibilityHint("Opens your character sheet")
                .padding(.horizontal, 16)

                HomeStatBadgeRow(
                    streak: levelManager.streakCount,
                    crystals: sparksManager.balance,
                    coins: sparksManager.coins,
                    onCrystalsTap: { showingAvatarPicker = true; AnalyticsService.track("Home.avatarPicker", opensScreen: true) },
                    onCoinsTap: { showingAvatarPicker = true; AnalyticsService.track("Home.avatarPicker", opensScreen: true) }
                )
                .padding(.horizontal, 16)

                homeDailyQuestCard
                    .padding(.horizontal, 16)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 20)
        .background(
            RoundedRectangle(cornerRadius: 20)
                .fill(homeCardFill)
        )
        .overlay(alignment: .topTrailing) {
            Button(action: { showingAvatarPicker = true; AnalyticsService.track("Home.avatarPicker", opensScreen: true) }) {
                Image(systemName: "pencil.circle.fill")
                    .font(.system(size: 30))
                    .symbolRenderingMode(.palette)
                    .foregroundStyle(EmberColors.ember, EmberColors.dusk)
                    .shadow(color: EmberColors.ember.opacity(0.35), radius: 8)
            }
            .accessibilityLabel("Edit avatar")
            .padding(.top, 12)
            .padding(.trailing, 12)
        }
    }

    private var homeCardFill: Color {
        if companionManager.activeBackgroundId == ShopCatalog.noneBackgroundId {
            return .clear
        }
        if let hex = companionManager.backgroundHex() {
            return Color(hex: hex)
        }
        return EmberColors.lightPlum
    }

    private var homeEmoteIcon: String? {
        ShopLookTokens.emoteIconName(for: companionManager.activeEmoteId)
    }

    private var homeDailyQuestCard: some View {
        let kind = DailyQuestKind.quest(forDayKey: XPRules.dayKey())
        let complete = levelManager.todaysQuest.isComplete
        return HomeDailyQuestCard(
            title: levelManager.todaysQuest.title,
            subtitle: HomeDailyQuestCopy.subtitle(for: kind),
            isComplete: complete,
            steps: HomeDailyQuestCopy.steps(
                kind: kind,
                breakfast: mealLogged(.breakfast),
                lunch: mealLogged(.lunch),
                dinner: mealLogged(.dinner),
                isComplete: complete
            ),
            buttonTitle: HomeDailyQuestCopy.buttonTitle(for: kind),
            onAction: homeDailyQuestAction(for: kind),
            progress: homeDailyQuestProgress(for: kind)
        )
    }

    private func homeDailyQuestProgress(for kind: DailyQuestKind) -> Double? {
        switch kind {
        case .proteinRange:
            let goal = calorieGoalManager.dailyProteinGoal
            return goal > 0 ? foodDataManager.totalProtein / goal : 0
        case .calorieRange:
            let goal = calorieGoalManager.dailyCalorieGoal
            return goal > 0 ? foodDataManager.totalCaloriesConsumed / goal : 0
        default:
            return nil
        }
    }

    private func mealLogged(_ meal: MealType) -> Bool {
        foodDataManager.todayFoodEntries.contains { $0.resolvedMealType == meal.rawValue }
    }

    private func homeDailyQuestAction(for kind: DailyQuestKind) -> (() -> Void)? {
        guard !levelManager.todaysQuest.isComplete else { return nil }
        return { applyHomeDailyQuestAction(kind) }
    }

    private func applyHomeDailyQuestAction(_ kind: DailyQuestKind) {
        guard !levelManager.todaysQuest.isComplete else { return }
        switch kind {
        case .proteinRange, .logThreeMeals, .calorieRange:
            selectedTab = 1
        case .movementGoal:
            selectedTab = 2
        case .recoveryGoal:
            showingWaterGoal = true; AnalyticsService.track("Home.waterGoal", opensScreen: true)
        }
    }
    
    private var remainingCaloriesCard: some View {
        Button(action: { showingGoalSettings = true; AnalyticsService.track("Home.goalSettings", opensScreen: true) }) {
            HomeCaloriesCard(
                remaining: Int(remainingCalories),
                eaten: Int(foodDataManager.totalCaloriesConsumed),
                goal: Int(calorieGoalManager.dailyCalorieGoal)
            )
            .contentShape(RoundedRectangle(cornerRadius: 22))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Calories, \(Int(remainingCalories)) remaining")
        .accessibilityHint("Opens daily calorie goal and food settings")
    }

    private var weightCard: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 10) {
                ZStack {
                    Circle()
                        .fill(HomeQuickActionPalette.foodFill)
                        .frame(width: 34, height: 34)
                    Image(systemName: "scalemass.fill")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundColor(EmberColors.ember)
                }
                .accessibilityHidden(true)

                Text("Weight")
                    .font(.headline)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                    .foregroundColor(EmberColors.cream)

                Spacer(minLength: 8)
            }

            ViewThatFits(in: .horizontal) {
                HStack(alignment: .center, spacing: 12) {
                    currentWeightDisplay
                    Spacer(minLength: 8)
                    addWeightButton
                }
                VStack(alignment: .leading, spacing: 12) {
                    currentWeightDisplay
                    addWeightButton
                }
            }

            WeightProjectionChart(
                startingWeightLb: weightManager.startingWeightLb,
                currentWeightLb: weightManager.currentWeightLb,
                history: weightManager.history,
                unit: weightManager.unit
            )
            .onTapGesture {
                showingWeightSettings = true; AnalyticsService.track("Home.weightSettings", opensScreen: true)
            }
            .accessibilityAddTraits(.isButton)
            .accessibilityHint("Opens weight history")
        }
        .padding(.horizontal, 4)
        .padding(.top, 4)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// Most recent logged weight in the user's unit, then starting weight if none logged.
    private var displayedHomeWeight: Double? {
        if let current = weightManager.displayedCurrent {
            return current
        }
        if let latest = weightManager.history.first {
            return weightManager.unit.fromPounds(latest.weightLb)
        }
        return weightManager.displayedStarting
    }

    private var homeWeightIsLogged: Bool {
        weightManager.displayedCurrent != nil || !weightManager.history.isEmpty
    }

    private var homeWeightSubtitle: String {
        let unit = weightManager.unit.label
        if homeWeightIsLogged, let current = displayedHomeWeight {
            if let starting = weightManager.displayedStarting {
                let delta = current - starting
                let formatted = WeightManager.format(abs(delta))
                if abs(delta) < 0.05 {
                    return "Same as starting weight"
                } else if delta < 0 {
                    return "\(formatted) \(unit) down from start"
                } else {
                    return "\(formatted) \(unit) up from start"
                }
            }
            if let caption = weightManager.deltaCaption {
                return caption
            }
            return "Latest weigh-in"
        }
        if weightManager.displayedStarting != nil {
            return "Starting weight"
        }
        return "No weight logged"
    }

    private var currentWeightDisplay: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                if let weight = displayedHomeWeight {
                    Text(WeightManager.format(weight))
                        .font(.system(size: 40, weight: .bold, design: .rounded))
                        .foregroundColor(EmberColors.ember)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                        .monospacedDigit()

                    Text(weightManager.unit.label)
                        .font(.title3)
                        .foregroundColor(EmberColors.cream.opacity(0.7))
                } else {
                    Text("—")
                        .font(.system(size: 40, weight: .bold, design: .rounded))
                        .foregroundColor(EmberColors.ember)
                }
            }

            Text(homeWeightSubtitle)
                .font(.subheadline)
                .foregroundColor(EmberColors.muted)
                .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(homeWeightAccessibilityLabel)
    }

    private var homeWeightAccessibilityLabel: String {
        if let weight = displayedHomeWeight {
            return "Current weight, \(WeightManager.format(weight)) \(weightManager.unit.label). \(homeWeightSubtitle)"
        }
        return "No weight logged"
    }

    private var addWeightButton: some View {
        Button(action: { showingWeightSettings = true; AnalyticsService.track("Home.weightSettings", opensScreen: true) }) {
            HStack(spacing: 6) {
                Image(systemName: "plus")
                    .font(.system(size: 14, weight: .bold))
                Text("Add Weight")
                    .font(.system(size: 15, weight: .semibold))
            }
            .foregroundColor(.white)
            .padding(.horizontal, 16)
            .padding(.vertical, 11)
            .background(
                Capsule(style: .continuous)
                    .fill(EmberColors.ember)
            )
        }
        .buttonStyle(.plain)
        .fixedSize(horizontal: true, vertical: false)
        .accessibilityLabel("Add weight")
        .accessibilityHint("Opens the log weight form")
    }
    
    private var waterCard: some View {
        VStack(spacing: 16) {
            HStack(alignment: .center, spacing: 8) {
                Image(systemName: "drop.fill")
                    .foregroundColor(EmberColors.ember)
                
                Text("Stay Hydrated")
                    .font(.headline)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                    .foregroundColor(EmberColors.cream)
                
                Spacer(minLength: 8)
                
                Text("\(Int(waterManager.totalOz)) / \(Int(waterManager.goalOz)) fl oz")
                    .font(.subheadline)
                    .fontWeight(.semibold)
                    .foregroundColor(EmberColors.cream)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
            }
            
            Text("\(waterManager.totalMl) mL")
                .font(.caption)
                .foregroundColor(EmberColors.cream.opacity(0.7))
                .frame(maxWidth: .infinity, alignment: .trailing)
            
            let columns = Array(repeating: GridItem(.flexible(), spacing: 8), count: min(8, waterManager.glassesGoal))
            LazyVGrid(columns: columns, spacing: 8) {
                ForEach(0..<waterManager.glassesGoal, id: \.self) { index in
                    WaterGlassView(
                        isFilled: index < waterManager.glassesLogged,
                        onTap: {
                            if index < waterManager.glassesLogged {
                                waterManager.removeGlass()
                            } else if index == waterManager.glassesLogged {
                                if waterManager.logGlass() {
                                    syncRPGProgress()
                                    // Show Ember talk toast only on even-numbered glasses (2, 4, 6, ...)
                                    if waterManager.glassesLogged % 2 == 0 {
                                        emberTalkManager.showWaterPhrase()
                                    }
                                }
                            }
                        }
                    )
                }
            }
            .padding(.top, 8)
        }
        .padding()
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 16)
                .fill(EmberColors.lightPlum)
        )
        .contentShape(RoundedRectangle(cornerRadius: 16))
        .onTapGesture {
            showingWaterGoal = true; AnalyticsService.track("Home.waterGoal", opensScreen: true)
        }
        .accessibilityElement(children: .contain)
        .accessibilityHint("Tap card (outside cups) to edit water goal")
    }
    
    private var dailySummaryCard: some View {
        VStack(spacing: 12) {
            Text("Today's Summary")
                .lineLimit(1)
                .minimumScaleFactor(0.75)
                .font(.headline)
                .foregroundColor(EmberColors.cream)
                .frame(maxWidth: .infinity, alignment: .leading)
            
            HStack(spacing: 12) {
                SummaryItem(
                    icon: "target",
                    label: "Goal",
                    value: "\(Int(calorieGoalManager.dailyCalorieGoal))",
                    color: EmberColors.cream
                )
                
                SummaryItem(
                    icon: "flame.fill",
                    label: "Burned",
                    value: "+\(Int(healthKitManager.totalCaloriesBurned))",
                    color: Color.orange
                )
                
                SummaryItem(
                    icon: "fork.knife",
                    label: "Eaten",
                    value: "-\(Int(foodDataManager.totalCaloriesConsumed))",
                    color: Color.blue
                )
            }
        }
        .padding()
        .background(
            RoundedRectangle(cornerRadius: 16)
                .fill(EmberColors.lightPlum)
        )
    }
    
    private var quickStatsCard: some View {
        MacrosCard(
            protein: foodDataManager.totalProtein,
            carbs: foodDataManager.totalCarbs,
            fat: foodDataManager.totalFat,
            sodium: foodDataManager.totalSodium,
            proteinTarget: calorieGoalManager.dailyProteinGoal,
            carbsTarget: calorieGoalManager.dailyCarbsGoal,
            fatTarget: calorieGoalManager.dailyFatGoal,
            sodiumTarget: calorieGoalManager.dailySodiumGoal
        )
    }
}

struct SummaryItem: View {
    let icon: String
    let label: String
    let value: String
    let color: Color
    
    var body: some View {
        VStack(spacing: 8) {
            Image(systemName: icon)
                .font(.title3)
                .foregroundColor(color)
            
            Text(value)
                .font(.title3)
                .fontWeight(.bold)
                .foregroundColor(EmberColors.cream)
            
            Text(label)
                .font(.caption)
                .foregroundColor(EmberColors.cream.opacity(0.7))
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 12)
        .background(
            RoundedRectangle(cornerRadius: 12)
                .fill(EmberColors.darkPlum)
        )
    }
}


struct GoalSettingsView: View {
    @Binding var isPresented: Bool
    @EnvironmentObject var calorieGoalManager: CalorieGoalManager
    @State private var goalInput: String = ""
    
    var body: some View {
        NavigationView {
            ZStack {
                EmberColors.dusk
                    .ignoresSafeArea()
                
                VStack(spacing: 24) {
                    VStack(spacing: 8) {
                        Text("Daily Calorie Goal")
                            .font(.headline)
                            .foregroundColor(EmberColors.cream)
                        
                        TextField("Enter goal", text: $goalInput)
                            .keyboardType(.numberPad)
                            .font(.system(size: 48, weight: .bold, design: .rounded))
                            .foregroundColor(EmberColors.ember)
                            .multilineTextAlignment(.center)
                            .padding()
                            .background(
                                RoundedRectangle(cornerRadius: 16)
                                    .fill(EmberColors.lightPlum)
                            )
                    }
                    .padding(.horizontal)
                    
                    Spacer()
                }
                .padding(.top, 12)
            }
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbarColorScheme(.light, for: .navigationBar)
            .toolbarBackground(EmberColors.dusk, for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("Cancel") {
                        isPresented = false
                    }
                    .foregroundColor(EmberColors.cream)
                }
                
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Save") {
                        if let goal = Double(goalInput) {
                            calorieGoalManager.dailyCalorieGoal = goal
                        }
                        isPresented = false
                    }
                    .foregroundColor(EmberColors.ember)
                }
            }
            .onAppear {
                goalInput = String(Int(calorieGoalManager.dailyCalorieGoal))
            }
        }
    }
}


struct WeightSettingsView: View {
    @Binding var isPresented: Bool
    @EnvironmentObject var weightManager: WeightManager
    @State private var startingInput: String = ""
    @State private var currentInput: String = ""
    @State private var goalInput: String = ""
    @State private var unit: WeightUnit = .lb
    @StateObject private var speechRecognizer = SpeechRecognizer()
    /// Tracks unsaved field values in pounds so unit toggles convert correctly.
    @State private var draftStartingLb: Double?
    @State private var draftCurrentLb: Double?
    @State private var draftGoalLb: Double?
    private enum PlainWeightField { case starting, goal }
    @FocusState private var plainField: PlainWeightField?
    
    var body: some View {
        NavigationView {
            ZStack {
                EmberColors.dusk.ignoresSafeArea()
                
                ScrollView {
                    VStack(spacing: 24) {
                        Picker("Unit", selection: $unit) {
                            ForEach(WeightUnit.allCases) { u in
                                Text(u.label.uppercased()).tag(u)
                            }
                        }
                        .pickerStyle(.segmented)
                        .padding(.horizontal)
                        .onChange(of: unit) { oldUnit, newUnit in
                            syncDraftFromInputs(using: oldUnit)
                            refreshInputs(from: newUnit)
                        }
                        
                        VStack(spacing: 8) {
                            Text("Starting weight")
                                .font(.headline)
                                .foregroundColor(EmberColors.cream)
                            HStack(spacing: 8) {
                                TextField("e.g. 182.4", text: $startingInput)
                                    .keyboardType(.decimalPad)
                                    .font(.system(size: 36, weight: .bold, design: .rounded))
                                    .foregroundColor(EmberColors.ember.opacity(0.85))
                                    .multilineTextAlignment(.center)
                                    .fixedSize()
                                    .focused($plainField, equals: .starting)
                                Button { plainField = .starting } label: {
                                    Image(systemName: "pencil")
                                        .font(.system(size: 16, weight: .semibold))
                                        .foregroundColor(EmberColors.cream.opacity(0.6))
                                }
                                .buttonStyle(.plain)
                                .accessibilityLabel("Edit starting weight")
                            }
                            Text(unit.label)
                                .font(.subheadline)
                                .foregroundColor(EmberColors.cream.opacity(0.7))
                        }
                        .padding(.horizontal)
                        
                        VStack(spacing: 8) {
                            Text("Current weight")
                                .font(.headline)
                                .foregroundColor(EmberColors.cream)
                            ZStack(alignment: .trailing) {
                                TextField("e.g. 182.4", text: $currentInput)
                                    .keyboardType(.decimalPad)
                                    .font(.system(size: 40, weight: .bold, design: .rounded))
                                    .foregroundColor(EmberColors.ember)
                                    .multilineTextAlignment(.center)
                                    .padding()
                                    .background(RoundedRectangle(cornerRadius: 16).fill(EmberColors.lightPlum))
                                SpeechMicButton(recognizer: speechRecognizer, accessibilityName: "Dictate weight")
                                    .padding(.trailing, 10)
                            }
                            Text(unit.label)
                                .font(.subheadline)
                                .foregroundColor(EmberColors.cream.opacity(0.7))
                            if speechRecognizer.isListening {
                                Text(speechRecognizer.transcript.isEmpty ? "Listening…" : speechRecognizer.transcript)
                                    .font(.caption)
                                    .foregroundColor(EmberColors.cream.opacity(0.6))
                            }
                        }
                        .padding(.horizontal)
                        
                        VStack(spacing: 8) {
                            Text("Goal weight")
                                .font(.headline)
                                .foregroundColor(EmberColors.cream)
                            HStack(spacing: 8) {
                                TextField("e.g. 165.0", text: $goalInput)
                                    .keyboardType(.decimalPad)
                                    .font(.system(size: 40, weight: .bold, design: .rounded))
                                    .foregroundColor(EmberColors.ember)
                                    .multilineTextAlignment(.center)
                                    .fixedSize()
                                    .focused($plainField, equals: .goal)
                                Button { plainField = .goal } label: {
                                    Image(systemName: "pencil")
                                        .font(.system(size: 16, weight: .semibold))
                                        .foregroundColor(EmberColors.cream.opacity(0.6))
                                }
                                .buttonStyle(.plain)
                                .accessibilityLabel("Edit goal weight")
                            }
                            Text(unit.label)
                                .font(.subheadline)
                                .foregroundColor(EmberColors.cream.opacity(0.7))
                        }
                        .padding(.horizontal)
                        
                        WeightProjectionChart(
                            startingWeightLb: draftStartingLb ?? weightManager.startingWeightLb,
                            currentWeightLb: draftCurrentLb ?? weightManager.currentWeightLb,
                            history: weightManager.history,
                            unit: unit
                        )
                        .padding(.horizontal)
                        
                        if !weightManager.history.isEmpty {
                            VStack(alignment: .leading, spacing: 10) {
                                Text("Recent weigh-ins")
                                    .font(.headline)
                                    .foregroundColor(EmberColors.cream)
                                ForEach(weightManager.history.prefix(5)) { entry in
                                    HStack {
                                        Text(entry.date.formatted(date: .abbreviated, time: .omitted))
                                            .foregroundColor(EmberColors.cream.opacity(0.65))
                                        Spacer()
                                        Text("\(WeightManager.format(unit.fromPounds(entry.weightLb))) \(unit.label)")
                                            .foregroundColor(EmberColors.cream)
                                            .fontWeight(.semibold)
                                    }
                                    .padding(.vertical, 6)
                                }
                            }
                            .padding()
                            .background(RoundedRectangle(cornerRadius: 16).fill(EmberColors.lightPlum))
                            .padding(.horizontal)
                        }
                        
                        Spacer()
                    }
                    .padding(.top, 12)
                    .padding(.bottom, 24)
                }
            }
            .navigationTitle("Weight")
            .navigationBarTitleDisplayMode(.inline)
            .toolbarColorScheme(.light, for: .navigationBar)
            .toolbarBackground(EmberColors.dusk, for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("Cancel") { isPresented = false }
                        .foregroundColor(EmberColors.cream)
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Save") { save() }
                        .foregroundColor(EmberColors.ember)
                }
            }
            .speechPermissionAlert(speechRecognizer)
            .onChange(of: speechRecognizer.completedTranscript) { _, spoken in
                if !spoken.isEmpty {
                    applySpokenWeight(spoken)
                }
            }
            .onAppear {
                unit = weightManager.unit
                draftStartingLb = weightManager.startingWeightLb
                draftCurrentLb = weightManager.currentWeightLb
                draftGoalLb = weightManager.goalWeightLb
                refreshInputs(from: unit)
            }
            .onDisappear {
                speechRecognizer.stopListening()
            }
        }
    }
    
    private func applySpokenWeight(_ spoken: String) {
        guard let spokenValue = SpokenWeightParser.parse(spoken) else { return }
        let formatted = WeightManager.format(spokenValue)
        guard let value = WeightManager.parseBodyWeight(formatted) else { return }
        currentInput = formatted
        draftCurrentLb = unit.toPounds(value)
    }
    
    private func syncDraftFromInputs(using inputUnit: WeightUnit) {
        let startingTrimmed = startingInput.trimmingCharacters(in: .whitespacesAndNewlines)
        if startingTrimmed.isEmpty {
            draftStartingLb = nil
        } else if let s = WeightManager.parseBodyWeight(startingTrimmed) {
            draftStartingLb = inputUnit.toPounds(s)
        }
        
        if let c = WeightManager.parseBodyWeight(currentInput) {
            draftCurrentLb = inputUnit.toPounds(c)
        }
        
        let goalTrimmed = goalInput.trimmingCharacters(in: .whitespacesAndNewlines)
        if goalTrimmed.isEmpty {
            draftGoalLb = nil
        } else if let g = WeightManager.parseBodyWeight(goalTrimmed) {
            draftGoalLb = inputUnit.toPounds(g)
        }
    }
    
    private func refreshInputs(from displayUnit: WeightUnit) {
        if let lb = draftStartingLb {
            startingInput = WeightManager.format(displayUnit.fromPounds(lb))
        } else if startingInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            startingInput = ""
        }
        
        if let lb = draftCurrentLb {
            currentInput = WeightManager.format(displayUnit.fromPounds(lb))
        }
        
        if let lb = draftGoalLb {
            goalInput = WeightManager.format(displayUnit.fromPounds(lb))
        } else if goalInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            goalInput = ""
        }
    }
    
    private func save() {
        syncDraftFromInputs(using: unit)
        weightManager.unit = unit
        
        if let lb = draftStartingLb {
            weightManager.setStartingWeight(unit.fromPounds(lb))
        } else {
            weightManager.clearStarting()
        }
        
        if let lb = draftCurrentLb {
            _ = weightManager.logCurrentWeight(unit.fromPounds(lb))
        }
        
        if let lb = draftGoalLb {
            weightManager.setGoalWeight(unit.fromPounds(lb))
        } else {
            weightManager.clearGoal()
        }
        isPresented = false
    }
}

struct WaterGoalSettingsView: View {
    @Binding var isPresented: Bool
    @EnvironmentObject var waterManager: WaterManager
    @State private var flOzInput: String = ""
    
    var body: some View {
        NavigationView {
            ZStack {
                EmberColors.dusk.ignoresSafeArea()
                
                VStack(spacing: 24) {
                    VStack(spacing: 8) {
                        Text("Daily Water Goal")
                            .font(.headline)
                            .foregroundColor(EmberColors.cream)
                        
                        TextField("fl oz", text: $flOzInput)
                            .keyboardType(.numberPad)
                            .font(.system(size: 48, weight: .bold, design: .rounded))
                            .foregroundColor(EmberColors.ember)
                            .multilineTextAlignment(.center)
                            .padding()
                            .background(
                                RoundedRectangle(cornerRadius: 16)
                                    .fill(EmberColors.lightPlum)
                            )
                        
                        Text("fl oz / day")
                            .font(.subheadline)
                            .foregroundColor(EmberColors.cream.opacity(0.7))
                        
                        if let n = Int(flOzInput), n > 0 {
                            let cups = Int(ceil(Double(n) / WaterManager.ozPerGlass))
                            Text("≈ \(cups) cups · \(Int(WaterManager.ozPerGlass)) fl oz each / \(Int(Double(n) * 29.5735)) mL")
                                .font(.caption)
                                .foregroundColor(EmberColors.cream.opacity(0.55))
                        }
                    }
                    .padding()
                    
                    Text("Cups still log 8 fl oz servings. Goal is stored in fl oz (default 125).")
                        .font(.subheadline)
                        .foregroundColor(EmberColors.cream.opacity(0.7))
                        .multilineTextAlignment(.center)
                        .padding(.horizontal)
                    
                    Spacer()
                }
                .padding(.top, 12)
            }
            .navigationTitle("Water Goal")
            .navigationBarTitleDisplayMode(.inline)
            .toolbarColorScheme(.light, for: .navigationBar)
            .toolbarBackground(EmberColors.dusk, for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("Cancel") { isPresented = false }
                        .foregroundColor(EmberColors.cream)
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Save") {
                        if let n = Int(flOzInput), n > 0 {
                            waterManager.goalFlOz = Double(n)
                        }
                        isPresented = false
                    }
                    .foregroundColor(EmberColors.ember)
                }
            }
            .onAppear {
                flOzInput = String(Int(waterManager.goalFlOz))
            }
        }
    }
}

struct WaterGlassView: View {
    let isFilled: Bool
    let onTap: () -> Void
    
    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 6)
                .fill(isFilled ? EmberColors.ember : EmberColors.dusk)
                .frame(width: 32, height: 40)
            
            VStack(spacing: 2) {
                RoundedRectangle(cornerRadius: 2)
                    .fill(isFilled ? EmberColors.cream : EmberColors.cream.opacity(0.3))
                    .frame(width: 24, height: 3)
                
                RoundedRectangle(cornerRadius: 3)
                    .fill(isFilled ? EmberColors.cream.opacity(0.9) : EmberColors.cream.opacity(0.2))
                    .frame(width: 20, height: 28)
            }
        }
        .contentShape(Rectangle())
        .highPriorityGesture(
            TapGesture().onEnded { _ in onTap() }
        )
        .accessibilityAddTraits(.isButton)
        .accessibilityLabel(isFilled ? "Filled water glass" : "Empty water glass")
    }
}
