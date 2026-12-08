import SwiftUI
import SwiftData
import UIKit

/// Sheet and toast flags for Today's meals. Shared so the Food tab tiles
/// open the same flows as the standalone diary without duplicating state.
@MainActor
final class FoodDiaryPresentation: ObservableObject {
    @Published var showingAddFood = false
    @Published var showingFoodScan = false
    @Published var showingLabelScan = false
    @Published var showingBarcodeScanner = false
    @Published var scannedProduct: FoodProduct?
    @Published var showingFoodSearch = false
    @Published var entryToEdit: FoodEntry?
    @Published var copyToastMessage: String?
    @Published var showingScanSetupAlert = false
    @Published var mealToShare: MealType?
    @Published var copyFromTarget: FoodCopySheetTarget?
    @Published var openSharedMeal: IncomingSharedMeal?

    func presentAddFood() {
        showingAddFood = true
        AnalyticsService.track("FoodDiary.addFood", opensScreen: true)
    }

    func presentBarcodeScanner() {
        showingBarcodeScanner = true
        AnalyticsService.track("FoodDiary.barcodeScanner", opensScreen: true)
    }

    func presentFoodSearch() {
        showingFoodSearch = true
        AnalyticsService.track("FoodDiary.foodSearch", opensScreen: true)
    }

    func presentLabelScan() {
        showingLabelScan = true
        AnalyticsService.track("FoodDiary.labelScan", opensScreen: true)
    }

    func presentFoodScan() {
        if FoodScanService.isConfigured {
            showingFoodScan = true
            AnalyticsService.track("FoodDiary.foodScan", opensScreen: true)
        } else {
            showingScanSetupAlert = true
            AnalyticsService.track("FoodDiary.scanSetupAlert", opensScreen: false)
        }
    }
}

struct FoodDiaryView: View {
    @StateObject private var presentation = FoodDiaryPresentation()

    var body: some View {
        NavigationView {
            ZStack {
                TevleScreenBackground()
                FoodDiaryMealsBody(showsScanRow: true, presentation: presentation)
            }
            .navigationTitle("Food")
            .navigationBarTitleDisplayMode(.inline)
            .toolbarColorScheme(.light, for: .navigationBar)
            .toolbarBackground(TevlePalette.canvas, for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button(action: { presentation.presentAddFood() }) {
                        Image(systemName: "plus.circle.fill")
                            .font(.title2)
                            .foregroundColor(AddFoodPalette.orange)
                    }
                    .accessibilityLabel("Add food")
                }
            }
        }
        .navigationViewStyle(.stack)
        .presentationBackground(TevlePalette.canvas)
        .environment(\.colorScheme, .light)
    }
}

/// Today's meals list: calories remaining, Search Foods, macros, recents,
/// favorites, and Breakfast/Lunch/Dinner/Snacks. Used by the standalone Food
/// diary and embedded on the Food tab. The hub can hide calories and Search
/// Foods so it can render them above the four quick-action tiles.
struct FoodDiaryMealsBody<Leading: View>: View {
    var showsScanRow: Bool
    var showsCaloriesAndSearch: Bool
    @ObservedObject var presentation: FoodDiaryPresentation
    var leading: Leading
    private let includesLeading: Bool

    @EnvironmentObject var foodDataManager: FoodDataManager
    @EnvironmentObject var calorieGoalManager: CalorieGoalManager
    @EnvironmentObject var emberTalkManager: EmberTalkManager
    @EnvironmentObject var friendsManager: FriendsManager
    @ObservedObject private var favorites = FavoritesStore.shared

    init(
        showsScanRow: Bool,
        showsCaloriesAndSearch: Bool = true,
        presentation: FoodDiaryPresentation,
        @ViewBuilder leading: () -> Leading
    ) {
        self.showsScanRow = showsScanRow
        self.showsCaloriesAndSearch = showsCaloriesAndSearch
        self._presentation = ObservedObject(wrappedValue: presentation)
        self.leading = leading()
        self.includesLeading = Leading.self != EmptyView.self
    }

    /// The day currently shown on Food. Logging is today-only, so this is start of today.
    private var viewedDay: Date {
        Calendar.current.startOfDay(for: Date())
    }

