import SwiftUI

/// Locally persisted favorite foods (per device / per user). Favorites are snapshots of a
/// logged amount + nutrition, reusing `SharedMealItem` so logging matches normal entries.
/// They only add an entry point; search ranking and nutrition math are unchanged.
@MainActor
final class FavoritesStore: ObservableObject {
    static let shared = FavoritesStore()

    @Published private(set) var favorites: [SharedMealItem] = []
    private let key = "favorites.foods.v1"

    private init() {
        if let data = UserDefaults.standard.data(forKey: key),
           let saved = try? JSONDecoder().decode([SharedMealItem].self, from: data) {
            favorites = saved
        }
    }

    static func key(for name: String) -> String {
        name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }

    func isFavorite(_ name: String) -> Bool {
        let k = Self.key(for: name)
        return favorites.contains { Self.key(for: $0.name) == k }
    }

    /// Adds the snapshot, or removes the existing favorite with the same name.
    func toggle(_ entry: FoodEntry) {
        toggle(item: SharedMealItem(entry: entry))
    }

    func toggle(item: SharedMealItem) {
        let k = Self.key(for: item.name)
        if let i = favorites.firstIndex(where: { Self.key(for: $0.name) == k }) {
            favorites.remove(at: i)
        } else {
            favorites.insert(item, at: 0)
        }
        AnalyticsService.track("FoodDiary.favoriteToggle")
        save()
    }

    func remove(_ item: SharedMealItem) {
        let k = Self.key(for: item.name)
        favorites.removeAll { Self.key(for: $0.name) == k }
        save()
    }

    private func save() {
        if let data = try? JSONEncoder().encode(favorites) {
            UserDefaults.standard.set(data, forKey: key)
        }
    }

    /// Default-amount entry for a search result (1 serving, or its serving weight in grams).
    static func entry(from product: FoodProduct) -> FoodEntry {
        let grams = product.servingSizeGrams ?? 0
        return FoodEntry(
            name: product.name,
            calories: product.caloriesPerServing,
            protein: product.proteinPerServing,
            carbs: product.carbsPerServing,
            fat: product.fatPerServing,
            sodium: product.sodiumPerServing,
            servings: 1,
            caloriesPerServing: product.caloriesPerServing,
            proteinPerServing: product.proteinPerServing,
            carbsPerServing: product.carbsPerServing,
            fatPerServing: product.fatPerServing,
            sodiumPerServing: product.sodiumPerServing,
            servingSizeGrams: grams,
            amountUnit: grams > 0 ? FoodAmountUnit.grams.rawValue : FoodAmountUnit.servings.rawValue,
            amountQuantity: grams > 0 ? grams : 1,
            gramsPerCup: product.gramsPerCup ?? 0,
            gramsPerCupIsEstimated: product.gramsPerCupIsEstimated
        )
    }
}

/// Small star toggle used on search results and the serving sheet.
struct FavoriteStarButton: View {
    let isOn: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: isOn ? "star.fill" : "star")
                .font(.body)
                .foregroundColor(isOn ? EmberColors.gold : EmberColors.cream.opacity(0.5))
                .frame(width: 32, height: 32)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(isOn ? "Remove from favorites" : "Add to favorites")
    }
}

/// Favorites row: same look as Recents, one tap + logs it.
struct FavoriteFoodRow: View {
    let item: SharedMealItem
    @EnvironmentObject var foodDataManager: FoodDataManager
    @EnvironmentObject var emberTalkManager: EmberTalkManager

    var body: some View {
        Button {
            AnalyticsService.track("FoodDiary.favoriteLog")
            foodDataManager.addFoodEntry(item.makeEntry(mealType: MealType.suggested(), multiplier: 1, timestamp: Date()))
            emberTalkManager.showFoodPhrase()
        } label: {
            HStack(spacing: 10) {
                Image(systemName: "star.fill")
                    .font(.caption)
                    .foregroundColor(EmberColors.gold)
                    .frame(width: 24, height: 24)
                    .background(Circle().fill(EmberColors.dusk))
                Text(item.name)
                    .font(.subheadline)
                    .fontWeight(.medium)
                    .foregroundColor(EmberColors.cream)
                    .lineLimit(1)
                Spacer(minLength: 4)
                HStack(spacing: 6) {
                    Text("\(Int(item.calories)) cal")
                        .font(.caption)
                        .foregroundColor(EmberColors.cream.opacity(0.7))
                        .lineLimit(1)
                        .fixedSize()
                    if !item.amountLabel.isEmpty {
                        Text(item.amountLabel)
                            .font(.caption2)
                            .foregroundColor(EmberColors.ember.opacity(0.85))
                            .lineLimit(1)
                            .fixedSize()
                    }
                    Image(systemName: "plus.circle.fill")
                        .font(.body)
                        .foregroundColor(EmberColors.ember)
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(RoundedRectangle(cornerRadius: 10).fill(EmberColors.lightPlum))
        }
        .buttonStyle(.plain)
        .contextMenu {
            Button(role: .destructive) {
                AnalyticsService.track("FoodDiary.favoriteToggle")
                FavoritesStore.shared.remove(item)
            } label: {
                Label("Remove from Favorites", systemImage: "star.slash")
            }
        }
        .accessibilityLabel("Add favorite \(item.name), \(Int(item.calories)) calories")
    }
}
