import SwiftUI

// MARK: - Voice & mood

enum CompanionVoice: String {
    case ember, nyx, boulder, willow, orbit

    static func from(_ build: BuildKind?) -> CompanionVoice {
        switch build?.canonical {
        case .warrior?: return .ember
        case .assassin?: return .nyx
        case .tank?: return .boulder
        case .ranger?: return .willow
        default: return .orbit
        }
    }

    var personaPrompt: String {
        switch self {
        case .ember: return "You are Ember, an energetic, upbeat fire dragon. Short, warm, enthusiastic sentences."
        case .nyx: return "You are Nyx, a focused, quietly confident shadowcat. Crisp, direct, encouraging."
        case .boulder: return "You are Boulder, a calm, steady stone golem. Grounded, patient, reassuring."
        case .willow: return "You are Willow, a friendly, playful spirit wolf. Kind, casual, supportive."
        case .orbit: return "You are Orbit, an analytical, gently witty robot. Clear numbers, practical tips."
        }
    }
}

enum DayMood: String, CaseIterable {
    case great, tired, plan

    var chipTitle: String {
        switch self {
        case .great: return "Feeling great"
        case .tired: return "A little tired"
        case .plan: return "Let's make a plan"
        }
    }
}

enum CompanionTier: Int { case micro = 1, bubble = 2, celebration = 3 }

struct CompanionMessage: Identifiable, Equatable {
    let id = UUID()
    let tier: CompanionTier
    let topic: String
    let text: String
}

// MARK: - Settings keys

enum CompanionSettings {
    static let morningEnabled = "companion.morningEnabled"
    static let proactiveEnabled = "companion.proactiveEnabled"
    /// 0 = fewer (2/day), 1 = normal (4/day), 2 = more (6/day)
    static let frequency = "companion.frequency"

    static var dailyCap: Int {
        switch UserDefaults.standard.object(forKey: frequency) as? Int ?? 1 {
        case 0: return 2
        case 2: return 6
        default: return 4
        }
    }

    static var proactiveOn: Bool { UserDefaults.standard.object(forKey: proactiveEnabled) as? Bool ?? true }
}

// MARK: - Engine

/// Deterministic rules engine for reactions after logging. One message at a time,
/// capped per day, no repeated topics per day. Never praises undereating or weight loss.
@MainActor
final class CompanionCenter: ObservableObject {
    static let shared = CompanionCenter()

    @Published var current: CompanionMessage?
    @Published var celebration: CompanionMessage?
    @Published var microPulse = 0
    @Published var showCheckIn = false
    @Published var checkInContext: String?
    @Published private(set) var lastReactionAt = Date.distantPast
    @Published var mood: DayMood? {
        didSet { UserDefaults.standard.set(mood?.rawValue, forKey: "companion.mood.\(Self.dayKey())") }
    }

    var voice: CompanionVoice = .orbit
    var heroName: String = "Orbit"

    private let d = UserDefaults.standard
    private var clearTask: Task<Void, Never>?

    private init() {
        mood = d.string(forKey: "companion.mood.\(Self.dayKey())").flatMap(DayMood.init(rawValue:))
    }

