import SwiftUI

struct ProfileSettingsView: View {
    @EnvironmentObject var friendsManager: FriendsManager
    @EnvironmentObject var feedbackManager: FeedbackManager
    @EnvironmentObject var healthKitManager: HealthKitManager
    @EnvironmentObject var foodDataManager: FoodDataManager
    @EnvironmentObject var calorieGoalManager: CalorieGoalManager
    @EnvironmentObject var avatarManager: AvatarManager
    @EnvironmentObject var levelManager: LevelManager
    @EnvironmentObject var sparksManager: SparksManager
    @EnvironmentObject var companionManager: CompanionManager
    @EnvironmentObject var characterManager: CharacterManager
    @EnvironmentObject var weightManager: WeightManager
    @EnvironmentObject var workoutGoalManager: WorkoutGoalManager
    
    @AppStorage("profile.email") private var savedEmail: String = ""
    @AppStorage("profile.phone") private var savedPhone: String = ""
    @AppStorage(CompanionSettings.morningEnabled) private var morningGreeting = true
    @AppStorage(CompanionSettings.proactiveEnabled) private var proactiveMessages = true
    @AppStorage(CompanionSettings.frequency) private var messageFrequency = 1
    @AppStorage("profile.realName") private var savedRealName: String = ""
    @AppStorage("tevle.trackingMode") private var trackingMode = NutritionDetailLevel.balanced.rawValue
    
    @State private var showingFeedback = false
    @State private var showingGoals = false
    @State private var showingHealth = false
    @State private var showingAvatar = false
    @State private var showingCharacter = false
    @State private var showingPreferences = false
    @State private var showingTracking = false
    @State private var showingAbout = false
    @State private var realNameInput: String = ""
    @State private var emailInput: String = ""
    @State private var isSaving: Bool = false
    @State private var saveToast: String?
    @Environment(\.dismiss) private var dismiss
    
