import SwiftUI

/// Sleepy Ember mascot matching the Tevle app icon: a soft teardrop flame,
/// left inner sheen, detached upper-right wisp, closed-eye smile, no outline.
struct EmberFlameAvatar: View {
    var level: Int = 1
    var size: CGFloat = 220
    var style: AvatarStyle = AvatarStyle.presets[0]
    /// Cosmetic "Ember Glow" unlock — stronger aura bloom (status only).
    var extraGlow: Bool = false
    /// Soft ground aura. Off when nested inside `CompanionAvatarView`.
    var showsAura: Bool = true
    /// Optional companion prestige recolor.
    var paletteOverride: CompanionPalette? = nil
    /// Optional expression override (shop emotes / mood). Nil uses `style.eyeStyle`.
    var eyeOverride: AvatarStyle.EyeStyle? = nil
    /// When set, overrides level-based blaze.
    var forceBlaze: Bool? = nil
    var animate: Bool? = nil

    @State private var pulse = false
    @State private var sparkle = false

    private var blaze: Bool { forceBlaze ?? (style.forceBlaze || level >= 5) }
    private var shouldAnimate: Bool { animate ?? (size >= 44) }
    private var showAuraNow: Bool { showsAura && size >= 48 }

    private var resolvedEye: AvatarStyle.EyeStyle { eyeOverride ?? style.eyeStyle }

    var body: some View {
        let frameW = size
        let frameH = size * 1.22
        ZStack {
            if showAuraNow {
                aura
            }
            EmberFlameArt(
                size: size,
                blaze: blaze,
                style: style,
                paletteOverride: paletteOverride,
                eyeStyle: resolvedEye
            )
            .scaleEffect(shouldAnimate && pulse ? 1.03 : 1.0)
            .shadow(
                color: Color(hex: outerHex(2)).opacity(0.35),
                radius: size * 0.08,
                y: size * 0.04
            )

            if style.hasSideSparks || extraGlow {
                sparks
            }
            if style.hasCirclet {
                circlet
            }
            if style.hasHorns {
                horns
            }
        }
        .frame(width: frameW, height: frameH)
        .onAppear {
            guard shouldAnimate else { return }
            withAnimation(.easeInOut(duration: 2.2).repeatForever(autoreverses: true)) {
                pulse = true
            }
            withAnimation(.easeInOut(duration: 1.4).repeatForever(autoreverses: true)) {
                sparkle = true
            }
        }
        .accessibilityLabel("Ember")
    }

    private var aura: some View {
        Ellipse()
            .fill(
                RadialGradient(
                    colors: [
                        Color(hex: auraHex).opacity(extraGlow ? 0.85 : 0.45),
                        Color(hex: auraHex).opacity(extraGlow ? 0.32 : 0.14),
                        Color.clear
                    ],
                    center: .center,
                    startRadius: 8,
                    endRadius: size * (extraGlow ? 0.72 : 0.52)
                )
            )
            .frame(
                width: size * (extraGlow ? 1.12 : 0.88),
                height: size * (extraGlow ? 0.58 : 0.42)
            )
            .offset(y: size * 0.30)
            .blur(radius: extraGlow ? 26 : 16)
            .scaleEffect(pulse ? 1.08 : 0.94)
            .opacity(pulse ? 0.9 : 0.62)
            .accessibilityHidden(true)
    }

    private var sparks: some View {
        ZStack {
            Circle()
                .fill(Color(hex: sparkHex(0)))
                .frame(width: max(4, size * 0.035), height: max(4, size * 0.035))
                .offset(x: -size * 0.30, y: -size * 0.18)
                .opacity(sparkle ? 1 : 0.35)
            Circle()
                .fill(Color(hex: sparkHex(1)))
                .frame(width: max(3, size * 0.026), height: max(3, size * 0.026))
                .offset(x: size * 0.32, y: -size * 0.22)
                .opacity(sparkle ? 0.4 : 1)
        }
        .accessibilityHidden(true)
    }

