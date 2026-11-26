import SwiftUI

struct FeedbackSheetView: View {
    @Binding var isPresented: Bool
    @EnvironmentObject var feedbackManager: FeedbackManager
    
    @State private var draft = ""
    @State private var debouncedDraft = ""
    @State private var debounceTask: Task<Void, Never>?
    @State private var isSending = false
    @State private var showSuccess = false
    @State private var selectedItem: SelectedSharedFeedback?
    
    var body: some View {
        NavigationView {
            ZStack {
                EmberColors.dusk.ignoresSafeArea()
                
                List {
                    Section {
                        composerCard
                            .listRowInsets(EdgeInsets(top: 8, leading: 16, bottom: 8, trailing: 16))
                            .listRowSeparator(.hidden)
                            .listRowBackground(Color.clear)
                        
                        if showSuccess {
                            successBanner
                                .listRowInsets(EdgeInsets(top: 4, leading: 16, bottom: 8, trailing: 16))
                                .listRowSeparator(.hidden)
                                .listRowBackground(Color.clear)
                        }
                        
                        if !similarItems.isEmpty {
                            similarHeader
                                .listRowInsets(EdgeInsets(top: 4, leading: 16, bottom: 2, trailing: 16))
                                .listRowSeparator(.hidden)
                                .listRowBackground(Color.clear)
                            
                            ForEach(similarItems) { item in
                                SimilarFeedbackRow(item: item) {
                                    selectedItem = SelectedSharedFeedback(id: item.id)
                                }
                                .listRowInsets(EdgeInsets(top: 4, leading: 16, bottom: 4, trailing: 16))
                                .listRowSeparator(.hidden)
                                .listRowBackground(Color.clear)
                            }
                        }
                    }
                    
                    Section {
                        topFeedbackContent
                    } header: {
                        Text("Top feedback")
                            .font(.headline)
                            .foregroundColor(EmberColors.cream)
                            .textCase(nil)
                    }
                }
                .listStyle(.plain)
                .scrollContentBackground(.hidden)
            }
            .navigationTitle("Feedback")
            .navigationBarTitleDisplayMode(.inline)
            .toolbarColorScheme(.light, for: .navigationBar)
            .toolbarBackground(EmberColors.dusk, for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("Close") { isPresented = false }
                        .foregroundColor(EmberColors.cream)
                }
            }
            .task {
                await feedbackManager.refreshSharedFeedback()
            }
            .onChange(of: draft) { _, newValue in
                scheduleSuggestionUpdate(newValue)
            }
            .sheet(item: $selectedItem) { selection in
                SharedFeedbackDetailSheet(itemID: selection.id)
                    .environmentObject(feedbackManager)
            }
        }
    }
    
    private var similarItems: [SharedFeedbackItem] {
        feedbackManager.similarFeedback(for: debouncedDraft)
    }
    
    @ViewBuilder
    private var topFeedbackContent: some View {
        if feedbackManager.isLoadingShared && feedbackManager.topFeedback.isEmpty {
            HStack {
                Spacer()
                ProgressView()
                    .tint(EmberColors.cream)
                Spacer()
            }
            .listRowInsets(EdgeInsets(top: 12, leading: 16, bottom: 12, trailing: 16))
            .listRowSeparator(.hidden)
            .listRowBackground(Color.clear)
        } else if feedbackManager.topFeedback.isEmpty {
            Text(emptyTopMessage)
                .font(.subheadline)
                .foregroundColor(EmberColors.cream.opacity(0.55))
                .listRowInsets(EdgeInsets(top: 8, leading: 16, bottom: 8, trailing: 16))
                .listRowSeparator(.hidden)
                .listRowBackground(Color.clear)
        } else {
            ForEach(feedbackManager.topFeedback) { item in
                TopFeedbackRow(
                    item: item,
                    hasVoted: feedbackManager.hasVoted(item.id)
                ) {
                    Task {
                        await feedbackManager.upvote(item.id)
                    }
                }
                .listRowInsets(EdgeInsets(top: 6, leading: 16, bottom: 6, trailing: 16))
                .listRowSeparator(.hidden)
                .listRowBackground(Color.clear)
            }
        }
    }
    
    private var emptyTopMessage: String {
        if feedbackManager.isCloudKitAvailable {
            return "No shared feedback yet. Be the first to post."
        }
        return "Top feedback is unavailable without iCloud. You can still send a note."
    }
    
    private var similarHeader: some View {
        Text("Similar feedback")
            .font(.subheadline.weight(.semibold))
            .foregroundColor(EmberColors.cream.opacity(0.8))
            .frame(maxWidth: .infinity, alignment: .leading)
    }
    
    private var composerCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Tell us what's working, or what's not.")
                .font(.subheadline)
                .foregroundColor(EmberColors.cream.opacity(0.7))
            
            ZStack(alignment: .topLeading) {
                if draft.isEmpty {
                    Text("Your feedback…")
                        .foregroundColor(EmberColors.cream.opacity(0.35))
                        .padding(.horizontal, 14)
                        .padding(.vertical, 12)
                }
                TextEditor(text: $draft)
                    .scrollContentBackground(.hidden)
                    .foregroundColor(EmberColors.cream)
                    .frame(minHeight: 120)
                    .padding(8)
            }
            .background(
                RoundedRectangle(cornerRadius: 12)
                    .fill(EmberColors.dusk)
            )
            
            Button(action: send) {
                HStack {
                    if isSending {
                        ProgressView()
                            .tint(EmberColors.cream)
                    } else {
                        Image(systemName: "paperplane.fill")
                        Text("Send")
                            .fontWeight(.semibold)
                    }
                }
                .foregroundColor(EmberColors.cream)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 14)
                .background(
                    RoundedRectangle(cornerRadius: 14)
                        .fill(canSend ? EmberColors.ember : EmberColors.ember.opacity(0.35))
                )
            }
            .disabled(!canSend || isSending)
        }
        .padding(16)
        .background(
            RoundedRectangle(cornerRadius: 16)
                .fill(EmberColors.lightPlum)
        )
    }
    
    private var successBanner: some View {
        HStack(spacing: 10) {
            Image(systemName: "checkmark.circle.fill")
                .foregroundColor(.green)
            Text("Thanks — feedback sent.")
                .foregroundColor(EmberColors.cream)
            Spacer()
        }
        .padding(14)
        .background(
            RoundedRectangle(cornerRadius: 12)
                .fill(EmberColors.lightPlum)
        )
        .transition(.opacity.combined(with: .move(edge: .top)))
    }
    
    private var canSend: Bool {
        !draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }
    
    private func scheduleSuggestionUpdate(_ value: String) {
        debounceTask?.cancel()
        debounceTask = Task {
            try? await Task.sleep(nanoseconds: 300_000_000)
            if Task.isCancelled { return }
            await MainActor.run {
                debouncedDraft = value
            }
        }
    }
    
    private func send() {
        let text = draft
        isSending = true
        Task {
            let ok = await feedbackManager.submit(text)
            await MainActor.run {
                isSending = false
                if ok {
                    draft = ""
                    debouncedDraft = ""
                    withAnimation { showSuccess = true }
                    Task {
                        try? await Task.sleep(nanoseconds: 2_000_000_000)
                        await MainActor.run {
                            withAnimation { showSuccess = false }
                        }
                    }
                }
            }
        }
    }
}

