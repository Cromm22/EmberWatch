import SwiftUI

/// Compact header-pill colors. Separate from the Home currency cards so restyling
/// the cards does not retint the top-right streak capsule.
enum HomeStatBadgePalette {
    static let streakFill = Color(hex: "#FFD2B3")
    static let streakIcon = Color(hex: "#FF5314")
    static let streakInk = Color(hex: "#6B2410")

    static let valueInk = Color(hex: "#1A1A1A")
    static let labelInk = Color(hex: "#6B6B70")
    static let chevron = Color(hex: "#55555C")
}

/// Layout tokens for the two Home currency cards. File-level so these are not
/// MainActor-isolated with the SwiftUI views.
enum HomeStatBadgeMetrics {
    static let rowSpacing: CGFloat = 12
    static let cardHeight: CGFloat = 92
    static let cardCornerRadius: CGFloat = 20
    static let cardPadding: CGFloat = 14
    static let iconLeading: CGFloat = 14
    static let iconSize: CGFloat = 60
    static let iconTextSpacing: CGFloat = 10
    static let textStackSpacing: CGFloat = 1
    static let valueChevronSpacing: CGFloat = 6
    static let valueSize: CGFloat = 30
    static let labelSize: CGFloat = 17
    static let chevronSize: CGFloat = 17
    static let textMinimumScale: CGFloat = 0.5
}

/// Visual tokens for one Home currency card. Sampled from
/// docs/mocks/currency-badges-v4.png.
struct HomeStatBadgeStyle {
    let assetName: String
    let fill: Color

    /// Light periwinkle, flat — no gradient or rim.
    static let crystals = HomeStatBadgeStyle(
        assetName: "BadgeCrystalV4",
        fill: Color(hex: "#D3E0FB")
    )

    /// Light butter yellow, flat — no gradient or rim.
    static let coins = HomeStatBadgeStyle(
        assetName: "BadgeCoinsV4",
        fill: Color(hex: "#FCE6B4")
    )
}

/// Opaque tooltip chrome. File-level so these colors are not MainActor-isolated
/// with the SwiftUI views. Do not use `EmberColors.cream` here — that token is
/// near-black in the light theme and disappears on a dark popover.
enum HomeStatTooltipPalette {
    static let fill = Color(hex: "#1F1F24")
    static let text = Color.white
}

/// Compact name bubble shown when a Home streak / XP badge is tapped.
/// Solid near-black fill + white text so it stays readable on pastel cards.
/// Presentation chrome lives here so the modifier body stays type-checker thin.
private struct HomeStatTooltipLabel: View {
    let text: String

    var body: some View {
        label
            .presentationCompactAdaptation(.popover)
            .presentationBackground(HomeStatTooltipPalette.fill)
            .presentationCornerRadius(12)
    }

    private var label: some View {
        Text(text)
            .font(.system(size: 13, weight: .semibold, design: .rounded))
            .foregroundStyle(HomeStatTooltipPalette.text)
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .background(HomeStatTooltipPalette.fill, ignoresSafeAreaEdges: [])
            .fixedSize()
    }
}

/// Anchors a small auto-dismissing popover to a badge. Tap elsewhere also dismisses.
private struct HomeStatTooltipModifier: ViewModifier {
    let text: String
    var arrowEdge: Edge = .top
    @State private var isPresented = false

    func body(content: Content) -> some View {
        Button {
            isPresented = true
        } label: {
            content
        }
        .buttonStyle(.plain)
        .popover(isPresented: $isPresented, arrowEdge: arrowEdge) {
            HomeStatTooltipLabel(text: text)
                .onTapGesture { isPresented = false }
        }
        .task(id: isPresented) {
            guard isPresented else { return }
            do {
                try await Task.sleep(for: .seconds(2))
                isPresented = false
            } catch {
                // Cancelled because the bubble was already dismissed.
            }
        }
    }
}

private extension View {
    func homeStatTooltip(_ text: String, arrowEdge: Edge = .top) -> some View {
        modifier(HomeStatTooltipModifier(text: text, arrowEdge: arrowEdge))
    }
}

/// Compact top-right header badge: flame + streak day count (number only).
struct DailyStreakPill: View {
    let streak: Int

    var body: some View {
        HStack(spacing: 5) {
            Image(systemName: "flame.fill")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(HomeStatBadgePalette.streakIcon)
                .symbolRenderingMode(.monochrome)

            Text("\(max(0, streak))")
                .font(.system(size: 16, weight: .bold, design: .rounded))
                .foregroundStyle(HomeStatBadgePalette.streakInk)
                .monospacedDigit()
        }
        .padding(.horizontal, 14)
        .frame(height: 32)
        .background(
            Capsule(style: .continuous)
                .fill(HomeStatBadgePalette.streakFill)
        )
        .homeStatTooltip("Daily Streak", arrowEdge: .top)
        .fixedSize(horizontal: true, vertical: true)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Daily streak, day \(max(0, streak))")
        .accessibilityAddTraits(.isButton)
        .accessibilityHint("Shows Daily Streak")
    }
}

/// Catalog icon cropped from docs/mocks/currency-badges-v4.png
/// (BadgeCrystalV4 / BadgeCoinsV4). Square slot is ~44pt; `scaledToFit`
/// keeps the full glyph.
private struct HomeStatBadgeIcon: View {
    let assetName: String

