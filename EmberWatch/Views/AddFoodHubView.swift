import SwiftUI

/// Food tab, matched to the Add Food mock. Tiles only open existing flows.
/// Calories remaining and Search Foods sit above the four tiles; Macros,
/// Recents, Favorites, and meals from Today's meals follow below.
struct AddFoodHubView: View {
    @EnvironmentObject var foodDataManager: FoodDataManager
    @EnvironmentObject var router: TevleRouter
    @StateObject private var presentation = FoodDiaryPresentation()

    var body: some View {
        NavigationView {
            ZStack {
                TevleScreenBackground()
                FoodDiaryMealsBody(
                    showsScanRow: false,
                    showsCaloriesAndSearch: false,
                    presentation: presentation
                ) {
                    Section {
                        header
                    }
                    .listRowInsets(EdgeInsets(top: 8, leading: 16, bottom: 8, trailing: 16))
                    .listRowSeparator(.hidden)
                    .listRowBackground(Color.clear)

                    Section {
                        FoodDiaryCaloriesRemainingCard()
                    }
                    .listRowInsets(EdgeInsets(top: 8, leading: 16, bottom: 8, trailing: 16))
                    .listRowSeparator(.hidden)
                    .listRowBackground(Color.clear)

                    Section {
                        FoodDiarySearchFoodsButton {
                            presentation.presentFoodSearch()
                        }
                    }
                    .listRowInsets(EdgeInsets(top: 6, leading: 16, bottom: 6, trailing: 16))
                    .listRowSeparator(.hidden)
                    .listRowBackground(Color.clear)

                    Section {
                        tileGrid
                    }
                    .listRowInsets(EdgeInsets(top: 0, leading: 16, bottom: 10, trailing: 16))
                    .listRowSeparator(.hidden)
                    .listRowBackground(Color.clear)
                }
            }
            .navigationBarHidden(true)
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

    private var tileGrid: some View {
        LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
            AddFoodHubTile(icon: "camera.fill", title: "Take a photo", subtitle: "Scan your meal") {
                presentation.presentFoodScan()
            }
            AddFoodHubTile(icon: "barcode.viewfinder", title: "Scan barcode", subtitle: "Packaged food") {
                presentation.presentBarcodeScanner()
            }
            AddFoodHubTile(icon: "text.bubble.fill", title: "Describe meal", subtitle: "Type or speak") {
                presentation.presentAddFood()
            }
            AddFoodHubTile(icon: "plus.circle.fill", title: "Quick add", subtitle: "Enter nutrition") {
                presentation.presentAddFood()
            }
        }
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
