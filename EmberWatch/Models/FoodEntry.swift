import Foundation
import SwiftData

@Model
class FoodEntry {
    // CloudKit integration requires all attributes be optional OR have default values.
    // All properties now have defaults to prevent ModelContainer CloudKit config crashes.
    var id: UUID = UUID()
    var name: String = ""
    var calories: Double = 0
    var protein: Double = 0
    var carbs: Double = 0
    var fat: Double = 0
    /// Milligrams. Default 0 enables SwiftData lightweight migration from stores without sodium.
    var sodium: Double = 0
    var timestamp: Date = Date()
    /// Defaults enable SwiftData lightweight migration from stores without mealType.
    var mealType: String = "Snack"
    /// Number of servings logged (multiplier applied to per-serving nutrition).
    /// Defaults enable SwiftData lightweight migration from pre-servings stores.
    var servings: Double = 1.0
    var caloriesPerServing: Double = 0
    var proteinPerServing: Double = 0
    var carbsPerServing: Double = 0
    var fatPerServing: Double = 0
    var sodiumPerServing: Double = 0
    var servingSizeGrams: Double = 0
    /// `FoodAmountUnit.rawValue`. Empty string = infer grams/servings for pre-unit rows.
    var amountUnit: String = ""
    /// Count of the chosen unit (grams, servings, cups, or half-cups). 0 = infer from servings/grams.
    var amountQuantity: Double = 0
    /// Gram weight of 1 cup for this food. 0 = unknown; cup math uses density table or 240 g.
    var gramsPerCup: Double = 0
    /// True when `gramsPerCup` is the generic 240 g fallback. Default false for old rows.
    var gramsPerCupIsEstimated: Bool = false
    
    init(
        id: UUID = UUID(),
        name: String,
        calories: Double,
        protein: Double = 0,
        carbs: Double = 0,
        fat: Double = 0,
        sodium: Double = 0,
        timestamp: Date = Date(),
        mealType: String? = nil,
        servings: Double = 1.0,
        caloriesPerServing: Double? = nil,
        proteinPerServing: Double? = nil,
        carbsPerServing: Double? = nil,
        fatPerServing: Double? = nil,
        sodiumPerServing: Double? = nil,
        servingSizeGrams: Double = 0,
        amountUnit: String = "",
        amountQuantity: Double = 0,
        gramsPerCup: Double = 0,
        gramsPerCupIsEstimated: Bool = false
    ) {
        self.id = id
        self.name = name
        self.calories = calories
        self.protein = protein
        self.carbs = carbs
        self.fat = fat
        self.sodium = sodium
        self.timestamp = timestamp
        self.mealType = mealType ?? MealType.suggested(for: timestamp).rawValue
        let safeServings = max(servings, 0.01)
        self.servings = servings
        self.caloriesPerServing = caloriesPerServing ?? (calories / safeServings)
        self.proteinPerServing = proteinPerServing ?? (protein / safeServings)
        self.carbsPerServing = carbsPerServing ?? (carbs / safeServings)
        self.fatPerServing = fatPerServing ?? (fat / safeServings)
        self.sodiumPerServing = sodiumPerServing ?? (sodium / safeServings)
        self.servingSizeGrams = servingSizeGrams
        self.amountUnit = amountUnit
        self.amountQuantity = amountQuantity
        self.gramsPerCup = gramsPerCup
        self.gramsPerCupIsEstimated = gramsPerCupIsEstimated
    }
    
    /// Canonical meal type; derives from timestamp when unset/unknown (legacy rows).
    var resolvedMealType: String {
        let trimmed = mealType.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty {
            return MealType.suggested(for: timestamp).rawValue
        }
        if MealType(rawValue: trimmed) != nil {
            return trimmed
        }
        if trimmed.lowercased() == "snacks" {
            return MealType.snack.rawValue
        }
        return MealType.suggested(for: timestamp).rawValue
    }
    
    /// Persist a resolved mealType for rows that migrated with an empty/invalid value.
    @discardableResult
    func ensureMealTypeResolved() -> Bool {
        let resolved = resolvedMealType
        if mealType != resolved {
            mealType = resolved
            return true
        }
        return false
    }
    
    /// Per-serving calories, deriving from totals when legacy rows lack stored values.
    var effectiveCaloriesPerServing: Double {
        if caloriesPerServing > 0 { return caloriesPerServing }
        return calories / max(servings, 0.01)
    }
    
    var effectiveProteinPerServing: Double {
        if proteinPerServing > 0 || caloriesPerServing > 0 { return proteinPerServing }
        return protein / max(servings, 0.01)
    }
    
    var effectiveCarbsPerServing: Double {
        if carbsPerServing > 0 || caloriesPerServing > 0 { return carbsPerServing }
        return carbs / max(servings, 0.01)
    }
    
    var effectiveFatPerServing: Double {
        if fatPerServing > 0 || caloriesPerServing > 0 { return fatPerServing }
        return fat / max(servings, 0.01)
    }
    
