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

    private static let historyKey = "checkin.history.v1"
    private static let starters = ["How am I doing?", "What should I eat?", "Motivate me", "I'm tired today"]

    private var voice: CompanionVoice { CompanionVoice.from(characterManager.selectedBuild) }
    private var heroName: String { characterManager.selectedBuild.map { HeroNameStore.shared.name(for: $0) } ?? "Orbit" }
    private var heroImage: String { characterManager.selectedBuild?.heroImageName ?? "EmberHero" }

    var body: some View {
        NavigationView {
            VStack(spacing: 0) {
                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: 10) {
                            if messages.isEmpty {
                                bubble(CheckInMessage(fromUser: false, text: "Hi! I'm \(heroName). Ask me anything about your day."))
                            }
                            ForEach(messages) { bubble($0).id($0.id) }
                            if thinking {
                                HStack { ProgressView(); Text("\(heroName) is thinking…").font(.caption).foregroundColor(.secondary) }
                                    .id("thinking")
                            }
                        }
                        .padding()
                    }
                    .onChange(of: messages.count) { _, _ in
                        if let last = messages.last { withAnimation { proxy.scrollTo(last.id, anchor: .bottom) } }
                    }
                }
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(Self.starters, id: \.self) { s in
                            Button(s) { send(s, starter: true) }
                                .font(.caption.weight(.semibold))
                                .foregroundColor(EmberColors.ember)
                                .padding(.horizontal, 12).padding(.vertical, 7)
                                .background(Capsule().stroke(EmberColors.ember.opacity(0.6)))
                                .disabled(thinking)
                        }
                    }
                    .padding(.horizontal)
                    .padding(.vertical, 6)
                }
                HStack(spacing: 8) {
                    TextField("Message \(heroName)", text: $input, axis: .vertical)
                        .lineLimit(1...4)
                        .padding(10)
                        .background(RoundedRectangle(cornerRadius: 12).fill(Color(.secondarySystemBackground)))
                    Button {
                        send(input, starter: false)
                    } label: {
                        Image(systemName: "arrow.up.circle.fill").font(.title2).foregroundColor(EmberColors.ember)
                    }
                    .disabled(input.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || thinking)
                }
                .padding()
            }
            .navigationTitle("")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .principal) { EmptyView() }
                ToolbarItem(placement: .cancellationAction) { Button("Done") { dismiss() } }
                ToolbarItem(placement: .primaryAction) {
                    Menu {
                        Button("Clear history", role: .destructive) {
                            messages = []
                            saveHistory()
                        }
                    } label: { Image(systemName: "ellipsis.circle") }
                }
            }
            .onAppear {
                loadHistory()
                if let ctx = center.checkInContext {
                    messages.append(CheckInMessage(fromUser: false, text: ctx))
                    center.checkInContext = nil
                    saveHistory()
                }
            }
        }
    }

    private func bubble(_ m: CheckInMessage) -> some View {
        HStack(alignment: .bottom, spacing: 8) {
            if m.fromUser { Spacer(minLength: 40) } else {
                Image(heroImage).resizable().scaledToFit().frame(width: 28, height: 28)
            }
            Text(m.text)
                .font(.subheadline)
                .foregroundColor(m.fromUser ? .white : .black)
                .padding(10)
                .background(RoundedRectangle(cornerRadius: 14).fill(m.fromUser ? EmberColors.ember : Color(red: 0.93, green: 0.96, blue: 1.0)))
                .fixedSize(horizontal: false, vertical: true)
            if !m.fromUser { Spacer(minLength: 40) }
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
        \(voice.personaPrompt) Your name is \(heroName). You are a supportive personal health buddy inside the EmberWatch app.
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
