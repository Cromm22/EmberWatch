import SwiftUI

struct OnboardingView: View {
    @EnvironmentObject var avatarManager: AvatarManager
    @EnvironmentObject var levelManager: LevelManager
    @EnvironmentObject var friendsManager: FriendsManager
    @EnvironmentObject var healthKitManager: HealthKitManager
    @EnvironmentObject var characterManager: CharacterManager
    @EnvironmentObject var companionManager: CompanionManager
    
    @State private var step = 0
    @State private var nameDraft = ""
    @State private var selectedBuild: BuildKind?
    @State private var selectedSpecies: CompanionSpecies?
    
    private let totalSteps = 9 // avatar, name, premise, companion, intro, xp1, xp2, xp3, health
    
    var body: some View {
        ZStack {
            EmberColors.dusk.ignoresSafeArea()
            
            VStack(spacing: 0) {
                // Progress
                HStack(spacing: 8) {
                    ForEach(0..<totalSteps, id: \.self) { i in
                        Capsule()
                            .fill(i <= step ? EmberColors.ember : EmberColors.cream.opacity(0.2))
                            .frame(height: 4)
                    }
                }
                .padding(.horizontal, 24)
                .padding(.top, 16)
                .padding(.bottom, 8)
                
                TabView(selection: $step) {
                    avatarStep.tag(0)
                    nameStep.tag(1)
                    premiseStep.tag(2)
                    buildStep.tag(3)
                    introStep.tag(4)
                    xpStep(
                        title: "Earn XP every day",
                        bodyText: "Log meals, hit nutrition ranges, complete workouts, and keep a streak. XP comes from real-life habits — never from a shop."
                    ) {
                        Image(systemName: "flame.fill")
                            .font(.system(size: 56))
                            .foregroundColor(EmberColors.ember)
                            .shadow(color: EmberColors.ember.opacity(0.4), radius: 16)
                    }
                    .tag(5)
                    xpStep(
                        title: "Level 1 → 100",
                        bodyText: "Complete daily goals to power your Ember."
                    ) {
                        EmberGrowthOutlineIcon()
                    }
                    .tag(6)
                    xpStep(
                        title: "XP is never sold",
                        bodyText: "No boosters, no XP packs. Coins and Crystals are for cosmetics only — they never buy levels or health progress."
                    ) {
                        Image(systemName: "trophy.fill")
                            .font(.system(size: 56))
                            .foregroundColor(EmberColors.ember)
                            .shadow(color: EmberColors.ember.opacity(0.4), radius: 16)
                    }
                    .tag(7)
                    healthStep.tag(8)
                }
                .tabViewStyle(.page(indexDisplayMode: .never))
                .animation(.easeInOut(duration: 0.25), value: step)
                
                primaryButton
                    .padding(.horizontal, 24)
                    .padding(.bottom, 28)
                    .padding(.top, 8)
            }
        }
        .onAppear {
            nameDraft = avatarManager.emberName
        }
    }
    
    private var canContinue: Bool {
        switch step {
        case 0:
            return !avatarManager.selectedAvatarId.isEmpty
        case 1:
            return !nameDraft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        case 3:
            return selectedBuild != nil
        default:
            return true
        }
    }
    
    private var primaryButton: some View {
        Button {
            advance()
        } label: {
            Text(step == totalSteps - 1 ? "Get started" : "Continue")
                .font(.headline)
                .foregroundColor(canContinue ? EmberColors.ink : EmberColors.cream.opacity(0.4))
                .frame(maxWidth: .infinity)
                .padding()
                .background(
                    RoundedRectangle(cornerRadius: 16)
                        .fill(canContinue ? EmberColors.ember : EmberColors.lightPlum)
                )
        }
        .disabled(!canContinue)
    }
    
