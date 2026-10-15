import SwiftUI

/// Card-style build picker used by onboarding, the existing-user sheet,
/// Goals, and Profile. Changing a later selection does not reset stats.
struct BuildPickerView: View {
    let selected: BuildKind?
    let onSelect: (BuildKind) -> Void
    @State private var infoBuild: BuildKind?

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            ForEach(BuildKind.pickable) { build in
                BuildPickerCard(
                    build: build,
                    isSelected: selected?.canonical == build,
                    onSelect: { onSelect(build) }
                )
                .overlay(alignment: .bottomTrailing) {
                    Button { infoBuild = build } label: {
                        Image(systemName: "info.circle")
                            .font(.system(size: 20, weight: .semibold))
                            .foregroundColor(EmberColors.ember)
                            .padding(12)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("About \(build.displayName)")
                }
            }
        }
        .sheet(item: $infoBuild) { build in
            HeroDetailSheet(build: build)
        }
    }
}

/// Companion card: art, NAME, headline, "Best for", and star ratings.
struct BuildPickerCard: View {
    let build: BuildKind
    let isSelected: Bool
    let onSelect: () -> Void

    var body: some View {
        Button(action: onSelect) {
            HStack(alignment: .top, spacing: 14) {
                art
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text(build.uppercaseName)
                            .font(.system(size: 20, weight: .heavy, design: .rounded))
                            .foregroundColor(EmberColors.cream)
                        Spacer(minLength: 4)
                        if isSelected {
                            Image(systemName: "checkmark.circle.fill")
                                .font(.title3)
                                .foregroundColor(EmberColors.ember)
                        }
                    }
                    Text(build.cardHeadline)
                        .font(.subheadline.weight(.semibold))
                        .foregroundColor(EmberColors.ember)
                    Text("Best for: " + build.bestFor.joined(separator: " • "))
                        .font(.caption)
                        .foregroundColor(EmberColors.cream.opacity(0.75))
                        .fixedSize(horizontal: false, vertical: true)
                    CompanionStarGrid(build: build)
                        .padding(.top, 2)
                }
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(EmberColors.lightPlum)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .strokeBorder(isSelected ? EmberColors.ember : Color.clear, lineWidth: 2)
            )
        }
        .buttonStyle(.plain)
        .accessibilityLabel(accessibilityLabel)
    }

    @ViewBuilder
    private var art: some View {
        if let name = build.heroImageName {
            Image(name)
                .resizable()
                .scaledToFit()
                .frame(width: 84, height: 104)
                .accessibilityHidden(true)
        }
    }

    private var accessibilityLabel: String {
        let stats = CharacterStat.allCases
            .map { "\($0.shortLabel) \(build.stars(for: $0)) stars" }
            .joined(separator: ", ")
        return "\(build.displayName), \(build.creatureTitle). \(build.cardHeadline). Best for \(build.bestFor.joined(separator: ", ")). \(stats)."
    }
}

/// STR ★★★★★ style rows, ordered STR VIT END AGI REC as in the spec.
struct CompanionStarGrid: View {
    let build: BuildKind
    static let order: [CharacterStat] = [.strength, .vitality, .endurance, .agility, .recovery]

    var body: some View {
        VStack(alignment: .leading, spacing: 1) {
            ForEach(Self.order) { stat in
                HStack(spacing: 6) {
                    Text(stat.shortLabel)
                        .font(.caption2.weight(.bold).monospaced())
                        .foregroundColor(EmberColors.cream.opacity(0.8))
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                        .fixedSize(horizontal: true, vertical: false)
                        .frame(width: 36, alignment: .leading)
                    Text(build.stars(for: stat).starString)
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                        .font(.caption)
                        .foregroundColor(EmberColors.ember)
                }
            }
        }
        .accessibilityHidden(true)
    }
}

private struct BuildPickerIcon: View {
    let iconName: String
    let isSelected: Bool

    var body: some View {
        ZStack {
            Circle()
                .fill(isSelected ? EmberColors.ember.opacity(0.22) : EmberColors.dusk)
                .frame(width: 44, height: 44)
            Image(systemName: iconName)
                .font(.system(size: 18, weight: .semibold))
                .foregroundColor(EmberColors.ember)
        }
        .accessibilityHidden(true)
    }
}

struct BuildPrimaryStatChips: View {
    let stats: [CharacterStat]
    let isMage: Bool

    var body: some View {
        HStack(spacing: 6) {
            if isMage {
                BuildStatChip(text: "ALL STATS")
            } else {
                ForEach(stats) { stat in
                    BuildStatChip(text: stat.shortLabel)
                }
            }
            Spacer(minLength: 0)
        }
    }
}

private struct BuildStatChip: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.caption.weight(.bold))
            .foregroundColor(EmberColors.ember)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(
                Capsule(style: .continuous)
                    .fill(EmberColors.ember.opacity(0.14))
            )
    }
}

/// Companion chooser sheet (onboarding fallback, Change Companion, Goals, Profile).
struct BuildChoiceSheet: View {
    @EnvironmentObject var characterManager: CharacterManager
    @Binding var isPresented: Bool
    let allowsSkip: Bool

    @State private var draft: BuildKind?

    var body: some View {
        NavigationView {
            ZStack {
                EmberColors.dusk.ignoresSafeArea()

                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        Text("Pick the hero who'll grow alongside you. You can switch anytime — XP, level, and stats stay.")
                            .font(.subheadline)
                            .foregroundColor(EmberColors.muted)
                            .fixedSize(horizontal: false, vertical: true)

                        BuildPickerView(selected: draft) { build in
                            draft = build
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 12)
                    .padding(.bottom, 24)
                }
            }
            .navigationTitle("Choose your hero")
            .navigationBarTitleDisplayMode(.inline)
            .toolbarColorScheme(.light, for: .navigationBar)
            .toolbarBackground(EmberColors.dusk, for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    if allowsSkip {
                        Button("Later") {
                            isPresented = false
                        }
                        .foregroundColor(EmberColors.cream)
                    }
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Save") {
                        if let draft {
                            characterManager.selectBuild(draft)
                            isPresented = false
                        }
                    }
                    .foregroundColor(draft == nil ? EmberColors.muted : EmberColors.ember)
                    .disabled(draft == nil)
                }
            }
            .onAppear {
                draft = characterManager.selectedBuild
            }
        }
    }
}