    var body: some View {
        List {
            if includesLeading {
                leading
            }

            if showsCaloriesAndSearch {
                Section {
                    FoodDiaryCaloriesRemainingCard()
                }
                .listRowInsets(EdgeInsets(top: 8, leading: 16, bottom: 8, trailing: 16))
                .listRowSeparator(.hidden)
                .listRowBackground(Color.clear)
            }

            if !friendsManager.incomingMeals.isEmpty {
                Section {
                    ForEach(friendsManager.incomingMeals) { shared in
                        Button {
                            presentation.openSharedMeal = shared
                            AnalyticsService.track("FoodDiary.openSharedMeal", opensScreen: true)
                        } label: {
                            SharedMealBannerRow(meal: shared)
                        }
                        .buttonStyle(.plain)
                    }
                } header: {
                    diarySectionTitle("Shared with you")
                }
                .listRowInsets(EdgeInsets(top: 4, leading: 16, bottom: 4, trailing: 16))
                .listRowSeparator(.hidden)
                .listRowBackground(Color.clear)
            }

            if showsCaloriesAndSearch {
                Section {
                    addFoodPanel
                }
                .listRowInsets(EdgeInsets(top: 6, leading: 16, bottom: 6, trailing: 16))
                .listRowSeparator(.hidden)
                .listRowBackground(Color.clear)
            }

            Section {
                macrosSummaryCard
            }
            .listRowInsets(EdgeInsets(top: 8, leading: 16, bottom: 8, trailing: 16))
            .listRowSeparator(.hidden)
            .listRowBackground(Color.clear)

            if !foodDataManager.recentFoodEntries.isEmpty {
                Section {
                    ScrollView {
                        VStack(spacing: 8) {
                            ForEach(foodDataManager.recentFoodEntries, id: \.id) { entry in
                                RecentFoodRow(entry: entry)
                                    .environmentObject(foodDataManager)
                                    .environmentObject(emberTalkManager)
                            }
                        }
                    }
                    .frame(height: 184)
                } header: {
                    diarySectionTitle("Recents")
                }
                .listRowInsets(EdgeInsets(top: 2, leading: 16, bottom: 2, trailing: 16))
                .listRowSeparator(.hidden)
                .listRowBackground(Color.clear)
            }

            if !favorites.favorites.isEmpty {
                Section {
                    ForEach(favorites.favorites, id: \.self) { item in
                        FavoriteFoodRow(item: item)
                            .environmentObject(foodDataManager)
                            .environmentObject(emberTalkManager)
                            .padding(.vertical, 2)
                            .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                                Button(role: .destructive) {
                                    favorites.remove(item)
                                    AnalyticsService.track("FoodDiary.favoriteRemoveSwipe")
                                } label: {
                                    Label("Remove", systemImage: "star.slash")
                                }
                                .tint(.red)
                            }
                    }
                } header: {
                    diarySectionTitle("Favorites")
                }
                .listRowInsets(EdgeInsets(top: 2, leading: 16, bottom: 2, trailing: 16))
                .listRowSeparator(.hidden)
                .listRowBackground(Color.clear)
            }

            ForEach(MealType.allCases) { meal in
                mealTypeSection(for: meal)
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .tevleTabBarContentInset()
        .sheet(item: $presentation.copyFromTarget, onDismiss: {
            AnalyticsService.endScreen("FoodDiary.copyFrom")
            AnalyticsService.endScreen("FoodDiary.copyPreviousDay")
            MealType.allCases.forEach { AnalyticsService.endScreen("FoodDiary.copyFrom.\($0.rawValue)") }
        }) { target in
            CopyFromSheet(targetMeal: target.meal, viewedDay: viewedDay) { count in
                showCopyToast(count == 0 ? "Nothing to copy" : "Copied \(count) item\(count == 1 ? "" : "s")")
            }
            .environmentObject(foodDataManager)
        }
        .sheet(item: $presentation.mealToShare, onDismiss: { MealType.allCases.forEach { AnalyticsService.endScreen("FoodDiary.shareMeal.\($0.rawValue)") } }) { meal in
            ShareMealSheet(meal: meal, items: foodDataManager.entries(forMealType: meal))
                .environmentObject(friendsManager)
        }
        .sheet(item: $presentation.openSharedMeal, onDismiss: { AnalyticsService.endScreen("FoodDiary.openSharedMeal") }) { shared in
            SharedMealDetailSheet(meal: shared) { count in
                showCopyToast("Added \(count) item\(count == 1 ? "" : "s")")
            }
            .environmentObject(friendsManager)
            .environmentObject(foodDataManager)
        }
        .task { await friendsManager.fetchIncomingMeals() }
        .refreshable { await friendsManager.fetchIncomingMeals() }
        .sheet(isPresented: $presentation.showingAddFood, onDismiss: { AnalyticsService.endScreen("FoodDiary.addFood") }) {
            AddFoodView(isPresented: $presentation.showingAddFood)
                .environmentObject(foodDataManager)
                .environmentObject(emberTalkManager)
        }
        .sheet(isPresented: $presentation.showingFoodScan, onDismiss: { AnalyticsService.endScreen("FoodDiary.foodScan") }) {
            FoodScanSheet(isPresented: $presentation.showingFoodScan)
                .environmentObject(foodDataManager)
                .environmentObject(emberTalkManager)
        }
        .sheet(isPresented: $presentation.showingLabelScan, onDismiss: { AnalyticsService.endScreen("FoodDiary.labelScan") }) {
            ScanLabelSheet(isPresented: $presentation.showingLabelScan)
                .environmentObject(foodDataManager)
                .environmentObject(emberTalkManager)
        }
        .alert("AI scan isn't set up yet", isPresented: $presentation.showingScanSetupAlert) {
            Button("Enter manually") {
                presentation.presentAddFood()
            }
            Button("OK", role: .cancel) {}
        } message: {
            Text("Add an OpenAI API key on this device to estimate nutrition from photos, or enter the meal by hand.")
        }
        .sheet(isPresented: $presentation.showingBarcodeScanner, onDismiss: { AnalyticsService.endScreen("FoodDiary.barcodeScanner") }) {
            BarcodeScannerView(
                isPresented: $presentation.showingBarcodeScanner,
                scannedProduct: $presentation.scannedProduct
            )
        }
        .sheet(isPresented: $presentation.showingFoodSearch, onDismiss: { AnalyticsService.endScreen("FoodDiary.foodSearch") }) {
            FoodSearchView(isPresented: $presentation.showingFoodSearch)
                .environmentObject(foodDataManager)
                .environmentObject(emberTalkManager)
        }
        .sheet(item: $presentation.scannedProduct) { product in
            FoodServingSheet(
                isPresented: Binding(
                    get: { presentation.scannedProduct != nil },
                    set: { if !$0 { presentation.scannedProduct = nil } }
                ),
                product: product,
                onConfirm: { entry in
                    foodDataManager.addFoodEntry(entry)
                    emberTalkManager.showFoodPhrase()
                    presentation.scannedProduct = nil
                }
            )
        }
        .sheet(isPresented: Binding(
            get: { presentation.entryToEdit != nil },
            set: { if !$0 { presentation.entryToEdit = nil } }
        )) {
            if let entry = presentation.entryToEdit {
                EditServingsView(entry: entry, isPresentedEntry: $presentation.entryToEdit)
                    .environmentObject(foodDataManager)
            }
        }
        .overlay(alignment: .bottom) {
            if let copyToastMessage = presentation.copyToastMessage {
                Text(copyToastMessage)
                    .font(.subheadline)
                    .fontWeight(.medium)
                    .foregroundColor(TevlePalette.ink)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                    .background(
                        Capsule()
                            .fill(Color.white)
                            .overlay(
                                Capsule()
                                    .strokeBorder(AddFoodPalette.orange.opacity(0.45), lineWidth: 1)
                            )
                    )
                    .padding(.bottom, 24)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                    .allowsHitTesting(false)
            }
        }
        .environment(\.colorScheme, .light)
    }

    private func diarySectionTitle(_ title: String) -> some View {
        Text(title)
            .font(.subheadline)
            .fontWeight(.semibold)
            .foregroundColor(TevlePalette.ink)
            .textCase(nil)
    }
    
    /// Add Food entry panel, matched to docs/mocks/add-food-v1.png.
    /// Shown on the standalone Today's meals screen. The Food tab hub renders
    /// Search Foods above the quick-action tiles instead, and omits this panel.
    private var addFoodPanel: some View {
        VStack(alignment: .leading, spacing: 12) {
            if showsScanRow {
                Text("Add Food")
                    .font(.system(size: 28, weight: .bold))
                    .foregroundColor(AddFoodPalette.heading)
                    .accessibilityAddTraits(.isHeader)
            }
            FoodDiarySearchFoodsButton {
                presentation.presentFoodSearch()
            }
            if showsScanRow {
                HStack(spacing: 12) {
                    scanBarcodeButton
                    scanFoodButton
                    scanLabelButton
                }
            }
        }
        .buttonStyle(.plain)
    }

    private var scanFoodButton: some View {
        Button(action: { presentation.presentFoodScan() }) {
            AddFoodTile(icon: "camera.fill", title: "Scan Food")
        }
        .buttonStyle(.plain)
        .accessibilityHint("Take a photo of a meal to estimate nutrition")
    }

    private var scanLabelButton: some View {
        Button(action: { presentation.presentLabelScan() }) {
            AddFoodTile(icon: "list.bullet.rectangle.portrait", title: "Scan Label")
        }
        .buttonStyle(.plain)
        .accessibilityHint("Photograph a Nutrition or Supplement Facts label to save it as a custom food")
    }

    private var scanBarcodeButton: some View {
        Button(action: { presentation.presentBarcodeScanner() }) {
            AddFoodTile(icon: "barcode.viewfinder", title: "Scan Barcode")
        }
        .buttonStyle(.plain)
    }

    private var macrosSummaryCard: some View {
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
    
    private func mealTypeSection(for meal: MealType) -> some View {
        let items = foodDataManager.entries(forMealType: meal)
        return Section {
            if items.isEmpty {
                Text("Nothing logged")
                    .font(.caption)
                    .foregroundColor(TevlePalette.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .listRowInsets(EdgeInsets(top: 2, leading: 16, bottom: 2, trailing: 16))
                    .listRowSeparator(.hidden)
                    .listRowBackground(Color.clear)
            } else {
                ForEach(items, id: \.id) { entry in
                    FoodEntryRow(entry: entry) {
                        presentation.entryToEdit = entry
                    }
                    .environmentObject(foodDataManager)
                    .listRowInsets(EdgeInsets(top: 6, leading: 16, bottom: 6, trailing: 16))
                    .listRowSeparator(.hidden)
                    .listRowBackground(Color.clear)
                    .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                        Button(role: .destructive) {
                            foodDataManager.deleteFoodEntry(entry)
                        } label: {
                            Label("Delete", systemImage: "trash")
                        }
                        .tint(Color(red: 0.86, green: 0.22, blue: 0.27))
                    }
                    .swipeActions(edge: .leading, allowsFullSwipe: true) {
                        Button {
                            FavoritesStore.shared.toggle(entry)
                        } label: {
                            Label(favorites.isFavorite(entry.name) ? "Unfavorite" : "Favorite",
                                  systemImage: favorites.isFavorite(entry.name) ? "star.slash" : "star.fill")
                        }
                        .tint(EmberColors.gold)
                    }
                    .contextMenu {
                        Button {
                            FavoritesStore.shared.toggle(entry)
                        } label: {
                            Label(favorites.isFavorite(entry.name) ? "Remove from Favorites" : "Add to Favorites",
                                  systemImage: favorites.isFavorite(entry.name) ? "star.slash" : "star")
                        }
                        Menu {
                            ForEach(MealType.allCases.filter { $0.rawValue != entry.resolvedMealType }) { target in
                                Button(target.sectionTitle) {
                                    entry.mealType = target.rawValue
                                    foodDataManager.updateFoodEntry(entry)
                                    AnalyticsService.track("FoodDiary.moveMeal")
                                }
                            }
                        } label: {
                            Label("Move to", systemImage: "arrow.left.arrow.right")
                        }
                    }
                }
            }
        } header: {
            HStack(spacing: 8) {
                Image(systemName: meal.icon)
                    .font(.subheadline)
                    .foregroundColor(AddFoodPalette.orange)
                Text(meal.sectionTitle)
                    .font(.headline)
                    .fontWeight(.semibold)
                    .foregroundColor(TevlePalette.ink)
                    .textCase(nil)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                    .layoutPriority(2)
                Spacer()
                if !items.isEmpty {
                    Text("\(Int(items.reduce(0) { $0 + $1.calories })) cal")
                        .font(.caption)
                        .lineLimit(1)
                        .fixedSize()
                        .layoutPriority(1)
                        .foregroundColor(TevlePalette.secondary)
                }
                HStack(spacing: 8) {
                    Menu {
                        Button {
                            copyMealFromYesterday(meal)
                        } label: {
                            Label("Copy yesterday", systemImage: "doc.on.doc")
                        }
                        Button {
                            presentation.copyFromTarget = .meal(meal)
                            AnalyticsService.track("FoodDiary.copyFrom.\(meal.rawValue)", opensScreen: true)
                        } label: {
                            Label("Copy from a date…", systemImage: "calendar")
                        }
                    } label: {
                        mealHeaderActionLabel(systemName: "doc.on.doc")
                    }
                    .buttonStyle(.plain)
                    .menuIndicator(.hidden)
                    .accessibilityLabel("Copy \(meal.rawValue)")

                    Button {
                        if items.isEmpty {
                            showCopyToast("Add food to this meal to share it")
                        } else {
                            presentation.mealToShare = meal
                            AnalyticsService.track("FoodDiary.shareMeal.\(meal.rawValue)", opensScreen: true)
                        }
                    } label: {
                        mealHeaderActionLabel(systemName: "square.and.arrow.up")
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Share \(meal.rawValue)")
                }
            }
        }
    }
    

    /// Shared Copy / Share header control so both stay the same size and baseline.
    private func mealHeaderActionLabel(systemName: String) -> some View {
        Image(systemName: systemName)
            .font(.system(size: 14, weight: .semibold))
            .foregroundColor(AddFoodPalette.orange)
            .frame(width: 34, height: 28)
            .background(
                Capsule()
                    .fill(Color.white)
                    .overlay(
                        Capsule()
                            .strokeBorder(TevlePalette.cardBorder, lineWidth: 1)
                    )
            )
            .contentShape(Capsule())
    }

    private func copyMealFromYesterday(_ meal: MealType) {
        let count = foodDataManager.copyYesterdayMeal(toToday: meal)
        let message = count == 0 ? "Nothing to copy" : "Copied \(count) item\(count == 1 ? "" : "s")"
        showCopyToast(message)
        AnalyticsService.track("FoodDiary.copyYesterday.\(meal.rawValue)")
    }

    private func showCopyToast(_ message: String) {
        withAnimation(.easeInOut(duration: 0.2)) {
            presentation.copyToastMessage = message
        }
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 1_600_000_000)
            withAnimation(.easeInOut(duration: 0.25)) {
                if presentation.copyToastMessage == message {
                    presentation.copyToastMessage = nil
                }
            }
        }
    }
}

extension FoodDiaryMealsBody where Leading == EmptyView {
    init(showsScanRow: Bool, showsCaloriesAndSearch: Bool = true, presentation: FoodDiaryPresentation) {
        self.init(
            showsScanRow: showsScanRow,
            showsCaloriesAndSearch: showsCaloriesAndSearch,
            presentation: presentation
        ) {
            EmptyView()
        }
    }
}

/// Calories remaining card used by Today's meals and the Add Food hub.
struct FoodDiaryCaloriesRemainingCard: View {
    @EnvironmentObject var foodDataManager: FoodDataManager
    @EnvironmentObject var healthKitManager: HealthKitManager
    @EnvironmentObject var calorieGoalManager: CalorieGoalManager

