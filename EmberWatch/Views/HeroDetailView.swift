import SwiftUI

/// Per-hero detail screen, matched to docs/mocks/companion-detail-v1.png.
/// Active hero shows live level and stats; others show base star stats.
struct HeroDetailView: View {
    let build: BuildKind
    @EnvironmentObject var characterManager: CharacterManager
    @EnvironmentObject var levelManager: LevelManager
    @Environment(\.dismiss) private var dismiss

    @State private var tab: HeroDetailTab = .overview
    @State private var renaming = false
    @State private var nameDraft = ""
    @ObservedObject private var names = HeroNameStore.shared
    @State private var confirmSwitch = false

    private var hero: BuildKind { build.canonical }
    private var isActive: Bool { characterManager.selectedBuild?.canonical == hero }
    private var shownName: String { names.name(for: hero) }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                art
                header
                    .padding(.horizontal, 20)
                pills
                    .padding(.horizontal, 20)
                    .padding(.top, 16)
                tabBar
                    .padding(.top, 20)
                tabContent
                    .padding(.horizontal, 20)
                    .padding(.top, 18)
                    .padding(.bottom, 32)
            }
        }
        .background(HeroDetailPalette.background.ignoresSafeArea())
        .navigationBarTitleDisplayMode(.inline)
        .navigationBarBackButtonHidden(true)
        .toolbar {
            ToolbarItem(placement: .navigationBarLeading) {
                Button { dismiss() } label: {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 20, weight: .semibold))
                        .foregroundColor(HeroDetailPalette.ink)
                }
                .accessibilityLabel("Back")
            }
            ToolbarItem(placement: .principal) {
                Text(shownName)
                    .font(.system(size: 18, weight: .bold))
                    .foregroundColor(HeroDetailPalette.ink)
            }
            ToolbarItem(placement: .navigationBarTrailing) {
                Button {
                    if !isActive { confirmSwitch = true }
                } label: {
                    Image(systemName: isActive ? "heart.fill" : "heart")
                        .font(.system(size: 22, weight: .semibold))
                        .foregroundColor(HeroDetailPalette.orange)
                }
                .accessibilityLabel(isActive ? "Your hero" : "Make \(hero.displayName) your hero")
            }
        }
        .toolbarBackground(HeroDetailPalette.background, for: .navigationBar)
        .toolbarBackground(.visible, for: .navigationBar)
        .toolbarColorScheme(.light, for: .navigationBar)
        .alert("Rename \(hero.displayName)", isPresented: $renaming) {
            TextField(hero.displayName, text: $nameDraft)
            Button("Save") {
                names.setName(nameDraft, for: hero)
            }
            Button("Cancel", role: .cancel) {}
        }
        .alert("Make \(hero.displayName) your hero?", isPresented: $confirmSwitch) {
            Button("Choose \(hero.displayName)") { characterManager.selectBuild(hero) }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Your XP, level, and stats stay. You can switch back anytime.")
        }
    }

    // MARK: Sections

    @ViewBuilder
    private var art: some View {
        if hero.heroImageName != nil {
            EmberFlameAvatar(
                level: levelManager.level,
                size: 220,
                extraGlow: false
            )
            .frame(maxWidth: .infinity)
            .frame(height: 290)
            .padding(.horizontal, 24)
            .padding(.top, 4)
            .accessibilityLabel(hero.displayName)
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 10) {
                Text(shownName)
                    .font(.system(size: 40, weight: .heavy))
                    .foregroundColor(HeroDetailPalette.ink)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .contentShape(Rectangle())
                    .onTapGesture {
                        nameDraft = shownName
                        renaming = true; AnalyticsService.track("HeroDetail.rename")
                    }
                    .accessibilityAddTraits(.isButton)
                    .accessibilityHint("Rename")
                Button {
                    nameDraft = shownName
                    renaming = true; AnalyticsService.track("HeroDetail.renameName")
                } label: {
                    Image(systemName: "pencil")
                        .font(.system(size: 20, weight: .semibold))
                        .foregroundColor(HeroDetailPalette.muted)
                }
                .accessibilityLabel("Rename")
            }
            Text(hero.elementTitle)
                .font(.system(size: 19))
                .foregroundColor(HeroDetailPalette.muted)
        }
    }

    private var pills: some View {
        HStack(spacing: 12) {
            HStack(spacing: 6) {
                Image(systemName: "flame.fill")
                    .foregroundStyle(LinearGradient(colors: [Color(hex: "#FFB020"), Color(hex: "#F23A12")], startPoint: .top, endPoint: .bottom))
                Text(isActive ? "Lv \(levelManager.level)" : "Lv 1")
                    .foregroundColor(HeroDetailPalette.ink)
            }
            .heroPill(fill: .white, stroke: Color(hex: "#ECE6E1"))

            HStack(spacing: 6) {
                Image(systemName: hero.elementIcon)
                    .foregroundColor(HeroDetailPalette.orange)
                Text(hero.elementName)
                    .foregroundColor(HeroDetailPalette.ink)
            }
            .heroPill(fill: Color(hex: "#FFEDE2"), stroke: .clear)

            Text(hero.rarityName)
                .foregroundColor(Color(hex: "#2F6FE0"))
                .heroPill(fill: Color(hex: "#DCE9FF"), stroke: .clear)
        }
        .font(.system(size: 18, weight: .semibold))
    }

    private var tabBar: some View {
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                ForEach(HeroDetailTab.allCases) { item in
                    Button {
                        withAnimation(.easeInOut(duration: 0.2)) { tab = item }
                    } label: {
                        VStack(spacing: 8) {
                            Text(item.title)
                                .font(.system(size: 16, weight: tab == item ? .bold : .regular))
                                .foregroundColor(tab == item ? HeroDetailPalette.ink : HeroDetailPalette.muted)
                            Rectangle()
                                .fill(tab == item ? HeroDetailPalette.orange : Color.clear)
                                .frame(height: 3)
                        }
                        .frame(maxWidth: .infinity)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 8)
            Rectangle().fill(Color(hex: "#ECE8E4")).frame(height: 1)
        }
    }

    @ViewBuilder
    private var tabContent: some View {
        switch tab {
        case .overview: overview
        case .stats: statsDetail
        case .story: story
        case .evolution: evolution
        }
    }

    // MARK: Tabs

    private var overview: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text("Stats")
                .font(.system(size: 20, weight: .bold))
                .foregroundColor(HeroDetailPalette.ink)
            ForEach(HeroDetailStat.order, id: \.self) { stat in
                HStack(spacing: 12) {
                    HeroStatIcon(stat: stat)
                    Text("\(stat.fullName) (\(stat.shortLabel))")
                        .font(.system(size: 16))
                        .foregroundColor(HeroDetailPalette.ink)
                        .frame(width: 140, alignment: .leading)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                    HeroStatBar(stat: stat, fraction: fraction(stat))
                    Text(valueText(stat))
                        .font(.system(size: 16, weight: .medium).monospacedDigit())
                        .foregroundColor(HeroDetailPalette.ink)
                        .frame(width: 34, alignment: .trailing)
                }
            }
            if !isActive {
                Text("Base strengths. Choose \(hero.displayName) to grow these with your habits.")
                    .font(.footnote)
                    .foregroundColor(HeroDetailPalette.muted)
            }
        }
    }

    private var statsDetail: some View {
        VStack(alignment: .leading, spacing: 16) {
            ForEach(HeroDetailStat.order, id: \.self) { stat in
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        HeroStatIcon(stat: stat)
                        Text(stat.fullName)
                            .font(.system(size: 17, weight: .semibold))
                            .foregroundColor(HeroDetailPalette.ink)
                        Spacer()
                        Text(hero.stars(for: stat).starString)
                            .font(.system(size: 15))
                            .lineLimit(1)
                            .fixedSize(horizontal: true, vertical: false)
                            .foregroundColor(HeroDetailPalette.orange)
                    }
                    HeroStatBar(stat: stat, fraction: fraction(stat))
                    HStack {
                        Text(HeroDetailStat.source(stat))
                        Spacer()
                        Text(String(format: "%.2g× growth", hero.multiplier(for: stat)))
                            .fontWeight(.semibold)
                        if isActive {
                            Text("· \(valueText(stat))")
                        }
                    }
                    .font(.system(size: 13))
                    .foregroundColor(HeroDetailPalette.muted)
                }
            }
        }
    }

    private var story: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text("Backstory")
                .font(.system(size: 20, weight: .bold))
                .foregroundColor(HeroDetailPalette.ink)
            Text(hero.backstory)
                .font(.system(size: 16))
                .foregroundColor(HeroDetailPalette.ink.opacity(0.85))
                .fixedSize(horizontal: false, vertical: true)
            Text("In \(hero.displayName)'s words")
                .font(.system(size: 20, weight: .bold))
                .foregroundColor(HeroDetailPalette.ink)
            Text(hero.introText)
                .font(.system(size: 16))
                .italic()
                .foregroundColor(HeroDetailPalette.ink.opacity(0.85))
                .fixedSize(horizontal: false, vertical: true)
                .padding(16)
                .background(RoundedRectangle(cornerRadius: 16).fill(Color(hex: "#FFF3EA")))
        }
    }

    private var evolution: some View {
        let level = isActive ? levelManager.level : 1
        return VStack(alignment: .leading, spacing: 12) {
            Text("Evolution")
                .font(.system(size: 20, weight: .bold))
                .foregroundColor(HeroDetailPalette.ink)
            ForEach(HeroEvolutionStage.all, id: \.name) { stage in
                let reached = level >= stage.level
                let current = reached && HeroEvolutionStage.current(for: level).name == stage.name
                HStack(spacing: 14) {
                    ZStack {
                        Circle()
                            .fill(reached ? HeroDetailPalette.orange : Color(hex: "#EEEAE6"))
                            .frame(width: 40, height: 40)
                        Image(systemName: reached ? "checkmark" : "lock.fill")
                            .font(.system(size: 16, weight: .bold))
                            .foregroundColor(reached ? .white : HeroDetailPalette.muted)
                    }
                    VStack(alignment: .leading, spacing: 2) {
                        Text(stage.name)
                            .font(.system(size: 17, weight: .semibold))
                            .foregroundColor(reached ? HeroDetailPalette.ink : HeroDetailPalette.muted)
                        Text("Level \(stage.level)")
                            .font(.system(size: 14))
                            .foregroundColor(HeroDetailPalette.muted)
                    }
                    Spacer()
                    if current {
                        Text("Current")
                            .font(.system(size: 13, weight: .bold))
                            .foregroundColor(.white)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .background(Capsule().fill(HeroDetailPalette.orange))
                    }
                }
                .padding(12)
                .background(
                    RoundedRectangle(cornerRadius: 14)
                        .fill(current ? Color(hex: "#FFF3EA") : Color.white)
                )
            }
        }
    }

    // MARK: Values

    private func fraction(_ stat: CharacterStat) -> Double {
        if isActive { return characterManager.barFraction(for: stat) }
        return Double(hero.stars(for: stat)) / 5.0
    }

    private func valueText(_ stat: CharacterStat) -> String {
        if isActive { return "\(characterManager.displayedValue(for: stat))" }
        return "\(hero.stars(for: stat))★"
    }
}

