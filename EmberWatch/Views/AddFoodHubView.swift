import SwiftUI

/// Food tab, matched to the Add Food mock. Tiles only open existing flows.
struct AddFoodHubView: View {
    @EnvironmentObject var foodDataManager: FoodDataManager
    @EnvironmentObject var healthKitManager: HealthKitManager
    @EnvironmentObject var calorieGoalManager: CalorieGoalManager
    @EnvironmentObject var emberTalkManager: EmberTalkManager
    @EnvironmentObject var friendsManager: FriendsManager
    @EnvironmentObject var router: TevleRouter
    @ObservedObject private var favorites = FavoritesStore.shared

    @State private var showingAddFood = false
    @State private var showingFoodScan = false
    @State private var showingBarcodeScanner = false
    @State private var showingFoodSearch = false
    @State private var showingScanSetupAlert = false
    @State private var scannedProduct: FoodProduct?
    @State private var showingDiary = false
    @StateObject private var speechRecognizer = SpeechRecognizer()

    var body: some View {
        NavigationView {
            ZStack {
                TevleScreenBackground()
                ScrollView {
                    VStack(alignment: .leading, spacing: 18) {
                        header
                        searchField
                        tileGrid
                        emberRemembersCard
                        recentlyLogged
                        diaryLink
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 8)
                }
                .tevleTabBarContentInset()
            }
            .navigationBarHidden(true)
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
            .sheet(isPresented: $showingDiary) {
                FoodDiaryView()
                    .environmentObject(foodDataManager)
                    .environmentObject(healthKitManager)
                    .environmentObject(calorieGoalManager)
                    .environmentObject(emberTalkManager)
                    .environmentObject(friendsManager)
            }
            .alert("AI scan isn't set up yet", isPresented: $showingScanSetupAlert) {
                Button("Enter manually") {
                    showingAddFood = true
                    AnalyticsService.track("FoodDiary.addFood", opensScreen: true)
                }
                Button("OK", role: .cancel) {}
            } message: {
                Text("Add an OpenAI API key on this device to estimate nutrition from photos, or enter the meal by hand.")
            }
            .speechPermissionAlert(speechRecognizer)
            .onChange(of: speechRecognizer.completedTranscript) { _, spoken in
                let trimmed = spoken.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !trimmed.isEmpty else { return }
                showingAddFood = true
                AnalyticsService.track("FoodDiary.addFood", opensScreen: true)
            }
            .onAppear {
                foodDataManager.fetchTodayEntries()
                foodDataManager.fetchRecentEntries()
            }
        }
        .navigationViewStyle(.stack)
    }