    private var remainingCalories: Double {
        calorieGoalManager.calculateRemainingCalories(
            burned: healthKitManager.totalCaloriesBurned,
            consumed: foodDataManager.totalCaloriesConsumed
        )
    }

    var body: some View {
        HStack(alignment: .center, spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Calories")
                    .font(.headline)
                    .foregroundColor(TevlePalette.ink)

                Text(remainingCalories >= 0 ? "remaining" : "over")
                    .font(.subheadline)
                    .foregroundColor(TevlePalette.secondary)
                    .accessibilityHidden(true)
            }

            Spacer(minLength: 8)

            Text(Int(remainingCalories).formatted())
                .font(.system(size: 48, weight: .bold, design: .rounded))
                .foregroundColor(AddFoodPalette.orange)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .monospacedDigit()
                .accessibilityLabel("\(Int(remainingCalories)) calories \(remainingCalories >= 0 ? "remaining" : "over")")

            Image(systemName: remainingCalories >= 0 ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                .font(.title2)
                .foregroundColor(remainingCalories >= 0 ? Color.green : AddFoodPalette.orange)
                .accessibilityHidden(true)
        }
        .padding()
        .background(FoodDiarySurface())
    }
}

/// Orange Search Foods bar used by Today's meals and the Add Food hub.
struct FoodDiarySearchFoodsButton: View {
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 14) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 26, weight: .semibold))
                Text("Search Foods")
                    .font(.system(size: 22, weight: .semibold))
            }
            .foregroundColor(.white)
            .frame(maxWidth: .infinity)
            .frame(height: 70)
            .background(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(AddFoodPalette.orange)
                    .shadow(color: AddFoodPalette.orange.opacity(0.25), radius: 6, y: 3)
            )
            .contentShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        }
        .buttonStyle(.plain)
    }
}

struct FoodEntryRow: View {
    let entry: FoodEntry
    var onTap: (() -> Void)? = nil
    @EnvironmentObject var foodDataManager: FoodDataManager
    
    var body: some View {
        Button(action: { onTap?() }) {
            HStack(spacing: 16) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(entry.name)
                        .font(.headline)
                        .foregroundColor(TevlePalette.ink)
                        .multilineTextAlignment(.leading)
                    
                    HStack(spacing: 12) {
                        Text("\(Int(entry.calories)) cal")
                        Text(entry.amountDisplayLabel)
                            .font(.caption)
                            .foregroundColor(AddFoodPalette.orange)
                    }
                    .font(.subheadline)
                    .foregroundColor(TevlePalette.secondary)
                }
                
                Spacer(minLength: 8)
                
                VStack(alignment: .trailing, spacing: 4) {
                    Text(entry.timestamp, style: .time)
                        .font(.caption)
                        .foregroundColor(TevlePalette.secondary)
                    
                    Image(systemName: "chevron.right")
                        .font(.caption2)
                        .foregroundColor(TevlePalette.secondary.opacity(0.55))
                }
            }
            .padding()
            .background(FoodDiarySurface())
        }
        .buttonStyle(.plain)
        .accessibilityHint("Tap to edit amount. Swipe left to delete.")
    }
}

