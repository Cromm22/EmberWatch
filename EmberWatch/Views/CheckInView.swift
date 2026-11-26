import SwiftUI

struct CheckInMessage: Codable, Identifiable, Equatable {
    var id = UUID()
    let fromUser: Bool
    let text: String
    var date = Date()
}

/// Snapshot of the user's real data, used for the AI prompt and the template fallback.
struct CheckInSnapshot: Codable {
    var caloriesEaten: Int
    var calorieGoal: Int
    var caloriesRemaining: Int
    var proteinG: Int, proteinGoalG: Int
    var carbsG: Int, carbsGoalG: Int
    var fatG: Int, fatGoalG: Int
    var waterOz: Int, waterGoalOz: Int
    var workoutsToday: [String]
    var exerciseMinutesToday: Int
    var workoutsLast7Days: Int
    var avgCaloriesLast7Days: Int
    var daysLoggedLast7: Int
    var mood: String?
    var mealsLoggedToday: [String]
}

@MainActor
struct CheckInView: View {
    @EnvironmentObject var foodDataManager: FoodDataManager
    @EnvironmentObject var waterManager: WaterManager
    @EnvironmentObject var calorieGoalManager: CalorieGoalManager
    @EnvironmentObject var healthKitManager: HealthKitManager
    @EnvironmentObject var characterManager: CharacterManager
    @ObservedObject private var center = CompanionCenter.shared
    @Environment(\.dismiss) private var dismiss
    @State private var messages: [CheckInMessage] = []
    @State private var input = ""
    @State private var thinking = false
    @State private var pickedPrompt: String?
    @State private var keyboardOverlap: CGFloat = 0
    @FocusState private var isComposerFocused: Bool
    var embedded: Bool = false
    var onClose: (() -> Void)? = nil

    private static let historyKey = "checkin.history.v1"
    private static let starters = ["A simple plan", "Some motivation", "A healthier recipe", "Just checking in"]

    private var voice: CompanionVoice { CompanionVoice.from(characterManager.selectedBuild) }
    private var heroName: String { "Ember" }

    var body: some View {
        NavigationView {
            GeometryReader { geo in
                VStack(spacing: 0) {
                    header
                    messageList
                    composer
                }
                .padding(.bottom, composerBottomPadding)
                .frame(width: geo.size.width, height: geo.size.height, alignment: .top)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background {
                TevleScreenBackground()
                    .ignoresSafeArea()
                    .ignoresSafeArea(.keyboard)
            }
            .ignoresSafeArea(.keyboard)
            .onTevleKeyboardOverlap($keyboardOverlap)
            .navigationBarHidden(true)
            .onAppear {
                loadHistory()
                if let ctx = center.checkInContext {
                    messages.append(CheckInMessage(fromUser: false, text: ctx))
                    center.checkInContext = nil
                    saveHistory()
                }
            }
        }
        .navigationViewStyle(.stack)
        .ignoresSafeArea(.keyboard)
    }

    /// Tab-bar clearance stays constant (PR #182 zeros `tevleTabBarClearance` on
    /// keyboard, which used to shift the whole chat). Keyboard lift is layered
    /// on top so the composer rises without dropping the inset first.
    private var composerBottomPadding: CGFloat {
        let barClearance = embedded ? TevleTabBarLayout.contentClearance : 0
        return max(barClearance, keyboardOverlap)
    }

    private var header: some View {
        HStack(spacing: 10) {
            Button(action: closeChat) {
                Image(systemName: "xmark")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(TevlePalette.ink)
                    .frame(width: 36, height: 36)
                    .background(Circle().fill(Color.white.opacity(0.9)))
                    .overlay(Circle().strokeBorder(TevlePalette.cardBorder, lineWidth: 1))
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Close chat")
            .accessibilityHint(embedded ? "Returns to Today" : "Dismisses the chat")
            EmberFlameAvatar(level: 4, size: 36)
                .frame(width: 40, height: 44)
            VStack(alignment: .leading, spacing: 1) {
                Text("Ember")
                    .font(.system(size: 20, weight: .bold, design: .rounded))
                    .foregroundColor(TevlePalette.ink)
                Text("Always here for you")
                    .font(.system(size: 12, weight: .medium, design: .rounded))
                    .foregroundColor(TevlePalette.secondary)
            }
            Spacer()
            Menu {
                Button("Clear history", role: .destructive) {
                    messages = []
                    saveHistory()
                }
            } label: {
                Image(systemName: "ellipsis.circle")
                    .foregroundColor(TevlePalette.secondary)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(TevlePalette.canvas.ignoresSafeArea(.keyboard))
    }

    private var messageList: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 14) {
                    if messages.isEmpty {
                        emberBubble(openingLine)
                        promptList
                    }
                    ForEach(messages) { bubble($0).id($0.id) }
                    if thinking {
                        HStack(spacing: 8) {
                            EmberFlameAvatar(level: 3, size: 28)
                                .frame(width: 32, height: 36)
                            ProgressView()
                            Text("Ember is thinking…")
                                .font(.caption)
                                .foregroundColor(TevlePalette.secondary)
                        }
                        .id("thinking")
                    }
                    Color.clear
                        .frame(height: 1)
                        .id("chat-bottom")
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, 16)
                .frame(maxWidth: .infinity)
                .contentShape(Rectangle())
                .simultaneousGesture(TapGesture().onEnded {
                    isComposerFocused = false
                    TevleKeyboard.dismiss()
                })
            }
            .scrollDismissesKeyboard(.interactively)
            .defaultScrollAnchor(.bottom)
            .scrollBounceBehavior(.basedOnSize, axes: .vertical)
            .onAppear { scrollToLatest(proxy) }
            .onChange(of: messages.count) { _, _ in scrollToLatest(proxy) }
            .onChange(of: thinking) { _, _ in scrollToLatest(proxy) }
        }
    }

