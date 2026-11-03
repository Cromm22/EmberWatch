import SwiftUI

/// Compact greeting at the top of Home: hero, greeting + date, one line about yesterday,
/// three reply chips, and a Today's focus card shaped by the reply.
struct MorningGreetingView: View {
    @EnvironmentObject var foodDataManager: FoodDataManager
    @EnvironmentObject var waterManager: WaterManager
    @EnvironmentObject var calorieGoalManager: CalorieGoalManager
    @EnvironmentObject var characterManager: CharacterManager
    @ObservedObject private var center = CompanionCenter.shared
    @AppStorage(CompanionSettings.morningEnabled) private var enabled = true
    @AppStorage("profile.realName") private var realName = ""
    @State private var collapsed = false
    @State private var dismissed = false

    private var dayKey: String { CompanionCenter.dayKey() }
    var heroImage: String { characterManager.selectedBuild?.heroImageName ?? "EmberHero" }
    var heroName: String {
        characterManager.selectedBuild.map { HeroNameStore.shared.name(for: $0) } ?? "Orbit"
    }

    var body: some View {
        Group {
            if !enabled || dismissed {
                checkInPill
            } else {
                card
            }
        }
        .onAppear {
            dismissed = UserDefaults.standard.bool(forKey: "companion.greetingDismissed.\(dayKey)")
            collapsed = UserDefaults.standard.bool(forKey: "companion.greetingCollapsed.\(dayKey)")
            center.refreshMood()
        }
    }

    private var checkInPill: some View {
        HStack {
            Spacer()
            Button {
                AnalyticsService.track("Companion.checkInButton")
                center.openCheckIn(context: nil)
            } label: {
                HStack(spacing: 6) {
                    Image(heroImage).resizable().scaledToFit().frame(width: 22, height: 22)
                    Text("Check In").font(.caption.weight(.semibold)).lineLimit(1)
                }
                .foregroundColor(EmberColors.ember)
                .padding(.horizontal, 10).padding(.vertical, 6)
                .background(Capsule().fill(EmberColors.lightPlum))
            }
            .buttonStyle(.plain)
        }
    }

