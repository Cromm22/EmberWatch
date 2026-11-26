import SwiftUI
import UIKit

// MARK: - Router

/// Cross-tab sheets and destinations. Does not change nutrition or HealthKit math.
@MainActor
final class TevleRouter: ObservableObject {
    @Published var showLogSheet = false
    @Published var showSettings = false
    @Published var showNutrition = false
    @Published var showWorkouts = false
    @Published var showWeeklyReview = false
    @Published var showFoodDiary = false
    @Published var showGoals = false
    @Published var showWater = false
    @Published var showWeight = false
    @Published var showHealthConnect = false
    @Published var showCelebration = false
    @Published var celebrationLine: String = ""

    func presentCelebration(line: String) {
        celebrationLine = line
        showCelebration = true
    }
}

enum TevleTab: Int, CaseIterable, Identifiable {
    case today = 0
    case food = 1
    case progress = 2
    case ember = 3

    var id: Int { rawValue }
}

// MARK: - Palette helpers (EmberColors lives in ContentView for back-compat)

enum TevlePalette {
    static let canvas = Color(hex: "#F6F0E6")
    static let canvasDeep = Color(hex: "#EFE6D8")
    static let card = Color(hex: "#FBF7F1")
    static let cardBorder = Color(hex: "#EDE4D6")
    static let sage = Color(hex: "#2F4A3C")
    static let sageMid = Color(hex: "#3E5E4C")
    static let sageSoft = Color(hex: "#D8E4D6")
    static let sageRing = Color(hex: "#5C8A6A")
    static let peach = Color(hex: "#F0B48A")
    static let peachSoft = Color(hex: "#F8D7B8")
    static let skyTop = Color(hex: "#F6CBA6")
    static let skyMid = Color(hex: "#F8E0C4")
    static let hillBack = Color(hex: "#8FB089")
    static let hillMid = Color(hex: "#6E9A6C")
    static let hillFront = Color(hex: "#4F7A55")
    static let treeDark = Color(hex: "#2F5340")
    static let ink = Color(hex: "#2C2A26")
    static let secondary = Color(hex: "#8D877C")
    static let track = Color(hex: "#E8E0D4")
    static let protein = Color(hex: "#3F6B4E")
    static let carbs = Color(hex: "#7BA7B5")
    static let fat = Color(hex: "#E0B36A")
}

enum TevleRadius {
    static let card: CGFloat = 24
    static let tile: CGFloat = 20
    static let pill: CGFloat = 18
    static let sheet: CGFloat = 28
}

// MARK: - Shared chrome

struct TevleCardBackground: View {
    var corner: CGFloat = TevleRadius.card
    var fill: Color = TevlePalette.card

    var body: some View {
        RoundedRectangle(cornerRadius: corner, style: .continuous)
            .fill(fill)
            .shadow(color: Color.black.opacity(0.06), radius: 10, y: 3)
    }
}

struct TevleScreenBackground: View {
    var body: some View {
        TevlePalette.canvas.ignoresSafeArea()
    }
}

extension View {
    func tevleCard(corner: CGFloat = TevleRadius.card, padding: CGFloat = 16) -> some View {
        self
            .padding(padding)
            .background(TevleCardBackground(corner: corner))
    }

    func tevlePrimaryButton() -> some View {
        self
            .font(.system(size: 16, weight: .semibold, design: .rounded))
            .foregroundColor(TevlePalette.card)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 14)
            .background(
                Capsule(style: .continuous)
                    .fill(TevlePalette.sage)
            )
    }
}

struct TevleSectionHeader: View {
    let title: String
    var subtitle: String? = nil

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title)
                .font(.system(size: 20, weight: .bold, design: .rounded))
                .foregroundColor(TevlePalette.ink)
            Spacer(minLength: 8)
            if let subtitle {
                Text(subtitle)
                    .font(.system(size: 13, weight: .medium, design: .rounded))
                    .foregroundColor(TevlePalette.secondary)
            }
        }
    }
}

struct TevleThinBar: View {
    var progress: Double
    var color: Color = TevlePalette.sageRing
    var height: CGFloat = 5

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule()
                    .fill(TevlePalette.track)
                Capsule()
                    .fill(color)
                    .frame(width: max(height, geo.size.width * CGFloat(clamped)))
            }
        }
        .frame(height: height)
        .accessibilityHidden(true)
    }

    private var clamped: Double {
        min(1, max(0, progress))
    }
}

