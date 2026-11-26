import SwiftUI

/// Sleepy Ember mascot matching the Tevle app icon.
///
/// Default look is the transparent `EmberHero` cutout (already matches the
/// icon). Colorways, non-default moods, cosmetics, and level blaze are
/// overlays / modifiers on top of that raster.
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
            .scaleEffect(x: 1, y: blaze ? 1.045 : 1.0, anchor: .bottom)
            .scaleEffect(shouldAnimate && pulse ? 1.03 : 1.0)
            .shadow(
                color: Color(hex: outerHex(2)).opacity(0.35),
                radius: size * (blaze ? 0.10 : 0.08),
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
        .frame(width: size, height: size)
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
            .offset(y: size * 0.28)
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
                .offset(x: -size * 0.28, y: -size * 0.08)
                .opacity(sparkle ? 1 : 0.35)
            Circle()
                .fill(Color(hex: sparkHex(1)))
                .frame(width: max(3, size * 0.026), height: max(3, size * 0.026))
                .offset(x: size * 0.18, y: -size * 0.34)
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
            .offset(y: -size * 0.16)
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
        .frame(width: size, height: size)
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

// MARK: - Flame art (icon cutout)

/// Renders `EmberHero.png` (or the faceless variant + face overlay).
struct EmberFlameArt: View {
    var size: CGFloat
    var blaze: Bool
    var style: AvatarStyle
    var paletteOverride: CompanionPalette? = nil
    var eyeStyle: AvatarStyle.EyeStyle

    var body: some View {
        let colorway = EmberColorway.resolved(style: style, palette: paletteOverride)
        ZStack {
            Image(usesBakedFace ? "EmberHero" : "EmberHeroBlank")
                .resizable()
                .interpolation(.high)
                .scaledToFit()
                .emberColorway(colorway)
                .brightness(blaze ? 0.03 : 0)

            if !usesBakedFace {
                EmberFlameFaceOverlay(eyeStyle: eyeStyle)
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }

    /// Pixel-perfect icon face only when we are not recoloring or swapping mood.
    private var usesBakedFace: Bool {
        eyeStyle == .sleepy && !EmberColorway.resolved(style: style, palette: paletteOverride).enabled
    }
}

/// Eyes / mouth drawn in the 1024×1024 space of `EmberHero.png`.
private struct EmberFlameFaceOverlay: View {
    var eyeStyle: AvatarStyle.EyeStyle

    var body: some View {
        Canvas { context, canvasSize in
            let sx = canvasSize.width / 1024
            let sy = canvasSize.height / 1024
            func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
                CGPoint(x: x * sx, y: y * sy)
            }
            let face = Color(hex: EmberFlameFaceColor.olive)
            let stroke = max(26 * sx, 1.5)

            switch eyeStyle {
            case .sleepy:
                strokeUEye(context: context, p: p, cx: 390, color: face, width: stroke)
                strokeUEye(context: context, p: p, cx: 644, color: face, width: stroke)
            case .normal:
                fillDot(context: context, at: p(390, 636), rx: 9.5 * sx, ry: 11 * sy, color: face)
                fillDot(context: context, at: p(644, 636), rx: 9.5 * sx, ry: 11 * sy, color: face)
            case .wide:
                fillDot(context: context, at: p(390, 636), rx: 12 * sx, ry: 13.5 * sy, color: face)
                fillDot(context: context, at: p(644, 636), rx: 12 * sx, ry: 13.5 * sy, color: face)
                fillDot(context: context, at: p(394, 632), rx: 3.2 * sx, ry: 3.2 * sy, color: .white)
                fillDot(context: context, at: p(648, 632), rx: 3.2 * sx, ry: 3.2 * sy, color: .white)
            case .excited:
                strokeUEye(context: context, p: p, cx: 390, color: face, width: stroke * 0.95)
                strokeUEye(context: context, p: p, cx: 644, color: face, width: stroke * 0.95)
            }

            let mouthWidth: CGFloat = eyeStyle == .excited ? 78 : 64
            let mouthDrop: CGFloat = eyeStyle == .excited ? 40 : 34
            strokeArc(
                context: context,
                from: p(517 - mouthWidth, 714),
                to: p(517 + mouthWidth, 714),
                control: p(517, 714 + mouthDrop),
                color: face,
                width: stroke * (eyeStyle == .sleepy ? 1.0 : 0.92)
            )
        }
        .allowsHitTesting(false)
    }

    /// Icon sleepy eyes: downward-U (smiling closed lids), not ∩ eyebrows.
    private func strokeUEye(
        context: GraphicsContext,
        p: (CGFloat, CGFloat) -> CGPoint,
        cx: CGFloat,
        color: Color,
        width: CGFloat
    ) {
        strokeArc(
            context: context,
            from: p(cx - 50, 622),
            to: p(cx + 50, 622),
            control: p(cx, 658),
            color: color,
            width: width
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

/// Closed sleepy eyelid (U-shape, smiling). Shared with companion faces.
struct EmberSleepyLid: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.minY + rect.height * 0.22))
        path.addQuadCurve(
            to: CGPoint(x: rect.maxX, y: rect.minY + rect.height * 0.22),
            control: CGPoint(x: rect.midX, y: rect.maxY)
        )
        return path
    }
}

// MARK: - Colorways

private struct EmberColorway {
    var hueDegrees: Double
    var saturation: Double
    var brightness: Double
    var multiply: Color?
    var enabled: Bool

    static let classicHex = "#ff9a3c"

    static func resolved(style: AvatarStyle, palette: CompanionPalette?) -> EmberColorway {
        let tintHex = palette?.body ?? style.auraColor
        let classic = EmberHexHSB(hex: classicHex)
        let tint = EmberHexHSB(hex: tintHex)
        var hue = tint.h - classic.h
        if hue > 180 { hue -= 360 }
        if hue < -180 { hue += 360 }
        let hueDiff = min(abs(hue), 360 - abs(hue))
        let satDiff = abs(tint.s - classic.s)
        let briDiff = abs(tint.b - classic.b)
        let isClassicSkin = palette == nil && style.id == "classic"
        let closeToClassic = hueDiff < 12 && satDiff < 0.18 && briDiff < 0.18
        let enabled = !isClassicSkin && !closeToClassic

        let sat: Double
        let bright: Double
        var multiply: Color?
        if tint.s < 0.22 {
            sat = 0.16
            bright = 0.06
            multiply = Color(hex: tintHex)
        } else {
            sat = 1.0
            bright = (tint.b - classic.b) * 0.12
        }
        return EmberColorway(
            hueDegrees: hue,
            saturation: sat,
            brightness: bright,
            multiply: multiply,
            enabled: enabled
        )
    }
}

private struct EmberHexHSB {
    let h: Double
    let s: Double
    let b: Double

    init(hex: String) {
        let hex = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var int: UInt64 = 0
        Scanner(string: hex).scanHexInt64(&int)
        let r = Double((int >> 16) & 0xFF) / 255
        let g = Double((int >> 8) & 0xFF) / 255
        let bl = Double(int & 0xFF) / 255
        let maxv = max(r, g, bl)
        let minv = min(r, g, bl)
        let d = maxv - minv
        b = maxv
        s = maxv == 0 ? 0 : d / maxv
        if d == 0 {
            h = 0
        } else if maxv == r {
            h = (60 * ((g - bl) / d) + 360).truncatingRemainder(dividingBy: 360)
        } else if maxv == g {
            h = 60 * ((bl - r) / d) + 120
        } else {
            h = 60 * ((r - g) / d) + 240
        }
    }
}

private extension View {
    func emberColorway(_ colorway: EmberColorway) -> some View {
        self
            .hueRotation(.degrees(colorway.enabled && colorway.multiply == nil ? colorway.hueDegrees : 0))
            .saturation(colorway.enabled ? colorway.saturation : 1)
            .brightness(colorway.enabled ? colorway.brightness : 0)
            .colorMultiply(colorway.enabled ? (colorway.multiply ?? Color.white) : Color.white)
    }
}

// MARK: - Shapes (200×200, matching the square EmberHero PNG)

/// Two-lobe teardrop traced from the icon cutout: tall left tip, shorter
/// right tip with a deep notch, fully round bottom.
struct EmberFlameBodyShape: Shape {
    var blaze: Bool = false

    func path(in rect: CGRect) -> Path {
        let sx = rect.width / 200
        let sy = rect.height / 200
        let lift: CGFloat = blaze ? -4 : 0
        func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
            CGPoint(x: rect.minX + x * sx, y: rect.minY + (y + lift) * sy)
        }
        var path = Path()
        let tip = p(88.5, 18)
        path.move(to: tip)
        // Right side of the tall left tongue, down into the notch.
        path.addCurve(to: p(119.5, 73), control1: p(104, 28), control2: p(122, 52))
        // Up to the shorter right lobe.
        path.addCurve(to: p(133, 54), control1: p(124, 72), control2: p(128, 56))
        // Right outer edge down to the round bottom.
        path.addCurve(to: p(168.5, 129), control1: p(148, 62), control2: p(172, 96))
        path.addCurve(to: p(90, 191.5), control1: p(166, 168), control2: p(128, 194))
        // Left outer edge back up to the tall tip.
        path.addCurve(to: p(30, 133), control1: p(48, 188), control2: p(24, 160))
        path.addCurve(to: tip, control1: p(38, 88), control2: p(72, 42))
        path.closeSubpath()
        return path
    }
}

