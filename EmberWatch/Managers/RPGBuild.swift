import Foundation

/// Playable companions (docs/COMPANION_SPEC.md). Companions are the player's
/// main character. Raw values are the legacy build names so saved data keeps
/// decoding: warrior = Ember, assassin = Nyx, tank = Boulder, ranger = Willow,
/// mage = Orbit. `engineer` and `dragon` are retired builds kept decodable;
/// `canonical` migrates them (engineer → Orbit, dragon → Ember).
/// File-level / Sendable so Swift 6 does not isolate this on MainActor.
enum BuildKind: String, CaseIterable, Codable, Sendable, Identifiable {
    case warrior
    case assassin
    case tank
    case ranger
    case mage
    /// Retired: migrates to `.mage` (Orbit). Kept so saved raw values decode.
    case engineer
    /// Retired: migrates to `.warrior` (Ember). Kept so saved raw values decode.
    case dragon
    /// Retired: migrates to `.assassin` (Nyx). Kept so saved raw values decode.
    case vesper

    var id: String { rawValue }

    /// The five selectable companions, in picker order.
    static let pickable: [BuildKind] = [.warrior, .assassin, .tank, .ranger, .mage]

    /// Retired builds map onto their companion; everything else is itself.
    var canonical: BuildKind {
        switch self {
        case .engineer: return .mage
        case .dragon: return .warrior
        case .vesper: return .assassin
        default: return self
        }
    }

    /// Companion name (Ember, Nyx, Boulder, Willow, Orbit).
    var displayName: String {
        switch canonical {
        case .assassin: return "Nyx"
        case .tank: return "Boulder"
        case .ranger: return "Willow"
        case .mage: return "Orbit"
        case .vesper: return "Vesper"
        default: return "Ember"
        }
    }

    var uppercaseName: String { displayName.uppercased() }

    /// "The Dragon", "The Shadowcat", ...
    var creatureTitle: String {
        switch canonical {
        case .assassin: return "The Shadowcat"
        case .tank: return "The Golem"
        case .ranger: return "The Spirit Wolf"
        case .mage: return "The Robot"
        case .vesper: return "The Assassin"
        default: return "The Dragon"
        }
    }

    /// Element shown on the detail pill (Fire, Shadow, Stone, Spirit, Tech).
    var elementName: String {
        switch canonical {
        case .assassin: return "Shadow"
        case .tank: return "Stone"
        case .ranger: return "Spirit"
        case .mage: return "Tech"
        case .vesper: return "Shadow"
        default: return "Fire"
        }
    }

    var elementIcon: String {
        switch canonical {
        case .assassin: return "moon.fill"
        case .tank: return "mountain.2.fill"
        case .ranger: return "leaf.fill"
        case .mage: return "cpu.fill"
        case .vesper: return "moon.fill"
        default: return "flame.fill"
        }
    }

    /// Detail-screen subtitle: "The Fire Dragon", "The Shadow Cat", ...
    var elementTitle: String {
        switch canonical {
        case .assassin: return "The Shadow Cat"
        case .tank: return "The Stone Golem"
        case .ranger: return "The Spirit Wolf"
        case .mage: return "The Tech Robot"
        case .vesper: return "The Violet Assassin"
        default: return "The Fire Dragon"
        }
    }

    var rarityName: String { "Rare" }

    /// Legacy build role, shown as a subtitle.
    var roleName: String {
        switch canonical {
        case .assassin: return "Assassin"
        case .tank: return "Tank"
        case .ranger: return "Ranger"
        case .mage: return "Mage"
        case .vesper: return "Assassin"
        default: return "Warrior"
        }
    }

    /// Onboarding card headline, e.g. "🔥 Become Stronger".
    var cardHeadline: String {
        switch canonical {
        case .assassin: return "🌙 Get Lean & Quick"
        case .tank: return "🪨 Build Unbreakable Strength"
        case .ranger: return "🍃 Go the Distance"
        case .mage: return "⚙️ Optimize Every Day"
        case .vesper: return "🗡️ Train Fast & Sharp"
        default: return "🔥 Become Stronger"
        }
    }