    var body: some View {
        Image(assetName)
            .resizable()
            .scaledToFit()
            .frame(width: HomeStatBadgeMetrics.iconSize, height: HomeStatBadgeMetrics.iconSize)
            .accessibilityHidden(true)
    }
}

/// Flat pastel card fill. No gradient, glow, or rim.
private struct HomeStatBadgeChrome: View {
    let fill: Color

    var body: some View {
        RoundedRectangle(cornerRadius: HomeStatBadgeMetrics.cardCornerRadius, style: .continuous)
            .fill(LinearGradient(colors: [fill.opacity(0.75), fill], startPoint: .topLeading, endPoint: .bottomTrailing))
    }
}

/// Bold near-black value with a gray chevron on the right; Title-case
/// gray-dark label beneath. Split so the type checker stays thin.
private struct HomeStatBadgeTexts: View {
    let value: String
    let label: String

    var body: some View {
        VStack(alignment: .leading, spacing: HomeStatBadgeMetrics.textStackSpacing) {
            valueRow
            labelText
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var valueRow: some View {
        HStack(spacing: HomeStatBadgeMetrics.valueChevronSpacing) {
            Text(value)
                .font(.system(size: HomeStatBadgeMetrics.valueSize, weight: .bold))
                .foregroundStyle(HomeStatBadgePalette.valueInk)
                .lineLimit(1)
                .minimumScaleFactor(HomeStatBadgeMetrics.textMinimumScale)
                .monospacedDigit()
                .frame(minWidth: 0.0, alignment: .leading)
        }
    }

    private var labelText: some View {
        Text(label)
            .font(.system(size: HomeStatBadgeMetrics.labelSize, weight: .regular))
            .foregroundStyle(HomeStatBadgePalette.labelInk)
            .lineLimit(1)
            .minimumScaleFactor(HomeStatBadgeMetrics.textMinimumScale)
            .frame(minWidth: 0.0, maxWidth: .infinity, alignment: .leading)
    }
}

/// One equal-width Home currency card (Crystals / Coins).
struct HomeStatBadgeCard: View {
    let value: String
    let label: String
    let style: HomeStatBadgeStyle
    var action: (() -> Void)? = nil
    var tooltip: String? = nil
    var tooltipArrowEdge: Edge = .bottom

    private var isTappable: Bool { action != nil || tooltip != nil }

    var body: some View {
        tappableCard
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(label), \(value)")
            .accessibilityAddTraits(isTappable ? .isButton : [])
            .accessibilityHint(tooltip.map { "Shows \($0)" } ?? "")
    }

    @ViewBuilder
    private var tappableCard: some View {
        if let action {
            Button {
                action()
            } label: {
                cardContent
            }
            .buttonStyle(.plain)
        } else if let tooltip {
            cardContent
                .homeStatTooltip(tooltip, arrowEdge: tooltipArrowEdge)
        } else {
            cardContent
        }
    }

    private var cardContent: some View {
        HStack(spacing: HomeStatBadgeMetrics.iconTextSpacing) {
            HomeStatBadgeIcon(assetName: style.assetName)
            HomeStatBadgeTexts(value: value, label: label)
            Image(systemName: "chevron.right")
                .font(.system(size: HomeStatBadgeMetrics.chevronSize, weight: .semibold))
                .foregroundStyle(HomeStatBadgePalette.chevron)
                .fixedSize()
        }
        .padding(.leading, HomeStatBadgeMetrics.iconLeading)
        .padding(.trailing, HomeStatBadgeMetrics.cardPadding)
        .frame(
            maxWidth: .infinity,
            minHeight: HomeStatBadgeMetrics.cardHeight,
            maxHeight: HomeStatBadgeMetrics.cardHeight,
            alignment: .leading
        )
        .background(HomeStatBadgeChrome(fill: style.fill))
        .clipShape(cardShape)
    }

    private var cardShape: RoundedRectangle {
        RoundedRectangle(cornerRadius: HomeStatBadgeMetrics.cardCornerRadius, style: .continuous)
    }
}

/// Horizontal row of the two Home currency cards, bound to live crystals / coins.
/// `streak` stays on the initializer so Home call sites do not change; Daily
/// Streak is not shown in this row.
struct HomeStatBadgeRow: View {
    let crystals: Int
    let coins: Int
    var onCrystalsTap: (() -> Void)? = nil
    var onCoinsTap: (() -> Void)? = nil

    init(
        streak: Int = 0,
        crystals: Int,
        coins: Int,
        onCrystalsTap: (() -> Void)? = nil,
        onCoinsTap: (() -> Void)? = nil
    ) {
        self.crystals = crystals
        self.coins = coins
        self.onCrystalsTap = onCrystalsTap
        self.onCoinsTap = onCoinsTap
        _ = streak
    }

    var body: some View {
        HStack(spacing: HomeStatBadgeMetrics.rowSpacing) {
            crystalsCard
            coinsCard
        }
        .frame(maxWidth: .infinity)
    }

    private var crystalsCard: some View {
        HomeStatBadgeCard(
            value: XPRules.groupedNumber(max(0, crystals)),
            label: "Crystals",
            style: HomeStatBadgeStyle.crystals,
            action: onCrystalsTap
        )
    }

    private var coinsCard: some View {
        HomeStatBadgeCard(
            value: XPRules.groupedNumber(max(0, coins)),
            label: "Coins",
            style: HomeStatBadgeStyle.coins,
            action: onCoinsTap
        )
    }
}

// MARK: - Daily quest card

enum HomeDailyQuestPalette {
    static let fill = Color(hex: "#FFF1E6")
    static let border = Color(hex: "#FAD5B8")
    static let title = Color(hex: "#1A1A1A")
    static let subtitle = Color(hex: "#6E6A66")
    static let ribbonTop = Color(hex: "#FF7A22")
    static let ribbonBottom = Color(hex: "#F2560F")
    static let xp = Color(hex: "#FF5A14")
    static let stepTrack = Color(hex: "#E8E4DF")
    static let stepIdle = Color(hex: "#F4F1ED")
    static let stepDone = Color(hex: "#FF6A1A")
    static let sun = Color(hex: "#F5A623")
    static let burgerTop = Color(hex: "#E0A36A")
    static let burgerPatty = Color(hex: "#8B5A32")
    static let moon = Color(hex: "#7B6FE0")
    static let completedFill = Color(hex: "#D8EEDD")
    static let completedInk = Color(hex: "#2F8A4A")
}

enum HomeDailyQuestMetrics {
    static let cardCorner: CGFloat = 22
    static let ribbonWidth: CGFloat = 84
    static let ribbonHeight: CGFloat = 118
    static let stepSize: CGFloat = 30
}

enum HomeDailyQuestGlyph: Equatable {
    case sun
    case burger
    case moon
    case symbol(String)
}

struct HomeDailyQuestStep: Equatable {
    let glyph: HomeDailyQuestGlyph
    let label: String
    let isComplete: Bool

    func markingComplete() -> HomeDailyQuestStep {
        HomeDailyQuestStep(glyph: glyph, label: label, isComplete: true)
    }
}

/// Display-only copy and step layout for today's quest. Does not change quest logic.
enum HomeDailyQuestCopy {
    static func subtitle(for kind: DailyQuestKind) -> String {
        switch kind {
        case .logThreeMeals:
            return "Track breakfast, lunch, and dinner"
        case .proteinRange:
            return "Stay in today's protein target"
        case .movementGoal:
            return "Hit today's movement minutes"
        case .calorieRange:
            return "Stay in today's calorie range"
        case .recoveryGoal:
            return "Hit today's water goal"
        }
    }

    static func buttonTitle(for kind: DailyQuestKind) -> String {
        switch kind {
        case .logThreeMeals, .proteinRange, .calorieRange:
            return "Log Meal"
        case .movementGoal:
            return "Log Workout"
        case .recoveryGoal:
            return "Log Water"
        }
    }

    static func steps(
        kind: DailyQuestKind,
        breakfast: Bool,
        lunch: Bool,
        dinner: Bool,
        isComplete: Bool
    ) -> [HomeDailyQuestStep] {
        switch kind {
        case .logThreeMeals:
            return [
                HomeDailyQuestStep(glyph: .sun, label: "Breakfast", isComplete: isComplete || breakfast),
                HomeDailyQuestStep(glyph: .burger, label: "Lunch", isComplete: isComplete || lunch),
                HomeDailyQuestStep(glyph: .moon, label: "Dinner", isComplete: isComplete || dinner)
            ]
        case .proteinRange:
            return [HomeDailyQuestStep(glyph: .symbol("leaf.fill"), label: "Protein", isComplete: isComplete)]
        case .movementGoal:
            return [HomeDailyQuestStep(glyph: .symbol("figure.run"), label: "Move", isComplete: isComplete)]
        case .calorieRange:
            return [HomeDailyQuestStep(glyph: .symbol("fork.knife"), label: "Calories", isComplete: isComplete)]
        case .recoveryGoal:
            return [HomeDailyQuestStep(glyph: .symbol("drop.fill"), label: "Water", isComplete: isComplete)]
        }
    }
}

private struct HomeDailyQuestRibbonShape: Shape {
    func path(in rect: CGRect) -> Path {
        let notch = min(12.0, rect.height * 0.14)
        var path = Path()
        path.move(to: CGPoint(x: 0, y: 0))
        path.addLine(to: CGPoint(x: rect.maxX, y: 0))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY - notch))
        path.addLine(to: CGPoint(x: rect.midX, y: rect.maxY))
        path.addLine(to: CGPoint(x: 0, y: rect.maxY - notch))
        path.closeSubpath()
        return path
    }
}