    nonisolated static func dayKey(_ date: Date = Date()) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd"
        return f.string(from: date)
    }

    func refreshMood() {
        mood = d.string(forKey: "companion.mood.\(Self.dayKey())").flatMap(DayMood.init(rawValue:))
    }

    // MARK: Daily caps

    private var shownTopics: [String] {
        get { d.stringArray(forKey: "companion.topics.\(Self.dayKey())") ?? [] }
        set { d.set(newValue, forKey: "companion.topics.\(Self.dayKey())") }
    }

    // MARK: Workout history (local; HealthKit list only covers today)

    struct WorkoutRecord: Codable { let key: String; let type: String; let minutes: Double; let date: Date }

    private var workoutHistory: [WorkoutRecord] {
        get { (d.data(forKey: "companion.workouts").flatMap { try? JSONDecoder().decode([WorkoutRecord].self, from: $0) }) ?? [] }
        set {
            let trimmed = newValue.filter { $0.date > Date().addingTimeInterval(-120 * 86400) }
            d.set(try? JSONEncoder().encode(trimmed), forKey: "companion.workouts")
        }
    }

    func workoutsInLastDays(_ days: Int) -> Int {
        let cutoff = Calendar.current.startOfDay(for: Date().addingTimeInterval(-Double(days - 1) * 86400))
        return workoutHistory.filter { $0.date >= cutoff }.count
    }

    func workouts(on day: Date) -> [WorkoutRecord] {
        workoutHistory.filter { Calendar.current.isDate($0.date, inSameDayAs: day) }
    }

    // MARK: Events

    private var seenFood: Set<String> {
        get { Set(d.stringArray(forKey: "companion.seenFood.\(Self.dayKey())") ?? []) }
        set { d.set(Array(newValue), forKey: "companion.seenFood.\(Self.dayKey())") }
    }

    /// Call whenever today's food list changes. New entries trigger reactions; the first
    /// snapshot of the day (app launch) is recorded silently.
    func foodChanged(_ entries: [FoodEntry]) {
        let ids = Set(entries.map { $0.id.uuidString })
        let initKey = "companion.foodInit.\(Self.dayKey())"
        guard d.bool(forKey: initKey) else {
            seenFood = ids
            d.set(true, forKey: initKey)
            return
        }
        let new = entries.filter { !seenFood.contains($0.id.uuidString) }
        seenFood = seenFood.union(ids)
        guard let latest = new.max(by: { $0.timestamp < $1.timestamp }) else { return }
        micro()
        let mealProtein = new.reduce(0) { $0 + $1.protein }
        let mainMeals = Set(entries.map(\.resolvedMealType)).intersection(["Breakfast", "Lunch", "Dinner"])
        if mainMeals.count == 3 && !Set(entries.filter { !new.contains($0) }.map(\.resolvedMealType)).isSuperset(of: mainMeals) {
            post(.bubble, topic: "threeMeals", values: [:])
        } else if mealProtein >= 30 || latest.protein >= 30 {
            post(.bubble, topic: "protein", values: ["protein": "\(Int(max(mealProtein, latest.protein)))"])
        }
    }

    func waterChanged(fromOz: Double, toOz: Double, goalOz: Double) {
        guard toOz > fromOz else { return }
        micro()
        if fromOz < goalOz && toOz >= goalOz {
            post(.bubble, topic: "water", values: ["oz": "\(Int(goalOz))"])
        }
    }

    func workoutsChanged(_ workouts: [WorkoutData]) {
        var history = workoutHistory
        let known = Set(history.map(\.key))
        let initKey = "companion.workoutInit"
        let silent = !d.bool(forKey: initKey)
        d.set(true, forKey: initKey)
        var reactions: [(CompanionTier, String, [String: String])] = []
        for w in workouts.sorted(by: { $0.startDate < $1.startDate }) {
            let key = "\(w.displayName)|\(Int(w.startDate.timeIntervalSince1970))"
            guard !known.contains(key) else { continue }
            let minutes = w.duration / 60
            let previous = history.filter { $0.type == w.displayName }
            history.append(WorkoutRecord(key: key, type: w.displayName, minutes: minutes, date: w.startDate))
            guard !silent, Calendar.current.isDateInToday(w.startDate) else { continue }
            let values = ["type": w.displayName.lowercased(), "min": "\(Int(minutes.rounded()))"]
            if previous.count >= 2, let best = previous.map(\.minutes).max(), minutes > best + 0.5 {
                reactions.append((.celebration, "pb", values))
            } else if let last = previous.max(by: { $0.date < $1.date }), minutes > last.minutes + 0.5 {
                reactions.append((.bubble, "longer", values))
            } else {
                reactions.append((.micro, "", values))
            }
        }
        workoutHistory = history
        guard !reactions.isEmpty else { return }
        micro()
        if let r = reactions.first(where: { $0.0 != .micro }) {
            post(r.0, topic: r.1, values: r.2)
        } else {
            let week = workoutsInLastDays(7)
            if week == 3 || week == 5 {
                post(.bubble, topic: "week", values: ["n": "\(week)"])
            }
        }
    }

    // MARK: Posting

    private func micro() {
        lastReactionAt = Date()
        microPulse &+= 1
    }

    private func post(_ tier: CompanionTier, topic: String, values: [String: String]) {
        guard tier != .micro, CompanionSettings.proactiveOn else { return }
        var topics = shownTopics
        guard !topics.contains(topic), topics.count < CompanionSettings.dailyCap else { return }
        guard current == nil, celebration == nil else { return }
        topics.append(topic)
        shownTopics = topics
        lastReactionAt = Date()
        let text = CompanionCopy.line(topic: topic, voice: voice, mood: mood, values: values, seed: topics.count)
        let msg = CompanionMessage(tier: tier, topic: topic, text: text)
        if tier == .celebration { celebration = msg } else { current = msg }
        clearTask?.cancel()
        clearTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: tier == .celebration ? 6_000_000_000 : 4_500_000_000)
            guard !Task.isCancelled else { return }
            self?.dismiss()
        }
    }

    func dismiss() {
        current = nil
        celebration = nil
    }

    func openCheckIn(context: String?) {
        dismiss()
        checkInContext = context
        showCheckIn = true
    }
}