    /// "Best for" focus list on the onboarding card.
    var bestFor: [String] {
        switch canonical {
        case .assassin: return ["Fat Loss", "Agility", "Conditioning"]
        case .tank: return ["Heavy Lifting", "Power", "Resilience"]
        case .ranger: return ["Cardio", "Steps", "Endurance"]
        case .mage: return ["Recovery", "Sleep", "Consistency"]
        case .vesper: return ["Speed", "Agility", "Conditioning"]
        default: return ["Strength", "Muscle", "Discipline"]
        }
    }

    /// One-line goal shown on picker cards and the Character sheet.
    var goalLine: String {
        "\(creatureTitle) · \(roleName)"
    }

    var summary: String {
        switch canonical {
        case .assassin:
            return "Lean and athletic. Mobility, movement variety, and conditioning grow fastest."
        case .tank:
            return "Heavy lifting, strength milestones, protein, and steady recovery."
        case .ranger:
            return "Cardio, steps, and conditioning, with mobility close behind."
        case .mage:
            return "Sleep, rest, and recovery habits lead, backed by steady nutrition."
        case .vesper:
            return "Quick, athletic training. Agility, movement variety, and conditioning grow fastest."
        default:
            return "Strength workouts, protein consistency, and progressive overload."
        }
    }

    var backstory: String {
        switch canonical {
        case .assassin:
            return "Nyx slipped out of the Moonlit Wilds the night the stars went quiet. Fast, curious, and impossible to pin down, she's spent years learning that the quickest path isn't always the straightest one.\n\nShe doesn't care how big your first step is. She cares that you keep moving—and she'll be right there in the shadows, cheering you on."
        case .tank:
            return "Boulder woke up at the foot of the Ironroot Mountains after a thousand years of sleep. Slow to start and impossible to knock over, he learned that real strength is built one heavy stone at a time.\n\nHe's patient, steady, and fiercely loyal. If you show up, Boulder shows up—every single time."
        case .ranger:
            return "Willow runs the trails of the Evergreen Reach, a spirit wolf who has never met a hill she didn't want to climb. She believes every journey, no matter how long, is just a lot of small steps strung together.\n\nShe's found a new trail partner in you, and she's ready to see how far you can go together."
        case .mage:
            return "Orbit was built in the Starforge Observatory to study the habits of heroes. Somewhere between the data and the late-night calculations, he discovered that rest and consistency are the real secret ingredients.\n\nNow he tracks, adjusts, and optimizes—with a surprisingly warm circuit board. He thinks you two make an excellent system."
        case .vesper:
            return "Vesper trained in the hidden halls of the Violet Order, where students learn that speed comes from practice, not luck. She was the quietest in her class and the hardest to catch.\n\nNow she moves through the world helping new heroes find their rhythm. She doesn't care where you start—only that you keep showing up."
        default:
            return "Ember hatched from an ancient egg found deep inside the Ashen Peaks, where dragons once trained alongside legendary warriors. Unlike the enormous dragons of old, Ember began small, impatient, and determined to prove that greatness isn't something you're born with—it's something you build.\n\nEvery challenge makes his scales tougher and his flame brighter. Ember is convinced that the user may be exactly the training partner he has been waiting for."
        }
    }

    /// First words after the player picks this companion.
    var introText: String {
        switch canonical {
        case .assassin:
            return "Psst—over here. I'm Nyx.\n\nI move fast, I land soft, and I never take the boring route. Every step, every stretch, every bit of movement makes us quicker.\n\nNo pressure, no perfect days required. Just keep moving with me, and we'll surprise everyone—especially ourselves."
        case .tank:
            return "Hello. I'm Boulder.\n\nI don't rush. I don't quit. Every rep we stack makes us a little harder to move.\n\nSome days will be heavy. That's fine—heavy is where strength comes from. Let's build something that lasts."
        case .ranger:
            return "Hi! I'm Willow!\n\nI love the open trail—every walk, every run, every step takes us somewhere new.\n\nWe don't have to be fast. We just have to keep going. Ready for our first adventure?"
        case .mage:
            return "Greetings. I'm Orbit.\n\nI've studied many heroes. The great ones weren't perfect—they were consistent. Good sleep, steady fuel, smart training.\n\nI'll help us track it all and find the next best step. Initializing our journey… now."
        case .vesper:
            return "You found me. Not many do. I'm Vesper.\n\nI've trained in the shadows for years, and here's the secret: there isn't one. Quick feet, steady breath, a little more each day.\n\nMiss a day? No problem. The next quest starts now. Let's move."
        default:
            return "Hey! I'm Ember.\n\nI've spent my whole life hearing stories about legendary dragons and the heroes who fought beside them. I'm not a legend yet—but no journey starts that way.\n\nEvery workout we finish, every goal we hit, and every day we show up makes us stronger.\n\nI have a feeling you and I are going to do some incredible things together."
        }
    }

