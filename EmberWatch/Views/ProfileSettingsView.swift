import SwiftUI

struct ProfileSettingsView: View {
    @EnvironmentObject var friendsManager: FriendsManager
    @EnvironmentObject var characterManager: CharacterManager
    @EnvironmentObject var companionManager: CompanionManager
    @EnvironmentObject var avatarManager: AvatarManager
    @EnvironmentObject var levelManager: LevelManager
    @EnvironmentObject var feedbackManager: FeedbackManager
    
    @AppStorage("profile.email") private var savedEmail: String = ""
    @AppStorage("profile.phone") private var savedPhone: String = ""
    
    @State private var emailInput: String = ""
    @ObservedObject private var analytics = AnalyticsService.shared
    @State private var showingAnalytics = false
    @State private var showingFeedback = false
    @AppStorage(CompanionSettings.morningEnabled) private var morningGreeting = true
    @AppStorage(CompanionSettings.proactiveEnabled) private var proactiveMessages = true
    @AppStorage(CompanionSettings.frequency) private var messageFrequency = 1
    @AppStorage("profile.realName") private var savedRealName: String = ""
    @State private var realNameInput: String = ""
    @State private var phoneInput: String = ""
    @State private var isSaving: Bool = false
    @State private var showingBuildPicker = false
    @State private var showingCompanionPicker = false
    @State private var saveToast: String?
    