// MARK: - Copy

/// Message templates per voice. Tone: mostly encouragement, some coaching, a little humor.
/// Weight-neutral: never praises eating less, deficits or weight change.
enum CompanionCopy {
    static func line(topic: String, voice: CompanionVoice, mood: DayMood?, values: [String: String], seed: Int) -> String {
        let options = templates[topic]?[voice] ?? templates[topic]?[.orbit] ?? ["Nice work."]
        let dayHash = CompanionCenter.dayKey().unicodeScalars.reduce(0) { $0 + Int($1.value) }
        var text = options[(dayHash + seed) % options.count]
        for (k, v) in values { text = text.replacingOccurrences(of: "{\(k)}", with: v) }
        if mood == .tired, let soft = tiredSuffix[voice] { text += " " + soft }
        return text
    }

    static let tiredSuffix: [CompanionVoice: String] = [
        .ember: "Go easy on yourself today!",
        .nyx: "Rest counts too.",
        .boulder: "Slow and steady today.",
        .willow: "Be gentle with yourself, okay?",
        .orbit: "Low-energy mode noted."
    ]

    static let templates: [String: [CompanionVoice: [String]]] = [
        "protein": [
            .ember: ["{protein}g of protein! That meal's got serious fuel!", "Boom, {protein}g protein. Your muscles say thanks!"],
            .nyx: ["{protein}g protein. Clean, solid choice.", "Strong meal: {protein}g protein. Keep that focus."],
            .boulder: ["{protein}g protein. A sturdy meal to build on.", "That's {protein}g of protein. Steady fuel."],
            .willow: ["Ooh, {protein}g of protein! Tasty and strong.", "Nice pick! {protein}g protein in one go."],
            .orbit: ["Protein detected: {protein}g. Efficient fueling.", "{protein}g protein logged. My sensors approve."]
        ],
        "water": [
            .ember: ["Water goal smashed! {oz} oz of pure power!", "Hydration complete! You're on fire (the good kind)."],
            .nyx: ["Water goal reached. Sharp mind, sharp body.", "{oz} oz done. That's discipline."],
            .boulder: ["Water goal met. Like rain on a mountain.", "Fully hydrated. Well done."],
            .willow: ["You hit your water goal! Splashy!", "Hydration goal done! Your body's doing a happy dance."],
            .orbit: ["Hydration at 100%. Systems nominal.", "{oz} oz logged. Coolant levels optimal."]
        ],
        "threeMeals": [
            .ember: ["Breakfast, lunch AND dinner logged! Full-day fuel!", "Three meals tracked! You're crushing consistency!"],
            .nyx: ["All three meals logged. That's how habits form.", "Three for three today. Precise."],
            .boulder: ["Three meals logged. A steady rhythm.", "Every main meal tracked today. Solid ground."],
            .willow: ["All three meals in! You're on a roll!", "Breakfast, lunch, dinner—done! Love that."],
            .orbit: ["Meal coverage: 3/3. Data quality excellent.", "Three meals logged. Your trends just got smarter."]
        ],
        "longer": [
            .ember: ["{min} min {type}—longer than last time! Let's go!", "You went further than last time! That's growth!"],
            .nyx: ["{min} minutes. You beat your last {type}.", "Longer than last time. Quiet progress."],
            .boulder: ["{min} minute {type}, a little more than before. Good pace.", "More than last time. Brick by brick."],
            .willow: ["{min} min {type}! More than last time, yay!", "You went longer than last time! Fun, right?"],
            .orbit: ["{min} min {type}: +progress vs. last session.", "Session length up from last time. Trend: positive."]
        ],
        "week": [
            .ember: ["{n} workouts this week! You're unstoppable!", "That's workout #{n} this week. Blazing!"],
            .nyx: ["{n} workouts this week. Consistent.", "Workout {n} of the week. Keep the streak quiet and strong."],
            .boulder: ["{n} workouts this week. Strong foundation.", "{n} sessions this week. Steady wins."],
            .willow: ["{n} workouts this week! High five!", "Look at you, {n} workouts this week!"],
            .orbit: ["Weekly workouts: {n}. Above baseline.", "{n} sessions this week. Graph goes up."]
        ],
        "pb": [
            .ember: ["NEW PERSONAL BEST! {min} min {type}!", "Personal record! Longest {type} yet: {min} min!"],
            .nyx: ["Personal best: {min} min {type}.", "Longest {type} you've logged. Earned."],
            .boulder: ["A new personal best: {min} minutes. Mountains move.", "Longest {type} yet. Well done."],
            .willow: ["Your longest {type} ever—{min} min! Woohoo!", "Personal best! {min} min {type}!"],
            .orbit: ["Record updated: {min} min {type}. New personal best.", "Personal best detected. Logging for posterity."]
        ]
    ]
}

