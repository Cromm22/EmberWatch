import SwiftUI
import SwiftData
import UIKit

struct FoodDiaryView: View {
    @EnvironmentObject var foodDataManager: FoodDataManager
    @EnvironmentObject var healthKitManager: HealthKitManager
    @EnvironmentObject var calorieGoalManager: CalorieGoalManager
    @EnvironmentObject var emberTalkManager: EmberTalkManager
    @State private var showingAddFood = false
    @State private var showingFoodScan = false
    @State private var showingLabelScan = false
    @State private var showingBarcodeScanner = false
    @State private var scannedProduct: FoodProduct?
    @State private var showingFoodSearch = false
    @State private var entryToEdit: FoodEntry?
    @State private var copyToastMessage: String?
    @State private var showingScanSetupAlert = false
    @EnvironmentObject var friendsManager: FriendsManager
    @State private var mealToShare: MealType?
    @State private var copyFromTarget: MealType?
    @State private var openSharedMeal: IncomingSharedMeal?
    @ObservedObject private var favorites = FavoritesStore.shared
    
    var remainingCalories: Double {
        calorieGoalManager.calculateRemainingCalories(
            burned: healthKitManager.totalCaloriesBurned,
            consumed: foodDataManager.totalCaloriesConsumed
        )
    }
    