enum HeroDetailTab: String, CaseIterable, Identifiable {
    case overview, stats, story, evolution
    var id: String { rawValue }
    var title: String { rawValue.capitalized }
}

enum HeroDetailPalette {
    static let background = Color(hex: "#FBFAF8")
    static let ink = Color(hex: "#151515")
    static let muted = Color(hex: "#6E6A66")
    static let orange = Color(hex: "#FF5A1F")
    static let track = Color(hex: "#ECEAF0")
}

enum HeroDetailStat {
    static let order: [CharacterStat] = [.strength, .vitality, .endurance, .agility, .recovery]

    static func color(_ stat: CharacterStat) -> Color {
        switch stat {
        case .strength: return Color(hex: "#F0453A")
        case .vitality: return Color(hex: "#F7931E")
        case .endurance: return Color(hex: "#F5C21B")
        case .agility: return Color(hex: "#8E6CF0")
        case .recovery: return Color(hex: "#C17BEA")
        }
    }

    static func icon(_ stat: CharacterStat) -> String {
        switch stat {
        case .strength: return "figure.strengthtraining.traditional"
        case .vitality: return "heart.fill"
        case .endurance: return "shoeprints.fill"
        case .agility: return "bolt.fill"
        case .recovery: return "moon.fill"
        }
    }

