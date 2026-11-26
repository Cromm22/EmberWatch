import SwiftUI
import UIKit
import Spine

/// Rounded build portrait. Uses aspect-fit in a frame that matches the
/// image's ratio so the full figure and companion stay in view.
struct BuildHeroPortrait: View {
    let imageName: String
    var width: CGFloat
    var cornerRadius: CGFloat = 16
    var accessibilityName: String
    /// Plays the Spine rig when one exists for this hero. Off for snapshots
    /// (Share card), which can't capture a Metal view.
    var animated: Bool = true
    var emberLevel: Int = 4
    var emberStyle: AvatarStyle = AvatarStyle.presets[0]
    var extraGlow: Bool = false
    var emberEyeOverride: AvatarStyle.EyeStyle? = nil

    @State private var spineReady = false

    var body: some View {
        Group {
            if imageName == "EmberHero" {
                EmberFlameAvatar(
                    level: emberLevel,
                    size: width,
                    style: emberStyle,
                    extraGlow: extraGlow,
                    showsAura: extraGlow,
                    eyeOverride: emberEyeOverride,
                    animate: animated && width >= 40
                )
            } else {
                Image(imageName)
                    .resizable()
                    .scaledToFit()
                    // 0.001, not 0: SwiftUI drops hit-testing on fully transparent
                    // views, and the Spine overlay ignores hits, so at 0 the hero
                    // stopped receiving taps once the rig was ready.
                    .opacity(spineReady ? 0.001 : 1)
                    .overlay {
                        if animated, let rig = HeroSpineRig.rig(for: imageName) {
                            HeroSpineView(rig: rig, onReady: { spineReady = true })
                        }
                    }
            }
        }
        .frame(width: width, height: portraitHeight)
        .id(imageName)
        .onChange(of: imageName) { _, _ in spineReady = false }
        .clipShape(RoundedRectangle(cornerRadius: imageName == "EmberHero" ? 0 : cornerRadius, style: .continuous))
        .contentShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
        .accessibilityLabel(accessibilityName)
    }

    private var portraitHeight: CGFloat {
        width / max(imageAspectRatio, 0.01)
    }

    private var imageAspectRatio: CGFloat {
        if imageName == "EmberHero" { return 1 / 1.22 }
        let fallback: CGFloat = 0.41
        guard let image = UIImage(named: imageName) else { return fallback }
        let size = image.size
        guard size.height > 0 else { return fallback }
        return size.width / size.height
    }
}

/// Spine runtime export for a hero. Static image stays as the fallback
/// until the skeleton loads (or forever, if the files are missing).
struct HeroSpineRig: Equatable {
    /// Heroes that are themselves the creature: no companion overlay, and a
    /// tap randomly flexes or celebrates.
    static let standaloneHeroes: Set<String> = ["EmberHero"]

    let atlas: String
    let skeleton: String
    let animation: String
    /// One-shot clip played when the hero first loads so motion is obvious.
    var greeting: String? = nil

    static func rig(for heroImageName: String) -> HeroSpineRig? {
        // Ember is the sleepy icon mascot (vector). The old Spine 3D flame
        // is kept in the bundle but is no longer the in-app character.
        _ = heroImageName
        return nil
    }
}

/// One-shot hero reactions. Posted by observers of app events; the animated
/// hero plays the clip once, then returns to its idle loop.
enum HeroAnimationCenter {
    static let notification = Notification.Name("HeroAnimationRequested")
    static let eat = "eat"
    static let workout = "workout"
    static let celebrate = "celebrate"
    static let levelUp = "level-up"
    static let flex = "flex"

    /// Latest request, so a hero that was off screen can play it on return.
    @MainActor static var pending: (name: String, at: Date)?

    @MainActor
    static func play(_ name: String) {
        pending = (name, Date())
        NotificationCenter.default.post(name: notification, object: nil, userInfo: ["name": name])
    }
}

struct HeroSpineView: View {
    let rig: HeroSpineRig
    var onReady: () -> Void

    @State private var controller: SpineController?
    @State private var isVisible = false