struct RecentFoodRow: View {
    let entry: FoodEntry
    @EnvironmentObject var foodDataManager: FoodDataManager
    @EnvironmentObject var emberTalkManager: EmberTalkManager
    
    var body: some View {
        Button(action: {
            let newEntry = FoodEntry(
                name: entry.name,
                calories: entry.calories,
                protein: entry.protein,
                carbs: entry.carbs,
                fat: entry.fat,
                sodium: entry.sodium,
                mealType: MealType.suggested().rawValue,
                servings: entry.servings,
                caloriesPerServing: entry.effectiveCaloriesPerServing,
                proteinPerServing: entry.effectiveProteinPerServing,
                carbsPerServing: entry.effectiveCarbsPerServing,
                fatPerServing: entry.effectiveFatPerServing,
                sodiumPerServing: entry.effectiveSodiumPerServing,
                servingSizeGrams: entry.servingSizeGrams,
                amountUnit: entry.amountUnit,
                amountQuantity: entry.amountQuantity,
                gramsPerCup: entry.gramsPerCup,
                gramsPerCupIsEstimated: entry.gramsPerCupIsEstimated
            )
            foodDataManager.addFoodEntry(newEntry)
            emberTalkManager.showFoodPhrase()
        }) {
            HStack(spacing: 10) {
                Text(entry.name)
                    .font(.subheadline)
                    .fontWeight(.medium)
                    .foregroundColor(TevlePalette.ink)
                    .lineLimit(1)
                    .multilineTextAlignment(.leading)
                
                Spacer(minLength: 4)
                
                HStack(spacing: 6) {
                    Text("\(Int(entry.calories)) cal")
                        .font(.caption)
                        .foregroundColor(TevlePalette.secondary)
                    if !entry.amountDisplayLabel.isEmpty {
                        Text(entry.amountDisplayLabel)
                            .font(.caption2)
                            .foregroundColor(AddFoodPalette.orange)
                    }
                    Image(systemName: "plus.circle.fill")
                        .font(.body)
                        .foregroundColor(AddFoodPalette.orange)
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(FoodDiarySurface(corner: 10))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Add \(entry.name), \(Int(entry.calories)) calories")
    }
}

struct EditServingsView: View {
    let entry: FoodEntry
    @State private var favoriteTick = false
    @ObservedObject private var favoritesStore = FavoritesStore.shared
    @Binding var isPresentedEntry: FoodEntry?
    @EnvironmentObject var foodDataManager: FoodDataManager
    
    @State private var selectedUnit: FoodAmountUnit = .servings
    @State private var selectedQuantity: Double = 1.0
    
    private var caloriesPerServing: Double { entry.effectiveCaloriesPerServing }
    private var proteinPerServing: Double { entry.effectiveProteinPerServing }
    private var carbsPerServing: Double { entry.effectiveCarbsPerServing }
    private var fatPerServing: Double { entry.effectiveFatPerServing }
    private var sodiumPerServing: Double { entry.effectiveSodiumPerServing }
    
    private var previewServings: Double {
        FoodAmountMath.servingsMultiplier(
            unit: selectedUnit,
            quantity: selectedQuantity,
            servingSizeGrams: entry.servingSizeGrams,
            gramsPerCup: entry.resolvedGramsPerCup
        )
    }
    
    var body: some View {
        NavigationView {
            ZStack {
                EmberColors.dusk
                    .ignoresSafeArea()
                
                ScrollView {
                    VStack(spacing: 24) {
                        FavoriteToggleCapsule(isOn: FavoritesStore.shared.isFavorite(entry.name)) {
                            FavoritesStore.shared.toggle(entry)
                            favoriteTick.toggle()
                        }
                        .id(favoriteTick)

                        VStack(alignment: .leading, spacing: 8) {
                            Text("Move to")
                                .font(.subheadline.weight(.semibold))
                                .foregroundColor(EmberColors.cream.opacity(0.8))
                            Picker("Meal", selection: Binding(
                                get: { MealType(rawValue: entry.resolvedMealType) ?? .snack },
                                set: { newMeal in
                                    guard newMeal.rawValue != entry.resolvedMealType else { return }
                                    entry.mealType = newMeal.rawValue
                                    foodDataManager.updateFoodEntry(entry)
                                    AnalyticsService.track("FoodDiary.moveMeal")
                                    favoriteTick.toggle()
                                }
                            )) {
                                ForEach(MealType.allCases) { Text($0.sectionTitle).tag($0) }
                            }
                            .pickerStyle(.segmented)
                        }
                        .padding(.horizontal)
                        headerCard
                        nutritionCard
                        FoodAmountPickerView(
                            unit: $selectedUnit,
                            quantity: $selectedQuantity,
                            servingSizeGrams: entry.servingSizeGrams,
                            gramsPerCup: entry.resolvedGramsPerCup,
                            gramsPerCupIsEstimated: entry.resolvedGramsPerCupIsEstimated
                        )
                    }
                    .padding()
                }
            }
            .navigationTitle("Edit Amount")
            .navigationBarTitleDisplayMode(.inline)
            .toolbarColorScheme(.light, for: .navigationBar)
            .toolbarBackground(EmberColors.dusk, for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("Cancel") {
                        isPresentedEntry = nil
                    }
                    .foregroundColor(EmberColors.cream)
                }
                
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Save") {
                        entry.applyAmount(
                            unit: selectedUnit,
                            quantity: selectedQuantity,
                            gramsPerCup: entry.resolvedGramsPerCup,
                            gramsPerCupIsEstimated: entry.resolvedGramsPerCupIsEstimated
                        )
                        foodDataManager.updateFoodEntry(entry)
                        isPresentedEntry = nil
                    }
                    .foregroundColor(EmberColors.ember)
                    .fontWeight(.semibold)
                }
            }
            .onAppear {
                let mapped = FoodAmountMath.pickerSelection(
                    unit: entry.resolvedAmountUnit,
                    quantity: entry.resolvedAmountQuantity
                )
                selectedUnit = mapped.unit
                selectedQuantity = mapped.quantity
            }
        }
    }
    
    private var headerCard: some View {
        VStack(spacing: 12) {
            Image(systemName: "slider.horizontal.3")
                .font(.system(size: 40))
                .foregroundColor(EmberColors.ember)
            
            Text(entry.name)
                .font(.title2)
                .fontWeight(.semibold)
                .foregroundColor(EmberColors.cream)
                .multilineTextAlignment(.center)
            
            Text(entry.resolvedMealType)
                .font(.subheadline)
                .foregroundColor(EmberColors.cream.opacity(0.7))
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 24)
        .background(
            RoundedRectangle(cornerRadius: 16)
                .fill(EmberColors.lightPlum)
        )
    }
    