enum HomeDailyQuestRibbonFill {
    static var paint: LinearGradient {
        LinearGradient(
            colors: [HomeDailyQuestPalette.ribbonTop, HomeDailyQuestPalette.ribbonBottom],
            startPoint: .top,
            endPoint: .bottom
        )
    }
}

private struct HomeDailyQuestRibbon: View {
    var body: some View {
        VStack(spacing: 6) {
            Image(systemName: "flag.fill")
                .font(.system(size: 24, weight: .semibold))
                .foregroundStyle(Color.white)
                .padding(.top, 14)
            Text("DAILY\nQUEST")
                .font(.system(size: 15, weight: .heavy))
                .foregroundStyle(Color.white)
                .multilineTextAlignment(.center)
                .tracking(0.3)
                .lineSpacing(1)
            Spacer(minLength: 0)
        }
        .frame(width: HomeDailyQuestMetrics.ribbonWidth, height: HomeDailyQuestMetrics.ribbonHeight)
        .background(ribbonBackground)
    }

    private var ribbonBackground: some View {
        HomeDailyQuestRibbonShape()
            .fill(HomeDailyQuestRibbonFill.paint)
    }
}

private struct HomeQuestBurgerGlyph: View {
    var body: some View {
        VStack(spacing: 1.1) {
            Capsule()
                .fill(HomeDailyQuestPalette.burgerTop)
                .frame(width: 13, height: 4)
            Capsule()
                .fill(HomeDailyQuestPalette.burgerPatty)
                .frame(width: 13, height: 2.4)
            Capsule()
                .fill(HomeDailyQuestPalette.burgerTop)
                .frame(width: 13, height: 3.4)
        }
        .frame(width: 14, height: 12)
    }
}