    private func scrollToLatest(_ proxy: ScrollViewProxy) {
        // Pin to the sentinel instead of animating `scrollTo` on the last
        // bubble — that animation was shifting the whole chat when a message
        // or the typing indicator appeared.
        DispatchQueue.main.async {
            proxy.scrollTo("chat-bottom", anchor: .bottom)
        }
    }

    private func closeChat() {
        isComposerFocused = false
        TevleKeyboard.dismiss()
        if let onClose {
            onClose()
        } else {
            dismiss()
        }
    }

    private var openingLine: String {
        let remaining = Int(calorieGoalManager.calculateRemainingCalories(
            burned: healthKitManager.totalCaloriesBurned,
            consumed: foodDataManager.totalCaloriesConsumed
        ))
        if foodDataManager.todayFoodEntries.isEmpty {
            return "I'm here whenever you're ready. What would help you most right now?"
        }
        if remaining < 0 {
            return "Today didn't go quite as planned, and that's okay. One difficult day doesn't erase your progress. What would help you most right now?"
        }
        return "You're showing up. What would help you most right now?"
    }

    private var promptList: some View {
        VStack(alignment: .leading, spacing: 8) {
            ForEach(Self.starters, id: \.self) { option in
                Button {
                    pickedPrompt = option
                    send(option, starter: true)
                } label: {
                    HStack(spacing: 10) {
                        Circle()
                            .strokeBorder(pickedPrompt == option ? TevlePalette.sage : TevlePalette.track, lineWidth: 2)
                            .background(Circle().fill(pickedPrompt == option ? TevlePalette.sage : Color.clear))
                            .frame(width: 18, height: 18)
                        Text(option)
                            .font(.system(size: 15, weight: .medium, design: .rounded))
                            .foregroundColor(TevlePalette.ink)
                        Spacer()
                    }
                    .padding(.vertical, 6)
                }
                .buttonStyle(.plain)
                .disabled(thinking)
            }
        }
        .padding(14)
        .background(TevleCardBackground(corner: 18))
    }