    private var nutritionCard: some View {
        VStack(spacing: 16) {
            HStack {
                Text("Nutrition")
                    .font(.headline)
                    .foregroundColor(EmberColors.cream)
                
                Spacer()
                
                Text(FoodAmountMath.displayLabel(unit: selectedUnit, quantity: selectedQuantity))
                    .font(.subheadline)
                    .foregroundColor(EmberColors.ember)
            }
            
            HStack(spacing: 12) {
                NutritionValueCard(
                    label: "Calories",
                    value: Int(caloriesPerServing * previewServings),
                    unit: "cal",
                    color: EmberColors.ember
                )
                
                NutritionValueCard(
                    label: "Protein",
                    value: Int(proteinPerServing * previewServings),
                    unit: "g",
                    color: .orange
                )
            }
            
            HStack(spacing: 12) {
                NutritionValueCard(
                    label: "Carbs",
                    value: Int(carbsPerServing * previewServings),
                    unit: "g",
                    color: .blue
                )
                
                NutritionValueCard(
                    label: "Fat",
                    value: Int(fatPerServing * previewServings),
                    unit: "g",
                    color: .yellow
                )
            }
            
            HStack(spacing: 12) {
                NutritionValueCard(
                    label: "Sodium",
                    value: Int(sodiumPerServing * previewServings),
                    unit: "mg",
                    color: .mint
                )
            }
        }
        .padding()
        .background(
            RoundedRectangle(cornerRadius: 16)
                .fill(EmberColors.lightPlum)
        )
    }
}

private enum ManualFoodVoiceField: Equatable {
    case name
    case calories
    case protein
    case carbs
    case fat
    case sodium
    case servingGrams
}

/// Common serving-count labels for the Add Food sheet picker.
/// Calories stay as entered; this only labels the amount when grams are empty.
private enum ManualServingSizeOption: Double, CaseIterable, Identifiable {
    case half = 0.5
    case one = 1
    case oneAndHalf = 1.5
    case two = 2
    case three = 3

    var id: Double { rawValue }

    var label: String {
        switch self {
        case .half: return "1/2 serving"
        case .one: return "1 serving"
        case .oneAndHalf: return "1 1/2 servings"
        case .two: return "2 servings"
        case .three: return "3 servings"
        }
    }
}

private struct ManualFoodVoiceRow: View {
    @ObservedObject var recognizer: SpeechRecognizer
    let placeholder: String
    @Binding var text: String
    let keyboard: UIKeyboardType
    let accessibilityName: String
    let isFieldListening: Bool
    let listeningCaption: String
    let onMicPress: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 8) {
                TextField(
                    "",
                    text: $text,
                    prompt: Text(placeholder).foregroundColor(TevlePalette.secondary)
                )
                .keyboardType(keyboard)
                .font(.system(size: 16, weight: .medium, design: .rounded))
                .foregroundColor(TevlePalette.ink)
                .tint(TevlePalette.sage)
                SpeechMicButton(
                    recognizer: recognizer,
                    accessibilityName: accessibilityName,
                    listeningOverride: isFieldListening,
                    onPress: onMicPress,
                    idleColor: TevlePalette.secondary,
                    listeningColor: TevlePalette.sage
                )
            }
            if isFieldListening {
                Text(listeningCaption)
                    .font(.system(size: 12, weight: .medium, design: .rounded))
                    .foregroundColor(TevlePalette.secondary)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
    }
}

struct AddFoodView: View {
    @Binding var isPresented: Bool
    var initialMealType: MealType = MealType.suggested()
    var showsScanButton: Bool = true
    @EnvironmentObject var foodDataManager: FoodDataManager
    @EnvironmentObject var emberTalkManager: EmberTalkManager

    @StateObject private var speechRecognizer = SpeechRecognizer()
    @State private var voiceTarget: ManualFoodVoiceField?
    @State private var foodName = ""
    @State private var calories = ""
    @State private var protein = ""
    @State private var carbs = ""
    @State private var fat = ""
    @State private var sodium = ""
    @State private var servingGrams = ""
    @State private var selectedMealType: MealType = MealType.suggested()
    @State private var selectedServingSize: ManualServingSizeOption = .one
    @State private var didApplyInitialMeal = false
    @State private var showingFoodScan = false
    @State private var showingScanSetupAlert = false

    var body: some View {
        NavigationView {
            ZStack {
                TevleScreenBackground()
                ScrollView {
                    VStack(alignment: .leading, spacing: 18) {
                        if showsScanButton {
                            scanFoodCard
                        }
                        foodDetailsBlock
                        caloriesBlock
                        macrosBlock
                        servingBlock
                        servingGramsBlock
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 4)
                    .padding(.bottom, 28)
                }
                .scrollDismissesKeyboard(.interactively)
            }
            .navigationBarHidden(true)
            .safeAreaInset(edge: .top, spacing: 0) {
                sheetHeader
            }
            .speechPermissionAlert(speechRecognizer)
            .sheet(isPresented: $showingFoodScan, onDismiss: { AnalyticsService.endScreen("FoodDiary.foodScan") }) {
                FoodScanSheet(
                    isPresented: $showingFoodScan,
                    initialMealType: selectedMealType,
                    showsManualFallbackForm: false,
                    onLogged: {
                        isPresented = false
                    }
                )
                .environmentObject(foodDataManager)
                .environmentObject(emberTalkManager)
            }
            .alert("AI scan isn't set up yet", isPresented: $showingScanSetupAlert) {
                Button("OK", role: .cancel) {}
            } message: {
                Text("Add an OpenAI API key on this device to estimate nutrition from photos, or enter the meal by hand.")
            }
            .onAppear {
                if !didApplyInitialMeal {
                    selectedMealType = initialMealType
                    didApplyInitialMeal = true
                }
            }
            .onChange(of: speechRecognizer.transcript) { _, spoken in
                applyLiveTranscript(spoken)
            }
            .onChange(of: speechRecognizer.completedTranscript) { _, spoken in
                applyCompletedTranscript(spoken)
            }
            .onDisappear {
                speechRecognizer.stopListening()
            }
        }
        .navigationViewStyle(.stack)
        .presentationBackground(TevlePalette.canvas)
    }