    private var header: some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Add Food")
                    .font(.system(size: 30, weight: .bold, design: .rounded))
                    .foregroundColor(TevlePalette.ink)
                Text("What's on your plate today?")
                    .font(.system(size: 15, weight: .medium, design: .rounded))
                    .foregroundColor(TevlePalette.secondary)
            }
            Spacer()
            Button {
                router.showNutrition = true
                AnalyticsService.track("FoodHub.nutrition", opensScreen: true)
            } label: {
                Text("Nutrition")
                    .font(.system(size: 13, weight: .semibold, design: .rounded))
                    .foregroundColor(TevlePalette.sage)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 7)
                    .background(Capsule().fill(TevlePalette.sageSoft.opacity(0.7)))
            }
            .accessibilityLabel("Open nutrition")
        }
    }

    private var searchField: some View {
        HStack(spacing: 10) {
            Button {
                showingFoodSearch = true
                AnalyticsService.track("FoodDiary.foodSearch", opensScreen: true)
            } label: {
                HStack(spacing: 10) {
                    Image(systemName: "magnifyingglass")
                        .foregroundColor(TevlePalette.secondary)
                    Text("Search or describe your meal")
                        .font(.system(size: 15, weight: .medium, design: .rounded))
                        .foregroundColor(TevlePalette.secondary)
                    Spacer()
                }
            }
            .buttonStyle(.plain)
            Button {
                speechRecognizer.toggleListening()
            } label: {
                Image(systemName: speechRecognizer.isListening ? "mic.fill" : "mic")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundColor(speechRecognizer.isListening ? TevlePalette.sage : TevlePalette.secondary)
            }
            .accessibilityLabel("Dictate meal")
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 13)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(Color.white)
                .overlay(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .strokeBorder(TevlePalette.cardBorder, lineWidth: 1)
                )
        )
    }

    private var tileGrid: some View {
        LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
            AddFoodHubTile(icon: "camera.fill", title: "Take a photo", subtitle: "Scan your meal") {
                presentFoodScan()
            }
            AddFoodHubTile(icon: "barcode.viewfinder", title: "Scan barcode", subtitle: "Packaged food") {
                showingBarcodeScanner = true
                AnalyticsService.track("FoodDiary.barcodeScanner", opensScreen: true)
            }
            AddFoodHubTile(icon: "text.bubble.fill", title: "Describe meal", subtitle: "Type or speak") {
                showingAddFood = true
                AnalyticsService.track("FoodDiary.addFood", opensScreen: true)
            }
            AddFoodHubTile(icon: "plus.circle.fill", title: "Quick add", subtitle: "Enter nutrition") {
                showingAddFood = true
                AnalyticsService.track("FoodDiary.addFood", opensScreen: true)
            }
        }
    }

    private var emberRemembersCard: some View {
        Group {
            if let suggestion = rememberedMeal {
                HStack(alignment: .center, spacing: 12) {
                    EmberFlameAvatar(level: 3, size: 44)
                        .frame(width: 48, height: 52)
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Ember remembers")
                            .font(.system(size: 13, weight: .semibold, design: .rounded))
                            .foregroundColor(TevlePalette.peach)
                        Text(rememberedPrompt)
                            .font(.system(size: 14, weight: .medium, design: .rounded))
                            .foregroundColor(TevlePalette.secondary)
                        Text(suggestion.name)
                            .font(.system(size: 16, weight: .semibold, design: .rounded))
                            .foregroundColor(TevlePalette.ink)
                        Text("~\(Int(suggestion.calories)) kcal")
                            .font(.system(size: 13, weight: .medium, design: .rounded))
                            .foregroundColor(TevlePalette.secondary)
                    }
                    Spacer(minLength: 0)
                    Button {
                        relog(suggestion)
                    } label: {
                        Image(systemName: "plus")
                            .font(.system(size: 16, weight: .bold))
                            .foregroundColor(TevlePalette.sage)
                            .frame(width: 32, height: 32)
                            .background(Circle().strokeBorder(TevlePalette.sage, lineWidth: 1.5))
                    }
                    .accessibilityLabel("Add \(suggestion.name)")
                }
                .padding(14)
                .background(
                    RoundedRectangle(cornerRadius: 20, style: .continuous)
                        .fill(Color(hex: "#F8EEE2"))
                )
            }
        }
    }

    private var recentlyLogged: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Recently logged")
                .font(.system(size: 18, weight: .bold, design: .rounded))
                .foregroundColor(TevlePalette.ink)
            if foodDataManager.recentFoodEntries.isEmpty {
                Text("Nothing here yet. Log a meal and Ember will keep it handy.")
                    .font(.subheadline)
                    .foregroundColor(TevlePalette.secondary)
            } else {
                ForEach(foodDataManager.recentFoodEntries.prefix(8), id: \.id) { entry in
                    HStack(spacing: 12) {
                        foodGlyph(for: entry.name)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(entry.name)
                                .font(.system(size: 16, weight: .semibold, design: .rounded))
                                .foregroundColor(TevlePalette.ink)
                                .lineLimit(1)
                            Text("\(Int(entry.calories)) kcal")
                                .font(.system(size: 13, weight: .medium, design: .rounded))
                                .foregroundColor(TevlePalette.secondary)
                        }
                        Spacer()
                        Button {
                            relog(entry)
                        } label: {
                            Image(systemName: "plus")
                                .font(.system(size: 15, weight: .bold))
                                .foregroundColor(TevlePalette.sage)
                                .frame(width: 30, height: 30)
                                .background(Circle().strokeBorder(TevlePalette.sage, lineWidth: 1.5))
                        }
                        .accessibilityLabel("Add \(entry.name)")
                    }
                    .padding(.vertical, 6)
                }
            }
        }
        .padding(16)
        .background(TevleCardBackground())
    }

    private var diaryLink: some View {
        Button {
            showingDiary = true
            AnalyticsService.track("FoodHub.diary", opensScreen: true)
        } label: {
            HStack {
                Text("Today's meals")
                    .font(.system(size: 16, weight: .semibold, design: .rounded))
                Spacer()
                Text("\(foodDataManager.todayFoodEntries.count)")
                    .foregroundColor(TevlePalette.secondary)
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundColor(TevlePalette.secondary)
            }
            .foregroundColor(TevlePalette.ink)
            .padding(16)
            .background(TevleCardBackground())
        }
        .buttonStyle(.plain)
    }

    private var rememberedMeal: FoodEntry? {
        foodDataManager.recentFoodEntries.first
    }

    private var rememberedPrompt: String {
        let hour = Calendar.current.component(.hour, from: Date())
        if hour < 11 { return "Having your usual breakfast today?" }
        if hour < 15 { return "Want the same lunch as last time?" }
        return "Repeat something that already worked?"
    }

    private func presentFoodScan() {
        if FoodScanService.isConfigured {
            showingFoodScan = true
            AnalyticsService.track("FoodDiary.foodScan", opensScreen: true)
        } else {
            showingScanSetupAlert = true
            AnalyticsService.track("FoodDiary.scanSetupAlert", opensScreen: false)
        }
    }

    private func relog(_ entry: FoodEntry) {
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
        router.presentCelebration(line: "You logged your meal and kept your momentum going.")
    }

    private func foodGlyph(for name: String) -> some View {
        let lower = name.lowercased()
        let icon: String
        if lower.contains("yogurt") || lower.contains("milk") { icon = "cup.and.saucer.fill" }
        else if lower.contains("salad") || lower.contains("chicken") { icon = "leaf.fill" }
        else if lower.contains("banana") || lower.contains("apple") || lower.contains("berry") { icon = "carrot.fill" }
        else { icon = "fork.knife" }
        return Image(systemName: icon)
            .font(.system(size: 16, weight: .semibold))
            .foregroundColor(TevlePalette.sage)
            .frame(width: 40, height: 40)
            .background(Circle().fill(TevlePalette.sageSoft.opacity(0.7)))
    }
}

private struct AddFoodHubTile: View {
    let icon: String
    let title: String
    let subtitle: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 8) {
                Image(systemName: icon)
                    .font(.system(size: 26, weight: .semibold))
                    .foregroundColor(TevlePalette.sage)
                    .frame(height: 32)
                Text(title)
                    .font(.system(size: 15, weight: .semibold, design: .rounded))
                    .foregroundColor(TevlePalette.ink)
                    .multilineTextAlignment(.center)
                Text(subtitle)
                    .font(.system(size: 12, weight: .medium, design: .rounded))
                    .foregroundColor(TevlePalette.secondary)
                    .multilineTextAlignment(.center)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 18)
            .background(TevleCardBackground(corner: TevleRadius.tile))
        }
        .buttonStyle(.plain)
    }
}