    var body: some View {
        NavigationView {
            ZStack {
                TevleScreenBackground()
                ScrollView {
                    VStack(spacing: 16) {
                        profileHeader
                        settingsGroup {
                            Button { showingGoals = true } label: {
                                TevleSettingsRow(icon: "target", title: "Goals", subtitle: "Set and track your goals")
                            }
                            Button { showingPreferences = true } label: {
                                TevleSettingsRow(icon: "slider.horizontal.3", title: "Preferences", subtitle: "Notifications, coaching style")
                            }
                            Button { showingTracking = true } label: {
                                TevleSettingsRow(icon: "circle.lefthalf.filled", title: "Tracking Modes", subtitle: trackingMode.capitalized)
                            }
                            Button { showingHealth = true } label: {
                                TevleSettingsRow(icon: "applewatch", title: "Connected Devices", subtitle: "Apple Health, Wearables")
                            }
                        }
                        settingsGroup {
                            Button { showingFeedback = true } label: {
                                TevleSettingsRow(icon: "questionmark.circle", title: "Help & Support")
                            }
                            Button { showingAbout = true } label: {
                                TevleSettingsRow(icon: "info.circle", title: "About Tevle")
                            }
                        }
                        settingsGroup {
                            Button { showingAvatar = true } label: {
                                TevleSettingsRow(icon: "flame.fill", title: "Ember Shop", subtitle: "Looks and cosmetics")
                            }
                            Button { showingCharacter = true } label: {
                                TevleSettingsRow(icon: "person.crop.rectangle", title: "Character sheet")
                            }
                        }
                        FriendsAndShareSection()
                            .padding(.top, 4)
                    }
                    .padding(16)
                    .padding(.bottom, 28)
                    .buttonStyle(.plain)
                }
                if let saveToast {
                    VStack {
                        Spacer()
                        Text(saveToast)
                            .font(.subheadline.weight(.semibold))
                            .foregroundColor(TevlePalette.ink)
                            .padding(.horizontal, 16)
                            .padding(.vertical, 10)
                            .background(Capsule().fill(TevlePalette.peachSoft))
                            .padding(.bottom, 24)
                    }
                    .transition(.opacity)
                    .allowsHitTesting(false)
                }
            }
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { dismiss() }
                        .foregroundColor(TevlePalette.sage)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { save() }
                        .foregroundColor(TevlePalette.sage)
                        .disabled(isSaving)
                }
            }
            .onAppear {
                realNameInput = savedRealName
                emailInput = savedEmail
            }
            .sheet(isPresented: $showingFeedback, onDismiss: { AnalyticsService.endScreen("Profile.feedback") }) {
                FeedbackSheetView(isPresented: $showingFeedback)
                    .environmentObject(feedbackManager)
            }
            .sheet(isPresented: $showingGoals) {
                GoalsView(isPresented: $showingGoals)
                    .environmentObject(calorieGoalManager)
                    .environmentObject(weightManager)
                    .environmentObject(healthKitManager)
                    .environmentObject(foodDataManager)
                    .environmentObject(workoutGoalManager)
            }
            .sheet(isPresented: $showingHealth) {
                HealthConnectView(showsDismissButton: true)
                    .environmentObject(healthKitManager)
            }
            .sheet(isPresented: $showingAvatar) {
                AvatarPickerView()
                    .environmentObject(avatarManager)
                    .environmentObject(levelManager)
                    .environmentObject(sparksManager)
                    .environmentObject(companionManager)
                    .environmentObject(characterManager)
            }
            .sheet(isPresented: $showingCharacter) {
                CharacterSheetView(isPresented: $showingCharacter)
                    .environmentObject(characterManager)
                    .environmentObject(levelManager)
                    .environmentObject(avatarManager)
                    .environmentObject(companionManager)
                    .environmentObject(sparksManager)
            }
            .sheet(isPresented: $showingPreferences) {
                preferencesSheet
            }
            .sheet(isPresented: $showingTracking) {
                trackingSheet
            }
            .sheet(isPresented: $showingAbout) {
                aboutSheet
            }
        }
        .navigationViewStyle(.stack)
    }

    private var profileHeader: some View {
        HStack(spacing: 14) {
            EmberFlameAvatar(level: levelManager.level, size: 56, style: avatarManager.selectedStyle)
                .frame(width: 64, height: 72)
            VStack(alignment: .leading, spacing: 6) {
                TextField("Your name", text: $realNameInput)
                    .font(.system(size: 20, weight: .bold, design: .rounded))
                    .foregroundColor(TevlePalette.ink)
                    .textInputAutocapitalization(.words)
                TextField("Email", text: $emailInput)
                    .font(.system(size: 14, weight: .medium, design: .rounded))
                    .foregroundColor(TevlePalette.secondary)
                    .textInputAutocapitalization(.never)
                    .keyboardType(.emailAddress)
            }
            Spacer()
        }
        .padding(16)
        .background(TevleCardBackground())
    }

    private func settingsGroup<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        VStack(spacing: 0) {
            content()
                .padding(.vertical, 10)
        }
        .padding(.horizontal, 14)
        .background(TevleCardBackground())
    }

    private var preferencesSheet: some View {
        NavigationView {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    Toggle("Morning greeting", isOn: $morningGreeting)
                    Toggle("Messages after logging", isOn: $proactiveMessages)
                    if proactiveMessages {
                        Picker("How often", selection: $messageFrequency) {
                            Text("Fewer").tag(0)
                            Text("Normal").tag(1)
                            Text("More").tag(2)
                        }
                        .pickerStyle(.segmented)
                    }
                    CoachingStylePickerView()
                }
                .foregroundColor(TevlePalette.ink)
                .tint(TevlePalette.sage)
                .padding(20)
            }
            .background(TevleScreenBackground())
            .navigationTitle("Preferences")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { showingPreferences = false }
                        .foregroundColor(TevlePalette.sage)
                }
            }
        }
    }

    private var trackingSheet: some View {
        NavigationView {
            VStack(alignment: .leading, spacing: 16) {
                Text("How much nutrition detail Tevle shows. This does not change calorie math.")
                    .font(.subheadline)
                    .foregroundColor(TevlePalette.secondary)
                TevleSegmentedControl(
                    options: NutritionDetailLevel.allCases.map { ($0.rawValue, $0.title) },
                    selection: $trackingMode
                )
                Spacer()
            }
            .padding(20)
            .background(TevleScreenBackground())
            .navigationTitle("Tracking Modes")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { showingTracking = false }
                        .foregroundColor(TevlePalette.sage)
                }
            }
        }
    }

    private var aboutSheet: some View {
        NavigationView {
            VStack(spacing: 16) {
                EmberFlameAvatar(level: 5, size: 88)
                    .frame(height: 110)
                Text("tevle")
                    .font(.system(size: 32, weight: .semibold, design: .rounded))
                    .foregroundColor(TevlePalette.ink)
                Text("Small steps. Lasting change.")
                    .font(.title3.weight(.semibold))
                    .foregroundColor(TevlePalette.ink)
                Text("Personalized wellness guidance for real life. Ember is here to cheer you on — never to scold.")
                    .font(.subheadline)
                    .foregroundColor(TevlePalette.secondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 24)
                Spacer()
            }
            .padding(.top, 32)
            .background(TevleScreenBackground())
            .navigationTitle("About Tevle")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { showingAbout = false }
                        .foregroundColor(TevlePalette.sage)
                }
            }
        }
    }
    
    private func save() {
        isSaving = true
        let realName = realNameInput.trimmingCharacters(in: .whitespacesAndNewlines)
        savedRealName = realName
        savedEmail = emailInput.trimmingCharacters(in: .whitespacesAndNewlines)
        Task {
            await friendsManager.setMyRealName(realName)
            await friendsManager.updateMyContactInfo(
                email: savedEmail.isEmpty ? nil : savedEmail,
                phone: savedPhone.isEmpty ? nil : savedPhone
            )
            await MainActor.run {
                isSaving = false
                flashSaveToast("Profile updated!")
            }
        }
    }

    private func flashSaveToast(_ text: String) {
        withAnimation { saveToast = text }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.6) {
            withAnimation { if saveToast == text { saveToast = nil } }
        }
    }
}