    private var sheetHeader: some View {
        VStack(spacing: 6) {
            ZStack {
                HStack {
                    Button {
                        speechRecognizer.stopListening()
                        isPresented = false
                    } label: {
                        Text("Cancel")
                            .font(.system(size: 15, weight: .semibold, design: .rounded))
                            .foregroundColor(TevlePalette.sage)
                            .padding(.horizontal, 16)
                            .padding(.vertical, 8)
                            .background(Capsule(style: .continuous).fill(Color.white))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Cancel")

                    Spacer()

                    Button {
                        addFood()
                    } label: {
                        Text("Add")
                            .font(.system(size: 15, weight: .semibold, design: .rounded))
                            .foregroundColor(EmberColors.ember)
                            .padding(.horizontal, 18)
                            .padding(.vertical, 8)
                            .background(
                                Capsule(style: .continuous)
                                    .fill(TevlePalette.peachSoft)
                            )
                    }
                    .buttonStyle(.plain)
                    .disabled(!isValid)
                    .opacity(isValid ? 1 : 0.45)
                    .accessibilityLabel("Add food")
                }

                Text("Add Food")
                    .font(.system(size: 20, weight: .bold, design: .rounded))
                    .foregroundColor(TevlePalette.sage)
                    .accessibilityAddTraits(.isHeader)
                    .allowsHitTesting(false)
            }

            Text("Log a meal, snack, or ingredient.")
                .font(.system(size: 14, weight: .medium, design: .rounded))
                .foregroundColor(TevlePalette.secondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity)
        }
        .padding(.horizontal, 16)
        .padding(.top, 10)
        .padding(.bottom, 8)
        .background(TevlePalette.canvas)
    }

    private var scanFoodCard: some View {
        Button(action: presentFoodScan) {
            HStack(spacing: 12) {
                ScanFoodCameraGlyph()
                VStack(alignment: .leading, spacing: 2) {
                    Text("Scan Food")
                        .font(.system(size: 17, weight: .bold, design: .rounded))
                        .foregroundColor(TevlePalette.sage)
                    Text("Take a photo to estimate the food and macros.")
                        .font(.system(size: 13, weight: .medium, design: .rounded))
                        .foregroundColor(TevlePalette.sage.opacity(0.72))
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 4)
                Image(systemName: "chevron.right")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(TevlePalette.peach)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 14)
            .background(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [
                                TevlePalette.peach.opacity(0.55),
                                TevlePalette.peachSoft,
                                TevlePalette.skyMid
                            ],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                    )
            )
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Scan Food")
        .accessibilityHint("Take a photo of a meal to estimate nutrition")
    }

    private func presentFoodScan() {
        speechRecognizer.stopListening()
        if FoodScanService.isConfigured {
            showingFoodScan = true; AnalyticsService.track("FoodDiary.foodScan", opensScreen: true)
        } else {
            showingScanSetupAlert = true; AnalyticsService.track("FoodDiary.scanSetupAlert", opensScreen: false)
        }
    }

    private var foodDetailsBlock: some View {
        VStack(alignment: .leading, spacing: 10) {
            AddFoodFormSectionHeader(icon: "fork.knife", title: "Food Details")
            AddFoodFormCard {
                nameVoiceRow
                AddFoodHairline()
                AddFoodMenuPickerRow(
                    label: "Meal Type",
                    valueText: selectedMealType.rawValue,
                    selection: $selectedMealType,
                    options: MealType.allCases.map { ($0, $0.rawValue) }
                )
            }
        }
    }

    private var caloriesBlock: some View {
        VStack(alignment: .leading, spacing: 10) {
            AddFoodFormSectionHeader(icon: "flame.fill", title: "Calories", suffix: "(required)")
            AddFoodFormCard {
                caloriesVoiceRow
            }
        }
    }

    private var macrosBlock: some View {
        VStack(alignment: .leading, spacing: 10) {
            AddFoodFormSectionHeader(icon: "square.3.layers.3d", title: "Macros", suffix: "(optional)")
            AddFoodFormCard {
                proteinVoiceRow
                AddFoodHairline()
                carbsVoiceRow
                AddFoodHairline()
                fatVoiceRow
                AddFoodHairline()
                sodiumVoiceRow
            }
        }
    }

    private var servingBlock: some View {
        VStack(alignment: .leading, spacing: 10) {
            AddFoodFormSectionHeader(icon: "bowl.fill", title: "Serving", suffix: "(optional)")
            AddFoodFormCard {
                AddFoodMenuPickerRow(
                    label: "Serving Size",
                    valueText: selectedServingSize.label,
                    selection: $selectedServingSize,
                    options: ManualServingSizeOption.allCases.map { ($0, $0.label) }
                )
            }
        }
    }

    /// Existing grams field; the mock uses a serving-count picker instead.
    private var servingGramsBlock: some View {
        VStack(alignment: .leading, spacing: 10) {
            AddFoodFormSectionHeader(icon: "scalemass.fill", title: "Serving grams", suffix: "(optional)")
            AddFoodFormCard {
                servingVoiceRow
            }
        }
    }

    private var nameVoiceRow: some View {
        ManualFoodVoiceRow(
            recognizer: speechRecognizer,
            placeholder: "Food Name",
            text: $foodName,
            keyboard: .default,
            accessibilityName: "Dictate food name",
            isFieldListening: isListening(to: .name),
            listeningCaption: listeningCaption,
            onMicPress: { toggleVoice(for: .name) }
        )
    }

    private var caloriesVoiceRow: some View {
        ManualFoodVoiceRow(
            recognizer: speechRecognizer,
            placeholder: "Calories",
            text: $calories,
            keyboard: .decimalPad,
            accessibilityName: "Dictate calories",
            isFieldListening: isListening(to: .calories),
            listeningCaption: listeningCaption,
            onMicPress: { toggleVoice(for: .calories) }
        )
    }

    private var proteinVoiceRow: some View {
        ManualFoodVoiceRow(
            recognizer: speechRecognizer,
            placeholder: "Protein (g)",
            text: $protein,
            keyboard: .decimalPad,
            accessibilityName: "Dictate protein",
            isFieldListening: isListening(to: .protein),
            listeningCaption: listeningCaption,
            onMicPress: { toggleVoice(for: .protein) }
        )
    }

    private var carbsVoiceRow: some View {
        ManualFoodVoiceRow(
            recognizer: speechRecognizer,
            placeholder: "Carbs (g)",
            text: $carbs,
            keyboard: .decimalPad,
            accessibilityName: "Dictate carbs",
            isFieldListening: isListening(to: .carbs),
            listeningCaption: listeningCaption,
            onMicPress: { toggleVoice(for: .carbs) }
        )
    }

    private var fatVoiceRow: some View {
        ManualFoodVoiceRow(
            recognizer: speechRecognizer,
            placeholder: "Fat (g)",
            text: $fat,
            keyboard: .decimalPad,
            accessibilityName: "Dictate fat",
            isFieldListening: isListening(to: .fat),
            listeningCaption: listeningCaption,
            onMicPress: { toggleVoice(for: .fat) }
        )
    }

    private var sodiumVoiceRow: some View {
        ManualFoodVoiceRow(
            recognizer: speechRecognizer,
            placeholder: "Sodium (mg)",
            text: $sodium,
            keyboard: .decimalPad,
            accessibilityName: "Dictate sodium",
            isFieldListening: isListening(to: .sodium),
            listeningCaption: listeningCaption,
            onMicPress: { toggleVoice(for: .sodium) }
        )
    }

    private var servingVoiceRow: some View {
        ManualFoodVoiceRow(
            recognizer: speechRecognizer,
            placeholder: "Serving (g)",
            text: $servingGrams,
            keyboard: .decimalPad,
            accessibilityName: "Dictate serving grams",
            isFieldListening: isListening(to: .servingGrams),
            listeningCaption: listeningCaption,
            onMicPress: { toggleVoice(for: .servingGrams) }
        )
    }

    private var listeningCaption: String {
        let spoken = speechRecognizer.transcript
        if spoken.isEmpty {
            return "Listening…"
        }
        return spoken
    }

    private var isValid: Bool {
        !foodName.isEmpty && Double(calories) != nil
    }

    private func isListening(to target: ManualFoodVoiceField) -> Bool {
        speechRecognizer.isListening && voiceTarget == target
    }

    private func toggleVoice(for target: ManualFoodVoiceField) {
        if speechRecognizer.isListening {
            let receiveTarget = voiceTarget
            speechRecognizer.stopListening()
            if let receiveTarget {
                applySpoken(speechRecognizer.completedTranscript, to: receiveTarget)
            }
            if receiveTarget == target {
                voiceTarget = nil
                return
            }
            // Drop the target before starting the next field so a late
            // completedTranscript onChange cannot write into the new field.
            voiceTarget = nil
            Task { @MainActor in
                self.voiceTarget = target
                await self.speechRecognizer.startListening()
            }
            return
        }
        voiceTarget = target
        Task { @MainActor in
            await speechRecognizer.startListening()
        }
    }

    private func applyLiveTranscript(_ spoken: String) {
        guard speechRecognizer.isListening else { return }
        guard voiceTarget == .name else { return }
        let trimmed = spoken.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty {
            return
        }
        foodName = trimmed
    }

    private func applyCompletedTranscript(_ spoken: String) {
        guard let target = voiceTarget else { return }
        applySpoken(spoken, to: target)
    }

    private func applySpoken(_ spoken: String, to target: ManualFoodVoiceField) {
        let trimmed = spoken.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }

        if target == .name {
            foodName = trimmed
            return
        }

        guard let formatted = numericString(from: trimmed) else { return }
        switch target {
        case .name:
            break
        case .calories:
            calories = formatted
        case .protein:
            protein = formatted
        case .carbs:
            carbs = formatted
        case .fat:
            fat = formatted
        case .sodium:
            sodium = formatted
        case .servingGrams:
            servingGrams = formatted
        }
    }

