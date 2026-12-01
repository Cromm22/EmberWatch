import Foundation
import SwiftData
import SwiftUI

@MainActor
class FoodDataManager: ObservableObject {
    @Published var todayFoodEntries: [FoodEntry] = []
    @Published var recentFoodEntries: [FoodEntry] = []
    /// Unique recent foods kept for the Food tab Recents list.
    static let maxRecentFoods = 15
    @Published var totalCaloriesConsumed: Double = 0
    @Published var totalProtein: Double = 0
    @Published var totalCarbs: Double = 0
    @Published var totalFat: Double = 0
    @Published var totalSodium: Double = 0
    
    private var modelContext: ModelContext?
    
    func setModelContext(_ context: ModelContext) {
        self.modelContext = context
        fetchTodayEntries()
        fetchRecentEntries()
    }
    
    /// All food entries with timestamps in `[start, end)`.
    func entries(from start: Date, to end: Date) -> [FoodEntry] {
        guard let modelContext else { return [] }
        
        let predicate = #Predicate<FoodEntry> { entry in
            entry.timestamp >= start && entry.timestamp < end
        }
        
        let descriptor = FetchDescriptor<FoodEntry>(
            predicate: predicate,
            sortBy: [SortDescriptor(\.timestamp, order: .forward)]
        )
        