    private var composer: some View {
        HStack(spacing: 10) {
            TextField("Type a message...", text: $input, axis: .vertical)
                .lineLimit(1...4)
                .focused($isComposerFocused)
                .font(.system(size: 15, design: .rounded))
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .background(
                    Capsule(style: .continuous)
                        .fill(Color.white)
                        .overlay(Capsule(style: .continuous).strokeBorder(TevlePalette.cardBorder, lineWidth: 1))
                )
            Button {
                send(input, starter: false)
            } label: {
                Image(systemName: "arrow.up")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundColor(.white)
                    .frame(width: 36, height: 36)
                    .background(Circle().fill(TevlePalette.sage))
            }
            .disabled(input.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || thinking)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(TevlePalette.canvas.ignoresSafeArea(.keyboard))
    }

    private func emberBubble(_ text: String) -> some View {
        HStack(alignment: .top, spacing: 8) {
            EmberFlameAvatar(level: 3, size: 28)
                .frame(width: 32, height: 36)
            Text(text)
                .font(.system(size: 15, weight: .medium, design: .rounded))
                .foregroundColor(TevlePalette.ink)
                .padding(12)
                .background(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .fill(Color.white)
                )
            Spacer(minLength: 36)
        }
    }

    private func bubble(_ m: CheckInMessage) -> some View {
        HStack(alignment: .top, spacing: 8) {
            if m.fromUser {
                Spacer(minLength: 40)
                Text(m.text)
                    .font(.system(size: 15, weight: .medium, design: .rounded))
                    .foregroundColor(TevlePalette.card)
                    .padding(12)
                    .background(
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .fill(TevlePalette.sage)
                    )
            } else {
                EmberFlameAvatar(level: 3, size: 28)
                    .frame(width: 32, height: 36)
                Text(m.text)
                    .font(.system(size: 15, weight: .medium, design: .rounded))
                    .foregroundColor(TevlePalette.ink)
                    .padding(12)
                    .background(
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .fill(Color.white)
                    )
                Spacer(minLength: 36)
            }
        }
    }

    // MARK: Sending

    private func send(_ raw: String, starter: Bool) {
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        AnalyticsService.track(starter ? "CheckIn.prompt.\(text)" : "CheckIn.prompt.custom")
        input = ""
        messages.append(CheckInMessage(fromUser: true, text: text))
        saveHistory()
        thinking = true
        let snap = snapshot()
        let history = Array(messages.suffix(10))
        Task {
            var reply = await CheckInAI.reply(voice: voice, heroName: heroName, snapshot: snap, history: history)
            if reply == nil { AnalyticsService.track("CheckIn.fallback") }
            if reply == nil { reply = CheckInFallback.answer(text, snap: snap, voice: voice) }
            messages.append(CheckInMessage(fromUser: false, text: reply ?? ""))
            saveHistory()
            thinking = false
        }
    }

    private func snapshot() -> CheckInSnapshot {
        let cal = Calendar.current
        let today = cal.startOfDay(for: Date())
        let weekStart = cal.date(byAdding: .day, value: -7, to: today) ?? today
        let week = foodDataManager.entries(from: weekStart, to: today)
        let byDay = Dictionary(grouping: week) { cal.startOfDay(for: $0.timestamp) }
        let avg = byDay.isEmpty ? 0 : Int(byDay.values.map { $0.reduce(0) { $0 + $1.calories } }.reduce(0, +) / Double(byDay.count))
        let goal = Int(calorieGoalManager.dailyCalorieGoal)
        let eaten = Int(foodDataManager.totalCaloriesConsumed)
        let remaining = Int(calorieGoalManager.calculateRemainingCalories(burned: healthKitManager.totalCaloriesBurned, consumed: foodDataManager.totalCaloriesConsumed))
        return CheckInSnapshot(
            caloriesEaten: eaten, calorieGoal: goal, caloriesRemaining: remaining,
            proteinG: Int(foodDataManager.totalProtein), proteinGoalG: Int(calorieGoalManager.dailyProteinGoal),
            carbsG: Int(foodDataManager.totalCarbs), carbsGoalG: Int(calorieGoalManager.dailyCarbsGoal),
            fatG: Int(foodDataManager.totalFat), fatGoalG: Int(calorieGoalManager.dailyFatGoal),
            waterOz: Int(waterManager.totalOz), waterGoalOz: Int(waterManager.goalOz),
            workoutsToday: healthKitManager.workouts.filter { cal.isDateInToday($0.startDate) }.map { "\($0.displayName) \(Int($0.duration / 60)) min" },
            exerciseMinutesToday: Int(healthKitManager.exerciseMinutes),
            workoutsLast7Days: center.workoutsInLastDays(7),
            avgCaloriesLast7Days: avg,
            daysLoggedLast7: byDay.count,
            mood: center.mood?.rawValue,
            mealsLoggedToday: Array(Set(foodDataManager.todayFoodEntries.map(\.resolvedMealType))).sorted()
        )
    }

    private func loadHistory() {
        if let data = UserDefaults.standard.data(forKey: Self.historyKey),
           let saved = try? JSONDecoder().decode([CheckInMessage].self, from: data) {
            messages = saved
        }
    }

    private func saveHistory() {
        let trimmed = Array(messages.suffix(60))
        UserDefaults.standard.set(try? JSONEncoder().encode(trimmed), forKey: Self.historyKey)
    }
}

// MARK: - AI

enum CheckInAI {
    private static var apiKey: String? {
        guard let raw = Bundle.main.object(forInfoDictionaryKey: "OPENAI_API_KEY") as? String else { return nil }
        let key = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        let bad = ["", "your_api_key", "changeme", "todo", "xxx", "null", "none"]
        return bad.contains(key.lowercased()) || key.hasPrefix("$(") ? nil : key
    }