    /// Spoken number words first, then digits-only fallback so "250 calories" still fills 250.
    private func numericString(from spoken: String) -> String? {
        if let value = SpokenNumberParser.parse(spoken) {
            return SpokenNumberParser.format(value)
        }
        var compact = ""
        var sawDigit = false
        var sawDot = false
        for character in spoken {
            if character.isNumber {
                compact.append(character)
                sawDigit = true
            } else if (character == "." || character == ",") && !sawDot {
                compact.append(".")
                sawDot = true
            }
        }
        guard sawDigit, let value = Double(compact), value >= 0 else { return nil }
        return SpokenNumberParser.format(value)
    }

    private func addFood() {
        if speechRecognizer.isListening, let target = voiceTarget {
            speechRecognizer.stopListening()
            applySpoken(speechRecognizer.completedTranscript, to: target)
        } else {
            speechRecognizer.stopListening()
        }
        guard let caloriesValue = Double(calories) else { return }

        let proteinValue = Double(protein) ?? 0
        let carbsValue = Double(carbs) ?? 0
        let fatValue = Double(fat) ?? 0
        let sodiumValue = Double(sodium) ?? 0
        let servingValue = Double(servingGrams) ?? 0
        let loggedUnit: String
        let loggedQuantity: Double
        if servingValue > 0 {
            loggedUnit = FoodAmountUnit.grams.rawValue
            loggedQuantity = servingValue
        } else {
            loggedUnit = FoodAmountUnit.servings.rawValue
            loggedQuantity = selectedServingSize.rawValue
        }
        let cupWeight = FoodCupWeight.resolve(foodName: foodName)

        let entry = FoodEntry(
            name: foodName,
            calories: caloriesValue,
            protein: proteinValue,
            carbs: carbsValue,
            fat: fatValue,
            sodium: sodiumValue,
            mealType: selectedMealType.rawValue,
            servings: 1.0,
            caloriesPerServing: caloriesValue,
            proteinPerServing: proteinValue,
            carbsPerServing: carbsValue,
            fatPerServing: fatValue,
            sodiumPerServing: sodiumValue,
            servingSizeGrams: servingValue,
            amountUnit: loggedUnit,
            amountQuantity: loggedQuantity,
            gramsPerCup: cupWeight.grams,
            gramsPerCupIsEstimated: cupWeight.isEstimated
        )

        foodDataManager.addFoodEntry(entry)
        emberTalkManager.showFoodPhrase()
        isPresented = false
    }
}

private struct ScanFoodCameraGlyph: View {
    var body: some View {
        ZStack(alignment: .topTrailing) {
            Image(systemName: "camera.fill")
                .font(.system(size: 22, weight: .semibold))
                .foregroundColor(Color(hex: "#5A3D2B"))
                .frame(width: 36, height: 32)
            VStack(spacing: 3) {
                Capsule()
                    .fill(TevlePalette.peach)
                    .frame(width: 8, height: 2)
                    .rotationEffect(.degrees(-38))
                Capsule()
                    .fill(TevlePalette.peach)
                    .frame(width: 6, height: 2)
                    .rotationEffect(.degrees(48))
            }
            .offset(x: 6, y: -4)
        }
        .accessibilityHidden(true)
    }
}

private struct AddFoodFormSectionHeader: View {
    let icon: String
    let title: String
    var suffix: String? = nil

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: icon)
                .font(.system(size: 13, weight: .semibold))
                .foregroundColor(TevlePalette.sageMid)
                .frame(width: 28, height: 28)
                .background(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(TevlePalette.sageSoft)
                )
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(title)
                    .font(.system(size: 17, weight: .bold, design: .rounded))
                    .foregroundColor(TevlePalette.sage)
                if let suffix {
                    Text(suffix)
                        .font(.system(size: 17, weight: .medium, design: .rounded))
                        .foregroundColor(TevlePalette.sage.opacity(0.55))
                }
            }
            Spacer(minLength: 0)
        }
        .accessibilityElement(children: .combine)
    }
}

private struct AddFoodFormCard<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        VStack(spacing: 0) {
            content
        }
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(Color.white)
        )
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
    }
}

private struct AddFoodHairline: View {
    var body: some View {
        Rectangle()
            .fill(TevlePalette.cardBorder)
            .frame(height: 1)
            .padding(.leading, 16)
    }
}

private struct AddFoodMenuPickerRow<Value: Hashable>: View {
    let label: String
    let valueText: String
    @Binding var selection: Value
    let options: [(Value, String)]

    var body: some View {
        HStack {
            Text(label)
                .font(.system(size: 16, weight: .medium, design: .rounded))
                .foregroundColor(TevlePalette.secondary)
            Spacer(minLength: 8)
            Menu {
                Picker(label, selection: $selection) {
                    ForEach(Array(options.enumerated()), id: \.offset) { _, option in
                        Text(option.1).tag(option.0)
                    }
                }
            } label: {
                HStack(spacing: 4) {
                    Text(valueText)
                        .font(.system(size: 16, weight: .semibold, design: .rounded))
                        .foregroundColor(TevlePalette.sage)
                    Image(systemName: "chevron.up.chevron.down")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundColor(TevlePalette.sage)
                }
            }
            .accessibilityLabel(label)
            .accessibilityValue(valueText)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
    }
}

/// Colors sampled from docs/mocks/add-food-v1.png, aligned to the cream diary palette.
enum AddFoodPalette {
    static let orange = Color(hex: "#FF6F2C")
    static let tileFill = Color.white
    static let tileBorder = TevlePalette.cardBorder
    static let label = TevlePalette.ink
    static let heading = TevlePalette.ink
}

/// White diary card with the cream-border chrome used on Add Food tiles.
struct FoodDiarySurface: View {
    var corner: CGFloat = 16

    var body: some View {
        RoundedRectangle(cornerRadius: corner, style: .continuous)
            .fill(Color.white)
            .overlay(
                RoundedRectangle(cornerRadius: corner, style: .continuous)
                    .strokeBorder(TevlePalette.cardBorder, lineWidth: 1)
            )
    }
}

/// White cream-bordered square tile: orange icon centered above a dark label.
struct AddFoodTile: View {
    let icon: String
    let title: String

    var body: some View {
        VStack(spacing: 14) {
            Image(systemName: icon)
                .font(.system(size: 36, weight: .regular))
                .foregroundStyle(AddFoodPalette.orange)
                .frame(height: 44)
            Text(title)
                .font(.system(size: 17, weight: .medium))
                .foregroundColor(AddFoodPalette.label)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity)
        .frame(height: 124)
        .background(FoodDiarySurface(corner: 18))
        .contentShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
    }
}

/// Meal-header or whole-day copy sheet destination.
enum FoodCopySheetTarget: Identifiable, Sendable {
    case meal(MealType)
    case entireDay

    var id: String {
        switch self {
        case .meal(let meal): return meal.rawValue
        case .entireDay: return "entire-day"
        }
    }

    var meal: MealType? {
        switch self {
        case .meal(let meal): return meal
        case .entireDay: return nil
        }
    }
}

/// Cream "Copy from a date" sheet: graphical DatePicker plus selectable entries.
struct CopyFromSheet: View {
    let targetMeal: MealType?
    let viewedDay: Date
    var onDone: (Int) -> Void
    @EnvironmentObject var foodDataManager: FoodDataManager
    @Environment(\.dismiss) private var dismiss
    @State private var sourceDate: Date
    @State private var selectedIDs: Set<UUID> = []