    var body: some View {
        Group {
            if let controller {
                SpineView(
                    from: .bundle(atlasFileName: rig.atlas, skeletonFileName: rig.skeleton),
                    controller: controller,
                    mode: .fit,
                    alignment: .center,
                    backgroundColor: .clear
                )
            } else {
                Color.clear
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .onReceive(NotificationCenter.default.publisher(for: HeroAnimationCenter.notification)) { note in
            guard isVisible, let name = note.userInfo?["name"] as? String else { return }
            HeroAnimationCenter.pending = nil
            playOnce(name)
        }
        .onDisappear { isVisible = false }
        .onAppear {
            isVisible = true
            if let pending = HeroAnimationCenter.pending, Date().timeIntervalSince(pending.at) < 120 {
                HeroAnimationCenter.pending = nil
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { playOnce(pending.name) }
            }
            guard controller == nil else { return }
            let animation = rig.animation
            let greeting = rig.greeting
            let ready = onReady
            var didPaint = false
            controller = SpineController(onInitialized: { controller in
                let data = controller.skeletonData
                let name: String? = data.findAnimation(name: animation) != nil
                    ? animation
                    : data.animations.first?.name
                if let greeting, data.findAnimation(name: greeting) != nil {
                    _ = controller.animationState.setAnimationByName(trackIndex: 0, animationName: greeting, loop: false)
                    if let name {
                        _ = controller.animationState.addAnimationByName(trackIndex: 0, animationName: name, loop: true, delay: 0)
                    }
                } else if let name {
                    _ = controller.animationState.setAnimationByName(trackIndex: 0, animationName: name, loop: true)
                }
            }, onAfterPaint: { _ in
                guard !didPaint else { return }
                didPaint = true
                DispatchQueue.main.async { ready() }
            })
        }
    }

    private func playOnce(_ name: String) {
        guard let controller, controller.drawable != nil else { return }
        guard controller.skeletonData.findAnimation(name: name) != nil else { return }
        let idle = controller.skeletonData.findAnimation(name: rig.animation) != nil ? rig.animation : nil
        _ = controller.animationState.setAnimationByName(trackIndex: 0, animationName: name, loop: false)
        if let idle {
            _ = controller.animationState.addAnimationByName(trackIndex: 0, animationName: idle, loop: true, delay: 0)
        }
    }
}

/// Main identity portrait: build hero art when present, otherwise companion or Ember flame.
struct PlayerPortraitView: View {
    var heroImageName: String?
    var heroAccessibilityName: String
    var size: CGFloat
    var heroCornerRadius: CGFloat = 16
    var extraGlow: Bool = false
    var hasChosenCompanion: Bool
    var species: CompanionSpecies
    var stage: CompanionStage
    var tier: ProgressionTier
    var equipped: [EquipmentSlot: EquipmentItem] = [:]
    var effectId: String? = nil
    var prestigeSkinId: String? = nil
    var level: Int
    var style: AvatarStyle
    var emoteId: String? = nil

    var body: some View {
        portraitBody
    }

    @ViewBuilder
    private var portraitBody: some View {
        if let heroImageName {
            BuildHeroPortrait(
                imageName: heroImageName,
                width: size,
                cornerRadius: heroCornerRadius,
                accessibilityName: heroAccessibilityName,
                emberLevel: level,
                emberStyle: style,
                extraGlow: extraGlow,
                emberEyeOverride: AvatarStyle.EyeStyle.fromEmote(emoteId)
            )
            .overlay(alignment: .bottomTrailing) {
                if showsHeroCompanion {
                    heroCompanion
                        .offset(x: size * 0.22, y: -size * 0.04)
                        .allowsHitTesting(false)
                }
            }
            .padding(.trailing, showsHeroCompanion ? size * 0.22 : 0)
        } else if hasChosenCompanion {
            CompanionAvatarView(
                species: species,
                stage: stage,
                tier: tier,
                size: size,
                extraGlow: extraGlow,
                equipped: equipped,
                effectId: effectId,
                prestigeSkinId: prestigeSkinId
            )
        } else {
            EmberFlameAvatar(
                level: level,
                size: size,
                style: style,
                extraGlow: extraGlow,
                eyeOverride: AvatarStyle.EyeStyle.fromEmote(emoteId)
            )
        }
    }

    /// The Engineer hero is itself the robot, so it stands alone.
    private var showsHeroCompanion: Bool {
        hasChosenCompanion && !HeroSpineRig.standaloneHeroes.contains(heroImageName ?? "")
    }

    @ViewBuilder
    private var heroCompanion: some View {
        if let art = species.artAssetName {
            CompanionArtImage(assetName: art, size: size * 0.5)
        } else {
            CompanionAvatarView(
                species: species,
                stage: stage,
                tier: tier,
                size: size * 0.5,
                extraGlow: false
            )
        }
    }
}