    var body: some View {
        NavigationView {
            ZStack {
                EmberColors.dusk
                    .ignoresSafeArea()
                
                List {
                    Section {
                        remainingCaloriesCard
                    }
                    .listRowInsets(EdgeInsets(top: 8, leading: 16, bottom: 8, trailing: 16))
                    .listRowSeparator(.hidden)
                    .listRowBackground(Color.clear)
                    
                    if !friendsManager.incomingMeals.isEmpty {
                        Section {
                            ForEach(friendsManager.incomingMeals) { shared in
                                Button { openSharedMeal = shared; AnalyticsService.track("FoodDiary.openSharedMeal", opensScreen: true) } label: { SharedMealBannerRow(meal: shared) }
                                    .buttonStyle(.plain)
                            }
                        } header: {
                            Text("Shared with you")
                                .font(.subheadline)
                                .fontWeight(.semibold)
                                .foregroundColor(EmberColors.cream.opacity(0.85))
                                .textCase(nil)
                        }
                        .listRowInsets(EdgeInsets(top: 4, leading: 16, bottom: 4, trailing: 16))
                        .listRowSeparator(.hidden)
                        .listRowBackground(Color.clear)
                    }

                    Section {
                        addFoodPanel
                    }
                    .listRowInsets(EdgeInsets(top: 6, leading: 16, bottom: 6, trailing: 16))
                    .listRowSeparator(.hidden)
                    .listRowBackground(Color.clear)
                    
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
                            Text("Recents")
                                .font(.subheadline)
                                .fontWeight(.semibold)
                                .foregroundColor(EmberColors.cream.opacity(0.85))
                                .textCase(nil)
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
                            Text("Favorites")
                                .font(.subheadline)
                                .fontWeight(.semibold)
                                .foregroundColor(EmberColors.cream.opacity(0.85))
                                .textCase(nil)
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
            }
            .navigationTitle("Food")
            .sheet(item: $copyFromTarget) { target in
                CopyFromSheet(targetMeal: target) { count in
                    showCopyToast(count == 0 ? "Nothing to copy" : "Copied \(count) item\(count == 1 ? "" : "s")")
                }
                .environmentObject(foodDataManager)
                .presentationDetents([.height(400)])
            }
            .sheet(item: $mealToShare, onDismiss: { MealType.allCases.forEach { AnalyticsService.endScreen("FoodDiary.shareMeal.\($0.rawValue)") } }) { meal in
                ShareMealSheet(meal: meal, items: foodDataManager.entries(forMealType: meal))
                    .environmentObject(friendsManager)
            }
            .sheet(item: $openSharedMeal, onDismiss: { AnalyticsService.endScreen("FoodDiary.openSharedMeal") }) { shared in
                SharedMealDetailSheet(meal: shared) { count in
                    showCopyToast("Added \(count) item\(count == 1 ? "" : "s")")
                }
                .environmentObject(friendsManager)
                .environmentObject(foodDataManager)
            }
            .task { await friendsManager.fetchIncomingMeals() }
            .refreshable { await friendsManager.fetchIncomingMeals() }
            .navigationBarTitleDisplayMode(.inline)
            .toolbarColorScheme(.light, for: .navigationBar)
            .toolbarBackground(EmberColors.dusk, for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button(action: { showingAddFood = true; AnalyticsService.track("FoodDiary.addFood", opensScreen: true) }) {
                        Image(systemName: "plus.circle.fill")
                            .font(.title2)
                            .foregroundColor(EmberColors.ember)
                    }
                    .accessibilityLabel("Add food")
                }
            }
            .sheet(isPresented: $showingAddFood, onDismiss: { AnalyticsService.endScreen("FoodDiary.addFood") }) {
                AddFoodView(isPresented: $showingAddFood)
                    .environmentObject(foodDataManager)
                    .environmentObject(emberTalkManager)
            }
            .sheet(isPresented: $showingFoodScan, onDismiss: { AnalyticsService.endScreen("FoodDiary.foodScan") }) {
                FoodScanSheet(isPresented: $showingFoodScan)
                    .environmentObject(foodDataManager)
                    .environmentObject(emberTalkManager)
            }
            .sheet(isPresented: $showingLabelScan, onDismiss: { AnalyticsService.endScreen("FoodDiary.labelScan") }) {
                ScanLabelSheet(isPresented: $showingLabelScan)
                    .environmentObject(foodDataManager)
                    .environmentObject(emberTalkManager)
            }
            .alert("AI scan isn't set up yet", isPresented: $showingScanSetupAlert) {
                Button("Enter manually") {
                    showingAddFood = true; AnalyticsService.track("FoodDiary.addFood", opensScreen: true)
                }
                Button("OK", role: .cancel) {}
            } message: {
                Text("Add an OpenAI API key on this device to estimate nutrition from photos, or enter the meal by hand.")
            }
            .sheet(isPresented: $showingBarcodeScanner, onDismiss: { AnalyticsService.endScreen("FoodDiary.barcodeScanner") }) {
                BarcodeScannerView(
                    isPresented: $showingBarcodeScanner,
                    scannedProduct: $scannedProduct
                )
            }
            .sheet(isPresented: $showingFoodSearch, onDismiss: { AnalyticsService.endScreen("FoodDiary.foodSearch") }) {
                FoodSearchView(isPresented: $showingFoodSearch)
                    .environmentObject(foodDataManager)
                    .environmentObject(emberTalkManager)
            }
            .sheet(item: $scannedProduct) { product in
                FoodServingSheet(
                    isPresented: Binding(
                        get: { scannedProduct != nil },
                        set: { if !$0 { scannedProduct = nil } }
                    ),
                    product: product,
                    onConfirm: { entry in
                        foodDataManager.addFoodEntry(entry)
                        emberTalkManager.showFoodPhrase()
                        scannedProduct = nil
                    }
                )
            }
            .sheet(isPresented: Binding(
                get: { entryToEdit != nil },
                set: { if !$0 { entryToEdit = nil } }
            )) {
                if let entry = entryToEdit {
                    EditServingsView(entry: entry, isPresentedEntry: $entryToEdit)
                        .environmentObject(foodDataManager)
                }
            }
            .overlay(alignment: .bottom) {
                if let copyToastMessage {
                    Text(copyToastMessage)
                        .font(.subheadline)
                        .fontWeight(.medium)
                        .foregroundColor(EmberColors.cream)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 10)
                        .background(
                            Capsule()
                                .fill(EmberColors.dusk2.opacity(0.95))
                                .overlay(
                                    Capsule()
                                        .strokeBorder(EmberColors.ember.opacity(0.45), lineWidth: 1)
                                )
                        )
                        .padding(.bottom, 24)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                        .allowsHitTesting(false)
                }
            }
        }
    }
    
    private var remainingCaloriesCard: some View {
        HStack(alignment: .center, spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Calories")
                    .font(.headline)
                    .foregroundColor(EmberColors.cream)
                
                Text(remainingCalories >= 0 ? "remaining" : "over")
                    .font(.subheadline)
                    .foregroundColor(EmberColors.cream.opacity(0.7))
                    .accessibilityHidden(true)
            }
            
            Spacer(minLength: 8)
            
            Text("\(Int(remainingCalories))")
                .font(.system(size: 48, weight: .bold, design: .rounded))
                .foregroundColor(remainingCalories >= 0 ? EmberColors.ember : Color.orange)
                .accessibilityLabel("\(Int(remainingCalories)) calories \(remainingCalories >= 0 ? "remaining" : "over")")
            
            Image(systemName: remainingCalories >= 0 ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                .font(.title2)
                .foregroundColor(remainingCalories >= 0 ? Color.green : Color.orange)
                .accessibilityHidden(true)
        }
        .padding()
        .background(
            RoundedRectangle(cornerRadius: 16)
                .fill(EmberColors.lightPlum)
        )
    }
    
    /// Add Food entry panel, matched to docs/mocks/add-food-v1.png.
    private var addFoodPanel: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Add Food")
                .font(.system(size: 28, weight: .bold))
                .foregroundColor(AddFoodPalette.heading)
                .accessibilityAddTraits(.isHeader)
            searchFoodButton
            HStack(spacing: 12) {
                scanBarcodeButton
                scanFoodButton
                scanLabelButton
            }
        }
        .buttonStyle(.plain)
    }

    private var scanFoodButton: some View {
        Button(action: presentFoodScan) {
            AddFoodTile(icon: "camera.fill", title: "Scan Food")
        }
        .buttonStyle(.plain)
        .accessibilityHint("Take a photo of a meal to estimate nutrition")
    }

    private var scanLabelButton: some View {
        Button(action: { showingLabelScan = true; AnalyticsService.track("FoodDiary.labelScan", opensScreen: true) }) {
            AddFoodTile(icon: "list.bullet.rectangle.portrait", title: "Scan Label")
        }
        .buttonStyle(.plain)
        .accessibilityHint("Photograph a Nutrition or Supplement Facts label to save it as a custom food")
    }

    private func presentFoodScan() {
        if FoodScanService.isConfigured {
            showingFoodScan = true; AnalyticsService.track("FoodDiary.foodScan", opensScreen: true)
        } else {
            showingScanSetupAlert = true; AnalyticsService.track("FoodDiary.scanSetupAlert", opensScreen: false)
        }
    }
    
    private var scanBarcodeButton: some View {
        Button(action: { showingBarcodeScanner = true; AnalyticsService.track("FoodDiary.barcodeScanner", opensScreen: true) }) {
            AddFoodTile(icon: "barcode.viewfinder", title: "Scan Barcode")
        }
        .buttonStyle(.plain)
    }

    private var searchFoodButton: some View {
        Button(action: { showingFoodSearch = true; AnalyticsService.track("FoodDiary.foodSearch", opensScreen: true) }) {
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
                    .foregroundColor(EmberColors.cream.opacity(0.4))
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .listRowInsets(EdgeInsets(top: 2, leading: 16, bottom: 2, trailing: 16))
                    .listRowSeparator(.hidden)
                    .listRowBackground(Color.clear)
            } else {
                ForEach(items, id: \.id) { entry in
                    FoodEntryRow(entry: entry) {
                        entryToEdit = entry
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
                    .foregroundColor(EmberColors.ember)
                Text(meal.sectionTitle)
                    .font(.headline)
                    .fontWeight(.semibold)
                    .foregroundColor(EmberColors.cream)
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
                        .foregroundColor(EmberColors.cream.opacity(0.55))
                }
                if meal != .snack {
                    Button {
                        copyMealFromYesterday(meal)
                    } label: {
                        // Full label on wide screens; shorter or icon-only when tight.
                        ViewThatFits(in: .horizontal) {
                            HStack(spacing: 4) {
                                Image(systemName: "doc.on.doc")
                                    .font(.caption2)
                                Text("Copy Yesterday")
                                    .font(.caption2)
                                    .fontWeight(.medium)
                                    .lineLimit(1)
                                    .fixedSize()
                            }
                            HStack(spacing: 4) {
                                Image(systemName: "doc.on.doc")
                                    .font(.caption2)
                                Text("Copy")
                                    .font(.caption2)
                                    .fontWeight(.medium)
                                    .lineLimit(1)
                                    .fixedSize()
                            }
                            Image(systemName: "doc.on.doc")
                                .font(.caption2)
                        }
                        .foregroundColor(EmberColors.ember)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(
                            Capsule()
                                .fill(EmberColors.dusk)
                        )
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Copy yesterday's \(meal.rawValue)")
                }
                Button {
                    copyFromTarget = meal
                    AnalyticsService.track("FoodDiary.copyFrom.\(meal.rawValue)", opensScreen: true)
                } label: {
                    Image(systemName: "calendar.badge.clock")
                        .font(.caption2)
                        .foregroundColor(EmberColors.ember)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(Capsule().fill(EmberColors.dusk))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Copy \(meal.rawValue) from another day")
                do {
                    Button {
                        if items.isEmpty {
                            showCopyToast("Add food to this meal to share it")
                        } else {
                            mealToShare = meal
                            AnalyticsService.track("FoodDiary.shareMeal.\(meal.rawValue)", opensScreen: true)
                        }
                    } label: {
                        Image(systemName: "square.and.arrow.up")
                            .font(.caption2)
                            .foregroundColor(EmberColors.ember)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(Capsule().fill(EmberColors.dusk))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Share \(meal.rawValue)")
                }
            }
        }
    }
    
    private func copyMealFromYesterday(_ meal: MealType) {
        let count = foodDataManager.copyYesterdayMeal(toToday: meal)
        let message = count == 0 ? "Nothing to copy" : "Copied \(count) item\(count == 1 ? "" : "s")"
        showCopyToast(message)
    }

    private func showCopyToast(_ message: String) {
        withAnimation(.easeInOut(duration: 0.2)) {
            copyToastMessage = message
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.6) {
            withAnimation(.easeInOut(duration: 0.25)) {
                if copyToastMessage == message {
                    copyToastMessage = nil
                }
            }
        }
    }
}

struct FoodEntryRow: View {
    let entry: FoodEntry
    var onTap: (() -> Void)? = nil
    @EnvironmentObject var foodDataManager: FoodDataManager
    
    var body: some View {
        Button(action: { onTap?() }) {
            HStack(spacing: 16) {
                Image(systemName: mealTypeIcon)
                    .font(.title2)
                    .foregroundColor(EmberColors.ember)
                    .frame(width: 44, height: 44)
                    .background(
                        Circle()
                            .fill(EmberColors.dusk)
                    )
                
                VStack(alignment: .leading, spacing: 4) {
                    Text(entry.name)
                        .font(.headline)
                        .foregroundColor(EmberColors.cream)
                        .multilineTextAlignment(.leading)
                    
                    HStack(spacing: 12) {
                        Label("\(Int(entry.calories)) cal", systemImage: "flame.fill")
                        Text(entry.amountDisplayLabel)
                            .font(.caption)
                            .foregroundColor(EmberColors.ember)
                    }
                    .font(.subheadline)
                    .foregroundColor(EmberColors.cream.opacity(0.7))
                }
                
                Spacer(minLength: 8)
                
                VStack(alignment: .trailing, spacing: 4) {
                    Text(entry.timestamp, style: .time)
                        .font(.caption)
                        .foregroundColor(EmberColors.cream.opacity(0.6))
                    
                    Image(systemName: "chevron.right")
                        .font(.caption2)
                        .foregroundColor(EmberColors.cream.opacity(0.35))
                }
            }
            .padding()
            .background(
                RoundedRectangle(cornerRadius: 16)
                    .fill(EmberColors.lightPlum)
            )
        }
        .buttonStyle(.plain)
        .accessibilityHint("Tap to edit amount. Swipe left to delete.")
    }
    
    private var mealTypeIcon: String {
        MealType(rawValue: entry.resolvedMealType)?.icon ?? "fork.knife"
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
                Image(systemName: "clock.arrow.circlepath")
                    .font(.caption)
                    .foregroundColor(EmberColors.ember)
                    .frame(width: 24, height: 24)
                    .background(
                        Circle()
                            .fill(EmberColors.dusk)
                    )
                
                Text(entry.name)
                    .font(.subheadline)
                    .fontWeight(.medium)
                    .foregroundColor(EmberColors.cream)
                    .lineLimit(1)
                
                Spacer(minLength: 4)
                
                HStack(spacing: 6) {
                    Text("\(Int(entry.calories)) cal")
                        .font(.caption)
                        .foregroundColor(EmberColors.cream.opacity(0.7))
                    if !entry.amountDisplayLabel.isEmpty {
                        Text(entry.amountDisplayLabel)
                            .font(.caption2)
                            .foregroundColor(EmberColors.ember.opacity(0.85))
                    }
                    Image(systemName: "plus.circle.fill")
                        .font(.body)
                        .foregroundColor(EmberColors.ember)
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(
                RoundedRectangle(cornerRadius: 10)
                    .fill(EmberColors.lightPlum)
            )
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
        VStack(alignment: .leading, spacing: 6) {
            fieldRow
            if isFieldListening {
                Text(listeningCaption)
                    .font(.caption)
                    .foregroundColor(EmberColors.cream.opacity(0.6))
            }
        }
    }
    
    private var fieldRow: some View {
        HStack(spacing: 8) {
            TextField(placeholder, text: $text)
                .keyboardType(keyboard)
                .foregroundColor(EmberColors.cream)
            SpeechMicButton(
                recognizer: recognizer,
                accessibilityName: accessibilityName,
                listeningOverride: isFieldListening,
                onPress: onMicPress
            )
        }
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
    @State private var didApplyInitialMeal = false
    @State private var showingFoodScan = false
    @State private var showingScanSetupAlert = false
    
    var body: some View {
        NavigationView {
            ZStack {
                EmberColors.dusk
                    .ignoresSafeArea()
                
                Form {
                    if showsScanButton {
                        scanFoodSection
                    }
                    foodDetailsSection
                    caloriesSection
                    macrosSection
                    servingSection
                }
                .scrollContentBackground(.hidden)
            }
            .navigationTitle("Add Food")
            .navigationBarTitleDisplayMode(.inline)
            .toolbarColorScheme(.light, for: .navigationBar)
            .toolbarBackground(EmberColors.dusk, for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("Cancel") {
                        speechRecognizer.stopListening()
                        isPresented = false
                    }
                    .foregroundColor(EmberColors.cream)
                }
                
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Add") {
                        addFood()
                    }
                    .foregroundColor(EmberColors.ember)
                    .disabled(!isValid)
                }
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
    }
    
    private var scanFoodSection: some View {
        Section {
            Button(action: presentFoodScan) {
                HStack {
                    Image(systemName: "camera.fill")
                        .font(.title3)
                    Text("Scan Food")
                        .font(.headline)
                    Spacer()
                    Image(systemName: "chevron.right")
                        .font(.caption)
                        .foregroundColor(EmberColors.cream.opacity(0.35))
                }
                .foregroundColor(EmberColors.cream)
            }
            .accessibilityHint("Take a photo of a meal to estimate nutrition")
        }
        .listRowBackground(EmberColors.ember)
    }
    
    private func presentFoodScan() {
        speechRecognizer.stopListening()
        if FoodScanService.isConfigured {
            showingFoodScan = true; AnalyticsService.track("FoodDiary.foodScan", opensScreen: true)
        } else {
            showingScanSetupAlert = true; AnalyticsService.track("FoodDiary.scanSetupAlert", opensScreen: false)
        }
    }
    
    private var foodDetailsSection: some View {
        Section {
            nameVoiceRow
            
            Picker("Meal Type", selection: $selectedMealType) {
                ForEach(MealType.allCases, id: \.self) { type in
                    Text(type.rawValue).tag(type)
                }
            }
            .foregroundColor(EmberColors.cream)
        } header: {
            Text("Food Details")
        }
        .listRowBackground(EmberColors.lightPlum)
    }
    
    private var caloriesSection: some View {
        Section {
            caloriesVoiceRow
        } header: {
            Text("Calories (required)")
        }
        .listRowBackground(EmberColors.lightPlum)
    }
    
    private var macrosSection: some View {
        Section {
            proteinVoiceRow
            carbsVoiceRow
            fatVoiceRow
            sodiumVoiceRow
        } header: {
            Text("Macros (optional)")
        }
        .listRowBackground(EmberColors.lightPlum)
    }
    
    private var servingSection: some View {
        Section {
            servingVoiceRow
        } header: {
            Text("Serving (optional)")
        }
        .listRowBackground(EmberColors.lightPlum)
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
        
        guard let value = SpokenNumberParser.parse(trimmed) else { return }
        let formatted = SpokenNumberParser.format(value)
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
            loggedQuantity = 1.0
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

/// Colors sampled from docs/mocks/add-food-v1.png.
enum AddFoodPalette {
    static let orange = Color(hex: "#FF6F2C")
    static let tileFill = Color(hex: "#F4F4F6")
    static let tileBorder = Color(hex: "#E9E9EC")
    static let label = Color(hex: "#1C1C1E")
    static let heading = Color(hex: "#111111")
}

/// Light-gray square tile: orange icon centered above a dark label.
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
        .background(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(AddFoodPalette.tileFill)
                .overlay(
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .strokeBorder(AddFoodPalette.tileBorder, lineWidth: 1)
                )
        )
        .contentShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
    }
}

/// MyFitnessPal-style "Copy from": pick a source meal and any of the past 30 days.
struct CopyFromSheet: View {
    let targetMeal: MealType
    var onDone: (Int) -> Void
    @EnvironmentObject var foodDataManager: FoodDataManager
    @Environment(\.dismiss) private var dismiss
    @State private var sourceMeal: MealType
    @State private var daysAgo: Int = 1

    init(targetMeal: MealType, onDone: @escaping (Int) -> Void) {
        self.targetMeal = targetMeal
        self.onDone = onDone
        _sourceMeal = State(initialValue: targetMeal)
    }

    private var preview: [FoodEntry] {
        foodDataManager.entries(forMealType: sourceMeal, daysAgo: daysAgo)
    }

    private func label(for daysAgo: Int) -> String {
        let date = Calendar.current.date(byAdding: .day, value: -daysAgo, to: Date()) ?? Date()
        return date.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day())
    }

    var body: some View {
        let items = preview
        VStack(spacing: 12) {
            ZStack {
                Text("Copy from")
                    .font(.headline)
                    .foregroundColor(.black)
                HStack {
                    Spacer()
                    Button { dismiss() } label: {
                        Image(systemName: "xmark")
                            .font(.headline)
                            .foregroundColor(.black)
                    }
                    .accessibilityLabel("Close")
                }
            }
            .padding(.top, 16)

            HStack(spacing: 0) {
                Picker("Meal", selection: $sourceMeal) {
                    ForEach(MealType.allCases) { Text($0.sectionTitle).tag($0) }
                }
                .pickerStyle(.wheel)
                .frame(maxWidth: .infinity)
                Picker("Day", selection: $daysAgo) {
                    ForEach(1...30, id: \.self) { Text(label(for: $0)).tag($0) }
                }
                .pickerStyle(.wheel)
                .frame(maxWidth: .infinity)
            }
            .frame(height: 170)

            Group {
                if items.isEmpty {
                    Text("Nothing logged")
                        .foregroundColor(.gray)
                } else {
                    Text("\(items.count) item\(items.count == 1 ? "" : "s") · \(Int(items.reduce(0) { $0 + $1.calories })) cal → \(targetMeal.sectionTitle) today")
                        .foregroundColor(Color.black.opacity(0.7))
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }
            }
            .font(.subheadline)

            Button {
                let count = foodDataManager.copyMeal(sourceMeal: sourceMeal, daysAgo: daysAgo, toToday: targetMeal)
                AnalyticsService.track("FoodDiary.copyFromLog")
                onDone(count)
                dismiss()
            } label: {
                Text("Log")
                    .font(.headline)
                    .foregroundColor(.white)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 14)
                    .background(Capsule().fill(items.isEmpty ? Color.blue.opacity(0.35) : Color.blue))
            }
            .disabled(items.isEmpty)
            .padding(.bottom, 12)
        }
        .padding(.horizontal, 20)
        .background(Color.white.ignoresSafeArea())
    }
}