private struct SelectedSharedFeedback: Identifiable {
    let id: String
}

private struct SimilarFeedbackRow: View {
    let item: SharedFeedbackItem
    let onSelect: () -> Void
    
    var body: some View {
        Button(action: onSelect) {
            VStack(alignment: .leading, spacing: 6) {
                Text(item.text)
                    .font(.subheadline)
                    .foregroundColor(EmberColors.cream)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                Text("\(item.upvotes) upvotes")
                    .font(.caption)
                    .foregroundColor(EmberColors.cream.opacity(0.5))
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(12)
            .background(
                RoundedRectangle(cornerRadius: 12)
                    .fill(EmberColors.lightPlum.opacity(0.85))
            )
        }
        .buttonStyle(.plain)
        .accessibilityHint("Shows the full feedback so you can upvote it.")
    }
}

private struct TopFeedbackRow: View {
    let item: SharedFeedbackItem
    let hasVoted: Bool
    let onUpvote: () -> Void
    
    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Text(item.text)
                .font(.body)
                .foregroundColor(EmberColors.cream)
                .lineLimit(3)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
            
            Button(action: onUpvote) {
                VStack(spacing: 4) {
                    Image(systemName: hasVoted ? "hand.thumbsup.fill" : "arrow.up")
                        .font(.system(size: 16, weight: .semibold))
                    Text("\(item.upvotes)")
                        .font(.caption.weight(.semibold))
                }
                .foregroundColor(hasVoted ? EmberColors.ember : EmberColors.cream)
                .frame(width: 44)
                .padding(.vertical, 6)
            }
            .buttonStyle(.plain)
            .disabled(hasVoted)
            .accessibilityLabel(hasVoted ? "Upvoted" : "Upvote")
            .accessibilityValue("\(item.upvotes) upvotes")
        }
        .padding(14)
        .background(
            RoundedRectangle(cornerRadius: 12)
                .fill(EmberColors.lightPlum)
        )
    }
}