private struct HomeDailyQuestStepGlyph: View {
    let glyph: HomeDailyQuestGlyph
    let isComplete: Bool

    var body: some View {
        switch glyph {
        case .sun:
            Image(systemName: "sun.max.fill")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(HomeDailyQuestPalette.sun)
        case .burger:
            HomeQuestBurgerGlyph()
        case .moon:
            Image(systemName: "moon.fill")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(HomeDailyQuestPalette.moon)
        case .symbol(let name):
            Image(systemName: name)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(isComplete ? HomeDailyQuestPalette.stepDone : HomeDailyQuestPalette.subtitle)
        }
    }
}

private struct HomeDailyQuestStepDot: View {
    let step: HomeDailyQuestStep

    var body: some View {
        VStack(spacing: 4) {
            ZStack {
                Circle()
                    .fill(step.isComplete ? HomeDailyQuestPalette.stepDone.opacity(0.18) : HomeDailyQuestPalette.stepIdle)
                    .overlay(circleStroke)
                    .frame(width: HomeDailyQuestMetrics.stepSize, height: HomeDailyQuestMetrics.stepSize)
                HomeDailyQuestStepGlyph(glyph: step.glyph, isComplete: step.isComplete)
            }
            Text(step.label)
                .font(.system(size: 9, weight: .regular))
                .foregroundStyle(HomeDailyQuestPalette.subtitle)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
        }
        .frame(minWidth: 34)
    }

    private var circleStroke: some View {
        Circle()
            .strokeBorder(
                step.isComplete ? HomeDailyQuestPalette.stepDone : HomeDailyQuestPalette.stepTrack,
                lineWidth: 1
            )
    }
}

private struct HomeDailyQuestStepConnector: View {
    let isLit: Bool

    var body: some View {
        Rectangle()
            .fill(isLit ? HomeDailyQuestPalette.stepDone.opacity(0.55) : HomeDailyQuestPalette.stepTrack)
            .frame(height: 2)
            .frame(maxWidth: .infinity)
            .padding(.top, 13)
    }
}

/// Icon chip + label + segmented orange pills (mock home-v5).
private struct HomeDailyQuestProgressRow: View {
    let step: HomeDailyQuestStep
    let progress: Double
    static let segments = 6

    var body: some View {
        HStack(spacing: 8) {
            ZStack {
                Circle()
                    .fill(Color.white)
                    .overlay(Circle().strokeBorder(HomeDailyQuestPalette.stepTrack, lineWidth: 1))
                    .frame(width: HomeDailyQuestMetrics.stepSize, height: HomeDailyQuestMetrics.stepSize)
                HomeDailyQuestStepGlyph(glyph: step.glyph, isComplete: step.isComplete)
            }
            Text(step.label)
                .font(.system(size: 14, weight: .medium))
                .foregroundStyle(HomeDailyQuestPalette.title.opacity(0.8))
                .lineLimit(1)
                .fixedSize()
            HStack(spacing: 2) {
                ForEach(0..<Self.segments, id: \.self) { i in
                    Capsule()
                        .fill(segmentLit(i) ? AnyShapeStyle(HomeDailyQuestActionGradient.paint) : AnyShapeStyle(HomeDailyQuestPalette.stepTrack))
                        .frame(height: 10)
                        .overlay(Capsule().strokeBorder(Color.white.opacity(segmentLit(i) ? 0.7 : 0), lineWidth: 1))
                }
            }
            .frame(maxWidth: 140)
        }
    }

    private func segmentLit(_ i: Int) -> Bool {
        Double(i) < (min(1, max(0, progress)) * Double(Self.segments)).rounded()
    }
}

private struct HomeDailyQuestStepTrack: View {
    let steps: [HomeDailyQuestStep]
    var progress: Double? = nil

    var body: some View {
        if steps.count <= 1 {
            single
        } else {
            multi
        }
    }

    @ViewBuilder
    private var single: some View {
        if let step = steps.first {
            HomeDailyQuestProgressRow(step: step, progress: step.isComplete ? 1 : (progress ?? 0))
        }
    }

    private var multi: some View {
        HStack(alignment: .top, spacing: 0) {
            ForEach(Array(steps.enumerated()), id: \.offset) { index, step in
                if index > 0 {
                    HomeDailyQuestStepConnector(isLit: steps[index - 1].isComplete)
                }
                HomeDailyQuestStepDot(step: step)
            }
        }
        .frame(maxWidth: .infinity)
    }
}

