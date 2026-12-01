import SwiftUI
import UIKit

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
    @Environment(\.scenePhase) private var scenePhase
    @StateObject private var focusCompletions = TodayFocusCompletionStore()
    @State private var checkInMessage: String = CheckInPhrases.next()

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                topBar
                greetingBlock
                TevleLandscapeHeader(
                    speech: checkInMessage,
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
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { focusCompletions.noteCalendarChange() }
        }
        .onChange(of: selectedTab) { old, tab in
            if tab == TevleTab.today.rawValue, old != tab {
                checkInMessage = CheckInPhrases.next()
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.significantTimeChangeNotification)) { _ in
            focusCompletions.noteCalendarChange()
        }
    }

    private var topBar: some View {
        HStack(alignment: .center) {
            Text("Tevle")
                .font(.system(size: 33, weight: .semibold, design: .rounded))
                .foregroundColor(TevlePalette.ink)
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

    private var walkDone: Bool {
        healthKitManager.exerciseMinutes >= 10 || !healthKitManager.workouts.isEmpty
    }

    private var mealDone: Bool {
        !foodDataManager.todayFoodEntries.isEmpty
    }

    private var waterDone: Bool {
        waterManager.glassesLogged >= waterManager.glassesGoal
    }

    private func autoDone(for id: TodayFocusItemID) -> Bool {
        switch id {
        case .walk: return walkDone
        case .meal: return mealDone
        case .water: return waterDone
        case .meditate, .stretch, .sleep, .veggies, .screenBreak, .mobility, .win:
            return false
        }
    }

    private func subtitle(for item: TodayFocusItem) -> String {
        switch item.id {
        case .walk:
            return walkDone
                ? "\(Int(healthKitManager.exerciseMinutes)) min of exercise"
                : item.subtitle
        case .water:
            return "\(waterManager.glassesLogged) of \(waterManager.glassesGoal) glasses today"
        default:
            return item.subtitle
        }
    }

    private var todayFocus: some View {
        VStack(alignment: .leading, spacing: 12) {
            TevleSectionHeader(title: "Today's focus", subtitle: "Personalized for you")
            ForEach(focusCompletions.todayItems()) { item in
                TodayFocusRow(
                    icon: item.icon,
                    title: item.title,
                    subtitle: subtitle(for: item),
                    done: focusCompletions.isCompleted(item.id, autoDone: autoDone(for: item.id)),
                    onToggle: { toggleFocus(item.id, autoDone: autoDone(for: item.id)) },
                    onSwap: { swapFocus(item.id) }
                )
                .id(item.id)
                .transition(.opacity.combined(with: .scale(scale: 0.98)))
            }
        }
        .padding(16)
        .background(TevleCardBackground())
    }

    private func toggleFocus(_ id: TodayFocusItemID, autoDone: Bool) {
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        let nowComplete = withAnimation(.spring(response: 0.32, dampingFraction: 0.78)) {
            focusCompletions.toggle(id, autoDone: autoDone)
        }
        AnalyticsService.track("Home.focusToggle.\(id.rawValue)")
        guard nowComplete else { return }
        let ids = focusCompletions.todayItemIDs()
        if focusCompletions.areAllCompleted(ids, autoDone: { self.autoDone(for: $0) }) {
            router.presentCelebration(
                headline: FocusCelebrationHeadlines.next(),
                line: Self.focusCelebrationLine
            )
        }
    }

    private func swapFocus(_ id: TodayFocusItemID) {
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        withAnimation(.spring(response: 0.38, dampingFraction: 0.86)) {
            _ = focusCompletions.swapItem(id)
        }
        AnalyticsService.track("Home.focusSwap.\(id.rawValue)")
    }

    /// Subtitle under the rotating focus-completion headline.
    private static let focusCelebrationLine =
        "You followed through on today's focus and kept your momentum going."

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

// MARK: - Check-in speech

/// Uplifting Ember lines for the Today check-in card.
/// Picks at random and never repeats the previous phrase.
enum CheckInPhrases {
    static let phrases = [
        "You're doing better than you think.",
        "Every small step counts. Proud of you!",
        "Today is a fresh start. Let's make it a good one.",
        "Your future self is cheering you on.",
        "Progress, not perfection.",
        "You've got this, one choice at a time.",
        "Showing up is half the win. Nice job being here!",
        "Be kind to yourself today. You're growing.",
        "Little habits, big glow-up.",
        "Ember believes in you!",
    ]

    static let lastPhraseKey = "tevle.checkin.lastPhrase"

    static func next(defaults: UserDefaults = .standard) -> String {
        let last = defaults.string(forKey: lastPhraseKey)
        let pool = phrases.filter { $0 != last }
        let choice = pool.randomElement() ?? phrases[0]
        defaults.set(choice, forKey: lastPhraseKey)
        return choice
    }
}

// MARK: - Today's focus checklist

enum TodayFocusItemID: String, CaseIterable {
    case walk
    case meal
    case water
    case meditate
    case stretch
    case sleep
    case veggies
    case screenBreak
    case mobility
    case win
}

struct TodayFocusItem: Identifiable, Equatable, Hashable {
    let id: TodayFocusItemID
    let icon: String
    let title: String
    let subtitle: String

    static let dailyCount = 3

    static let pool: [TodayFocusItem] = [
        TodayFocusItem(id: .walk, icon: "figure.walk", title: "Take a 15-minute walk", subtitle: "Make time for movement"),
        TodayFocusItem(id: .meal, icon: "fork.knife", title: "Log a balanced meal", subtitle: "Stay aware of your nutrition"),
        TodayFocusItem(id: .water, icon: "drop.fill", title: "Drink another glass of water", subtitle: "Stay hydrated"),
        TodayFocusItem(id: .meditate, icon: "figure.mind.and.body", title: "Meditate for 5 minutes", subtitle: "A short pause for your mind"),
        TodayFocusItem(id: .stretch, icon: "figure.flexibility", title: "Stretch for 10 minutes", subtitle: "Loosen up and reset"),
        TodayFocusItem(id: .sleep, icon: "bed.double.fill", title: "Get 7+ hours of sleep tonight", subtitle: "Protect tonight's rest"),
        TodayFocusItem(id: .veggies, icon: "leaf.fill", title: "Eat a serving of veggies", subtitle: "Add color to your plate"),
        TodayFocusItem(id: .screenBreak, icon: "iphone.slash", title: "Take a screen-free break", subtitle: "Give your eyes a rest"),
        TodayFocusItem(id: .mobility, icon: "figure.yoga", title: "Do 10 minutes of mobility or yoga", subtitle: "Move gently and stay limber"),
        TodayFocusItem(id: .win, icon: "star.fill", title: "Write down one win from today", subtitle: "Notice something that went well"),
    ]

    static let byID: [TodayFocusItemID: TodayFocusItem] = Dictionary(
        uniqueKeysWithValues: pool.map { ($0.id, $0) }
    )
}

/// Picks 3 focus items for the local day from the pool of 10.
/// Seeded by date so relaunch and re-render keep the same set; avoids yesterday's exact set when another combination exists.
/// Manual swaps persist under `tevle.focus.picks.YYYY-MM-DD` for the rest of that local day.
enum TodayFocusDailyPicks {
    static let picksKeyPrefix = "tevle.focus.picks"

    static func items(now: Date = Date(), calendar: Calendar = .current, defaults: UserDefaults = .standard) -> [TodayFocusItem] {
        itemIDs(now: now, calendar: calendar, defaults: defaults).compactMap { TodayFocusItem.byID[$0] }
    }

    static func itemIDs(now: Date = Date(), calendar: Calendar = .current, defaults: UserDefaults = .standard) -> [TodayFocusItemID] {
        let todayKey = TodayFocusCompletionStore.dayKey(now, calendar: calendar)
        if let stored = persistedIDs(dayKey: todayKey, defaults: defaults) {
            return stored
        }
        return seededItemIDs(now: now, calendar: calendar)
    }

    static func picksKey(_ dayKey: String) -> String {
        "\(picksKeyPrefix).\(dayKey)"
    }

    /// Replaces `id` with a random pool item that is not currently shown. Persists the new set for today.
    @discardableResult
    static func replace(
        _ id: TodayFocusItemID,
        now: Date = Date(),
        calendar: Calendar = .current,
        defaults: UserDefaults = .standard
    ) -> TodayFocusItemID? {
        var ids = itemIDs(now: now, calendar: calendar, defaults: defaults)
        guard let index = ids.firstIndex(of: id) else { return nil }
        let shown = Set(ids)
        let candidates = TodayFocusItem.pool.map(\.id).filter { !shown.contains($0) }
        guard let replacement = candidates.randomElement() else { return nil }
        ids[index] = replacement
        defaults.set(ids.map(\.rawValue), forKey: picksKey(TodayFocusCompletionStore.dayKey(now, calendar: calendar)))
        return replacement
    }

    static func persistedIDs(dayKey: String, defaults: UserDefaults) -> [TodayFocusItemID]? {
        guard let raw = defaults.stringArray(forKey: picksKey(dayKey)),
              raw.count == TodayFocusItem.dailyCount else { return nil }
        let ids = raw.compactMap(TodayFocusItemID.init(rawValue:))
        guard ids.count == TodayFocusItem.dailyCount, Set(ids).count == TodayFocusItem.dailyCount else { return nil }
        return ids
    }

    static func seededItemIDs(now: Date = Date(), calendar: Calendar = .current) -> [TodayFocusItemID] {
        let today = calendar.startOfDay(for: now)
        let todayKey = TodayFocusCompletionStore.dayKey(today, calendar: calendar)
        guard let yesterday = calendar.date(byAdding: .day, value: -1, to: today) else {
            return draw(dayKey: todayKey)
        }
        let yesterdayKey = TodayFocusCompletionStore.dayKey(yesterday, calendar: calendar)
        var yesterdayAvoided: Set<TodayFocusItemID> = []
        if let dayBefore = calendar.date(byAdding: .day, value: -1, to: yesterday) {
            yesterdayAvoided = Set(draw(dayKey: TodayFocusCompletionStore.dayKey(dayBefore, calendar: calendar)))
        }
        let yesterdayIDs = draw(dayKey: yesterdayKey, avoiding: yesterdayAvoided)
        return draw(dayKey: todayKey, avoiding: Set(yesterdayIDs))
    }

    static func draw(dayKey: String, avoiding: Set<TodayFocusItemID> = []) -> [TodayFocusItemID] {
        let pool = TodayFocusItem.pool.map(\.id)
        for salt in UInt64(0)..<32 {
            var rng = SplitMix64(seed: fnv64(dayKey) &+ salt &* 0x9E3779B97F4A7C15)
            var items = pool
            for i in stride(from: items.count - 1, through: 1, by: -1) {
                let j = Int.random(in: 0...i, using: &rng)
                items.swapAt(i, j)
            }
            let pick = Array(items.prefix(TodayFocusItem.dailyCount))
            if avoiding.isEmpty || Set(pick) != avoiding {
                return pick
            }
        }
        var fallback = Array(pool.prefix(TodayFocusItem.dailyCount))
        if let swap = pool.first(where: { !avoiding.contains($0) && !fallback.contains($0) }), !fallback.isEmpty {
            fallback[fallback.count - 1] = swap
        }
        return fallback
    }

    private static func fnv64(_ string: String) -> UInt64 {
        var hash: UInt64 = 14_695_981_039_346_656_037
        for byte in string.utf8 {
            hash ^= UInt64(byte)
            hash = hash &* 1_099_511_628_211
        }
        return hash
    }
}

private struct SplitMix64: RandomNumberGenerator {
    private var state: UInt64

    init(seed: UInt64) {
        state = seed == 0 ? 0x9E3779B97F4A7C15 : seed
    }

    mutating func next() -> UInt64 {
        state &+= 0x9E3779B97F4A7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9
        z = (z ^ (z >> 27)) &* 0x94D049BB133111EB
        return z ^ (z >> 31)
    }
}

/// One Today's focus row. Tapping the row toggles completion; the trailing swap control replaces the goal.
private struct TodayFocusRow: View {
    let icon: String
    let title: String
    let subtitle: String
    let done: Bool
    let onToggle: () -> Void
    let onSwap: () -> Void

    var body: some View {
        HStack(spacing: 8) {
            Button(action: onToggle) {
                HStack(spacing: 12) {
                    Image(systemName: icon)
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundColor(done ? TevlePalette.sage.opacity(0.7) : TevlePalette.sage)
                        .frame(width: 22)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(title)
                            .font(.system(size: 16, weight: .semibold, design: .rounded))
                            .foregroundColor(done ? TevlePalette.secondary : TevlePalette.ink)
                            .strikethrough(done, color: TevlePalette.secondary)
                        Text(subtitle)
                            .font(.system(size: 13, weight: .medium, design: .rounded))
                            .foregroundColor(TevlePalette.secondary)
                    }
                    Spacer(minLength: 0)
                    TevleCheckCircle(filled: done)
                        .scaleEffect(done ? 1.04 : 1)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
                .animation(.spring(response: 0.32, dampingFraction: 0.78), value: done)
            }
            .buttonStyle(TodayFocusRowButtonStyle())
            .accessibilityLabel(title)
            .accessibilityValue(done ? "Completed" : "Not completed")
            .accessibilityHint("Marks this focus item complete or incomplete")
            .accessibilityAddTraits(.isButton)
            .accessibilityAddTraits(done ? .isSelected : [])

            Button(action: onSwap) {
                Image(systemName: "arrow.triangle.2.circlepath")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundColor(TevlePalette.secondary)
                    .frame(width: 28, height: 28)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Swap goal")
            .accessibilityHint("Replaces this focus item with a different one")
        }
        .contextMenu {
            Button {
                onSwap()
            } label: {
                Label("Swap goal", systemImage: "arrow.triangle.2.circlepath")
            }
        }
    }
}

private struct TodayFocusRowButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .opacity(configuration.isPressed ? 0.7 : 1)
    }
}

/// Per-item, per-day completion for Today's focus.
/// Live auto-done is the default; a tap stores an override for that local day.
@MainActor
final class TodayFocusCompletionStore: ObservableObject {
    static let keyPrefix = "tevle.focus"

    private let defaults: UserDefaults
    private let calendar: Calendar

    init(defaults: UserDefaults = .standard, calendar: Calendar = .current) {
        self.defaults = defaults
        self.calendar = calendar
    }

    func isCompleted(_ id: TodayFocusItemID, autoDone: Bool, now: Date = Date()) -> Bool {
        Self.resolved(override: override(for: id, now: now), autoDone: autoDone)
    }

    func todayItems(now: Date = Date()) -> [TodayFocusItem] {
        TodayFocusDailyPicks.items(now: now, calendar: calendar, defaults: defaults)
    }

    func todayItemIDs(now: Date = Date()) -> [TodayFocusItemID] {
        TodayFocusDailyPicks.itemIDs(now: now, calendar: calendar, defaults: defaults)
    }

    func areAllCompleted(_ ids: [TodayFocusItemID], autoDone: (TodayFocusItemID) -> Bool, now: Date = Date()) -> Bool {
        ids.allSatisfy { isCompleted($0, autoDone: autoDone($0), now: now) }
    }

    @discardableResult
    func toggle(_ id: TodayFocusItemID, autoDone: Bool, now: Date = Date()) -> Bool {
        let next = !isCompleted(id, autoDone: autoDone, now: now)
        objectWillChange.send()
        defaults.set(next, forKey: storageKey(id, now: now))
        return next
    }

    /// Replaces a shown item with another from the pool. The incoming item starts incomplete.
    @discardableResult
    func swapItem(_ id: TodayFocusItemID, now: Date = Date()) -> TodayFocusItemID? {
        guard let replacement = TodayFocusDailyPicks.replace(id, now: now, calendar: calendar, defaults: defaults) else {
            return nil
        }
        defaults.set(false, forKey: storageKey(replacement, now: now))
        objectWillChange.send()
        return replacement
    }

    func override(for id: TodayFocusItemID, now: Date = Date()) -> Bool? {
        let key = storageKey(id, now: now)
        guard defaults.object(forKey: key) != nil else { return nil }
        return defaults.bool(forKey: key)
    }

    func noteCalendarChange() {
        objectWillChange.send()
    }

    func storageKey(_ id: TodayFocusItemID, now: Date = Date()) -> String {
        "\(Self.keyPrefix).\(Self.dayKey(now, calendar: calendar)).\(id.rawValue)"
    }

    static func resolved(override: Bool?, autoDone: Bool) -> Bool {
        override ?? autoDone
    }

    nonisolated static func dayKey(_ date: Date, calendar: Calendar = .current) -> String {
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
    }
}