    init(targetMeal: MealType?, viewedDay: Date, onDone: @escaping (Int) -> Void) {
        self.targetMeal = targetMeal
        let viewedStart = Calendar.current.startOfDay(for: viewedDay)
        self.viewedDay = viewedStart
        self.onDone = onDone
        let yesterday = Calendar.current.date(byAdding: .day, value: -1, to: viewedStart) ?? viewedStart
        _sourceDate = State(initialValue: yesterday)
    }

    private var latestCopyableDate: Date {
        Calendar.current.date(byAdding: .day, value: -1, to: viewedDay) ?? viewedDay
    }

    private var dateRange: ClosedRange<Date> {
        Date.distantPast ... latestCopyableDate
    }

    private var preview: [FoodEntry] {
        foodDataManager.entries(on: sourceDate, meal: targetMeal)
    }

    private var selectedCount: Int {
        preview.filter { selectedIDs.contains($0.id) }.count
    }

    private var sheetTitle: String {
        targetMeal == nil ? "Copy a previous day" : "Copy from a date"
    }

    private var sheetSubtitle: String {
        if let targetMeal {
            return "Add \(targetMeal.sectionTitle.lowercased()) from an earlier day."
        }
        return "Add meals from an earlier day."
    }

    var body: some View {
        NavigationView {
            ZStack {
                TevleScreenBackground()
                VStack(spacing: 0) {
                    ScrollView {
                        VStack(alignment: .leading, spacing: 18) {
                            datePickerBlock
                            previewBlock
                        }
                        .padding(.horizontal, 16)
                        .padding(.top, 4)
                        .padding(.bottom, 16)
                    }
                    copyButton
                        .padding(.horizontal, 16)
                        .padding(.bottom, 16)
                }
            }
            .navigationBarHidden(true)
            .safeAreaInset(edge: .top, spacing: 0) {
                sheetHeader
            }
            .onAppear {
                selectAllPreview()
            }
            .onChange(of: Calendar.current.startOfDay(for: sourceDate)) { _, _ in
                selectAllPreview()
            }
        }
        .navigationViewStyle(.stack)
        .presentationBackground(TevlePalette.canvas)
        .environment(\.colorScheme, .light)
    }

    private var sheetHeader: some View {
        VStack(spacing: 6) {
            ZStack {
                HStack {
                    Button {
                        dismiss()
                    } label: {
                        Text("Cancel")
                            .font(.system(size: 15, weight: .semibold, design: .rounded))
                            .foregroundColor(TevlePalette.sage)
                            .padding(.horizontal, 16)
                            .padding(.vertical, 8)
                            .background(Capsule(style: .continuous).fill(Color.white))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Cancel")

                    Spacer()
                }

                Text(sheetTitle)
                    .font(.system(size: 20, weight: .bold, design: .rounded))
                    .foregroundColor(TevlePalette.sage)
                    .accessibilityAddTraits(.isHeader)
                    .allowsHitTesting(false)
            }

            Text(sheetSubtitle)
                .font(.system(size: 14, weight: .medium, design: .rounded))
                .foregroundColor(TevlePalette.secondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity)
        }
        .padding(.horizontal, 16)
        .padding(.top, 10)
        .padding(.bottom, 8)
        .background(TevlePalette.canvas)
    }

    private var datePickerBlock: some View {
        VStack(alignment: .leading, spacing: 10) {
            AddFoodFormSectionHeader(icon: "calendar", title: "Date")
            AddFoodFormCard {
                DatePicker(
                    "Previous date",
                    selection: $sourceDate,
                    in: dateRange,
                    displayedComponents: .date
                )
                .datePickerStyle(.graphical)
                .labelsHidden()
                .tint(TevlePalette.sage)
                .padding(.horizontal, 4)
                .padding(.bottom, 4)
                .accessibilityLabel("Previous date")
            }
        }
    }

    private var previewBlock: some View {
        VStack(alignment: .leading, spacing: 10) {
            AddFoodFormSectionHeader(
                icon: "fork.knife",
                title: targetMeal?.sectionTitle ?? "Meals",
                suffix: preview.isEmpty ? nil : "(\(preview.count))"
            )
            AddFoodFormCard {
                if preview.isEmpty {
                    emptyState
                } else if targetMeal == nil {
                    groupedPreview
                } else {
                    entryRows(preview)
                }
            }
        }
    }

    private var emptyState: some View {
        VStack(spacing: 8) {
            Image(systemName: "fork.knife")
                .font(.system(size: 28, weight: .regular))
                .foregroundColor(TevlePalette.secondary.opacity(0.7))
            Text("Nothing logged on this date")
                .font(.system(size: 16, weight: .semibold, design: .rounded))
                .foregroundColor(TevlePalette.ink)
            Text("Pick another day to copy from.")
                .font(.system(size: 13, weight: .medium, design: .rounded))
                .foregroundColor(TevlePalette.secondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 16)
        .padding(.vertical, 28)
        .accessibilityElement(children: .combine)
    }

    private var groupedPreview: some View {
        VStack(spacing: 0) {
            ForEach(MealType.allCases) { meal in
                let items = preview.filter { $0.resolvedMealType == meal.rawValue }
                if !items.isEmpty {
                    VStack(alignment: .leading, spacing: 0) {
                        Text(meal.sectionTitle)
                            .font(.system(size: 13, weight: .semibold, design: .rounded))
                            .foregroundColor(TevlePalette.secondary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, 16)
                            .padding(.top, 12)
                            .padding(.bottom, 4)
                        entryRows(items)
                    }
                }
            }
        }
    }

    private func entryRows(_ items: [FoodEntry]) -> some View {
        ForEach(Array(items.enumerated()), id: \.element.id) { index, entry in
            VStack(spacing: 0) {
                if index > 0 {
                    AddFoodHairline()
                }
                previewRow(entry)
            }
        }
    }

    private func previewRow(_ entry: FoodEntry) -> some View {
        let isOn = selectedIDs.contains(entry.id)
        return Button {
            if isOn {
                selectedIDs.remove(entry.id)
            } else {
                selectedIDs.insert(entry.id)
            }
        } label: {
            HStack(spacing: 12) {
                Image(systemName: isOn ? "checkmark.circle.fill" : "circle")
                    .font(.title3)
                    .foregroundColor(isOn ? TevlePalette.sage : TevlePalette.secondary.opacity(0.55))
                Text(entry.name)
                    .font(.system(size: 16, weight: .semibold, design: .rounded))
                    .foregroundColor(TevlePalette.ink)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                Spacer(minLength: 8)
                Text("\(Int(entry.calories)) cal")
                    .font(.system(size: 14, weight: .medium, design: .rounded))
                    .foregroundColor(TevlePalette.secondary)
                    .fixedSize()
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(entry.name)
        .accessibilityValue("\(Int(entry.calories)) calories")
        .accessibilityAddTraits(isOn ? [.isSelected] : [])
    }

    private var copyButton: some View {
        let count = selectedCount
        return Button {
            let countCopied = foodDataManager.copySelectedEntries(
                ids: selectedIDs,
                from: sourceDate,
                onto: viewedDay,
                meal: targetMeal
            )
            AnalyticsService.track("FoodDiary.copyFromLog")
            onDone(countCopied)
            dismiss()
        } label: {
            Text(count == 0 ? "Copy items" : "Copy \(count) item\(count == 1 ? "" : "s")")
                .tevlePrimaryButton()
                .opacity(count == 0 ? 0.45 : 1)
        }
        .buttonStyle(.plain)
        .disabled(count == 0)
        .accessibilityLabel(count == 0 ? "Copy items" : "Copy \(count) items")
    }

    private func selectAllPreview() {
        selectedIDs = Set(preview.map(\.id))
    }
}