    /// Returns nil on missing key, no credits, network or parse errors (caller falls back).
    static func reply(voice: CompanionVoice, heroName: String, snapshot: CheckInSnapshot, history: [CheckInMessage]) async -> String? {
        guard let apiKey else { return nil }
        let enc = JSONEncoder()
        enc.outputFormatting = [.sortedKeys]
        let json = (try? enc.encode(snapshot)).flatMap { String(data: $0, encoding: .utf8) } ?? "{}"
        let system = """
        \(voice.personaPrompt) Your name is Ember. You are a supportive personal health buddy inside the Tevle app. Never call yourself a companion.
        Coaching style: \(CoachingStyle.current.promptHint)
        Tone: about 80% encouragement, 15% practical coaching, 5% light humor. Keep replies under 90 words.
        Use the user's real data below; quote numbers when helpful. Today's data (JSON): \(json)
        Safety rules: no medical diagnoses or claims; suggest seeing a professional for medical concerns.
        Never encourage undereating, skipping meals, large calorie deficits or rapid weight loss; never praise eating less.
        Stay weight-neutral, never shame or guilt. If calories remaining is negative, don't scold; suggest balance.
        """
        var msgs: [[String: String]] = [["role": "system", "content": system]]
        for m in history { msgs.append(["role": m.fromUser ? "user" : "assistant", "content": m.text]) }
        let body: [String: Any] = ["model": "gpt-4o-mini", "messages": msgs, "temperature": 0.7, "max_tokens": 220]
        guard let url = URL(string: "https://api.openai.com/v1/chat/completions"),
              let data = try? JSONSerialization.data(withJSONObject: body) else { return nil }
        var req = URLRequest(url: url, timeoutInterval: 20)
        req.httpMethod = "POST"
        req.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.httpBody = data
        do {
            let (respData, resp) = try await URLSession.shared.data(for: req)
            guard (resp as? HTTPURLResponse)?.statusCode == 200,
                  let obj = try JSONSerialization.jsonObject(with: respData) as? [String: Any],
                  let choices = obj["choices"] as? [[String: Any]],
                  let message = choices.first?["message"] as? [String: Any],
                  let content = message["content"] as? String else { return nil }
            let trimmed = content.trimmingCharacters(in: .whitespacesAndNewlines)
            return trimmed.isEmpty ? nil : trimmed
        } catch {
            return nil
        }
    }
}

// MARK: - Deterministic fallback

enum CheckInFallback {
    static func answer(_ question: String, snap s: CheckInSnapshot, voice: CompanionVoice) -> String {
        let q = question.lowercased()
        let proteinLeft = max(0, s.proteinGoalG - s.proteinG)
        let waterLeft = max(0, s.waterGoalOz - s.waterOz)
        if q.contains("eat") || q.contains("food") || q.contains("hungry") {
            var parts: [String] = []
            if s.caloriesRemaining > 0 { parts.append("You have about \(s.caloriesRemaining) cal left today.") }
            if proteinLeft > 0 {
                parts.append("Protein is \(proteinLeft) g short. Greek yogurt, eggs, chicken, tofu or a protein shake are easy wins.")
            } else {
                parts.append("Protein's covered. Add veggies or fruit for fiber and color.")
            }
            if s.caloriesRemaining <= 0 { parts.append("If you're hungry, eat. Pick something balanced and enjoy it.") }
            return parts.joined(separator: " ")
        }
        if q.contains("tired") || q.contains("exhaust") || q.contains("sleep") {
            return "Thanks for telling me. Today, keep it simple: regular meals, \(waterLeft > 0 ? "\(waterLeft) oz more water, " : "")a gentle walk if you feel like it, and an earlier night. Rest is part of progress."
        }
        if q.contains("motivat") {
            let lines: [CompanionVoice: String] = [
                .ember: "You've shown up \(s.daysLoggedLast7) of the last 7 days. That's real fire! One more good choice today keeps it burning.",
                .nyx: "\(s.daysLoggedLast7) of 7 days logged. Consistency beats intensity. Next step: one small, deliberate win.",
                .boulder: "\(s.daysLoggedLast7) days logged this week. Mountains are built a stone at a time. Place one more today.",
                .willow: "You've logged \(s.daysLoggedLast7) of the last 7 days! I'm proud of you. Let's do something fun and active today?",
                .orbit: "Data says: \(s.daysLoggedLast7)/7 days logged, \(s.workoutsLast7Days) workouts this week. Trend positive. Recommended action: keep going."
            ]
            return lines[voice] ?? lines[.orbit]!
        }
        // "How am I doing?" and anything else: summary.
        var parts = ["Today: \(s.caloriesEaten) of \(s.calorieGoal) cal, protein \(s.proteinG)/\(s.proteinGoalG) g, water \(s.waterOz)/\(s.waterGoalOz) oz."]
        if !s.workoutsToday.isEmpty { parts.append("Workouts: \(s.workoutsToday.joined(separator: ", ")).") }
        parts.append("This week: \(s.workoutsLast7Days) workout\(s.workoutsLast7Days == 1 ? "" : "s"), \(s.daysLoggedLast7) days logged\(s.avgCaloriesLast7Days > 0 ? ", about \(s.avgCaloriesLast7Days) cal/day on average" : "").")
        if proteinLeft > 0 { parts.append("Easy next win: add some protein (\(proteinLeft) g to go).") }
        else if waterLeft > 0 { parts.append("Easy next win: \(waterLeft) oz more water.") }
        else { parts.append("You're on track. Nice work!") }
        return parts.joined(separator: " ")
    }
}