private struct HomeDailyQuestMain: View {
    let title: String
    let subtitle: String
    let steps: [HomeDailyQuestStep]
    var progress: Double? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            texts
            HomeDailyQuestStepTrack(steps: steps, progress: progress)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.top, 12)
    }

    private var texts: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title)
                .font(.system(size: 21, weight: .bold))
                .foregroundStyle(HomeDailyQuestPalette.title)
                .lineLimit(2)
                .minimumScaleFactor(0.7)
            Text(subtitle)
                .font(.system(size: 15, weight: .regular))
                .foregroundStyle(HomeDailyQuestPalette.subtitle)
                .lineLimit(2)
                .minimumScaleFactor(0.7)
        }
    }
}

enum HomeDailyQuestActionGradient {
    static var paint: LinearGradient {
        LinearGradient(
            colors: [Color(hex: "#FF7A22"), Color(hex: "#FF5414")],
            startPoint: .leading,
            endPoint: .trailing
        )
    }
}

private struct HomeDailyQuestXPBadge: View {
    var body: some View {
        ZStack {
            Image(systemName: "hexagon.fill")
                .font(.system(size: 24, weight: .bold))
                .foregroundStyle(HomeDailyQuestPalette.xp)
            Image(systemName: "star.fill")
                .font(.system(size: 10, weight: .heavy))
                .foregroundStyle(Color.white)
        }
        .accessibilityHidden(true)
    }
}

private struct HomeDailyQuestXPLabel: View {
    var body: some View {
        HStack(spacing: 4) {
            Text("+\(XPRules.dailyQuestXP)")
                .font(.system(size: 21, weight: .bold, design: .rounded))
                .foregroundStyle(HomeDailyQuestPalette.xp)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            HomeDailyQuestXPBadge()
        }
    }
}

private struct HomeDailyQuestActionFill: View {
    var body: some View {
        Capsule()
            .fill(HomeDailyQuestActionGradient.paint)
    }
}

private struct HomeDailyQuestActionButton: View {
    let title: String
    var onAction: (() -> Void)?

    var body: some View {
        Button {
            onAction?()
        } label: {
            label
        }
        .buttonStyle(.plain)
        .disabled(onAction == nil)
        .accessibilityLabel(title)
    }

    private var label: some View {
        HStack(spacing: 3) {
            Text(title)
                .font(.system(size: 17, weight: .bold))
                .lineLimit(1)
                .minimumScaleFactor(0.65)
            Image(systemName: "chevron.right")
                .font(.system(size: 14, weight: .bold))
        }
        .foregroundStyle(Color.white)
        .padding(.horizontal, 18)
        .padding(.vertical, 12)
        .background(HomeDailyQuestActionFill())
        .shadow(color: Color(hex: "#FF5414").opacity(0.35), radius: 6, y: 3)
    }
}

private struct HomeDailyQuestCompletedFill: View {
    var body: some View {
        Capsule()
            .fill(HomeDailyQuestPalette.completedFill)
    }
}

/// Non-interactive success chip. Not a Button — no chevron, no navigation.
private struct HomeDailyQuestCompletedPill: View {
    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 13, weight: .semibold))
            Text("Completed")
                .font(.system(size: 13, weight: .bold))
                .lineLimit(1)
                .minimumScaleFactor(0.65)
        }
        .foregroundStyle(HomeDailyQuestPalette.completedInk)
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .background(HomeDailyQuestCompletedFill())
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

private struct HomeDailyQuestRewardControl: View {
    let isComplete: Bool
    let buttonTitle: String
    var onAction: (() -> Void)?

    var body: some View {
        if isComplete {
            HomeDailyQuestCompletedPill()
        } else {
            HomeDailyQuestActionButton(
                title: buttonTitle,
                onAction: onAction
            )
        }
    }
}

private struct HomeDailyQuestReward: View {
    let isComplete: Bool
    let buttonTitle: String
    var onAction: (() -> Void)?

    var body: some View {
        VStack(alignment: .trailing, spacing: 10) {
            HomeDailyQuestXPLabel()
            HomeDailyQuestRewardControl(
                isComplete: isComplete,
                buttonTitle: buttonTitle,
                onAction: onAction
            )
        }
        .frame(minWidth: 108, alignment: .trailing)
        .padding(.top, 12)
        .padding(.trailing, 12)
    }
}

private struct HomeDailyQuestChrome: View {
    var body: some View {
        RoundedRectangle(cornerRadius: HomeDailyQuestMetrics.cardCorner, style: .continuous)
            .fill(LinearGradient(colors: [Color(hex: "#FFF7F0"), HomeDailyQuestPalette.fill], startPoint: .leading, endPoint: .trailing))
            .overlay(border)
    }

    private var border: some View {
        RoundedRectangle(cornerRadius: HomeDailyQuestMetrics.cardCorner, style: .continuous)
            .strokeBorder(HomeDailyQuestPalette.border, lineWidth: 1.2)
    }
}