struct TevleSegmentedControl<Value: Hashable>: View {
    let options: [(Value, String)]
    @Binding var selection: Value

    var body: some View {
        HStack(spacing: 0) {
            ForEach(Array(options.enumerated()), id: \.offset) { _, option in
                TevleSegmentButton(
                    title: option.1,
                    selected: selection == option.0
                ) {
                    withAnimation(.easeInOut(duration: 0.18)) { selection = option.0 }
                }
            }
        }
        .padding(4)
        .background(
            Capsule(style: .continuous)
                .fill(Color.white.opacity(0.7))
                .overlay(
                    Capsule(style: .continuous)
                        .strokeBorder(TevlePalette.cardBorder, lineWidth: 1)
                )
        )
    }
}

private struct TevleSegmentButton: View {
    let title: String
    let selected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 14, weight: selected ? .semibold : .medium, design: .rounded))
                .foregroundColor(selected ? TevlePalette.card : TevlePalette.secondary)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 8)
                .background(
                    Capsule(style: .continuous)
                        .fill(selected ? TevlePalette.sage : Color.clear)
                )
        }
        .buttonStyle(.plain)
    }
}

struct TevleCheckCircle: View {
    var filled: Bool
    var size: CGFloat = 22

    var body: some View {
        ZStack {
            Circle()
                .strokeBorder(filled ? TevlePalette.sage : TevlePalette.track, lineWidth: 2)
                .background(Circle().fill(filled ? TevlePalette.sage : Color.clear))
            if filled {
                Image(systemName: "checkmark")
                    .font(.system(size: size * 0.42, weight: .bold))
                    .foregroundColor(TevlePalette.card)
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

/// Greeting first name from the profile, never a hardcoded sample name.
enum TevleUserName {
    static func displayName(realName: String, fallback: String) -> String {
        let trimmed = realName.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty { return fallback }
        return trimmed.split(separator: " ").first.map(String.init) ?? trimmed
    }

    static func timeOfDayGreeting(now: Date = Date()) -> String {
        let hour = Calendar.current.component(.hour, from: now)
        if hour < 12 { return "Good morning" }
        if hour < 17 { return "Good afternoon" }
        return "Good evening"
    }
}

// MARK: - Landscape + Ember

struct TevleLandscapeHeader: View {
    let speech: String
    var emberSize: CGFloat = 86
    var onCheckIn: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            ZStack(alignment: .bottom) {
                landscape
                HStack(alignment: .center, spacing: 10) {
                    EmberFlameAvatar(level: 4, size: emberSize, extraGlow: false)
                        .frame(width: emberSize, height: emberSize * 1.15)
                        .accessibilityLabel("Ember")
                    speechBubble
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 14)
                .padding(.bottom, 18)
            }
            .frame(height: 168)
            .clipShape(RoundedRectangle(cornerRadius: TevleRadius.card, style: .continuous))

            Button(action: onCheckIn) {
                HStack(spacing: 8) {
                    Text("Let's check in")
                    Image(systemName: "arrow.right")
                        .font(.system(size: 13, weight: .bold))
                }
            }
            .tevlePrimaryButton()
            .padding(.horizontal, 28)
            .offset(y: -18)
            .padding(.bottom, -8)
        }
        .padding(.bottom, 4)
    }

    private var speechBubble: some View {
        Text(speech)
            .font(.system(size: 14, weight: .medium, design: .rounded))
            .foregroundColor(TevlePalette.ink)
            .multilineTextAlignment(.leading)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .background(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(Color.white.opacity(0.94))
                    .shadow(color: Color.black.opacity(0.08), radius: 6, y: 2)
            )
            .overlay(alignment: .leading) {
                TevleBubbleTail()
                    .fill(Color.white.opacity(0.94))
                    .frame(width: 12, height: 12)
                    .offset(x: -6, y: 6)
            }
    }

    private var landscape: some View {
        ZStack(alignment: .bottom) {
            LinearGradient(
                colors: [TevlePalette.skyTop, TevlePalette.skyMid, Color(hex: "#F3E7D2")],
                startPoint: .top,
                endPoint: .bottom
            )
            TevleHillShape(peak: 0.42)
                .fill(TevlePalette.hillBack.opacity(0.85))
                .frame(height: 88)
                .offset(y: 8)
            TevleHillShape(peak: 0.62)
                .fill(TevlePalette.hillMid)
                .frame(height: 72)
            TevleHillShape(peak: 0.28)
                .fill(TevlePalette.hillFront)
                .frame(height: 52)
            HStack {
                TevlePineTree()
                    .frame(width: 22, height: 38)
                    .offset(x: 16, y: -18)
                Spacer()
                TevlePineTree()
                    .frame(width: 18, height: 30)
                    .offset(x: -22, y: -10)
                TevlePineTree()
                    .frame(width: 26, height: 44)
                    .offset(x: -8, y: -16)
            }
            .foregroundColor(TevlePalette.treeDark)
        }
    }
}

private struct TevleHillShape: Shape {
    var peak: CGFloat

    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: 0, y: rect.maxY))
        path.addQuadCurve(
            to: CGPoint(x: rect.maxX, y: rect.maxY),
            control: CGPoint(x: rect.width * peak, y: rect.minY)
        )
        path.closeSubpath()
        return path
    }
}