    var effectiveSodiumPerServing: Double {
        if sodiumPerServing > 0 || caloriesPerServing > 0 { return sodiumPerServing }
        return sodium / max(servings, 0.01)
    }
    
    var effectiveGrams: Double {
        guard servingSizeGrams > 0 else { return 0 }
        return servingSizeGrams * servings
    }
    
    /// Recalculate totals from per-serving nutrition × new servings count.
    func applyServings(_ newServings: Double) {
        let s = max(newServings, 0.01)
        let calPS = effectiveCaloriesPerServing
        let proPS = effectiveProteinPerServing
        let carbPS = effectiveCarbsPerServing
        let fatPS = effectiveFatPerServing
        let sodiumPS = effectiveSodiumPerServing
        
        servings = newServings
        caloriesPerServing = calPS
        proteinPerServing = proPS
        carbsPerServing = carbPS
        fatPerServing = fatPS
        sodiumPerServing = sodiumPS
        calories = calPS * s
        protein = proPS * s
        carbs = carbPS * s
        fat = fatPS * s
        sodium = sodiumPS * s
    }
    
    func applyGrams(_ newGrams: Double) {
        guard servingSizeGrams > 0 else { return }
        let newServings = newGrams / servingSizeGrams
        applyServings(newServings)
        amountUnit = FoodAmountUnit.grams.rawValue
        amountQuantity = newGrams
    }
    
    var resolvedCupWeight: ResolvedCupWeight {
        FoodCupWeight.resolve(
            foodName: name,
            explicitGrams: gramsPerCup > 0 ? gramsPerCup : nil,
            isExplicitEstimated: gramsPerCupIsEstimated
        )
    }
    
    var resolvedGramsPerCup: Double {
        resolvedCupWeight.grams
    }
    
    var resolvedGramsPerCupIsEstimated: Bool {
        resolvedCupWeight.isEstimated
    }
    
    var resolvedAmountUnit: FoodAmountUnit {
        if let unit = FoodAmountUnit(rawValue: amountUnit) {
            return unit
        }
        if servingSizeGrams > 0 {
            return .grams
        }
        return .servings
    }
    
    var resolvedAmountQuantity: Double {
        if amountQuantity > 0 {
            return amountQuantity
        }
        switch resolvedAmountUnit {
        case .grams:
            let grams = effectiveGrams
            if grams > 0 { return grams }
            if servingSizeGrams > 0 { return servingSizeGrams }
            return 100
        case .servings:
            return servings > 0 ? servings : 1
        case .cup:
            let grams = effectiveGrams
            let cup = resolvedGramsPerCup
            if cup > 0 && grams > 0 {
                return grams / cup
            }
            return 1
        case .halfCup:
            let grams = effectiveGrams
            let half = resolvedGramsPerCup * 0.5
            if half > 0 && grams > 0 {
                return grams / half
            }
            return 1
        case .tbsp:
            let grams = effectiveGrams
            let tbsp = resolvedGramsPerCup / FoodCupWeight.tablespoonsPerCup
            if tbsp > 0 && grams > 0 {
                return grams / tbsp
            }
            return 1
        }
    }
    
    var amountDisplayLabel: String {
        FoodAmountMath.displayLabel(
            unit: resolvedAmountUnit,
            quantity: resolvedAmountQuantity
        )
    }
    
    func applyAmount(
        unit: FoodAmountUnit,
        quantity: Double,
        gramsPerCup newGramsPerCup: Double? = nil,
        gramsPerCupIsEstimated newIsEstimated: Bool? = nil
    ) {
        if let newGramsPerCup, newGramsPerCup > 0 {
            gramsPerCup = newGramsPerCup
        }
        if let newIsEstimated {
            gramsPerCupIsEstimated = newIsEstimated
        }
        amountUnit = unit.rawValue
        amountQuantity = quantity
        let multiplier = FoodAmountMath.servingsMultiplier(
            unit: unit,
            quantity: quantity,
            servingSizeGrams: servingSizeGrams,
            gramsPerCup: resolvedGramsPerCup
        )
        applyServings(multiplier)
    }
}

enum MealType: String, CaseIterable, Identifiable, Sendable {
    case breakfast = "Breakfast"
    case lunch = "Lunch"
    case dinner = "Dinner"
    case snack = "Snack"
    
    var id: String { rawValue }
    
    /// Section header label (Snacks plural for clarity).
    var sectionTitle: String {
        switch self {
        case .snack: return "Snacks"
        default: return rawValue
        }
    }
    
    var icon: String {
        switch self {
        case .breakfast: return "sunrise.fill"
        case .lunch: return "sun.max.fill"
        case .dinner: return "moon.stars.fill"
        case .snack: return "cup.and.saucer.fill"
        }
    }
    
    /// Breakfast before 11:00, Lunch 11:00–15:59, Dinner 16:00–20:59, else Snacks.
    static func suggested(for date: Date = Date()) -> MealType {
        let hour = Calendar.current.component(.hour, from: date)
        switch hour {
        case ..<11: return .breakfast
        case 11..<16: return .lunch
        case 16..<21: return .dinner
        default: return .snack
        }
    }
}
