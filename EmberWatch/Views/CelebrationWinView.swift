import SwiftUI

/// Headlines for the Today's focus completion celebration.
/// Picks at random and never repeats the previous phrase.
enum FocusCelebrationHeadlines {
    static let phrases = [
        "A healthy choice is a win!",
        "One more box checked. You're on a roll!",
        "Look at you go. That's progress!",
        "Small steps, big glow. Nice work!",
        "You showed up for yourself today.",
        "That's how habits are built. Keep it up!",
        "Ember's proud of you!",
        "Momentum looks good on you.",
        "Done and done. What's next?",
        "Crushed it. Ember's doing a happy dance!",
    ]

    static let lastHeadlineKey = "tevle.focus.celebration.lastHeadline"

    static func next(defaults: UserDefaults = .standard) -> String {
        let last = defaults.string(forKey: lastHeadlineKey)
        let pool = phrases.filter { $0 != last }
        let choice = pool.randomElement() ?? phrases[0]
        defaults.set(choice, forKey: lastHeadlineKey)
        return choice
    }
}

/// Full-screen celebration matching the mock. Small XP / water events stay as bottom toasts.
struct CelebrationWinView: View {
    var headline: String = "A healthy choice is a win!"
    var line: String
    var onDismiss: () -> Void

    var body: some View {
        ZStack {
            LinearGradient(
                colors: [TevlePalette.skyTop, TevlePalette.canvas, Color(hex: "#E8F0E4")],
                startPoint: .top,
                endPoint: .bottom
            )
            .ignoresSafeArea()

            VStack(spacing: 18) {
                Spacer()
                EmberFlameAvatar(level: 5, size: 140, extraGlow: true)
                    .frame(height: 170)
                    .accessibilityHidden(true)

                Text(headline)
                    .font(.system(size: 28, weight: .bold, design: .rounded))
                    .foregroundColor(TevlePalette.ink)
                    .multilineTextAlignment(.center)
                    .lineSpacing(2)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity)
                    .padding(.horizontal, 28)

                Text(line)
                    .font(.system(size: 16, weight: .medium, design: .rounded))
                    .foregroundColor(TevlePalette.secondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity)
                    .padding(.horizontal, 32)

                Spacer()

                Button("Awesome!", action: onDismiss)
                    .tevlePrimaryButton()
                    .padding(.horizontal, 40)
                    .padding(.bottom, 36)
            }
        }
    }
}