private struct TevlePineTree: View {
    var body: some View {
        VStack(spacing: 0) {
            Triangle()
                .fill(TevlePalette.treeDark)
                .frame(height: 12)
            Triangle()
                .fill(TevlePalette.treeDark)
                .frame(height: 14)
                .offset(y: -4)
            Triangle()
                .fill(TevlePalette.treeDark)
                .frame(height: 16)
                .offset(y: -8)
            Rectangle()
                .fill(Color(hex: "#5A3D2B"))
                .frame(width: 4, height: 8)
                .offset(y: -8)
        }
    }
}

private struct Triangle: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.midX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
        path.closeSubpath()
        return path
    }
}

private struct TevleBubbleTail: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.maxX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.minX, y: rect.midY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        path.closeSubpath()
        return path
    }
}

// MARK: - Tab bar

/// Metrics for the overlay tab bar, including the raised Log (+) button.
/// The home indicator is a separate system safe-area inset; this is the extra
/// clearance tab content needs above that so the last row can rest fully above
/// the bar.
enum TevleTabBarLayout {
    static let logButtonSize: CGFloat = 54
    static let logButtonLift: CGFloat = 10
    static let itemIconHeight: CGFloat = 24
    static let itemSpacing: CGFloat = 4
    static let labelHeight: CGFloat = 13
    static let barPaddingTop: CGFloat = 10
    static let barPaddingBottom: CGFloat = 6
    static let contentGap: CGFloat = 8

    static var rowHeight: CGFloat {
        max(itemIconHeight, logButtonSize) + itemSpacing + labelHeight
    }

    /// Height of the bar chrome above the home indicator, raised + included.
    static var barHeight: CGFloat {
        rowHeight + barPaddingTop + barPaddingBottom + logButtonLift
    }

    /// Extra bottom safe-area for tab roots.
    /// Ember chat applies this as stable composer padding (not the toggling
    /// environment inset) so the header does not jump when the keyboard appears.
    /// Do not apply on sheets — they cover the bar.
    static var contentClearance: CGFloat { barHeight + contentGap }
}

private struct TevleTabBarClearanceKey: EnvironmentKey {
    static let defaultValue: CGFloat = 0
}

extension EnvironmentValues {
    /// Extra bottom inset matching the overlay tab bar. `0` on sheets / keyboard.
    var tevleTabBarClearance: CGFloat {
        get { self[TevleTabBarClearanceKey.self] }
        set { self[TevleTabBarClearanceKey.self] = newValue }
    }
}

private struct TevleTabBarContentInsetModifier: ViewModifier {
    @Environment(\.tevleTabBarClearance) private var clearance

    func body(content: Content) -> some View {
        content.safeAreaInset(edge: .bottom, spacing: 0) {
            Rectangle()
                .fill(Color.clear)
                .frame(height: clearance)
                .accessibilityHidden(true)
                .allowsHitTesting(false)
        }
    }
}

extension View {
    /// Extra bottom safe area so scroll views and pinned footers clear
    /// `TevleTabBar`, including the raised Log button. No-op when clearance is 0.
    func tevleTabBarContentInset() -> some View {
        modifier(TevleTabBarContentInsetModifier())
    }

