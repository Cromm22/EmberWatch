import SwiftUI

struct ProfileSettingsView: View {
    @Binding var isPresented: Bool
    @EnvironmentObject var friendsManager: FriendsManager
    @EnvironmentObject var characterManager: CharacterManager
    @EnvironmentObject var companionManager: CompanionManager
    @EnvironmentObject var avatarManager: AvatarManager
    @EnvironmentObject var levelManager: LevelManager
    
    @AppStorage("profile.email") private var savedEmail: String = ""
    @AppStorage("profile.phone") private var savedPhone: String = ""
    
    @State private var emailInput: String = ""
    @ObservedObject private var analytics = AnalyticsService.shared
    @State private var showingAnalytics = false
    @AppStorage(CompanionSettings.morningEnabled) private var morningGreeting = true
    @AppStorage(CompanionSettings.proactiveEnabled) private var proactiveMessages = true
    @AppStorage(CompanionSettings.frequency) private var messageFrequency = 1
    @AppStorage("profile.realName") private var savedRealName: String = ""
    @State private var realNameInput: String = ""
    @State private var phoneInput: String = ""
    @State private var isSaving: Bool = false
    @State private var showingBuildPicker = false
    @State private var showingCompanionPicker = false
    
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
                        
                        Spacer()
                    }
                    .padding(.bottom, 24)
                }
            }
            .navigationTitle("Profile")
            .navigationBarTitleDisplayMode(.inline)
            .toolbarColorScheme(.light, for: .navigationBar)
            .toolbarBackground(EmberColors.dusk, for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("Cancel") {
                        isPresented = false
                    }
                    .foregroundColor(EmberColors.cream)
                }
                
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
        }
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
                isPresented = false
                friendsManager.toast = "Profile updated!"
            }
        }
    }
}