/// VoiceOver activation only while the quest is still open. Completed cards
/// stay static — no button trait and no accessibility action.
private struct HomeDailyQuestAccess: ViewModifier {
    let isInteractive: Bool
    let buttonTitle: String
    var onAction: (() -> Void)?

    func body(content: Content) -> some View {
        if isInteractive {
            content
                .accessibilityAddTraits(.isButton)
                .accessibilityHint("Opens \(buttonTitle)")
                .accessibilityAction {
                    onAction?()
                }
        } else {
            content
        }
    }
}

/// Home Daily Quest card. Bound to existing quest title / completion; steps and
/// the action button adapt per `DailyQuestKind` without changing quest logic.
/// When `isComplete` is true the card is static: all steps show done, the
/// action is a Completed pill, and taps / VoiceOver do not route anywhere.
struct HomeDailyQuestCard: View {
    let title: String
    let subtitle: String
    let isComplete: Bool
    let steps: [HomeDailyQuestStep]
    let buttonTitle: String
    var onAction: (() -> Void)? = nil
    /// 0...1 progress for single-step quests (e.g. protein eaten / goal).
    var progress: Double? = nil

    var body: some View {
        let interactive = !isComplete && onAction != nil
        let track = displayedSteps
        return HStack(alignment: .top, spacing: 8) {
            HomeDailyQuestRibbon()
            HomeDailyQuestMain(title: title, subtitle: subtitle, steps: track, progress: progress)
            HomeDailyQuestReward(
                isComplete: isComplete,
                buttonTitle: buttonTitle,
                onAction: interactive ? onAction : nil
            )
        }
        .padding(.bottom, 14)
        .padding(.leading, 10)
        .background(HomeDailyQuestChrome())
        .shadow(color: Color(hex: "#FF7A22").opacity(0.12), radius: 10, y: 3)
        .clipShape(
            RoundedRectangle(cornerRadius: HomeDailyQuestMetrics.cardCorner, style: .continuous)
        )
        .allowsHitTesting(interactive)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityText(for: track))
        .modifier(
            HomeDailyQuestAccess(
                isInteractive: interactive,
                buttonTitle: buttonTitle,
                onAction: onAction
            )
        )
    }

    private var displayedSteps: [HomeDailyQuestStep] {
        isComplete ? steps.map { $0.markingComplete() } : steps
    }

    private func accessibilityText(for track: [HomeDailyQuestStep]) -> String {
        let stepBits = track
            .map { $0.isComplete ? "\($0.label) done" : $0.label }
            .joined(separator: ", ")
        let state = isComplete ? "complete" : "+\(XPRules.dailyQuestXP) XP"
        return "Daily quest, \(title), \(state), \(stepBits)"
    }
}

// MARK: - Home XP bar

enum HomeXPBarGradient {
    static var fill: LinearGradient {
        LinearGradient(
            colors: [
                EmberColors.ember,
                EmberColors.emberAccent,
                Color.orange.opacity(0.9)
            ],
            startPoint: .leading,
            endPoint: .trailing
        )
    }

    static var wave: LinearGradient {
        LinearGradient(
            colors: [
                Color.white.opacity(0),
                Color.white.opacity(0.3),
                Color.white.opacity(0)
            ],
            startPoint: .leading,
            endPoint: .trailing
        )
    }
}

private struct HomeXPGainToast: View {
    let amount: Int
    let offset: CGFloat
    let opacity: Double

    var body: some View {
        HStack {
            Spacer()
            HStack(spacing: 4) {
                Image(systemName: "sparkle")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundColor(EmberColors.ember)
                Text("+\(amount)")
                    .font(.headline.weight(.bold))
                    .foregroundColor(EmberColors.ember)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .background(toastFill)
            .offset(y: offset)
            .opacity(opacity)
            Spacer()
        }
    }

    private var toastFill: some View {
        Capsule()
            .fill(EmberColors.cream)
            .shadow(color: EmberColors.ember.opacity(0.4), radius: 8, y: 2)
    }
}

enum HomeXPBarPalette {
    static let pillTop = Color(hex: "#FF7A22")
    static let pillBottom = Color(hex: "#FF4E10")
    static let track = Color(hex: "#ECECF1")
    static let fillStart = Color(hex: "#FF6A1A")
    static let fillEnd = Color(hex: "#FFC93A")
    static let label = Color(hex: "#3E3E48")
}

/// White rounded card: orange "Lv N" pill, orange→yellow progress, "x / y XP".
private struct HomeXPProgressTrack: View {
    let fraction: Double
    let level: Int
    let xpInto: Int
    let xpNeeded: Int
    let barScale: CGFloat
    let wavePhase: CGFloat

    var body: some View {
        HStack(spacing: 10) {
            levelPill
            GeometryReader { geo in
                bar(width: geo.size.width)
                    .frame(maxHeight: .infinity)
            }
            .frame(height: 18)
            Text(xpText)
                .font(.system(size: 13, weight: .semibold, design: .rounded))
                .foregroundStyle(HomeXPBarPalette.label)
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .fixedSize(horizontal: true, vertical: false)
        }
        .padding(.leading, 6)
        .padding(.trailing, 14)
        .frame(height: 56)
        .background(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .fill(Color.white)
                .shadow(color: Color(hex: "#FF7A22").opacity(0.18), radius: 10, y: 2)
        )
    }