        do {
            return try modelContext.fetch(descriptor)
        } catch {
            print("Failed to fetch food entries in range: \(error)")
            return []
        }
    }
    
    func fetchTodayEntries() {
        guard let modelContext else { return }
        
        let calendar = Calendar.current
        let startOfDay = calendar.startOfDay(for: Date())
        let endOfDay = calendar.date(byAdding: .day, value: 1, to: startOfDay)!
        
        let predicate = #Predicate<FoodEntry> { entry in
            entry.timestamp >= startOfDay && entry.timestamp < endOfDay
        }
        
        let descriptor = FetchDescriptor<FoodEntry>(
            predicate: predicate,
            sortBy: [SortDescriptor(\.timestamp, order: .reverse)]
        )
        
        do {
            let fetched = try modelContext.fetch(descriptor)
            var didMigrate = false
            for entry in fetched {
                if entry.ensureMealTypeResolved() {
                    didMigrate = true
                }
            }
            if didMigrate {
                try? modelContext.save()
            }
            todayFoodEntries = fetched
            calculateTotals()
        } catch {
            print("Failed to fetch food entries: \(error)")
        }
    }
    
    func addFoodEntry(_ entry: FoodEntry) {
        guard let modelContext else { return }
        
        modelContext.insert(entry)
        try? modelContext.save()
        HeroAnimationCenter.play(HeroAnimationCenter.eat)
        fetchTodayEntries()
        fetchRecentEntries()
    }
    
    func deleteFoodEntry(_ entry: FoodEntry) {
        guard let modelContext else { return }
        
        modelContext.delete(entry)
        try? modelContext.save()
        fetchTodayEntries()
    }
    
    func updateFoodEntry(_ entry: FoodEntry) {
        guard let modelContext else { return }
        
        try? modelContext.save()
        fetchTodayEntries()
    }
    
    private func calculateTotals() {
        totalCaloriesConsumed = todayFoodEntries.reduce(0) { $0 + $1.calories }
        totalProtein = todayFoodEntries.reduce(0) { $0 + $1.protein }
        totalCarbs = todayFoodEntries.reduce(0) { $0 + $1.carbs }
        totalFat = todayFoodEntries.reduce(0) { $0 + $1.fat }
        totalSodium = todayFoodEntries.reduce(0) { $0 + $1.sodium }
    }
    
    func fetchRecentEntries() {
        guard let modelContext else { return }
        
        let calendar = Calendar.current
        let sevenDaysAgo = calendar.date(byAdding: .day, value: -7, to: Date())!
        
        let predicate = #Predicate<FoodEntry> { entry in
            entry.timestamp >= sevenDaysAgo
        }
        
        let descriptor = FetchDescriptor<FoodEntry>(
            predicate: predicate,
            sortBy: [SortDescriptor(\.timestamp, order: .reverse)]
        )
        
        do {
            let allRecent = try modelContext.fetch(descriptor)
            var seen = Set<String>()
            var unique: [FoodEntry] = []
            
            for entry in allRecent {
                let key = "\(entry.name)_\(Int(entry.calories))"
                if !seen.contains(key) {
                    seen.insert(key)
                    unique.append(entry)
                    if unique.count >= Self.maxRecentFoods {
                        break
                    }
                }
            }
            
            recentFoodEntries = unique
        } catch {
            print("Failed to fetch recent entries: \(error)")
        }
    }
    
    func entries(forMealType meal: MealType) -> [FoodEntry] {
        todayFoodEntries.filter { $0.resolvedMealType == meal.rawValue }
    }

    /// Entries logged on `day`. When `meal` is set, only that meal type is returned.
    func entries(on day: Date, meal: MealType? = nil) -> [FoodEntry] {
        let calendar = Calendar.current
        let start = calendar.startOfDay(for: day)
        guard let end = calendar.date(byAdding: .day, value: 1, to: start) else { return [] }
        let all = entries(from: start, to: end)
        guard let meal else { return all }
        return all.filter { $0.resolvedMealType == meal.rawValue }
    }

    /// Entries logged for `meal` on the day `daysAgo` days before today.
    func entries(forMealType meal: MealType, daysAgo: Int) -> [FoodEntry] {
        let calendar = Calendar.current
        let startOfToday = calendar.startOfDay(for: Date())
        guard let start = calendar.date(byAdding: .day, value: -daysAgo, to: startOfToday) else { return [] }
        return entries(on: start, meal: meal)
    }

    /// Copies yesterday's entries for `meal` onto today (new IDs, today's calendar date).
    /// Allows re-copy (adds another set of entries). Returns number of entries copied.
    @discardableResult
    func copyYesterdayMeal(toToday meal: MealType) -> Int {
        copyMeal(sourceMeal: meal, daysAgo: 1, toToday: meal)
    }

    /// Copies `sourceMeal` from `daysAgo` days back into today's `meal` (new IDs, today's date).
    @discardableResult
    func copyMeal(sourceMeal: MealType, daysAgo: Int, toToday meal: MealType, ids: Set<UUID>? = nil) -> Int {
        duplicateEntries(
            daysAgo: daysAgo,
            sourceMeals: [sourceMeal],
            destinationMeal: meal,
            ids: ids
        )
    }

    /// Copies selected entries from `sourceDay` onto `targetDay`.
    /// Items keep their original meal type (and original serving / macros).
    @discardableResult
    func copySelectedEntries(
        ids: Set<UUID>,
        from sourceDay: Date,
        onto targetDay: Date = Date(),
        meal: MealType? = nil
    ) -> Int {
        guard !ids.isEmpty else { return 0 }
        let calendar = Calendar.current
        let daysAgo = calendar.dateComponents(
            [.day],
            from: calendar.startOfDay(for: sourceDay),
            to: calendar.startOfDay(for: targetDay)
        ).day ?? 0
        guard daysAgo > 0 else { return 0 }
        return duplicateEntries(
            daysAgo: daysAgo,
            sourceMeals: meal.map { [$0] } ?? Array(MealType.allCases),
            destinationMeal: nil,
            ids: ids,
            onto: targetDay
        )
    }

    /// Shared duplication path for Copy Yesterday and Copy from a date.
    /// New IDs, original serving and macros, time-of-day preserved on the target calendar date.
    @discardableResult
    private func duplicateEntries(
        daysAgo: Int,
        sourceMeals: [MealType],
        destinationMeal: MealType?,
        ids: Set<UUID>?,
        onto targetDay: Date = Date()
    ) -> Int {
        guard let modelContext else { return 0 }
        if let ids, ids.isEmpty { return 0 }

        let calendar = Calendar.current
        let startOfTarget = calendar.startOfDay(for: targetDay)
        guard let startOfSource = calendar.date(byAdding: .day, value: -daysAgo, to: startOfTarget),
              let endOfSource = calendar.date(byAdding: .day, value: 1, to: startOfSource) else {
            return 0
        }

        let predicate = #Predicate<FoodEntry> { entry in
            entry.timestamp >= startOfSource && entry.timestamp < endOfSource
        }

        let descriptor = FetchDescriptor<FoodEntry>(
            predicate: predicate,
            sortBy: [SortDescriptor(\.timestamp, order: .forward)]
        )

        do {
            let sourceEntries = try modelContext.fetch(descriptor)
            let allowedMeals = Set(sourceMeals.map(\.rawValue))
            let toCopy = sourceEntries.filter { entry in
                allowedMeals.contains(entry.resolvedMealType)
                    && (ids?.contains(entry.id) ?? true)
            }
            guard !toCopy.isEmpty else { return 0 }

            for (index, source) in toCopy.enumerated() {
                // Preserve time-of-day on the target calendar date.
                let comps = calendar.dateComponents([.hour, .minute, .second], from: source.timestamp)
                var timestamp = calendar.date(
                    bySettingHour: comps.hour ?? 12,
                    minute: comps.minute ?? 0,
                    second: comps.second ?? 0,
                    of: targetDay
                ) ?? targetDay
                if index > 0 {
                    timestamp = timestamp.addingTimeInterval(TimeInterval(index) * 0.001)
                }

                let copy = FoodEntry(
                    name: source.name,
                    calories: source.calories,
                    protein: source.protein,
                    carbs: source.carbs,
                    fat: source.fat,
                    sodium: source.sodium,
                    timestamp: timestamp,
                    mealType: destinationMeal?.rawValue ?? source.resolvedMealType,
                    servings: source.servings,
                    caloriesPerServing: source.effectiveCaloriesPerServing,
                    proteinPerServing: source.effectiveProteinPerServing,
                    carbsPerServing: source.effectiveCarbsPerServing,
                    fatPerServing: source.effectiveFatPerServing,
                    sodiumPerServing: source.effectiveSodiumPerServing,
                    servingSizeGrams: source.servingSizeGrams,
                    amountUnit: source.amountUnit,
                    amountQuantity: source.amountQuantity,
                    gramsPerCup: source.gramsPerCup,
                    gramsPerCupIsEstimated: source.gramsPerCupIsEstimated
                )
                modelContext.insert(copy)
            }

            try? modelContext.save()
            fetchTodayEntries()
            fetchRecentEntries()
            return toCopy.count
        } catch {
            print("Failed to copy food entries: \(error)")
            return 0
        }
    }
}

