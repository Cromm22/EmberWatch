import SwiftUI

enum NutritionDetailLevel: String, CaseIterable, Identifiable {
    case simple
    case balanced
    case advanced

    var id: String { rawValue }
    var title: String {
        switch self {
        case .simple: return "Simple"
        case .balanced: return "Balanced"
        case .advanced: return "Advanced"
        }
    }
}

/// Nutrition screen from the mock. Remaining / consumed / target use the same calorie math as Home.
struct NutritionView: View {
    @EnvironmentObject var foodDataManager: FoodDataManager
    @EnvironmentObject var calorieGoalManager: CalorieGoalManager
    @EnvironmentObject var healthKitManager: HealthKitManager
    @AppStorage("tevle.trackingMode") private var trackingMode = NutritionDetailLevel.balanced.rawValue
    @Environment(\.dismiss) private var dismiss
    var showsDismiss: Bool = true

    private var remaining: Double {
        calorieGoalManager.calculateRemainingCalories(
            burned: healthKitManager.totalCaloriesBurned,
            consumed: foodDataManager.totalCaloriesConsumed
        )
    }

    private var consumed: Double { foodDataManager.totalCaloriesConsumed }
    private var target: Double { calorieGoalManager.dailyCalorieGoal }
    private var onTrack: Bool { remaining >= 0 }

    var body: some View {
        NavigationView {
            ZStack {
                TevleScreenBackground()
                ScrollView {
                    VStack(spacing: 20) {
                        TevleSegmentedControl(
                            options: NutritionDetailLevel.allCases.map { ($0.rawValue, $0.title) },
                            selection: $trackingMode
                        )
                        remainingCard
                        if trackingMode != NutritionDetailLevel.simple.rawValue {
                            macroBlock("Protein", consumed: foodDataManager.totalProtein, target: calorieGoalManager.dailyProteinGoal, color: TevlePalette.protein)
                            macroBlock("Carbs", consumed: foodDataManager.totalCarbs, target: calorieGoalManager.dailyCarbsGoal, color: TevlePalette.carbs)
                            macroBlock("Fat", consumed: foodDataManager.totalFat, target: calorieGoalManager.dailyFatGoal, color: TevlePalette.fat)
                        }
                        if trackingMode == NutritionDetailLevel.advanced.rawValue {
                            macroBlock("Sodium", consumed: foodDataManager.totalSodium, target: calorieGoalManager.dailySodiumGoal, color: Color(hex: "#6AA8B5"), unit: "mg")
                            HStack {
                                summaryChip("Burned", "+\(Int(healthKitManager.totalCaloriesBurned))")
                                summaryChip("Goal", "\(Int(target))")
                            }
                        }
                        onTrackPill
                        tipCard
                    }
                    .padding(16)
                    .padding(.bottom, 28)
                }
            }
            .navigationTitle("Nutrition")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                if showsDismiss {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Close") { dismiss() }
                            .foregroundColor(TevlePalette.sage)
                    }
                }
            }
        }
        .navigationViewStyle(.stack)
    }

    private var remainingCard: some View {
        HStack(alignment: .center, spacing: 18) {
            ZStack {
                Circle()
                    .stroke(TevlePalette.sageSoft, lineWidth: 14)
                Circle()
                    .trim(from: 0, to: ringProgress)
                    .stroke(TevlePalette.sageRing, style: StrokeStyle(lineWidth: 14, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                VStack(spacing: 2) {
                    Text("\(Int(remaining))")
                        .font(.system(size: 36, weight: .bold, design: .rounded))
                        .foregroundColor(TevlePalette.ink)
                        .minimumScaleFactor(0.6)
                        .lineLimit(1)
                        .monospacedDigit()
                    Text("remaining")
                        .font(.system(size: 13, weight: .medium, design: .rounded))
                        .foregroundColor(TevlePalette.secondary)
                }
            }
            .frame(width: 148, height: 148)

            VStack(alignment: .leading, spacing: 10) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Calories consumed")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundColor(TevlePalette.secondary)
                    Text(Int(consumed).formatted())
                        .font(.system(size: 28, weight: .bold, design: .rounded))
                        .foregroundColor(TevlePalette.ink)
                        .monospacedDigit()
                }
                Text("Daily target: \(Int(target).formatted())")
                    .font(.system(size: 14, weight: .medium, design: .rounded))
                    .foregroundColor(TevlePalette.secondary)
            }
            Spacer(minLength: 0)
        }
        .padding(18)
        .background(TevleCardBackground())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(Int(remaining)) calories remaining. \(Int(consumed)) consumed of \(Int(target)) target.")
    }

    private var ringProgress: CGFloat {
        guard target > 0 else { return 0 }
        return CGFloat(min(1, max(0, consumed / target)))
    }

    private func macroBlock(_ name: String, consumed: Double, target: Double, color: Color, unit: String = "g") -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(name)
                    .font(.system(size: 15, weight: .semibold, design: .rounded))
                    .foregroundColor(TevlePalette.ink)
                Spacer()
                Text("\(Int(consumed.rounded())) / \(Int(target.rounded())) \(unit)")
                    .font(.system(size: 14, weight: .medium, design: .rounded))
                    .foregroundColor(TevlePalette.secondary)
                    .monospacedDigit()
            }
            TevleThinBar(progress: target > 0 ? consumed / target : 0, color: color, height: 8)
        }
        .padding(.horizontal, 4)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(name), \(Int(consumed.rounded())) of \(Int(target.rounded())) \(unit)")
    }

    private var onTrackPill: some View {
        HStack(spacing: 8) {
            Image(systemName: onTrack ? "checkmark.circle.fill" : "leaf.circle.fill")
                .foregroundColor(onTrack ? TevlePalette.sage : TevlePalette.peach)
            Text(onTrack ? "You're on track!" : "There's still room today")
                .font(.system(size: 15, weight: .semibold, design: .rounded))
                .foregroundColor(TevlePalette.ink)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(
            Capsule(style: .continuous)
                .fill(onTrack ? TevlePalette.sageSoft.opacity(0.7) : TevlePalette.peachSoft.opacity(0.7))
        )
    }

    private var tipCard: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: "leaf.fill")
                .foregroundColor(TevlePalette.sageMid)
            Text(tipCopy)
                .font(.system(size: 15, weight: .medium, design: .rounded))
                .foregroundColor(TevlePalette.ink)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(16)
        .background(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(Color(hex: "#F4EFE4"))
        )
    }

    private var tipCopy: String {
        let proteinLeft = calorieGoalManager.dailyProteinGoal - foodDataManager.totalProtein
        if proteinLeft > 15 {
            return "A little more protein at your next meal would round things out nicely."
        }
        if foodDataManager.totalCaloriesConsumed == 0 {
            return "Whenever you're ready, log a meal and Ember will keep the picture honest."
        }
        return "Try adding more vegetables at your next meal."
    }

    private func summaryChip(_ label: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label)
                .font(.caption)
                .foregroundColor(TevlePalette.secondary)
            Text(value)
                .font(.system(size: 18, weight: .bold, design: .rounded))
                .foregroundColor(TevlePalette.ink)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(TevleCardBackground(corner: 16))
    }
}
