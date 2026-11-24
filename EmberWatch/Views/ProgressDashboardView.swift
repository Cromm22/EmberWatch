import SwiftUI

enum ProgressRange: String, CaseIterable, Identifiable {
    case eightWeeks
    case threeMonths
    case oneYear

    var id: String { rawValue }

    var title: String {
        switch self {
        case .eightWeeks: return "8 weeks"
        case .threeMonths: return "3 months"
        case .oneYear: return "1 year"
        }
    }

    var dayCount: Int {
        switch self {
        case .eightWeeks: return 56
        case .threeMonths: return 90
        case .oneYear: return 365
        }
    }

    var weekBuckets: Int {
        switch self {
        case .eightWeeks: return 8
        case .threeMonths: return 12
        case .oneYear: return 12
        }
    }
}

/// Progress tab: real metrics only. Steps are omitted because HealthKit does not read step count.
struct ProgressDashboardView: View {
    @EnvironmentObject var foodDataManager: FoodDataManager
    @EnvironmentObject var calorieGoalManager: CalorieGoalManager
    @EnvironmentObject var healthKitManager: HealthKitManager
    @EnvironmentObject var weightManager: WeightManager
    @EnvironmentObject var levelManager: LevelManager
    @EnvironmentObject var friendsManager: FriendsManager
    @EnvironmentObject var avatarManager: AvatarManager
    @EnvironmentObject var characterManager: CharacterManager
    @EnvironmentObject var companionManager: CompanionManager
    @EnvironmentObject var sparksManager: SparksManager
    @EnvironmentObject var router: TevleRouter

    @State private var range: ProgressRange = .eightWeeks
    @State private var foodEntries: [FoodEntry] = []
    @State private var workouts: [WorkoutData] = []
    @State private var energyByDay: [Date: Double] = [:]
    @State private var showingBoard = false
    @State private var showingLegacyProgress = false

