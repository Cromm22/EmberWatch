import SwiftUI

/// Center Log sheet from the mock. Tiles route to existing log flows.
struct WeeklyHealthReviewView: View {
    @EnvironmentObject var router: TevleRouter
    var onFood: () -> Void
    var onWater: () -> Void
    var onWorkout: () -> Void
    var onWeight: () -> Void
    var onEmber: () -> Void

    var body: some View {
        NavigationView {
            ZStack {
                TevleScreenBackground()
                ScrollView {
                    VStack(alignment: .leading, spacing: 20) {
                        Text("Weekly Health Review")
                            .font(.system(size: 26, weight: .bold, design: .rounded))
                            .foregroundColor(TevlePalette.ink)
                        Text("What would you like to log?")
                            .font(.system(size: 16, weight: .medium, design: .rounded))
                            .foregroundColor(TevlePalette.secondary)

                        LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
                            logTile(icon: "fork.knife", title: "Food", fill: Color(hex: "#F3E4D4"), action: onFood)
                            logTile(icon: "drop.fill", title: "Water", fill: Color(hex: "#D9E8F2"), action: onWater)
                            logTile(icon: "figure.run", title: "Workout", fill: Color(hex: "#E4F0DC"), action: onWorkout)
                            logTile(icon: "scalemass.fill", title: "Weight", fill: Color(hex: "#EEE4F4"), action: onWeight)
                        }

                        Text("Activity and wellbeing logging aren't in Tevle yet, so those tiles stay off this sheet.")
                            .font(.caption)
                            .foregroundColor(TevlePalette.secondary)

                        Button(action: onEmber) {
                            HStack(spacing: 10) {
                                Image(systemName: "mic.fill")
                                    .foregroundColor(TevlePalette.sage)
                                Text("Or just tell Ember what you did")
                                    .font(.system(size: 15, weight: .semibold, design: .rounded))
                                    .foregroundColor(TevlePalette.ink)
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 16)
                            .background(TevleCardBackground(corner: 18))
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(20)
                }
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { router.showLogSheet = false }
                        .foregroundColor(TevlePalette.sage)
                }
            }
        }
        .navigationViewStyle(.stack)
        .presentationDetents([.medium, .large])
    }

    private func logTile(icon: String, title: String, fill: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 10) {
                Image(systemName: icon)
                    .font(.system(size: 22, weight: .semibold))
                    .foregroundColor(TevlePalette.sage)
                    .frame(width: 44, height: 44)
                    .background(Circle().fill(Color.white.opacity(0.8)))
                Text(title)
                    .font(.system(size: 13, weight: .semibold, design: .rounded))
                    .foregroundColor(TevlePalette.ink)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 16)
            .background(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(fill)
            )
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
    }
}