    private var circlet: some View {
        Circle()
            .stroke(
                LinearGradient(
                    colors: [
                        Color(hex: sparkHex(0)).opacity(0.85),
                        Color(hex: sparkHex(1)).opacity(0.4)
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                ),
                lineWidth: max(1.6, size * 0.012)
            )
            .frame(width: size * 0.30, height: size * 0.30)
            .offset(y: -size * 0.34)
            .rotationEffect(.degrees(sparkle ? 6 : -6))
            .accessibilityHidden(true)
    }

    private var horns: some View {
        ZStack {
            EmberHornShape(isLeft: true)
                .fill(Color(hex: outerHex(2)))
            EmberHornShape(isLeft: false)
                .fill(Color(hex: outerHex(2)))
        }
        .frame(width: size, height: size * 1.22)
        .opacity(0.92)
        .accessibilityHidden(true)
    }

    private func outerHex(_ index: Int) -> String {
        let colors = resolvedOuter
        return colors[min(index, colors.count - 1)]
    }

    private var resolvedOuter: [String] {
        if let paletteOverride {
            return [paletteOverride.belly, paletteOverride.body, paletteOverride.accent, paletteOverride.accent]
        }
        return style.outerColors
    }

    private var auraHex: String {
        paletteOverride?.aura ?? style.auraColor
    }

    private func sparkHex(_ index: Int) -> String {
        if let paletteOverride {
            return index == 0 ? paletteOverride.belly : paletteOverride.body
        }
        let colors = style.sparkColors
        return colors[min(index, colors.count - 1)]
    }
}

// MARK: - Flame art

/// Vector flame + face in a 200×248 design space.
struct EmberFlameArt: View {
    var size: CGFloat
    var blaze: Bool
    var style: AvatarStyle
    var paletteOverride: CompanionPalette? = nil
    var eyeStyle: AvatarStyle.EyeStyle

    var body: some View {
        let w = size
        let h = size * 1.24
        Canvas { context, canvasSize in
            let sx = canvasSize.width / 200
            let sy = canvasSize.height / 248
            func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
                CGPoint(x: x * sx, y: y * sy)
            }

            let outer = resolvedOuter
            let inner = resolvedInner
            let core = resolvedCore

            let bodyPath = EmberFlameBodyShape(blaze: blaze).path(
                in: CGRect(origin: .zero, size: canvasSize)
            )
            let wispPath = EmberFlameWispShape(blaze: blaze).path(
                in: CGRect(origin: .zero, size: canvasSize)
            )

            let bodyGradient = Gradient(stops: [
                .init(color: Color(hex: core[0]), location: 0),
                .init(color: Color(hex: inner[0]), location: 0.28),
                .init(color: Color(hex: outer[1]), location: 0.62),
                .init(color: Color(hex: outer[2]), location: 1)
            ])
            let glowCenter = p(98, 172)
            let glowRadius = (blaze ? 102 : 94) * sx

            context.fill(
                bodyPath,
                with: .radialGradient(bodyGradient, center: glowCenter, startRadius: 0, endRadius: glowRadius)
            )
            context.fill(
                wispPath,
                with: .linearGradient(
                    Gradient(colors: [Color(hex: outer[1]), Color(hex: outer[2])]),
                    startPoint: p(128, 6),
                    endPoint: p(142, 56)
                )
            )

            // Soft left-side inner sheen (the icon's lighter tongue).
            let sheen = EmberFlameSheenShape().path(in: CGRect(origin: .zero, size: canvasSize))
            var sheenContext = context
            sheenContext.clip(to: bodyPath)
            sheenContext.fill(
                sheen,
                with: .linearGradient(
                    Gradient(colors: [
                        Color(hex: core[0]).opacity(0.70),
                        Color(hex: inner[1]).opacity(0.18),
                        Color.clear
                    ]),
                    startPoint: p(70, 70),
                    endPoint: p(130, 190)
                )
            )

            drawFace(context: context, p: p, sx: sx, sy: sy)
        }
        .frame(width: w, height: h)
        .accessibilityHidden(true)
    }

    private var resolvedOuter: [String] {
        if let paletteOverride {
            return [paletteOverride.belly, paletteOverride.body, paletteOverride.accent, paletteOverride.accent]
        }
        return style.outerColors
    }

    private var resolvedInner: [String] {
        if let paletteOverride {
            return [paletteOverride.belly, paletteOverride.body, paletteOverride.body]
        }
        return style.innerColors
    }

    private var resolvedCore: [String] {
        if let paletteOverride {
            return ["#fff8dc", paletteOverride.belly, paletteOverride.body]
        }
        return style.coreColors
    }