    private func advance() {
        if step == 1 {
            avatarManager.emberName = nameDraft.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        if step == 3, let selectedBuild {
            characterManager.selectBuild(selectedBuild)
            // The companion is the hero: its species follows the choice.
            let species = CompanionSpecies.defaultPairing(for: selectedBuild)
            selectedSpecies = species
            companionManager.selectSpecies(species, level: max(1, levelManager.level))
        }
        if step >= totalSteps - 1 {
            healthKitManager.ensureAuthorization()
            avatarManager.completeOnboarding()
            // Update CloudKit profile with onboarding data
            Task {
                await friendsManager.updateMyProfile(
                    name: avatarManager.emberName,
                    avatarId: avatarManager.selectedAvatarId,
                    totalXP: levelManager.totalXP,
                    level: levelManager.level,
                    build: characterManager.selectedBuild?.rawValue,
                    companion: companionManager.selectedSpecies?.rawValue
                )
            }
            return
        }
        withAnimation { step += 1 }
    }
    
    private var avatarStep: some View {
        VStack(spacing: 16) {
            Text("Pick your Ember")
                .font(.title.bold())
                .foregroundColor(EmberColors.cream)
            
            Text("Choose one of 20 flames — you can change it later.")
                .font(.subheadline)
                .foregroundColor(EmberColors.cream.opacity(0.7))
                .multilineTextAlignment(.center)
                .padding(.horizontal)
            
            EmberFlameAvatar(
                level: max(1, levelManager.level),
                size: 140,
                style: avatarManager.selectedStyle
            )
            .frame(height: 160)
            
            ScrollView {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 72), spacing: 12)], spacing: 12) {
                    ForEach(AvatarStyle.presets) { style in
                        Button {
                            avatarManager.selectAvatar(style.id)
                        } label: {
                            VStack(spacing: 6) {
                                EmberFlameAvatar(level: 3, size: 56, style: style)
                                    .frame(width: 64, height: 72)
                                    .background(
                                        RoundedRectangle(cornerRadius: 12)
                                            .strokeBorder(
                                                avatarManager.selectedAvatarId == style.id
                                                ? EmberColors.ember
                                                : Color.clear,
                                                lineWidth: 2
                                            )
                                            .background(
                                                RoundedRectangle(cornerRadius: 12)
                                                    .fill(EmberColors.lightPlum)
                                            )
                                    )
                                Text(style.name)
                                    .font(.caption2)
                                    .foregroundColor(EmberColors.cream.opacity(0.7))
                                    .lineLimit(1)
                            }
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 8)
            }
        }
        .padding(.top, 8)
    }
    
    private var nameStep: some View {
        VStack(spacing: 24) {
            Spacer(minLength: 12)
            
            EmberFlameAvatar(
                level: max(1, levelManager.level),
                size: 160,
                style: avatarManager.selectedStyle
            )
            
            Text("Name your Ember")
                .font(.title.bold())
                .foregroundColor(EmberColors.cream)
            
            TextField("e.g. Blaze", text: $nameDraft)
                .font(.title2.weight(.semibold))
                .foregroundColor(EmberColors.cream)
                .multilineTextAlignment(.center)
                .padding()
                .background(
                    RoundedRectangle(cornerRadius: 16)
                        .fill(EmberColors.lightPlum)
                )
                .padding(.horizontal, 24)
            
            Spacer()
        }
    }
    
    private var premiseStep: some View {
        ScrollView {
            VStack(spacing: 20) {
                Image(systemName: "map.fill")
                    .font(.system(size: 56))
                    .foregroundColor(EmberColors.ember)
                    .shadow(color: EmberColors.ember.opacity(0.4), radius: 16)
                    .padding(.top, 40)
                Text("Every great hero begins with a quest…")
                    .font(.title.bold())
                    .foregroundColor(EmberColors.cream)
                    .multilineTextAlignment(.center)
                Text("But no hero walks it alone. Choose a companion who will train beside you, grow with every habit you build, and celebrate every win along the way.")
                    .font(.body)
                    .foregroundColor(EmberColors.cream.opacity(0.75))
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                VStack(spacing: 4) {
                    Text("QuestFit")
                        .font(.system(size: 28, weight: .heavy, design: .rounded))
                        .foregroundColor(EmberColors.ember)
                    Text("Your journey. Your companion. Your legend.")
                        .font(.headline)
                        .foregroundColor(EmberColors.cream)
                        .multilineTextAlignment(.center)
                }
                .padding(.top, 8)
            }
            .padding(.horizontal, 24)
            .frame(maxWidth: .infinity)
        }
    }

    private var buildStep: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text("Choose your companion")
                    .font(.title.bold())
                    .foregroundColor(EmberColors.cream)
                    .frame(maxWidth: .infinity, alignment: .center)
                    .padding(.top, 8)

                Text("Your companion is your hero. Their strengths shape how your stats grow. You can switch anytime — XP and stats stay.")
                    .font(.subheadline)
                    .foregroundColor(EmberColors.cream.opacity(0.7))
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity)
                    .padding(.horizontal, 8)

                BuildPickerView(selected: selectedBuild) { build in
                    selectedBuild = build
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 12)
        }
    }

    private var introStep: some View {
        ScrollView {
            VStack(spacing: 18) {
                if let build = selectedBuild {
                    if let art = build.heroImageName {
                        BuildHeroPortrait(imageName: art, width: 170, cornerRadius: 0, accessibilityName: build.displayName)
                            .padding(.top, 16)
                    }
                    Text(build.displayName)
                        .font(.system(size: 30, weight: .heavy, design: .rounded))
                        .foregroundColor(EmberColors.ember)
                    Text(build.creatureTitle)
                        .font(.subheadline.weight(.semibold))
                        .foregroundColor(EmberColors.muted)
                    Text(build.introText)
                        .font(.body)
                        .foregroundColor(EmberColors.cream)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(16)
                        .background(
                            RoundedRectangle(cornerRadius: 18, style: .continuous)
                                .fill(EmberColors.lightPlum)
                        )
                }
            }
            .padding(.horizontal, 20)
            .frame(maxWidth: .infinity)
        }
    }

    private var companionStep: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text("Choose your Ember")
                    .font(.title.bold())
                    .foregroundColor(EmberColors.cream)
                    .frame(maxWidth: .infinity, alignment: .center)
                    .padding(.top, 8)
                
                Text("This companion evolves as you level. You can rename it on Home.")
                    .font(.subheadline)
                    .foregroundColor(EmberColors.cream.opacity(0.7))
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity)
                    .padding(.horizontal, 8)
                
                CompanionPickerView(
                    selected: selectedSpecies,
                    suggested: nil,
                    previewLevel: 1,
                    onSelect: { species in
                        selectedSpecies = species
                    }
                )
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 12)
        }
    }
    
    private func xpStep<Icon: View>(
        title: String,
        bodyText: String,
        @ViewBuilder icon: () -> Icon
    ) -> some View {
        VStack(spacing: 28) {
            Spacer(minLength: 40)
            
            icon()
            
            Text(title)
                .font(.title.bold())
                .foregroundColor(EmberColors.cream)
                .multilineTextAlignment(.center)
            
            Text(bodyText)
                .font(.body)
                .foregroundColor(EmberColors.cream.opacity(0.75))
                .multilineTextAlignment(.center)
                .padding(.horizontal, 28)
            
            Spacer()
        }
    }
    
    private var healthStep: some View {
        VStack(spacing: 24) {
            Spacer(minLength: 40)
            
            Image(systemName: "applewatch")
                .font(.system(size: 56))
                .foregroundColor(EmberColors.ember)
                .shadow(color: EmberColors.ember.opacity(0.4), radius: 16)
            
            Text("Connect Apple Watch")
                .font(.title.bold())
                .foregroundColor(EmberColors.cream)
                .multilineTextAlignment(.center)
            
            Text("Ember reads workouts and Move calories from Apple Health. After a reinstall you’ll be asked again — allow Workouts, Active Energy, and Exercise Minutes so Watch activity shows up.")
                .font(.body)
                .foregroundColor(EmberColors.cream.opacity(0.75))
                .multilineTextAlignment(.center)
                .padding(.horizontal, 28)
            
            if healthKitManager.authorizationStatus == .authorized {
                HStack(spacing: 8) {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundColor(.green)
                    Text("Apple Health connected")
                        .font(.subheadline.weight(.semibold))
                        .foregroundColor(EmberColors.cream)
                }
                .padding(.top, 8)
            } else {
                Button {
                    healthKitManager.requestAuthorization()
                } label: {
                    HStack {
                        Image(systemName: "heart.circle.fill")
                        Text("Allow Health Access")
                    }
                    .font(.headline)
                    .foregroundColor(EmberColors.ink)
                    .frame(maxWidth: .infinity)
                    .padding()
                    .background(
                        RoundedRectangle(cornerRadius: 16)
                            .fill(EmberColors.ember)
                    )
                }
                .padding(.horizontal, 28)
                .padding(.top, 8)
            }
            
            Spacer()
        }
    }
}