    func onTevleKeyboardVisibility(_ isVisible: Binding<Bool>) -> some View {
        self
            .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { _ in
                isVisible.wrappedValue = true
            }
            .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { _ in
                isVisible.wrappedValue = false
            }
    }

    /// Extra height the keyboard currently covers above this view's bottom safe area.
    /// Tracks interactive dismiss via `keyboardLayoutGuide` (unlike will-show/hide).
    func onTevleKeyboardOverlap(_ overlap: Binding<CGFloat>) -> some View {
        background {
            TevleKeyboardOverlapReader(overlap: overlap)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
    }
}

enum TevleKeyboard {
    static func dismiss() {
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
    }
}

/// Reads `keyboardLayoutGuide` so chat composers can follow the keyboard,
/// including interactive scroll-to-dismiss, without offsetting the whole screen.
private struct TevleKeyboardOverlapReader: UIViewRepresentable {
    @Binding var overlap: CGFloat

    func makeCoordinator() -> Coordinator {
        Coordinator(overlap: $overlap)
    }

    func makeUIView(context: Context) -> TevleKeyboardGuideView {
        let view = TevleKeyboardGuideView()
        view.onOverlapChange = { newValue, duration in
            context.coordinator.setOverlap(newValue, duration: duration)
        }
        return view
    }

    func updateUIView(_ uiView: TevleKeyboardGuideView, context: Context) {
        context.coordinator.overlap = $overlap
        uiView.onOverlapChange = { newValue, duration in
            context.coordinator.setOverlap(newValue, duration: duration)
        }
    }

    final class Coordinator {
        var overlap: Binding<CGFloat>

        init(overlap: Binding<CGFloat>) {
            self.overlap = overlap
        }

        func setOverlap(_ newValue: CGFloat, duration: TimeInterval) {
            guard abs(overlap.wrappedValue - newValue) > 0.5 else { return }
            let apply = { [weak self] in
                guard let self else { return }
                if duration > 0.01 {
                    withAnimation(.easeOut(duration: duration)) {
                        self.overlap.wrappedValue = newValue
                    }
                } else {
                    self.overlap.wrappedValue = newValue
                }
            }
            if Thread.isMainThread {
                apply()
            } else {
                DispatchQueue.main.async(execute: apply)
            }
        }
    }
}

private final class TevleKeyboardGuideView: UIView {
    var onOverlapChange: ((CGFloat, TimeInterval) -> Void)?
    private var didInstallGuide = false
    private var tokens: [NSObjectProtocol] = []

    override init(frame: CGRect) {
        super.init(frame: frame)
        isUserInteractionEnabled = false
        backgroundColor = .clear
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    deinit {
        tokens.forEach { NotificationCenter.default.removeObserver($0) }
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        installGuideIfNeeded()
        publishOverlap(duration: 0)
    }

    private func installGuideIfNeeded() {
        guard window != nil, !didInstallGuide else { return }
        didInstallGuide = true
        // A 1pt probe attached to the keyboard guide relayouts as it moves,
        // including interactive scroll-to-dismiss. Not pinned to our bottom,
        // so a hidden keyboard below this view cannot invert the constraint.
        let probe = UIView()
        probe.isHidden = true
        probe.isUserInteractionEnabled = false
        probe.translatesAutoresizingMaskIntoConstraints = false
        addSubview(probe)
        NSLayoutConstraint.activate([
            probe.leadingAnchor.constraint(equalTo: leadingAnchor),
            probe.widthAnchor.constraint(equalToConstant: 1),
            probe.heightAnchor.constraint(equalToConstant: 1),
            probe.topAnchor.constraint(equalTo: keyboardLayoutGuide.topAnchor)
        ])

        let center = NotificationCenter.default
        let names = [
            UIResponder.keyboardWillChangeFrameNotification,
            UIResponder.keyboardDidChangeFrameNotification,
            UIResponder.keyboardWillHideNotification
        ]
        for name in names {
            tokens.append(center.addObserver(forName: name, object: nil, queue: .main) { [weak self] note in
                let duration = (note.userInfo?[UIResponder.keyboardAnimationDurationUserInfoKey] as? NSNumber)?.doubleValue ?? 0
                self?.publishOverlap(duration: duration)
            })
        }
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        publishOverlap(duration: 0)
    }

    private func publishOverlap(duration: TimeInterval) {
        guard bounds.height > 1 else { return }
        let keyboardTop = keyboardLayoutGuide.layoutFrame.minY
        // How much of *this* view the keyboard covers. Hidden keyboard: 0.
        onOverlapChange?(max(0, bounds.maxY - keyboardTop), duration)
    }
}

struct TevleTabBar: View {
    @Binding var selectedTab: Int
    var incomingFoodCount: Int = 0
    var onLog: () -> Void