    private var xpText: String {
        if level >= LevelManager.maxLevel { return "Max" }
        return "\(XPRules.groupedNumber(max(0, xpInto))) / \(XPRules.groupedNumber(max(0, xpNeeded))) XP"
    }

    private var levelPill: some View {
        Text(level >= LevelManager.maxLevel ? "Max Lv" : "Lv \(level)")
            .font(.system(size: 22, weight: .bold, design: .rounded))
            .foregroundStyle(Color.white)
            .lineLimit(1)
            .fixedSize()
            .padding(.horizontal, 18)
            .frame(height: 44)
            .background(
                Capsule(style: .continuous)
                    .fill(LinearGradient(colors: [HomeXPBarPalette.pillTop, HomeXPBarPalette.pillBottom], startPoint: .top, endPoint: .bottom))
                    .shadow(color: HomeXPBarPalette.pillBottom.opacity(0.35), radius: 4, y: 2)
            )
    }

    private func bar(width: CGFloat) -> some View {
        let fillWidth = width * CGFloat(min(1, max(0, fraction)))
        return ZStack(alignment: .leading) {
            Capsule().fill(HomeXPBarPalette.track).frame(height: 18)
            Capsule()
                .fill(LinearGradient(colors: [HomeXPBarPalette.fillStart, HomeXPBarPalette.fillEnd], startPoint: .leading, endPoint: .trailing))
                .frame(width: fillWidth, height: 18)
                .scaleEffect(x: barScale, y: barScale, anchor: .leading)
            if fraction > 0 {
                Capsule()
                    .fill(HomeXPBarGradient.wave)
                    .frame(width: 50, height: 18)
                    .offset(x: wavePhase * fillWidth - 25)
                    .mask(Capsule().frame(width: fillWidth, height: 18).frame(maxWidth: .infinity, alignment: .leading))
            }
        }
    }
}

/// Home XP bar (level + progress to next). Extracted so HomeView can
/// place it under the hero and wrap it in a Character-sheet button.
struct HomeXPProgressBar: View {
    let level: Int
    let progressFraction: Double
    var xpIntoLevel: Int = 0
    var xpForNextLevel: Int = 0
    var barScale: CGFloat = 1
    var wavePhase: CGFloat = 0
    var showXPGain: Bool = false
    var xpGainAmount: Int = 0
    var xpGainOffset: CGFloat = 0
    var xpGainOpacity: Double = 0

    var body: some View {
        ZStack {
            HomeXPProgressTrack(
                fraction: progressFraction,
                level: level,
                xpInto: xpIntoLevel,
                xpNeeded: xpForNextLevel,
                barScale: barScale,
                wavePhase: wavePhase
            )

            if showXPGain {
                HomeXPGainToast(amount: xpGainAmount, offset: xpGainOffset, opacity: xpGainOpacity)
            }
        }
        .frame(height: 60)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(levelLabel)
    }

    private var levelLabel: String {
        if level >= LevelManager.maxLevel {
            return "Max level"
        }
        return "Level \(level), \(xpIntoLevel) of \(xpForNextLevel) experience"
    }
}

/// Calories ring card (mock home-v5): flame + "Calories", big orange remaining
/// number, and an orange gradient ring showing eaten / goal.
struct HomeCaloriesCard: View {
    let remaining: Int
    let eaten: Int
    let goal: Int

    private var fraction: Double {
        goal > 0 ? min(1, max(0, Double(eaten) / Double(goal))) : 0
    }

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 10) {
                    HomeCaloriesFlame()
                    Text("Calories")
                        .font(.system(size: 22, weight: .bold))
                        .foregroundStyle(Color(hex: "#1A1A1A"))
                }
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(XPRules.groupedNumber(remaining))
                        .font(.system(size: 52, weight: .bold, design: .rounded))
                        .foregroundStyle(remaining >= 0 ? Color(hex: "#FF5A14") : Color(hex: "#E23B2E"))
                        .lineLimit(1)
                        .minimumScaleFactor(0.5)
                        .monospacedDigit()
                    Text("cal")
                        .font(.system(size: 26, weight: .semibold, design: .rounded))
                        .foregroundStyle(Color(hex: "#55555C"))
                }
                Text(remaining >= 0 ? "remaining" : "over")
                    .font(.system(size: 18, weight: .regular))
                    .foregroundStyle(Color(hex: "#6B6B70"))
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            ring
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 16)
        .background(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .fill(Color.white)
                .shadow(color: Color.black.opacity(0.06), radius: 10, y: 2)
        )
    }

    private var ring: some View {
        ZStack {
            Circle().stroke(Color(hex: "#EFEFF3"), lineWidth: 14)
            Circle()
                .trim(from: 0, to: fraction)
                .stroke(
                    AngularGradient(colors: [Color(hex: "#FFB020"), Color(hex: "#FF7A22"), Color(hex: "#FF4E10")], center: .center, startAngle: .degrees(0), endAngle: .degrees(360 * max(fraction, 0.01))),
                    style: StrokeStyle(lineWidth: 14, lineCap: .round)
                )
                .rotationEffect(.degrees(-90))
            VStack(spacing: 2) {
                ringValue(eaten, "eaten")
                Rectangle().fill(Color(hex: "#E2E2E8")).frame(width: 52, height: 1).padding(.vertical, 3)
                ringValue(goal, "goal")
            }
        }
        .frame(width: 118, height: 118)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(eaten) eaten of \(goal) goal")
    }

    private func ringValue(_ value: Int, _ label: String) -> some View {
        VStack(spacing: 0) {
            Text(XPRules.groupedNumber(value))
                .font(.system(size: 17, weight: .bold, design: .rounded))
                .foregroundStyle(Color(hex: "#2A2A33"))
                .monospacedDigit()
            Text(label)
                .font(.system(size: 12))
                .foregroundStyle(Color(hex: "#6B6B70"))
        }
    }
}