    var body: some View {
        NavigationView {
            ZStack {
                TevleScreenBackground()
                ScrollView {
                    VStack(alignment: .leading, spacing: 18) {
                        header
                        TevleSegmentedControl(
                            options: ProgressRange.allCases.map { ($0, $0.title) },
                            selection: $range
                        )
                        statGrid
                        weeklyChart
                        reflectionCard
                        moreLinks
                    }
                    .padding(16)
                    .padding(.bottom, 100)
                }
            }
            .navigationBarHidden(true)
            .onAppear { reload() }
            .onChange(of: range) { _, _ in reload() }
            .sheet(isPresented: $showingBoard) {
                BoardView()
                    .environmentObject(levelManager)
                    .environmentObject(sparksManager)
                    .environmentObject(friendsManager)
                    .environmentObject(avatarManager)
                    .environmentObject(characterManager)
                    .environmentObject(companionManager)
            }
            .sheet(isPresented: $showingLegacyProgress) {
                WeeklyProgressView(isPresented: $showingLegacyProgress)
                    .environmentObject(weightManager)
                    .environmentObject(foodDataManager)
                    .environmentObject(calorieGoalManager)
                    .environmentObject(healthKitManager)
            }
        }
        .navigationViewStyle(.stack)
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Your Progress")
                .font(.system(size: 30, weight: .bold, design: .rounded))
                .foregroundColor(TevlePalette.ink)
            Text(rangeCaption)
                .font(.system(size: 14, weight: .medium, design: .rounded))
                .foregroundColor(TevlePalette.secondary)
        }
    }

    private var rangeCaption: String {
        "Last \(range.dayCount) days"
    }

    private var window: (start: Date, end: Date) {
        let cal = Calendar.current
        let end = cal.date(byAdding: .day, value: 1, to: cal.startOfDay(for: Date())) ?? Date()
        let start = cal.date(byAdding: .day, value: -range.dayCount, to: cal.startOfDay(for: Date())) ?? Date()
        return (start, end)
    }

    private var consistentDays: Int {
        let cal = Calendar.current
        var days = Set<Date>()
        for entry in foodEntries {
            days.insert(cal.startOfDay(for: entry.timestamp))
        }
        for workout in workouts {
            days.insert(cal.startOfDay(for: workout.startDate))
        }
        return days.count
    }

    private var totalActiveHours: Double {
        workouts.reduce(0) { $0 + $1.duration } / 3600.0
    }

    private var averageActiveEnergy: Int {
        let values = energyByDay.values.filter { $0 > 0 }
        guard !values.isEmpty else { return Int(healthKitManager.totalCaloriesBurned) }
        return Int(values.reduce(0, +) / Double(values.count))
    }

    private var workoutCount: Int { workouts.count }

    private var weightDeltaText: String {
        let weighIns = weightManager.weighIns(from: window.start, to: window.end)
        guard weighIns.count >= 2, let first = weighIns.first, let last = weighIns.last else {
            return "—"
        }
        let delta = weightManager.unit.fromPounds(last.weightLb - first.weightLb)
        let formatted = WeightManager.format(abs(delta))
        if abs(delta) < 0.05 { return "0 \(weightManager.unit.label)" }
        return "\(delta < 0 ? "-" : "+")\(formatted) \(weightManager.unit.label)"
    }

    private var statGrid: some View {
        LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
            ProgressStatCard(
                icon: "figure.walk",
                title: "Avg. active energy",
                value: averageActiveEnergy == 0 ? "—" : averageActiveEnergy.formatted(),
                delta: energyDeltaCaption,
                tint: TevlePalette.sage
            )
            ProgressStatCard(
                icon: "calendar",
                title: "Consistent days",
                value: "\(consistentDays)",
                delta: "of \(range.dayCount) days",
                tint: TevlePalette.sageMid
            )
            ProgressStatCard(
                icon: "clock.fill",
                title: "Active time",
                value: totalActiveHours == 0 ? "—" : String(format: "%.1f hrs", totalActiveHours),
                delta: workoutCount == 1 ? "1 workout" : "\(workoutCount) workouts",
                tint: TevlePalette.peach
            )
            ProgressStatCard(
                icon: "scalemass.fill",
                title: "Weight",
                value: weightDeltaText,
                delta: "First to latest weigh-in",
                tint: TevlePalette.fat
            )
        }
    }

    private var energyDeltaCaption: String {
        guard !energyByDay.isEmpty else { return "Move calories / day" }
        return "Move calories / day"
    }

    private var weeklyPoints: [Double] {
        let cal = Calendar.current
        let buckets = range.weekBuckets
        let daysPerBucket = max(1, range.dayCount / buckets)
        var counts = Array(repeating: 0.0, count: buckets)
        var logged = Set<Date>()
        for entry in foodEntries {
            logged.insert(cal.startOfDay(for: entry.timestamp))
        }
        for workout in workouts {
            logged.insert(cal.startOfDay(for: workout.startDate))
        }
        let start = window.start
        for day in logged {
            let offset = cal.dateComponents([.day], from: start, to: day).day ?? 0
            let index = min(buckets - 1, max(0, offset / daysPerBucket))
            counts[index] += 1
        }
        return counts
    }

    private var weeklyChart: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Weekly consistency")
                .font(.system(size: 18, weight: .bold, design: .rounded))
                .foregroundColor(TevlePalette.ink)
            WeeklyConsistencyChart(points: weeklyPoints)
                .frame(height: 140)
            HStack {
                ForEach(0..<weeklyPoints.count, id: \.self) { i in
                    Text(range == .eightWeeks ? "W\(i + 1)" : "\(i + 1)")
                        .font(.system(size: 10, weight: .medium, design: .rounded))
                        .foregroundColor(TevlePalette.secondary)
                        .frame(maxWidth: .infinity)
                }
            }
        }
        .padding(16)
        .background(TevleCardBackground())
    }

    private var reflectionCard: some View {
        HStack(alignment: .top, spacing: 12) {
            EmberFlameAvatar(level: 3, size: 42)
                .frame(width: 46, height: 50)
            VStack(alignment: .leading, spacing: 4) {
                Text("Ember's reflection")
                    .font(.system(size: 15, weight: .bold, design: .rounded))
                    .foregroundColor(TevlePalette.ink)
                Text(reflectionCopy)
                    .font(.system(size: 14, weight: .medium, design: .rounded))
                    .foregroundColor(TevlePalette.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(16)
        .background(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .fill(Color(hex: "#F4E9DA"))
        )
    }

    private var reflectionCopy: String {
        if consistentDays == 0 && workoutCount == 0 {
            return "Whenever you're ready, one logged meal or walk will start this picture."
        }
        if Double(consistentDays) >= Double(range.dayCount) * 0.5 {
            return "You're finding your rhythm. Your consistent effort is making a difference."
        }
        if workoutCount >= 3 {
            return "Movement is showing up. Keep stacking those sessions — Ember's proud of the follow-through."
        }
        return "You're building the habit. A few more logged days and this chart will tell a stronger story."
    }

    private var moreLinks: some View {
        VStack(spacing: 10) {
            Button {
                showingLegacyProgress = true
            } label: {
                TevleSettingsRow(icon: "chart.bar.fill", title: "This week's details", subtitle: "Weight, calorie days, workouts")
            }
            .buttonStyle(.plain)
            .tevleCard(padding: 12)

            Button {
                showingBoard = true
            } label: {
                TevleSettingsRow(icon: "person.2.fill", title: "Friends", subtitle: "Board and friend codes")
            }
            .buttonStyle(.plain)
            .tevleCard(padding: 12)

            Button {
                router.showWeeklyReview = true
            } label: {
                TevleSettingsRow(icon: "sparkles", title: "Your week with Ember", subtitle: "A gentle recap")
            }
            .buttonStyle(.plain)
            .tevleCard(padding: 12)
        }
    }

    private func reload() {
        let win = window
        foodEntries = foodDataManager.entries(from: win.start, to: win.end)
        healthKitManager.fetchWeekActivity(from: win.start, to: win.end) { fetchedWorkouts, energy in
            workouts = fetchedWorkouts
            energyByDay = energy
        }
    }
}

private struct ProgressStatCard: View {
    let icon: String
    let title: String
    let value: String
    let delta: String
    let tint: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Image(systemName: icon)
                .font(.system(size: 16, weight: .semibold))
                .foregroundColor(tint)
            Text(title)
                .font(.system(size: 12, weight: .medium, design: .rounded))
                .foregroundColor(TevlePalette.secondary)
            Text(value)
                .font(.system(size: 26, weight: .bold, design: .rounded))
                .foregroundColor(TevlePalette.ink)
                .minimumScaleFactor(0.6)
                .lineLimit(1)
                .monospacedDigit()
            Text(delta)
                .font(.system(size: 12, weight: .medium, design: .rounded))
                .foregroundColor(TevlePalette.sageMid)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(TevleCardBackground(corner: 18))
    }
}

struct WeeklyConsistencyChart: View {
    let points: [Double]

    var body: some View {
        GeometryReader { geo in
            let maxY = max(points.max() ?? 1, 1)
            let stepX = points.count > 1 ? geo.size.width / CGFloat(points.count - 1) : geo.size.width
            Path { path in
                for (i, value) in points.enumerated() {
                    let x = CGFloat(i) * stepX
                    let y = geo.size.height - CGFloat(value / maxY) * (geo.size.height - 8) - 4
                    if i == 0 { path.move(to: CGPoint(x: x, y: y)) }
                    else { path.addLine(to: CGPoint(x: x, y: y)) }
                }
            }
            .stroke(TevlePalette.sageMid, style: StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round))

            ForEach(Array(points.enumerated()), id: \.offset) { i, value in
                let x = CGFloat(i) * stepX
                let y = geo.size.height - CGFloat(value / maxY) * (geo.size.height - 8) - 4
                Circle()
                    .fill(TevlePalette.sage)
                    .frame(width: 8, height: 8)
                    .position(x: x, y: y)
            }
        }
        .padding(.horizontal, 6)
        .accessibilityLabel("Weekly consistency chart")
    }
}