/// Detached leaf-shaped wisp on the upper right, above the notch.
struct EmberFlameWispShape: Shape {
    var blaze: Bool = false

    func path(in rect: CGRect) -> Path {
        let sx = rect.width / 200
        let sy = rect.height / 200
        let lift: CGFloat = blaze ? -4 : 0
        func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
            CGPoint(x: rect.minX + x * sx, y: rect.minY + (y + lift) * sy)
        }
        var path = Path()
        path.move(to: p(114.6, 7.6))
        path.addCurve(to: p(131.2, 35.8), control1: p(124, 10), control2: p(134, 22))
        path.addCurve(to: p(114.6, 7.6), control1: p(128, 50), control2: p(112, 22))
        path.closeSubpath()
        return path
    }
}

private struct EmberHornShape: Shape {
    var isLeft: Bool

    func path(in rect: CGRect) -> Path {
        let sx = rect.width / 200
        let sy = rect.height / 200
        func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
            CGPoint(x: rect.minX + x * sx, y: rect.minY + y * sy)
        }
        var path = Path()
        if isLeft {
            path.move(to: p(72, 42))
            path.addLine(to: p(62, 10))
            path.addLine(to: p(88, 32))
        } else {
            path.move(to: p(128, 58))
            path.addLine(to: p(148, 28))
            path.addLine(to: p(120, 52))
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

#Preview("Glacier") {
    ZStack {
        Color(hex: "#F6F0E6").ignoresSafeArea()
        EmberFlameAvatar(level: 5, size: 240, style: AvatarStyle.presets[1])
    }
}
