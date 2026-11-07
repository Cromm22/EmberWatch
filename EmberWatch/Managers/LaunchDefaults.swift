import Foundation

/// Values applied when a first launch (or a legacy install) is missing data
/// that used to be collected during onboarding. Existing stored values are
/// preserved; Home is never gated on a walkthrough.
enum LaunchDefaults {
    static let defaultAvatarId = "classic"
    static let unnamedDisplayName = "Your Ember"
    static let defaultBuild = BuildKind.warrior

    /// Keep a saved flame if it is still in the catalog; otherwise Classic.
    static func resolvedAvatarId(_ stored: String?, validIds: Set<String>) -> String {
        guard let stored, validIds.contains(stored) else { return defaultAvatarId }
        return stored
    }

    /// Ember is currently the only playable hero (`BuildKind.pickable`).
    /// Missing and legacy stored builds all resolve to Ember so Home is not
    /// blocked on a first-run picker. XP, level, and stats are not reset.
    static func resolvedBuild(storedRaw: String?) -> BuildKind {
        if BuildKind.parse(storedRaw) != nil {
            return .warrior
        }
        return defaultBuild
    }

    /// Keep a saved companion; if none, pair the default for the resolved build.
    static func resolvedCompanion(storedRaw: String?, build: BuildKind) -> CompanionSpecies {
        CompanionSpecies.parse(storedRaw) ?? CompanionSpecies.defaultPairing(for: build)
    }

    static func displayName(emberName: String) -> String {
        let trimmed = emberName.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? unnamedDisplayName : trimmed
    }
}
