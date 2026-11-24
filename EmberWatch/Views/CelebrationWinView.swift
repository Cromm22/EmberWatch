import SwiftUI

/// Full-screen celebration matching the mock. Small XP / water events stay as bottom toasts.
struct CelebrationWinView: View {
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

                Text("A healthy choice is a win!")
                    .font(.system(size: 28, weight: .bold, design: .rounded))
                    .foregroundColor(TevlePalette.ink)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 28)

                Text(line)
                    .font(.system(size: 16, weight: .medium, design: .rounded))
                    .foregroundColor(TevlePalette.secondary)
                    .multilineTextAlignment(.center)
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