// MARK: - Overlay (L1 / L2 / L3)

struct CompanionReactionOverlay: View {
    @ObservedObject var center = CompanionCenter.shared
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var heroImage: String
    @State private var showCheck = false

    var body: some View {
        ZStack {
            if showCheck {
                Image(systemName: "checkmark.circle.fill")
                    .font(.system(size: 44))
                    .foregroundColor(EmberColors.ember)
                    .background(Circle().fill(Color.white).padding(4))
                    .transition(reduceMotion ? .opacity : .scale.combined(with: .opacity))
                    .allowsHitTesting(false)
            }
            VStack {
                if let msg = center.current {
                    bubble(msg)
                        .transition(reduceMotion ? .opacity : .move(edge: .top).combined(with: .opacity))
                }
                Spacer()
            }
            if let msg = center.celebration {
                celebration(msg)
                    .transition(reduceMotion ? .opacity : .scale.combined(with: .opacity))
            }
        }
        .animation(reduceMotion ? .easeInOut(duration: 0.2) : .spring(response: 0.35, dampingFraction: 0.75), value: center.current)
        .animation(reduceMotion ? .easeInOut(duration: 0.2) : .spring(response: 0.35, dampingFraction: 0.75), value: center.celebration)
        .animation(reduceMotion ? .easeInOut(duration: 0.15) : .spring(response: 0.3, dampingFraction: 0.5), value: showCheck)
        .onChange(of: center.microPulse) { _, _ in
            guard center.current == nil, center.celebration == nil else { return }
            showCheck = true
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) { showCheck = false }
        }
    }

    private func bubble(_ msg: CompanionMessage) -> some View {
        Button {
            AnalyticsService.track("Companion.bubbleTap")
            center.openCheckIn(context: msg.text)
        } label: {
            HStack(spacing: 10) {
                Image(heroImage)
                    .resizable()
                    .scaledToFit()
                    .frame(width: 36, height: 36)
                    .background(Circle().fill(EmberColors.ember.opacity(0.12)))
                Text(msg.text)
                    .font(.subheadline.weight(.semibold))
                    .foregroundColor(EmberColors.ink)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                Image(systemName: "bubble.left.fill")
                    .font(.caption)
                    .foregroundColor(EmberColors.ember)
            }
            .padding(12)
            .background(RoundedRectangle(cornerRadius: 18).fill(Color.white).shadow(color: .black.opacity(0.12), radius: 10, y: 4))
            .padding(.horizontal, 16)
            .padding(.top, 8)
        }
        .buttonStyle(.plain)
        .accessibilityHint("Opens Check In")
    }

    private func celebration(_ msg: CompanionMessage) -> some View {
        VStack(spacing: 12) {
            Image(heroImage)
                .resizable()
                .scaledToFit()
                .frame(width: 96, height: 96)
            Text("Personal best!")
                .font(.title2.bold())
                .foregroundColor(EmberColors.ember)
            Text(msg.text)
                .font(.headline)
                .foregroundColor(EmberColors.ink)
                .multilineTextAlignment(.center)
            HStack(spacing: 12) {
                Button("Skip") { center.dismiss() }
                    .foregroundColor(EmberColors.ink.opacity(0.6))
                Button("Check In") {
                    AnalyticsService.track("Companion.bubbleTap")
                    center.openCheckIn(context: msg.text)
                }
                .fontWeight(.semibold)
                .foregroundColor(.white)
                .padding(.horizontal, 16).padding(.vertical, 8)
                .background(Capsule().fill(EmberColors.ember))
            }
        }
        .padding(24)
        .background(RoundedRectangle(cornerRadius: 24).fill(Color.white).shadow(color: .black.opacity(0.18), radius: 20, y: 8))
        .padding(32)
        .onTapGesture { center.dismiss() }
    }
}