    var iconName: String {
        switch canonical {
        case .assassin: return "moon.stars.fill"
        case .tank: return "mountain.2.fill"
        case .ranger: return "pawprint.fill"
        case .mage: return "cpu.fill"
        case .vesper: return "sparkles"
        default: return "flame.fill"
        }
    }

    /// Home / Character sheet portrait. Ember and Orbit have Spine rigs
    /// (fire_dragon, robot_companion); the others use static companion art.
    /// Human hero art (WarriorHero, etc.) is reserved for Phase 3 NPC trainers.
    var heroImageName: String? {
        switch canonical {
        case .assassin: return "CompanionShadowcat"
        case .tank: return "CompanionGolem"
        case .ranger: return "CompanionSpiritWolf"
        case .mage: return "EngineerHero"
        case .vesper: return "VesperHero"
        default: return "DrakebornHero"
        }
    }

    /// Spec star ratings (1–5) per stat.
    var starRatings: [CharacterStat: Int] {
        switch canonical {
        case .assassin:
            return [.strength: 3, .vitality: 3, .endurance: 4, .agility: 5, .recovery: 4]
        case .tank:
            return [.strength: 5, .vitality: 5, .endurance: 3, .agility: 1, .recovery: 4]
        case .ranger:
            return [.strength: 3, .vitality: 4, .endurance: 5, .agility: 5, .recovery: 3]
        case .mage:
            return [.strength: 2, .vitality: 4, .endurance: 3, .agility: 3, .recovery: 5]
        case .vesper:
            return [.strength: 3, .vitality: 3, .endurance: 4, .agility: 5, .recovery: 4]
        default:
            return [.strength: 5, .vitality: 4, .endurance: 3, .agility: 2, .recovery: 3]
        }
    }

    func stars(for stat: CharacterStat) -> Int {
        starRatings[stat] ?? 3
    }

    /// Five-star stats are the companion's primaries.
    var primaryStats: [CharacterStat] {
        CharacterStat.allCases.filter { stars(for: $0) == 5 }
    }

    var recommendedBehaviors: [String] {
        switch canonical {
        case .assassin:
            return ["Mobility / flexibility", "Movement variety", "Conditioning", "Rest days"]
        case .tank:
            return ["Heavy lifting", "Protein", "Strength milestones", "Recovery"]
        case .ranger:
            return ["Cardio", "Steps", "Mobility", "Hydration"]
        case .mage:
            return ["Sleep", "Rest / recovery", "Hydration", "Steady nutrition"]
        case .vesper:
            return ["Agility / mobility", "Intervals", "Movement variety", "Rest days"]
        default:
            return ["Strength workouts", "Protein consistency", "Progressive overload"]
        }
    }

    func isPrimary(_ stat: CharacterStat) -> Bool {
        stars(for: stat) == 5
    }

    /// Star rating → growth weight. 5★ keeps the old primary bonus,
    /// 3★ is neutral, lower ratings grow a little slower.
    func multiplier(for stat: CharacterStat) -> Double {
        switch stars(for: stat) {
        case 5: return StatRules.primaryStatMultiplier
        case 4: return 1.25
        case 3: return 1.0
        case 2: return 0.85
        default: return 0.75
        }
    }

    /// Parses a stored raw value and migrates retired builds.
    static func parse(_ raw: String?) -> BuildKind? {
        guard let raw, !raw.isEmpty else { return nil }
        return BuildKind(rawValue: raw)?.canonical
    }
}

extension Int {
    /// "★★★★☆" for a 1–5 rating.
    var starString: String {
        let n = Swift.max(0, Swift.min(5, self))
        return String(repeating: "★", count: n) + String(repeating: "☆", count: 5 - n)
    }
}