    static func iconColor(_ stat: CharacterStat) -> Color {
        stat == .endurance ? Color(hex: "#2FBF71") : color(stat)
    }

    static func source(_ stat: CharacterStat) -> String {
        switch stat {
        case .strength: return "Resistance training, overload"
        case .vitality: return "Nutrition, protein, hydration"
        case .endurance: return "Cardio, steps, conditioning"
        case .agility: return "Mobility, movement variety"
        case .recovery: return "Sleep, rest, recovery"
        }
    }
}

private struct HeroStatIcon: View {
    let stat: CharacterStat
    var body: some View {
        Image(systemName: HeroDetailStat.icon(stat))
            .font(.system(size: 20, weight: .semibold))
            .foregroundColor(HeroDetailStat.iconColor(stat))
            .frame(width: 26)
            .accessibilityHidden(true)
    }
}

private struct HeroStatBar: View {
    let stat: CharacterStat
    let fraction: Double
    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(HeroDetailPalette.track)
                Capsule()
                    .fill(LinearGradient(colors: [HeroDetailStat.color(stat), HeroDetailStat.color(stat).opacity(0.75)], startPoint: .leading, endPoint: .trailing))
                    .frame(width: geo.size.width * CGFloat(min(1, max(0, fraction))))
            }
        }
        .frame(height: 14)
    }
}