    var body: some View {
        HStack(alignment: .bottom, spacing: 0) {
            tabButton(tab: .today, title: "Today", systemImage: "sun.max")
            tabButton(tab: .food, title: "Food", systemImage: "fork.knife", badge: incomingFoodCount)
            logButton
            tabButton(tab: .progress, title: "Progress", systemImage: "chart.line.uptrend.xyaxis")
            tabButton(tab: .ember, title: "Ember", systemImage: "flame.fill")
        }
        .padding(.horizontal, 10)
        .padding(.top, TevleTabBarLayout.barPaddingTop)
        .padding(.bottom, TevleTabBarLayout.barPaddingBottom)
        .background(
            Rectangle()
                .fill(Color.white.opacity(0.96))
                .shadow(color: Color.black.opacity(0.06), radius: 8, y: -2)
                .ignoresSafeArea(edges: .bottom)
        )
    }

    private var logButton: some View {
        Button(action: onLog) {
            VStack(spacing: TevleTabBarLayout.itemSpacing) {
                ZStack {
                    Circle()
                        .fill(TevlePalette.sage)
                        .frame(width: TevleTabBarLayout.logButtonSize, height: TevleTabBarLayout.logButtonSize)
                        .shadow(color: TevlePalette.sage.opacity(0.28), radius: 8, y: 3)
                    Image(systemName: "plus")
                        .font(.system(size: 22, weight: .bold))
                        .foregroundColor(.white)
                }
                Text("Log")
                    .font(.system(size: 11, weight: .medium, design: .rounded))
                    .foregroundColor(TevlePalette.secondary)
            }
            .frame(maxWidth: .infinity)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Log")
        .offset(y: -TevleTabBarLayout.logButtonLift)
    }

    private func tabButton(tab: TevleTab, title: String, systemImage: String, badge: Int = 0) -> some View {
        let selected = selectedTab == tab.rawValue
        return Button {
            selectedTab = tab.rawValue
        } label: {
            VStack(spacing: TevleTabBarLayout.itemSpacing) {
                ZStack(alignment: .topTrailing) {
                    Image(systemName: systemImage)
                        .font(.system(size: 20, weight: selected ? .semibold : .regular))
                        .foregroundColor(selected ? TevlePalette.sage : TevlePalette.secondary)
                        .frame(height: TevleTabBarLayout.itemIconHeight)
                    if badge > 0 {
                        Text("\(min(badge, 9))")
                            .font(.system(size: 9, weight: .bold))
                            .foregroundColor(.white)
                            .padding(.horizontal, 4)
                            .padding(.vertical, 1)
                            .background(Capsule().fill(TevlePalette.peach))
                            .offset(x: 8, y: -6)
                    }
                }
                Text(title)
                    .font(.system(size: 11, weight: selected ? .semibold : .medium, design: .rounded))
                    .foregroundColor(selected ? TevlePalette.sage : TevlePalette.secondary)
            }
            .frame(maxWidth: .infinity)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

struct TevleSettingsRow: View {
    let icon: String
    let title: String
    var subtitle: String? = nil

    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: icon)
                .font(.system(size: 16, weight: .semibold))
                .foregroundColor(TevlePalette.sage)
                .frame(width: 22)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 16, weight: .semibold, design: .rounded))
                    .foregroundColor(TevlePalette.ink)
                if let subtitle {
                    Text(subtitle)
                        .font(.system(size: 13))
                        .foregroundColor(TevlePalette.secondary)
                }
            }
            Spacer()
            Image(systemName: "chevron.right")
                .font(.system(size: 12, weight: .semibold))
                .foregroundColor(TevlePalette.secondary.opacity(0.7))
        }
        .padding(.vertical, 4)
    }
}
