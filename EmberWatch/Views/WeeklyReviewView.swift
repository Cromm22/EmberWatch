import SwiftUI

/// "Your week with Ember" recap built from real food, water, and workout data.
struct WeeklyReviewView: View {
    @EnvironmentObject var foodDataManager: FoodDataManager
    @EnvironmentObject var calorieGoalManager: CalorieGoalManager
    @EnvironmentObject var healthKitManager: HealthKitManager
    @EnvironmentObject var waterManager: WaterManager
    @EnvironmentObject var weightManager: WeightManager
    @Environment(\.dismiss) private var dismiss

    @State private var snapshot: WeeklyProgressSnapshot?
    @State private var foodDays = 0
    @State private var workoutDays = 0

    var body: some View {
        NavigationView {
            ZStack {
                TevleScreenBackground()
                ScrollView {
                    VStack(alignment: .leading, spacing: 18) {
                        header
                        Text(headline)
                            .font(.system(size: 26, weight: .bold, design: .rounded))
                            .foregroundColor(TevlePalette.ink)
                        Text(summary)
                            .font(.system(size: 16, weight: .medium, design: .rounded))
                            .foregroundColor(TevlePalette.secondary)

                        section("What went well", items: wentWell)
                        section("Your focus for next week", items: nextFocus)

                        Button("Got it!") { dismiss() }
                            .tevlePrimaryButton()
                            .padding(.top, 8)
                    }
                    .padding(20)
                    .padding(.bottom, 24)
                }
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { dismiss() }
                        .foregroundColor(TevlePalette.sage)
                }
            }
            .onAppear { reload() }
        }
        .navigationViewStyle(.stack)
    }

    private var header: some View {
        HStack(spacing: 10) {
            EmberFlameAvatar(level: 4, size: 42)
                .frame(width: 46, height: 50)
            VStack(alignment: .leading, spacing: 2) {
                Text("Your week with Ember")
                    .font(.system(size: 16, weight: .bold, design: .rounded))
                    .foregroundColor(TevlePalette.ink)
                Text(rangeLabel)
                    .font(.caption)
                    .foregroundColor(TevlePalette.secondary)
            }
        }
    }

    private var rangeLabel: String {
        snapshot?.rangeLabel ?? ""
    }

    private var headline: String {
        if foodDays == 0 && workoutDays == 0 {
            return "This week is still wide open."
        }
        if foodDays >= 5 || workoutDays >= 3 {
            return "You're finding your rhythm."
        }
        return "You showed up this week."
    }

    private var summary: String {
        if foodDays == 0 && workoutDays == 0 {
            return "Log a meal, a walk, or a glass of water and next week's recap will have something to celebrate."
        }
        var parts: [String] = []
        if foodDays > 0 {
            parts.append("You made time for your health on \(foodDays) day\(foodDays == 1 ? "" : "s").")
        }
        if workoutDays > 0 {
            parts.append("Movement showed up \(workoutDays) day\(workoutDays == 1 ? "" : "s").")
        }
        parts.append("That's the kind of consistency Ember loves.")
        return parts.joined(separator: " ")
    }

    private var wentWell: [String] {
        var items: [String] = []
        if workoutDays > 0 {
            items.append("You moved on \(workoutDays) day\(workoutDays == 1 ? "" : "s") this week.")
        }
        if foodDataManager.totalProtein > 0 {
            items.append("You logged protein in your meals.")
        }
        if waterManager.glassesLogged > 0 {
            items.append("Hydration is on the board today — keep that going.")
        }
        if let snap = snapshot, snap.onCalorieDays > 0 {
            items.append("You stayed at or under calories on \(snap.onCalorieDays) logged day\(snap.onCalorieDays == 1 ? "" : "s").")
        }
        if items.isEmpty {
            items.append("Opening Tevle counts. Next week we'll have more to point at.")
        }
        return items
    }

    private var nextFocus: [String] {
        var items: [String] = []
        if workoutDays < 3 {
            items.append("Take three 15-minute walks.")
        } else {
            items.append("Keep a regular movement routine.")
        }
        if foodDays < 5 {
            items.append("Log one meal on more days this week.")
        } else {
            items.append("Keep protein in the picture at lunch or dinner.")
        }
        items.append("Drink water with two meals a day.")
        return items
    }

    private func section(_ title: String, items: [String]) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title)
                .font(.system(size: 16, weight: .bold, design: .rounded))
                .foregroundColor(TevlePalette.ink)
            ForEach(items, id: \.self) { item in
                HStack(alignment: .top, spacing: 10) {
                    TevleCheckCircle(filled: true, size: 18)
                    Text(item)
                        .font(.system(size: 15, weight: .medium, design: .rounded))
                        .foregroundColor(TevlePalette.ink)
                }
            }
        }
    }

    private func reload() {
        let window = WeeklyProgressWindow.lastSevenDays()
        let food = foodDataManager.entries(from: window.start, to: window.end)
        let cal = Calendar.current
        foodDays = Set(food.map { cal.startOfDay(for: $0.timestamp) }).count
        healthKitManager.fetchWeekActivity(from: window.start, to: window.end) { workouts, energy in
            workoutDays = Set(workouts.map { cal.startOfDay(for: $0.startDate) }).count
            snapshot = WeeklyProgressSnapshot.build(
                weighIns: weightManager.weighIns(from: window.start, to: window.end),
                unit: weightManager.unit,
                foodEntries: food,
                energyByDay: energy,
                workouts: workouts,
                remainingCalories: { burned, consumed in
                    calorieGoalManager.calculateRemainingCalories(burned: burned, consumed: consumed)
                },
                start: window.start,
                end: window.end
            )
        }
    }
}