/// Two-tone flame: orange-red outer with a yellow inner flame.
private struct HomeCaloriesFlame: View {
    var body: some View {
        ZStack {
            Image(systemName: "flame.fill")
                .font(.system(size: 30, weight: .bold))
                .foregroundStyle(LinearGradient(colors: [Color(hex: "#FF7A1A"), Color(hex: "#F23A12")], startPoint: .top, endPoint: .bottom))
            Image(systemName: "flame.fill")
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(Color(hex: "#FFD23A"))
                .offset(y: 6)
        }
        .frame(width: 34, height: 36)
        .accessibilityHidden(true)
    }
}

/// Soft pastel fills for the Home Quick Actions row (Log Food / Workout / Progress / Goals).
enum HomeQuickActionPalette {
    static let foodFill = Color(hex: "#FFE4D2")
    static let foodIcon = Color(hex: "#FF6A2B")

    static let workoutFill = Color(hex: "#D9E6FF")
    static let workoutIcon = Color(hex: "#3B6FE8")

    static let progressFill = Color(hex: "#E6DEFF")
    static let progressIcon = Color(hex: "#7B63E0")

    static let goalsFill = Color(hex: "#D8F3E6")
    static let goalsIcon = Color(hex: "#2FA36A")

    static let label = Color(hex: "#1A1A1A")
}

/// One colored Quick Action tile on Home (icon above label).
struct HomeQuickActionButton: View {
    let icon: String
    let title: String
    let fill: Color
    let iconColor: Color
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 10) {
                Image(systemName: icon)
                    .font(.system(size: 24, weight: .semibold))
                    .foregroundStyle(iconColor)
                    .symbolRenderingMode(.monochrome)
                    .frame(height: 30)

                Text(title)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(HomeQuickActionPalette.label)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                    .multilineTextAlignment(.center)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 18)
            .background(
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .fill(fill)
            )
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
        .accessibilityAddTraits(.isButton)
    }
}

/// Four-up Quick Actions row: Log Food, Log Workout, Progress, Goals.
struct HomeQuickActionRow: View {
    var onLogFood: () -> Void
    var onLogWorkout: () -> Void
    var onProgress: () -> Void
    var onGoals: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            HomeQuickActionButton(
                icon: "plus.circle.fill",
                title: "Log Food",
                fill: HomeQuickActionPalette.foodFill,
                iconColor: HomeQuickActionPalette.foodIcon,
                action: onLogFood
            )

            HomeQuickActionButton(
                icon: "figure.run",
                title: "Log Workout",
                fill: HomeQuickActionPalette.workoutFill,
                iconColor: HomeQuickActionPalette.workoutIcon,
                action: onLogWorkout
            )

            HomeQuickActionButton(
                icon: "chart.bar.fill",
                title: "Progress",
                fill: HomeQuickActionPalette.progressFill,
                iconColor: HomeQuickActionPalette.progressIcon,
                action: onProgress
            )

            HomeQuickActionButton(
                icon: "doc.fill",
                title: "Goals",
                fill: HomeQuickActionPalette.goalsFill,
                iconColor: HomeQuickActionPalette.goalsIcon,
                action: onGoals
            )
        }
        .frame(maxWidth: .infinity)
    }
}

#Preview("Streak pill") {
    DailyStreakPill(streak: 6)
        .padding()
        .background(Color.white)
}

#Preview("Stat cards") {
    HomeStatBadgeRow(streak: 23, crystals: 1000, coins: 215)
        .padding()
        .background(Color.white)
}

#Preview("Daily quest") {
    HomeDailyQuestCard(
        title: "Log all 3 meals",
        subtitle: "Track breakfast, lunch, and dinner",
        isComplete: false,
        steps: HomeDailyQuestCopy.steps(
            kind: .logThreeMeals,
            breakfast: true,
            lunch: false,
            dinner: false,
            isComplete: false
        ),
        buttonTitle: "Log Meal",
        onAction: {}
    )
    .padding()
    .background(Color.white)
}

#Preview("Daily quest complete") {
    HomeDailyQuestCard(
        title: "Log all 3 meals",
        subtitle: "Track breakfast, lunch, and dinner",
        isComplete: true,
        steps: HomeDailyQuestCopy.steps(
            kind: .logThreeMeals,
            breakfast: true,
            lunch: true,
            dinner: false,
            isComplete: true
        ),
        buttonTitle: "Log Meal",
        onAction: {}
    )
    .padding()
    .background(Color.white)
}

#Preview("Quick actions") {
    HomeQuickActionRow(
        onLogFood: {},
        onLogWorkout: {},
        onProgress: {},
        onGoals: {}
    )
    .padding()
    .background(Color.white)
}