    private func drawFace(
        context: GraphicsContext,
        p: (CGFloat, CGFloat) -> CGPoint,
        sx: CGFloat,
        sy: CGFloat
    ) {
        let face = Color(hex: EmberFlameFaceColor.olive)
        let stroke = max(2.4 * sx, 1.15)
        let eyeY: CGFloat = 158
        let leftX: CGFloat = 71
        let rightX: CGFloat = 129

        switch eyeStyle {
        case .sleepy:
            strokeArc(
                context: context,
                from: p(leftX - 15, eyeY + 3),
                to: p(leftX + 15, eyeY + 3),
                control: p(leftX, eyeY - 9),
                color: face,
                width: stroke * 1.15
            )
            strokeArc(
                context: context,
                from: p(rightX - 15, eyeY + 3),
                to: p(rightX + 15, eyeY + 3),
                control: p(rightX, eyeY - 9),
                color: face,
                width: stroke * 1.15
            )
        case .normal:
            fillDot(context: context, at: p(leftX, eyeY), rx: 5.2 * sx, ry: 6.2 * sy, color: face)
            fillDot(context: context, at: p(rightX, eyeY), rx: 5.2 * sx, ry: 6.2 * sy, color: face)
        case .wide:
            fillDot(context: context, at: p(leftX, eyeY), rx: 6.4 * sx, ry: 7.4 * sy, color: face)
            fillDot(context: context, at: p(rightX, eyeY), rx: 6.4 * sx, ry: 7.4 * sy, color: face)
            fillDot(context: context, at: p(leftX + 1.6, eyeY - 1.4), rx: 1.6 * sx, ry: 1.6 * sy, color: .white)
            fillDot(context: context, at: p(rightX + 1.6, eyeY - 1.4), rx: 1.6 * sx, ry: 1.6 * sy, color: .white)
        case .excited:
            strokeArc(
                context: context,
                from: p(leftX - 14, eyeY + 6),
                to: p(leftX + 14, eyeY + 6),
                control: p(leftX, eyeY - 10),
                color: face,
                width: stroke
            )
            strokeArc(
                context: context,
                from: p(rightX - 14, eyeY + 6),
                to: p(rightX + 14, eyeY + 6),
                control: p(rightX, eyeY - 10),
                color: face,
                width: stroke
            )
        }

        let mouthWidth: CGFloat = eyeStyle == .excited ? 20 : 16
        let mouthDrop: CGFloat = eyeStyle == .excited ? 14 : 11
        strokeArc(
            context: context,
            from: p(100 - mouthWidth, 186),
            to: p(100 + mouthWidth, 186),
            control: p(100, 186 + mouthDrop),
            color: face,
            width: stroke * (eyeStyle == .sleepy ? 1.05 : 0.95)
        )
    }

    private func strokeArc(
        context: GraphicsContext,
        from: CGPoint,
        to: CGPoint,
        control: CGPoint,
        color: Color,
        width: CGFloat
    ) {
        var path = Path()
        path.move(to: from)
        path.addQuadCurve(to: to, control: control)
        context.stroke(path, with: .color(color), style: StrokeStyle(lineWidth: width, lineCap: .round))
    }

    private func fillDot(
        context: GraphicsContext,
        at center: CGPoint,
        rx: CGFloat,
        ry: CGFloat,
        color: Color
    ) {
        let rect = CGRect(x: center.x - rx, y: center.y - ry, width: rx * 2, height: ry * 2)
        context.fill(Path(ellipseIn: rect), with: .color(color))
    }
}

enum EmberFlameFaceColor {
    static let olive = "#5F542B"
}

/// Closed sleepy eyelid (n-shape). Shared with companion faces.
struct EmberSleepyLid: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.midY + rect.height * 0.18))
        path.addQuadCurve(
            to: CGPoint(x: rect.maxX, y: rect.midY + rect.height * 0.18),
            control: CGPoint(x: rect.midX, y: rect.minY)
        )
        return path
    }
}

// MARK: - Shapes (200×248)

/// Main teardrop, left-leaning tip, concave under the right wisp.
struct EmberFlameBodyShape: Shape {
    var blaze: Bool = false

    func path(in rect: CGRect) -> Path {
        let sx = rect.width / 200
        let sy = rect.height / 248
        let tipY: CGFloat = blaze ? 4 : 10
        func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
            CGPoint(x: rect.minX + x * sx, y: rect.minY + y * sy)
        }
        var path = Path()
        let tip = p(82, tipY + 6)
        path.move(to: tip)
        // Left outer: stays relatively vertical under the tip, then balloons.
        path.addCurve(to: p(22, 118), control1: p(72, 42), control2: p(44, 82))
        path.addCurve(to: p(4, 186), control1: p(4, 148), control2: p(-2, 168))
        path.addCurve(to: p(100, 248), control1: p(12, 224), control2: p(52, 250))
        path.addCurve(to: p(196, 180), control1: p(150, 248), control2: p(204, 218))
        path.addCurve(to: p(138, 62), control1: p(192, 136), control2: p(170, 92))
        path.addCurve(to: tip, control1: p(120, 42), control2: p(100, 22))
        path.closeSubpath()
        return path
    }
}

