import SwiftUI

/// Layout for the Log sheet item row. Sized so four items stay on one line
/// down to a 375pt-wide iPhone, with no wrapping or horizontal scrolling.
private enum LogSheetRowMetrics {
    static let horizontalPadding: CGFloat = 20
    static let itemSpacing: CGFloat = 10
    static let iconToCircleRatio: CGFloat = 0.36
    static let iconLabelSpacing: CGFloat = 8
    static let labelSize: CGFloat = 13
    static let labelMinimumScale: CGFloat = 0.65
}

/// Center Log sheet. Items route to existing log flows.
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
                        Text("What would you like to log?")
                            .font(.system(size: 26, weight: .bold, design: .rounded))
                            .foregroundColor(TevlePalette.ink)
                            .fixedSize(horizontal: false, vertical: true)

                        HStack(spacing: LogSheetRowMetrics.itemSpacing) {
                            logItem(icon: "fork.knife", title: "Food", fill: Color(hex: "#F3E4D4"), action: onFood)
                            logItem(icon: "drop.fill", title: "Water", fill: Color(hex: "#D9E8F2"), action: onWater)
                            logItem(icon: "figure.run", title: "Workout", fill: Color(hex: "#E4F0DC"), action: onWorkout)
                            logItem(icon: "scalemass.fill", title: "Weight", fill: Color(hex: "#EEE4F4"), action: onWeight)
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
                    .padding(LogSheetRowMetrics.horizontalPadding)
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

    private func logItem(icon: String, title: String, fill: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: LogSheetRowMetrics.iconLabelSpacing) {
                LogItemCircleIcon(icon: icon, fill: fill)
                Text(title)
                    .font(.system(size: LogSheetRowMetrics.labelSize, weight: .semibold, design: .rounded))
                    .foregroundColor(TevlePalette.ink)
                    .lineLimit(1)
                    .minimumScaleFactor(LogSheetRowMetrics.labelMinimumScale)
                    .multilineTextAlignment(.center)
            }
            .frame(maxWidth: .infinity)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
        .accessibilityAddTraits(.isButton)
    }
}

/// Circle fill behind a log item icon. Scales with the equal-width column.
private struct LogItemCircleIcon: View {
    let icon: String
    let fill: Color

    var body: some View {
        Color.clear
            .aspectRatio(1, contentMode: .fit)
            .overlay {
                Circle().fill(fill)
            }
            .overlay {
                GeometryReader { geo in
                    Image(systemName: icon)
                        .font(.system(size: geo.size.width * LogSheetRowMetrics.iconToCircleRatio, weight: .semibold))
                        .foregroundColor(TevlePalette.sage)
                        .symbolRenderingMode(.monochrome)
                        .frame(width: geo.size.width, height: geo.size.height)
                }
            }
    }
}

#Preview("Log 375") {
    WeeklyHealthReviewView(
        onFood: {},
        onWater: {},
        onWorkout: {},
        onWeight: {},
        onEmber: {}
    )
    .environmentObject(TevleRouter())
    .frame(width: 375)
}

#Preview("Log 440") {
    WeeklyHealthReviewView(
        onFood: {},
        onWater: {},
        onWorkout: {},
        onWeight: {},
        onEmber: {}
    )
    .environmentObject(TevleRouter())
    .frame(width: 440)
}
