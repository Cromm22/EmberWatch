import SwiftUI

/// Today tab, matched to the mock. All numbers come from live managers.
struct TodayHomeView: View {
    @EnvironmentObject var healthKitManager: HealthKitManager
    @EnvironmentObject var foodDataManager: FoodDataManager
    @EnvironmentObject var calorieGoalManager: CalorieGoalManager
    @EnvironmentObject var waterManager: WaterManager
    @EnvironmentObject var avatarManager: AvatarManager
    @EnvironmentObject var levelManager: LevelManager
    @EnvironmentObject var workoutGoalManager: WorkoutGoalManager
    @EnvironmentObject var router: TevleRouter
    @Binding var selectedTab: Int
    @AppStorage("profile.realName") private var realName: String = ""

    var remainingCalories: Double {
        calorieGoalManager.calculateRemainingCalories(
            burned: healthKitManager.totalCaloriesBurned,
            consumed: foodDataManager.totalCaloriesConsumed
        )
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                topBar
                greetingBlock
                TevleLandscapeHeader(
                    speech: emberSpeech,
                    emberLevel: levelManager.level,
                    emberStyle: avatarManager.selectedStyle,
                    onCheckIn: {
                    selectedTab = TevleTab.ember.rawValue
                    AnalyticsService.track("Home.checkIn")
                })
                if healthKitManager.authorizationStatus != .authorized {
                    healthBanner
                }
                todayFocus
                dailySnapshot
                consistencyBanner
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
        }
        .tevleTabBarContentInset()
        .background(TevleScreenBackground())
    }

    private var topBar: some View {
        HStack(alignment: .center) {
            VStack(alignment: .leading, spacing: 2) {
                Text("tevle")
                    .font(.system(size: 28, weight: .semibold, design: .rounded))
                    .foregroundColor(TevlePalette.ink)
                Text(Date().formatted(.dateTime.weekday(.wide).month(.wide).day()))
                    .font(.system(size: 13, weight: .medium, design: .rounded))
                    .foregroundColor(TevlePalette.secondary)
            }
            Spacer()
            Button {
                router.showWeeklyReview = true
                AnalyticsService.track("Home.weeklyReview", opensScreen: true)
            } label: {
                Image(systemName: "bell")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundColor(TevlePalette.ink)
                    .frame(width: 36, height: 36)
                    .background(Circle().fill(Color.white.opacity(0.85)))
            }
            .accessibilityLabel("Weekly review")
            Button {
                router.showSettings = true
                AnalyticsService.track("Home.settings", opensScreen: true)
            } label: {
                EmberFlameAvatar(level: levelManager.level, size: 34, style: avatarManager.selectedStyle)
                    .frame(width: 36, height: 40)
                    .clipShape(Circle())
                    .overlay(Circle().strokeBorder(Color.white, lineWidth: 2))
            }
            .accessibilityLabel("Settings")
        }
    }

    private var greetingName: String {
        TevleUserName.displayName(
            realName: realName,
            fallback: avatarManager.emberName.isEmpty ? "there" : avatarManager.emberName
        )
    }

    private var greetingBlock: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("\(TevleUserName.timeOfDayGreeting()), \(greetingName).")
                .font(.system(size: 28, weight: .bold, design: .rounded))
                .foregroundColor(TevlePalette.ink)
                .fixedSize(horizontal: false, vertical: true)
            Text("Let's make today a good day.")
                .font(.system(size: 15, weight: .medium, design: .rounded))
                .foregroundColor(TevlePalette.secondary)
        }
    }

    private var emberSpeech: String {
        if levelManager.streakCount >= 3 {
            return "You made time for yourself \(levelManager.streakCount) days running. Let's build on that today."
        }
        if foodDataManager.todayFoodEntries.isEmpty {
            return "Whenever you're ready, log a meal and I'll keep you company on the details."
        }
        if remainingCalories >= 0 {
            return "Nice start. You're on track — keep it kind and steady."
        }
        return "One choice at a time. Today still has room for a win."
    }

    private var walkDone: Bool {
        healthKitManager.exerciseMinutes >= 10 || !healthKitManager.workouts.isEmpty
    }

    private var mealDone: Bool {
        !foodDataManager.todayFoodEntries.isEmpty
    }

    private var waterDone: Bool {
        waterManager.glassesLogged >= waterManager.glassesGoal
    }

    private var todayFocus: some View {
        VStack(alignment: .leading, spacing: 12) {
            TevleSectionHeader(title: "Today's focus", subtitle: "Personalized for you")
            focusRow(
                icon: "figure.walk",
                title: walkDone ? "You moved today" : "Take a 15-minute walk",
                subtitle: walkDone
                    ? "\(Int(healthKitManager.exerciseMinutes)) min of exercise"
                    : "Make time for movement",
                done: walkDone
            ) {
                router.showWorkouts = true
                AnalyticsService.track("Home.focusWalk", opensScreen: true)
            }
            focusRow(
                icon: "fork.knife",
                title: mealDone ? "Meal logged" : "Log your next meal",
                subtitle: mealDone ? "Stay aware of your nutrition" : "Stay aware of your nutrition",
                done: mealDone
            ) {
                selectedTab = TevleTab.food.rawValue
                AnalyticsService.track("Home.focusMeal")
            }
            focusRow(
                icon: "drop.fill",
                title: waterDone ? "Hydration goal hit" : "Drink another glass of water",
                subtitle: "\(waterManager.glassesLogged) of \(waterManager.glassesGoal) glasses today",
                done: waterDone
            ) {
                router.showWater = true
                AnalyticsService.track("Home.focusWater", opensScreen: true)
            }
        }
        .padding(16)
        .background(TevleCardBackground())
    }

    private func focusRow(icon: String, title: String, subtitle: String, done: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Image(systemName: icon)
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundColor(TevlePalette.sage)
                    .frame(width: 22)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.system(size: 16, weight: .semibold, design: .rounded))
                        .foregroundColor(TevlePalette.ink)
                    Text(subtitle)
                        .font(.system(size: 13, weight: .medium, design: .rounded))
                        .foregroundColor(TevlePalette.secondary)
                }
                Spacer()
                TevleCheckCircle(filled: done)
            }
        }
        .buttonStyle(.plain)
    }

    private var dailySnapshot: some View {
        VStack(alignment: .leading, spacing: 12) {
            TevleSectionHeader(title: "Your daily snapshot")
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
                snapshotCard(
                    title: "Nutrition",
                    value: Int(foodDataManager.totalCaloriesConsumed).formatted(),
                    caption: "of \(Int(calorieGoalManager.dailyCalorieGoal).formatted()) kcal",
                    progress: calorieGoalManager.dailyCalorieGoal > 0
                        ? foodDataManager.totalCaloriesConsumed / calorieGoalManager.dailyCalorieGoal
                        : 0
                ) {
                    router.showNutrition = true
                    AnalyticsService.track("Home.nutrition", opensScreen: true)
                }
                snapshotCard(
                    title: "Movement",
                    value: movementValue,
                    caption: movementCaption,
                    progress: movementProgress
                ) {
                    router.showWorkouts = true
                    AnalyticsService.track("Home.movement", opensScreen: true)
                }
                snapshotCard(
                    title: "Protein",
                    value: "\(Int(foodDataManager.totalProtein.rounded())) g",
                    caption: "of \(Int(calorieGoalManager.dailyProteinGoal.rounded())) g",
                    progress: calorieGoalManager.dailyProteinGoal > 0
                        ? foodDataManager.totalProtein / calorieGoalManager.dailyProteinGoal
                        : 0
                ) {
                    router.showNutrition = true
                }
                snapshotCard(
                    title: "Hydration",
                    value: "\(waterManager.glassesLogged) glasses",
                    caption: "of \(waterManager.glassesGoal)",
                    progress: waterManager.glassesGoal > 0
                        ? Double(waterManager.glassesLogged) / Double(waterManager.glassesGoal)
                        : 0
                ) {
                    router.showWater = true
                    AnalyticsService.track("Home.water", opensScreen: true)
                }
            }
        }
    }

    private var movementValue: String {
        if healthKitManager.exerciseMinutes > 0 {
            return "\(Int(healthKitManager.exerciseMinutes)) min"
        }
        if healthKitManager.totalCaloriesBurned > 0 {
            return "\(Int(healthKitManager.totalCaloriesBurned))"
        }
        return "—"
    }

    private var movementCaption: String {
        if healthKitManager.exerciseMinutes > 0 {
            let goal = max(workoutGoalManager.targetMinutes, 1)
            return "of \(goal) min exercise"
        }
        return "kcal active energy"
    }

    private var movementProgress: Double {
        let goal = Double(max(workoutGoalManager.targetMinutes, 1))
        if healthKitManager.exerciseMinutes > 0 {
            return healthKitManager.exerciseMinutes / goal
        }
        return 0
    }

    private func snapshotCard(title: String, value: String, caption: String, progress: Double, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 8) {
                Text(title)
                    .font(.system(size: 13, weight: .medium, design: .rounded))
                    .foregroundColor(TevlePalette.secondary)
                Text(value)
                    .font(.system(size: 22, weight: .bold, design: .rounded))
                    .foregroundColor(TevlePalette.ink)
                    .minimumScaleFactor(0.6)
                    .lineLimit(1)
                    .monospacedDigit()
                Text(caption)
                    .font(.system(size: 12, weight: .medium, design: .rounded))
                    .foregroundColor(TevlePalette.secondary)
                TevleThinBar(progress: progress)
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(TevleCardBackground(corner: 18))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(title), \(value), \(caption)")
    }

    private var consistencyBanner: some View {
        HStack(alignment: .top, spacing: 10) {
            EmberFlameAvatar(level: 3, size: 28, showsAura: false, animate: false)
                .frame(width: 32, height: 36)
            VStack(alignment: .leading, spacing: 2) {
                Text("You're building consistency")
                    .font(.system(size: 15, weight: .bold, design: .rounded))
                    .foregroundColor(TevlePalette.ink)
                Text(consistencyLine)
                    .font(.system(size: 13, weight: .medium, design: .rounded))
                    .foregroundColor(TevlePalette.secondary)
            }
            Spacer(minLength: 0)
        }
        .padding(14)
        .background(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(Color(hex: "#F3E9DC"))
        )
    }

    private var consistencyLine: String {
        if levelManager.streakCount > 0 {
            return "You made time for your health on \(levelManager.streakCount) of the last 7 days."
        }
        return "Log a meal, a walk, or water — one small step still counts."
    }

    private var healthBanner: some View {
        Button {
            if healthKitManager.authorizationStatus == .denied {
                router.showHealthConnect = true
            } else {
                healthKitManager.requestAuthorization()
            }
        } label: {
            HStack(spacing: 10) {
                Image(systemName: "heart.circle.fill")
                    .foregroundColor(TevlePalette.sage)
                VStack(alignment: .leading, spacing: 2) {
                    Text(healthKitManager.authorizationStatus == .denied ? "Health access is off" : "Connect Apple Health")
                        .font(.system(size: 15, weight: .semibold, design: .rounded))
                        .foregroundColor(TevlePalette.ink)
                    Text("Sync workouts and Move calories from your watch or tracker.")
                        .font(.caption)
                        .foregroundColor(TevlePalette.secondary)
                }
                Spacer()
            }
            .padding(14)
            .background(TevleCardBackground(corner: 18))
        }
        .buttonStyle(.plain)
    }
}