/// Detached leaf-shaped wisp on the upper right.
struct EmberFlameWispShape: Shape {
    var blaze: Bool = false

    func path(in rect: CGRect) -> Path {
        let sx = rect.width / 200
        let sy = rect.height / 248
        func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
            CGPoint(x: rect.minX + x * sx, y: rect.minY + y * sy)
        }
        let top: CGFloat = blaze ? 0 : 2
        var path = Path()
        path.move(to: p(128, top))
        path.addCurve(to: p(148, 32), control1: p(134, 8), control2: p(146, 16))
        path.addCurve(to: p(138, 58), control1: p(150, 44), control2: p(146, 56))
        path.addCurve(to: p(128, top), control1: p(126, 44), control2: p(124, 18))
        path.closeSubpath()
        return path
    }
}

/// Soft inner tongue sheen, clipped to the body.
private struct EmberFlameSheenShape: Shape {
    func path(in rect: CGRect) -> Path {
        let sx = rect.width / 200
        let sy = rect.height / 248
        func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
            CGPoint(x: rect.minX + x * sx, y: rect.minY + y * sy)
        }
        var path = Path()
        path.move(to: p(84, 28))
        path.addCurve(to: p(118, 120), control1: p(102, 48), control2: p(122, 84))
        path.addCurve(to: p(64, 196), control1: p(114, 158), control2: p(92, 192))
        path.addCurve(to: p(36, 120), control1: p(36, 176), control2: p(28, 144))
        path.addCurve(to: p(84, 28), control1: p(46, 72), control2: p(64, 38))
        path.closeSubpath()
        return path
    }
}

private struct EmberHornShape: Shape {
    var isLeft: Bool

    func path(in rect: CGRect) -> Path {
        let sx = rect.width / 200
        let sy = rect.height / 248
        func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
            CGPoint(x: rect.minX + x * sx, y: rect.minY + y * sy)
        }
        var path = Path()
        if isLeft {
            path.move(to: p(58, 52))
            path.addLine(to: p(42, 18))
            path.addLine(to: p(70, 44))
        } else {
            path.move(to: p(142, 52))
            path.addLine(to: p(160, 18))
            path.addLine(to: p(130, 44))
        }
        path.closeSubpath()
        return path
    }
}

/// Stroke-only silhouette (body + wisp) for level-up / growth art.
struct EmberFlameOutlineShape: Shape {
    var blaze: Bool = false

    func path(in rect: CGRect) -> Path {
        var path = EmberFlameBodyShape(blaze: blaze).path(in: rect)
        path.addPath(EmberFlameWispShape(blaze: blaze).path(in: rect))
        return path
    }
}

/// Beginner outline beside a larger powerful outline — reads as Ember growth.
struct EmberGrowthOutlineIcon: View {
    private let tealAccent = Color(hex: "#2dd4bf")

    var body: some View {
        HStack(alignment: .bottom, spacing: 18) {
            EmberFlameOutlineShape(blaze: false)
                .stroke(
                    EmberColors.ember.opacity(0.9),
                    style: StrokeStyle(lineWidth: 2.25, lineCap: .round, lineJoin: .round)
                )
                .frame(width: 36, height: 44)

            EmberFlameOutlineShape(blaze: true)
                .stroke(
                    LinearGradient(
                        colors: [EmberColors.ember, tealAccent],
                        startPoint: .top,
                        endPoint: .bottomTrailing
                    ),
                    style: StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round)
                )
                .frame(width: 72, height: 88)
                .shadow(color: EmberColors.ember.opacity(0.35), radius: 14, y: 4)
                .shadow(color: tealAccent.opacity(0.2), radius: 10, y: 2)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Ember growing from beginner to full power")
    }
}

/// Compact Ember for tabs, FABs, and chat bubbles.
struct EmberHeroArt: View {
    var size: CGFloat
    var level: Int = 4
    var style: AvatarStyle = AvatarStyle.presets[0]
    var extraGlow: Bool = false
    var showsAura: Bool = false
    var paletteOverride: CompanionPalette? = nil

    var body: some View {
        EmberFlameAvatar(
            level: level,
            size: size,
            style: style,
            extraGlow: extraGlow,
            showsAura: showsAura,
            paletteOverride: paletteOverride,
            animate: size >= 40
        )
    }
}

#Preview("Classic") {
    ZStack {
        Color(hex: "#F6F0E6").ignoresSafeArea()
        EmberFlameAvatar(level: 1, size: 240)
    }
}

#Preview("Blaze") {
    ZStack {
        Color(hex: "#F6F0E6").ignoresSafeArea()
        EmberFlameAvatar(level: 8, size: 240, extraGlow: true)
    }
}