/// Display-only evolution stages from the spec.
struct HeroEvolutionStage {
    let name: String
    let level: Int
    static let all: [HeroEvolutionStage] = [
        .init(name: "Hatchling", level: 1),
        .init(name: "Adventurer", level: 20),
        .init(name: "Champion", level: 40),
        .init(name: "Elite", level: 60),
        .init(name: "Mythic", level: 80),
        .init(name: "Legendary", level: 100)
    ]
    static func current(for level: Int) -> HeroEvolutionStage {
        all.last { level >= $0.level } ?? all[0]
    }
}

/// One name per hero, used on the Character sheet, detail screen, and shop.
/// Stored per hero (`heroNickname.<build>`); empty means the default name.
/// The active hero's name is mirrored to `AvatarManager.emberName` by
/// ContentView so the leaderboard / friends profile stay in sync.
@MainActor
final class HeroNameStore: ObservableObject {
    static let shared = HeroNameStore()
    @Published private(set) var revision = 0

    static let migratedKey = "heroNameStore.migrated.v1"

    var hasMigrated: Bool { UserDefaults.standard.bool(forKey: Self.migratedKey) }

    func name(for build: BuildKind) -> String {
        let custom = HeroNickname.get(for: build).trimmingCharacters(in: .whitespacesAndNewlines)
        return custom.isEmpty ? build.canonical.displayName : custom
    }

    func setName(_ raw: String, for build: BuildKind) {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        HeroNickname.set(trimmed == build.canonical.displayName ? "" : trimmed, for: build)
        revision += 1
    }

    /// One-time: carry the old Character-sheet name (emberName) onto the
    /// active hero unless that hero already has a custom detail-screen name.
    func migrateIfNeeded(activeBuild: BuildKind?, legacyName: String) {
        let defaults = UserDefaults.standard
        guard !defaults.bool(forKey: Self.migratedKey) else { return }
        guard let activeBuild else { return }
        let legacy = legacyName.trimmingCharacters(in: .whitespacesAndNewlines)
        let existing = HeroNickname.get(for: activeBuild).trimmingCharacters(in: .whitespacesAndNewlines)
        if existing.isEmpty, !legacy.isEmpty, legacy != "Your Ember" {
            HeroNickname.set(legacy, for: activeBuild)
        }
        defaults.set(true, forKey: Self.migratedKey)
        revision += 1
    }
}

/// Rename alert shared by the Character sheet and shop header.
struct HeroRenameAlert: ViewModifier {
    @Binding var isPresented: Bool
    let build: BuildKind
    @State private var draft = ""

    func body(content: Content) -> some View {
        content
            .alert("Rename \(HeroNameStore.shared.name(for: build))", isPresented: $isPresented) {
                TextField(build.canonical.displayName, text: $draft)
                Button("Save") { HeroNameStore.shared.setName(draft, for: build) }
                Button("Cancel", role: .cancel) {}
            }
            .onChange(of: isPresented) { _, shown in
                if shown { draft = HeroNameStore.shared.name(for: build) }
            }
    }
}

/// Per-hero display nickname storage.
enum HeroNickname {
    static func key(_ build: BuildKind) -> String { "heroNickname.\(build.canonical.rawValue)" }
    static func get(for build: BuildKind) -> String {
        UserDefaults.standard.string(forKey: key(build)) ?? ""
    }
    static func set(_ name: String, for build: BuildKind) {
        UserDefaults.standard.set(name, forKey: key(build))
    }
}

private extension View {
    func heroPill(fill: Color, stroke: Color) -> some View {
        self
            .padding(.horizontal, 18)
            .frame(height: 48)
            .background(
                Capsule().fill(fill)
                    .overlay(Capsule().strokeBorder(stroke, lineWidth: 1.5))
                    .shadow(color: Color.black.opacity(0.04), radius: 3, y: 1)
            )
    }
}

/// Sheet wrapper so the detail screen can be presented from anywhere.
struct HeroDetailSheet: View {
    let build: BuildKind
    var body: some View {
        NavigationStack {
            HeroDetailView(build: build)
        }
    }
}