private struct SharedFeedbackDetailSheet: View {
    let itemID: String
    @EnvironmentObject var feedbackManager: FeedbackManager
    @Environment(\.dismiss) private var dismiss
    
    var body: some View {
        NavigationView {
            ZStack {
                EmberColors.dusk.ignoresSafeArea()
                
                if let item = feedbackManager.catalog.first(where: { $0.id == itemID }) {
                    VStack(alignment: .leading, spacing: 16) {
                        ScrollView {
                            Text(item.text)
                                .font(.body)
                                .foregroundColor(EmberColors.cream)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        
                        Button {
                            Task {
                                await feedbackManager.upvote(item.id)
                            }
                        } label: {
                            HStack {
                                Image(systemName: feedbackManager.hasVoted(item.id) ? "hand.thumbsup.fill" : "arrow.up")
                                Text(feedbackManager.hasVoted(item.id) ? "Upvoted" : "Upvote")
                                    .fontWeight(.semibold)
                            }
                            .foregroundColor(EmberColors.cream)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 14)
                            .background(
                                RoundedRectangle(cornerRadius: 14)
                                    .fill(feedbackManager.hasVoted(item.id) ? EmberColors.ember.opacity(0.45) : EmberColors.ember)
                            )
                        }
                        .disabled(feedbackManager.hasVoted(item.id))
                    }
                    .padding(20)
                } else {
                    Text("This feedback is no longer available.")
                        .font(.subheadline)
                        .foregroundColor(EmberColors.cream.opacity(0.55))
                        .padding()
                }
            }
            .navigationTitle("Feedback")
            .navigationBarTitleDisplayMode(.inline)
            .toolbarColorScheme(.light, for: .navigationBar)
            .toolbarBackground(EmberColors.dusk, for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("Close") { dismiss() }
                        .foregroundColor(EmberColors.cream)
                }
            }
        }
    }
}

/// Floating Ember chat button (bottom-trailing, above tab bar).
struct EmberChatFAB: View {
    var heroImageName: String = "EmberHero"

    var body: some View {
        let _ = heroImageName
        return Button {
            AnalyticsService.track("FAB.emberChat", opensScreen: true)
            CompanionCenter.shared.openCheckIn(context: nil)
        } label: {
            ZStack {
                Circle()
                    .fill(Color(hex: "#FAF7F2"))
                    .shadow(color: Color.black.opacity(0.14), radius: 8, y: 3)
                EmberFlameAvatar(
                    level: 4,
                    size: 34,
                    showsAura: false,
                    animate: false
                )
                .frame(width: 40, height: 44)
                Circle()
                    .strokeBorder(Color.black.opacity(0.08), lineWidth: 1)
            }
            .frame(width: 52, height: 52)
        }
        .accessibilityLabel("Message Ember")
        .padding(.trailing, 18)
        .padding(.bottom, 8)
    }
}