    var body: some View {
        NavigationView {
            ZStack {
                EmberColors.dusk
                    .ignoresSafeArea()
                
                ScrollView {
                    VStack(spacing: 24) {
                        // Header info
                        VStack(spacing: 8) {
                            Image(systemName: "person.crop.circle.fill")
                                .font(.system(size: 50))
                                .foregroundColor(EmberColors.ember)
                            
                            Text("Contact Information")
                                .font(.title3.weight(.semibold))
                                .foregroundColor(EmberColors.cream)
                            
                            Text("Used to find you when friends pick you from Contacts. Invite codes still work.")
                                .font(.subheadline)
                                .foregroundColor(EmberColors.cream.opacity(0.7))
                                .multilineTextAlignment(.center)
                                .padding(.horizontal)
                        }
                        .padding(.top, 12)

                        Button {
                            showingFeedback = true
                            AnalyticsService.track("Profile.feedback", opensScreen: true)
                        } label: {
                            HStack(spacing: 12) {
                                Image(systemName: "megaphone.fill")
                                    .font(.title3)
                                    .foregroundColor(EmberColors.ember)
                                    .frame(width: 28)

                                VStack(alignment: .leading, spacing: 2) {
                                    Text("Feedback")
                                        .font(.headline)
                                        .foregroundColor(EmberColors.cream)
                                    Text("Share ideas and upvote others")
                                        .font(.subheadline)
                                        .foregroundColor(EmberColors.cream.opacity(0.7))
                                }

                                Spacer()

                                Image(systemName: "chevron.right")
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundColor(EmberColors.cream.opacity(0.4))
                            }
                            .padding()
                            .background(
                                RoundedRectangle(cornerRadius: 12)
                                    .fill(EmberColors.lightPlum)
                            )
                        }
                        .buttonStyle(.plain)
                        .padding(.horizontal)
                        
                        VStack(alignment: .leading, spacing: 10) {
                            Text("Check-ins")
                                .font(.headline)
                                .foregroundColor(EmberColors.cream)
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
                        }
                        .foregroundColor(EmberColors.cream)
                        .tint(EmberColors.ember)
                        .padding()
                        .background(RoundedRectangle(cornerRadius: 12).fill(EmberColors.lightPlum))
                        .padding(.horizontal)

                        if analytics.isAdmin {
                            Button {
                                showingAnalytics = true
                            } label: {
                                Label("Analytics", systemImage: "chart.bar.xaxis")
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundColor(EmberColors.ember)
                            }
                            .sheet(isPresented: $showingAnalytics) { AnalyticsDashboardView() }
                        }

                        Button {
                            showingBuildPicker = true; AnalyticsService.track("ProfileSettings.buildPicker", opensScreen: true)
                        } label: {
                            HStack(spacing: 12) {
                                Image(systemName: characterManager.selectedBuild?.iconName ?? "shield.fill")
                                    .font(.title3)
                                    .foregroundColor(EmberColors.ember)
                                    .frame(width: 28)
                                
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("Build")
                                        .font(.headline)
                                        .foregroundColor(EmberColors.cream)
                                    Text(characterManager.selectedBuild?.displayName ?? "Choose your hero")
                                        .font(.subheadline)
                                        .foregroundColor(EmberColors.cream.opacity(0.7))
                                }
                                
                                Spacer()
                                
                                Text("Change")
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundColor(EmberColors.ember)
                            }
                            .padding()
                            .background(
                                RoundedRectangle(cornerRadius: 12)
                                    .fill(EmberColors.lightPlum)
                            )
                        }
                        .buttonStyle(.plain)
                        .padding(.horizontal)

                        Button {
                            showingCompanionPicker = true; AnalyticsService.track("ProfileSettings.companionPicker", opensScreen: true)
                        } label: {
                            HStack(spacing: 12) {
                                Image(systemName: companionManager.resolvedSpecies.iconName)
                                    .font(.title3)
                                    .foregroundColor(EmberColors.ember)
                                    .frame(width: 28)

                                VStack(alignment: .leading, spacing: 2) {
                                    Text("Ember")
                                        .font(.headline)
                                        .foregroundColor(EmberColors.cream)
                                    Text(companionManager.selectedSpecies?.displayName ?? "Choose your Ember")
                                        .font(.subheadline)
                                        .foregroundColor(EmberColors.cream.opacity(0.7))
                                }

                                Spacer()

                                Text("Change")
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundColor(EmberColors.ember)
                            }
                            .padding()
                            .background(
                                RoundedRectangle(cornerRadius: 12)
                                    .fill(EmberColors.lightPlum)
                            )
                        }
                        .buttonStyle(.plain)
                        .padding(.horizontal)
                        
                        // Real name field
                        VStack(alignment: .leading, spacing: 8) {
                            Text("Your name")
                                .font(.headline)
                                .foregroundColor(EmberColors.cream)
                            TextField("Shown to friends", text: $realNameInput)
                                .textInputAutocapitalization(.words)
                                .font(.body)
                                .foregroundColor(EmberColors.cream)
                                .padding()
                                .background(
                                    RoundedRectangle(cornerRadius: 12)
                                        .fill(EmberColors.lightPlum)
                                )
                            Text("Friends see this instead of your hero's name")
                                .font(.caption)
                                .foregroundColor(EmberColors.cream.opacity(0.55))
                        }
                        .padding(.horizontal)

                        // Email field
                        VStack(alignment: .leading, spacing: 8) {
                            Text("Email")
                                .font(.headline)
                                .foregroundColor(EmberColors.cream)
                            
                            TextField("Optional", text: $emailInput)
                                .keyboardType(.emailAddress)
                                .textInputAutocapitalization(.never)
                                .autocorrectionDisabled()
                                .font(.body)
                                .foregroundColor(EmberColors.cream)
                                .padding()
                                .background(
                                    RoundedRectangle(cornerRadius: 12)
                                        .fill(EmberColors.lightPlum)
                                )
                            
                            Text("We'll normalize this as lowercase")
                                .font(.caption)
                                .foregroundColor(EmberColors.cream.opacity(0.55))
                        }
                        .padding(.horizontal)
                        
                        // Phone field
                        VStack(alignment: .leading, spacing: 8) {
                            Text("Phone")
                                .font(.headline)
                                .foregroundColor(EmberColors.cream)
                            
                            TextField("Optional", text: $phoneInput)
                                .keyboardType(.phonePad)
                                .font(.body)
                                .foregroundColor(EmberColors.cream)
                                .padding()
                                .background(
                                    RoundedRectangle(cornerRadius: 12)
                                        .fill(EmberColors.lightPlum)
                                )
                            
                            Text("Only digits are used for matching")
                                .font(.caption)
                                .foregroundColor(EmberColors.cream.opacity(0.55))
                        }
                        .padding(.horizontal)
                        
                        // Info box
                        VStack(alignment: .leading, spacing: 8) {
                            HStack(spacing: 8) {
                                Image(systemName: "info.circle.fill")
                                    .foregroundColor(EmberColors.ember)
                                Text("Privacy Note")
                                    .font(.headline)
                                    .foregroundColor(EmberColors.cream)
                            }
                            
                            Text("Email and phone are stored in CloudKit and used only for friend discovery. You only need to provide one — either is enough.")
                                .font(.subheadline)
                                .foregroundColor(EmberColors.cream.opacity(0.7))
                        }
                        .padding()
                        .background(
                            RoundedRectangle(cornerRadius: 12)
                                .fill(EmberColors.lightPlum)
                        )
                        .padding(.horizontal)

                        FriendsAndShareSection()
                            .padding(.horizontal, 16)
                        
                        Spacer()
                    }
                    .padding(.bottom, 72)
                }

                if let saveToast {
                    VStack {
                        Spacer()
                        Text(saveToast)
                            .font(.subheadline.weight(.semibold))
                            .foregroundColor(EmberColors.ink)
                            .padding(.horizontal, 16)
                            .padding(.vertical, 10)
                            .background(Capsule().fill(EmberColors.gold))
                            .padding(.bottom, 24)
                    }
                    .transition(.opacity)
                    .allowsHitTesting(false)
                }
            }
            .navigationTitle("Profile")
            .navigationBarTitleDisplayMode(.inline)
            .toolbarColorScheme(.light, for: .navigationBar)
            .toolbarBackground(EmberColors.dusk, for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Save") {
                        save()
                    }
                    .foregroundColor(EmberColors.ember)
                    .disabled(isSaving)
                }
            }
            .onAppear {
                emailInput = savedEmail
                realNameInput = savedRealName
                phoneInput = savedPhone
            }
            .sheet(isPresented: $showingBuildPicker, onDismiss: { AnalyticsService.endScreen("ProfileSettings.buildPicker") }) {
                BuildChoiceSheet(isPresented: $showingBuildPicker, allowsSkip: false)
                    .environmentObject(characterManager)
            }
            .sheet(isPresented: $showingCompanionPicker, onDismiss: { AnalyticsService.endScreen("ProfileSettings.companionPicker") }) {
                CompanionChoiceSheet(isPresented: $showingCompanionPicker, allowsSkip: false)
                    .environmentObject(companionManager)
                    .environmentObject(avatarManager)
                    .environmentObject(levelManager)
            }
            .sheet(isPresented: $showingFeedback, onDismiss: { AnalyticsService.endScreen("Profile.feedback") }) {
                FeedbackSheetView(isPresented: $showingFeedback)
                    .environmentObject(feedbackManager)
            }
        }
        .navigationViewStyle(.stack)
    }
    
    private func save() {
        isSaving = true
        
        // Trim inputs
        let email = emailInput.trimmingCharacters(in: .whitespacesAndNewlines)
        let phone = phoneInput.trimmingCharacters(in: .whitespacesAndNewlines)
        
        // Save locally
        savedEmail = email
        let realName = realNameInput.trimmingCharacters(in: .whitespacesAndNewlines)
        savedPhone = phone
        
        // Update CloudKit
        Task {
            await friendsManager.setMyRealName(realName)
            await friendsManager.updateMyContactInfo(
                email: email.isEmpty ? nil : email,
                phone: phone.isEmpty ? nil : phone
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