    private var card: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 10) {
                BuildHeroPortrait(imageName: heroImage, width: 40, cornerRadius: 0, accessibilityName: "Ember")
                    .frame(width: 56, height: 64)
                    .onTapGesture { HeroAnimationCenter.play(Bool.random() ? HeroAnimationCenter.flex : HeroAnimationCenter.celebrate) }
                VStack(alignment: .leading, spacing: 2) {
                    Text(greeting)
                        .font(.headline)
                        .foregroundColor(EmberColors.cream)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                    Text(Date().formatted(.dateTime.weekday(.wide).month().day()))
                        .font(.caption)
                        .foregroundColor(EmberColors.cream.opacity(0.6))
                        .lineLimit(1)
                }
                Spacer(minLength: 4)
                Button {
                    collapsed.toggle()
                    UserDefaults.standard.set(collapsed, forKey: "companion.greetingCollapsed.\(dayKey)")
                } label: {
                    Image(systemName: collapsed ? "chevron.down" : "chevron.up")
                        .font(.caption.weight(.bold))
                        .foregroundColor(EmberColors.cream.opacity(0.5))
                        .frame(width: 28, height: 28)
                }
                .accessibilityLabel(collapsed ? "Expand greeting" : "Collapse greeting")
                Button {
                    dismissed = true
                    UserDefaults.standard.set(true, forKey: "companion.greetingDismissed.\(dayKey)")
                    AnalyticsService.track("Companion.greetingDismiss")
                } label: {
                    Image(systemName: "xmark")
                        .font(.caption.weight(.bold))
                        .foregroundColor(EmberColors.cream.opacity(0.5))
                        .frame(width: 28, height: 28)
                }
                .accessibilityLabel("Hide greeting for today")
            }
            if !collapsed {
                Text("\(heroName): \(yesterdayLine)")
                    .font(.subheadline)
                    .foregroundColor(EmberColors.cream.opacity(0.85))
                    .fixedSize(horizontal: false, vertical: true)
                if let mood = center.mood {
                    focusCard(mood)
                } else {
                    chips
                }
                Button {
                    AnalyticsService.track("Companion.greetingCheckIn")
                    center.openCheckIn(context: center.mood.map { "Mood today: \($0.chipTitle)" })
                } label: {
                    Label("Check In", systemImage: "bubble.left.and.bubble.right.fill")
                        .font(.caption.weight(.semibold))
                        .foregroundColor(EmberColors.ember)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(14)
        .background(RoundedRectangle(cornerRadius: 16).fill(EmberColors.lightPlum))
    }

    private var chips: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 6) { chipButtons }
            VStack(alignment: .leading, spacing: 6) { chipButtons }
        }
    }

    @ViewBuilder private var chipButtons: some View {
        ForEach(DayMood.allCases, id: \.self) { mood in
            Button {
                AnalyticsService.track("Companion.morningChip.\(mood.rawValue)")
                center.mood = mood
            } label: {
                Text(mood.chipTitle)
                    .font(.caption.weight(.semibold))
                    .lineLimit(1)
                    .fixedSize()
                    .foregroundColor(EmberColors.ember)
                    .padding(.horizontal, 10).padding(.vertical, 6)
                    .background(Capsule().stroke(EmberColors.ember.opacity(0.6), lineWidth: 1))
            }
            .buttonStyle(.plain)
        }
    }

    private func focusCard(_ mood: DayMood) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("Today's focus").font(.caption.weight(.bold)).foregroundColor(EmberColors.cream.opacity(0.7))
                Spacer()
                Button("Change") { center.mood = nil }
                    .font(.caption2)
                    .foregroundColor(EmberColors.cream.opacity(0.5))
            }
            ForEach(focusItems(mood), id: \.0) { item in
                HStack(alignment: .top, spacing: 8) {
                    Image(systemName: item.1).foregroundColor(item.3).frame(width: 18)
                    VStack(alignment: .leading, spacing: 0) {
                        Text(item.0).font(.caption.weight(.semibold)).foregroundColor(EmberColors.cream)
                        Text(item.2).font(.caption).foregroundColor(EmberColors.cream.opacity(0.75))
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
        }
        .padding(10)
        .background(RoundedRectangle(cornerRadius: 12).fill(Color.white.opacity(0.6)))
    }

    private func focusItems(_ mood: DayMood) -> [(String, String, String, Color)] {
        let proteinLeft = max(0, Int(calorieGoalManager.dailyProteinGoal - foodDataManager.totalProtein))
        let waterLeft = max(0, Int(waterManager.goalOz - waterManager.totalOz))
        let blue = Color(red: 0.35, green: 0.6, blue: 0.95)
        let green = Color(red: 0.35, green: 0.75, blue: 0.5)
        switch mood {
        case .great:
            return [("Nutrition", "fork.knife", proteinLeft > 0 ? "Protein at each meal. \(proteinLeft) g to go." : "Protein goal covered. Enjoy a colorful meal.", EmberColors.ember),
                    ("Movement", "figure.walk", "Ride the energy: a 20–30 minute workout or brisk walk.", green),
                    ("Recovery", "drop.fill", waterLeft > 0 ? "\(waterLeft) oz of water to your goal." : "Water goal done. Stretch for 5 minutes tonight.", blue)]
        case .tired:
            return [("Nutrition", "fork.knife", "Keep meals simple and regular. Don't skip them.", EmberColors.ember),
                    ("Movement", "figure.walk", "A gentle 10-minute walk counts today.", green),
                    ("Recovery", "moon.zzz.fill", "Aim for an earlier night and sip water through the day.", blue)]
        case .plan:
            return [("Nutrition", "fork.knife", "Plan your next two meals with some protein each\(proteinLeft > 0 ? " (\(proteinLeft) g left)" : "").", EmberColors.ember),
                    ("Movement", "calendar", "Pick a time block for movement and put it on your calendar.", green),
                    ("Recovery", "drop.fill", "Set a wind-down time tonight. \(waterLeft > 0 ? "\(waterLeft) oz water to go." : "Water goal done.")", blue)]
        }
    }

    private var greeting: String {
        let h = Calendar.current.component(.hour, from: Date())
        let part = h < 12 ? "Good morning" : (h < 17 ? "Good afternoon" : "Good evening")
        let name = realName.trimmingCharacters(in: .whitespaces)
        return name.isEmpty ? part : "\(part), \(name)"
    }

    /// One line from yesterday's real data.
    private var yesterdayLine: String {
        let cal = Calendar.current
        let today = cal.startOfDay(for: Date())
        guard let yStart = cal.date(byAdding: .day, value: -1, to: today) else { return "Let's have a good day." }
        let entries = foodDataManager.entries(from: yStart, to: today)
        let meals = Set(entries.map(\.resolvedMealType)).intersection(["Breakfast", "Lunch", "Dinner"]).count
        let glasses = UserDefaults.standard.integer(forKey: "waterGlassesToday_\(Self.waterKey(yStart))")
        let waterOz = Double(glasses) * WaterManager.ozPerGlass
        let workouts = center.workouts(on: yStart)
        if let w = workouts.max(by: { $0.minutes < $1.minutes }) {
            return "Yesterday you did a \(Int(w.minutes.rounded())) min \(w.type.lowercased()). Nice momentum."
        }
        if waterOz >= waterManager.goalOz && waterManager.goalOz > 0 {
            return "You hit your water goal yesterday. Let's keep that going."
        }
        if meals == 3 {
            return "You logged all three meals yesterday. That consistency pays off."
        }
        if !entries.isEmpty {
            return "You logged \(entries.count) item\(entries.count == 1 ? "" : "s") yesterday. Every log helps."
        }
        return "Fresh start today. Log your first meal when you're ready."
    }

    private static func waterKey(_ date: Date) -> String {
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd"
        return f.string(from: date)
    }
}
