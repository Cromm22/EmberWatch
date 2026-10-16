import SwiftUI

// MARK: - Payload

struct SharedMealItem: Codable, Hashable {
    var name: String
    var calories: Double
    var protein: Double
    var carbs: Double
    var fat: Double
    var sodium: Double
    var servings: Double
    var caloriesPerServing: Double
    var proteinPerServing: Double
    var carbsPerServing: Double
    var fatPerServing: Double
    var sodiumPerServing: Double
    var servingSizeGrams: Double
    var amountUnit: String
    var amountQuantity: Double
    var gramsPerCup: Double
    var gramsPerCupIsEstimated: Bool
    var amountLabel: String

    init(entry: FoodEntry) {
        name = entry.name
        calories = entry.calories
        protein = entry.protein
        carbs = entry.carbs
        fat = entry.fat
        sodium = entry.sodium
        servings = entry.servings
        caloriesPerServing = entry.caloriesPerServing
        proteinPerServing = entry.proteinPerServing
        carbsPerServing = entry.carbsPerServing
        fatPerServing = entry.fatPerServing
        sodiumPerServing = entry.sodiumPerServing
        servingSizeGrams = entry.servingSizeGrams
        amountUnit = entry.amountUnit
        amountQuantity = entry.amountQuantity
        gramsPerCup = entry.gramsPerCup
        gramsPerCupIsEstimated = entry.gramsPerCupIsEstimated
        amountLabel = entry.amountDisplayLabel
    }

    /// New log entry scaled by `multiplier` (1 = as shared).
    func makeEntry(mealType: MealType, multiplier m: Double, timestamp: Date) -> FoodEntry {
        FoodEntry(
            name: name,
            calories: calories * m,
            protein: protein * m,
            carbs: carbs * m,
            fat: fat * m,
            sodium: sodium * m,
            timestamp: timestamp,
            mealType: mealType.rawValue,
            servings: servings * m,
            caloriesPerServing: caloriesPerServing,
            proteinPerServing: proteinPerServing,
            carbsPerServing: carbsPerServing,
            fatPerServing: fatPerServing,
            sodiumPerServing: sodiumPerServing,
            servingSizeGrams: servingSizeGrams,
            amountUnit: amountUnit,
            amountQuantity: amountQuantity * m,
            gramsPerCup: gramsPerCup,
            gramsPerCupIsEstimated: gramsPerCupIsEstimated
        )
    }
}

struct SharedMealPayload: Codable, Hashable {
    var senderName: String
    var mealName: String
    var mealDate: Date
    var note: String
    var items: [SharedMealItem]

    var totalCalories: Double { items.reduce(0) { $0 + $1.calories } }
    var totalProtein: Double { items.reduce(0) { $0 + $1.protein } }
    var totalCarbs: Double { items.reduce(0) { $0 + $1.carbs } }
    var totalFat: Double { items.reduce(0) { $0 + $1.fat } }
    var totalSodium: Double { items.reduce(0) { $0 + $1.sodium } }
}

struct IncomingSharedMeal: Identifiable, Hashable {
    let id: String
    let fromCode: String
    let senderName: String
    let sentAt: Date
    let payload: SharedMealPayload

    var headline: String { "\(senderName) shared \(payload.mealName)" }
}

// MARK: - Sender sheet

struct ShareMealSheet: View {
    let meal: MealType
    let items: [FoodEntry]
    @EnvironmentObject var friendsManager: FriendsManager
    @Environment(\.dismiss) private var dismiss
    @AppStorage("mealShare.senderName") private var senderName: String = ""
    @State private var selected: Set<String> = []
    @State private var note = ""
    @State private var isSending = false
    @State private var errorMessage: String?
    @State private var sentCount: Int?

    private var friends: [Friend] { friendsManager.friends.filter { !$0.isCurrentUser } }

    var body: some View {
        NavigationView {
            Form {
                Section("Meal") {
                    HStack {
                        Label(meal.sectionTitle, systemImage: meal.icon)
                        Spacer()
                        Text("\(items.count) item\(items.count == 1 ? "" : "s") · \(Int(items.reduce(0) { $0 + $1.calories })) cal")
                            .foregroundColor(.secondary)
                    }
                }
                Section {
                    if !friendsManager.isCloudKitAvailable {
                        Text(friendsManager.cloudKitError ?? "iCloud is unavailable. Sign in to iCloud to share meals.")
                            .foregroundColor(.secondary)
                    } else if friends.isEmpty {
                        Text("Add a friend to share meals. Use their invite code on the Friends screen.")
                            .foregroundColor(.secondary)
                    } else {
                        ForEach(friends) { friend in
                            Button {
                                if selected.contains(friend.id) { selected.remove(friend.id) } else { selected.insert(friend.id) }
                            } label: {
                                HStack {
                                    VStack(alignment: .leading, spacing: 1) {
                                        Text(friend.name).foregroundColor(.primary)
                                        if let hero = friend.heroName, hero != friend.name {
                                            Text(hero).font(.caption).foregroundColor(.secondary)
                                        }
                                    }
                                    Spacer()
                                    Image(systemName: selected.contains(friend.id) ? "checkmark.circle.fill" : "circle")
                                        .foregroundColor(selected.contains(friend.id) ? EmberColors.ember : .secondary)
                                }
                            }
                        }
                    }
                } header: { Text("Share with") }
                Section("From") {
                    TextField("Your name", text: $senderName)
                        .textInputAutocapitalization(.words)
                }
                Section("Note (optional)") {
                    TextField("e.g. Made a double batch!", text: $note, axis: .vertical)
                        .lineLimit(1...4)
                }
                if let errorMessage {
                    Section { Text(errorMessage).foregroundColor(.red) }
                }
                Section {
                    Button {
                        AnalyticsService.track("ShareMeal.send")
                        Task { await send() }
                    } label: {
                        HStack {
                            Spacer()
                            if isSending { ProgressView() } else { Text("Share Meal").fontWeight(.semibold) }
                            Spacer()
                        }
                    }
                    .disabled(selected.isEmpty || isSending || items.isEmpty)
                }
            }
            .onAppear {
                if senderName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    senderName = UserDefaults.standard.string(forKey: "profile.realName") ?? ""
                }
            }
            .navigationTitle("Share \(meal.sectionTitle)")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
            }
            .alert("Meal shared", isPresented: Binding(get: { sentCount != nil }, set: { if !$0 { sentCount = nil; dismiss() } })) {
                Button("OK") { sentCount = nil; dismiss() }
            } message: {
                Text("Sent to \(sentCount ?? 0) friend\(sentCount == 1 ? "" : "s").")
            }
        }
    }

    private func send() async {
        isSending = true
        errorMessage = nil
        let name = senderName.trimmingCharacters(in: .whitespacesAndNewlines)
        let payload = SharedMealPayload(
            senderName: name,
            mealName: meal.rawValue,
            mealDate: items.first?.timestamp ?? Date(),
            note: note.trimmingCharacters(in: .whitespacesAndNewlines),
            items: items.map(SharedMealItem.init(entry:))
        )
        let codes = friends.map(\.id).filter { selected.contains($0) }
        do {
            let count = try await friendsManager.shareMeal(payload, to: codes)
            if count < codes.count {
                errorMessage = "Shared with \(count) of \(codes.count). Try again for the rest."
            }
            sentCount = count
        } catch {
            errorMessage = "Couldn't share: \(error.localizedDescription)"
        }
        isSending = false
    }
}

// MARK: - Recipient

struct SharedMealBannerRow: View {
    let meal: IncomingSharedMeal

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "gift.fill")
                .foregroundColor(EmberColors.ember)
                .frame(width: 32, height: 32)
                .background(Circle().fill(EmberColors.ember.opacity(0.15)))
            VStack(alignment: .leading, spacing: 2) {
                Text(meal.headline)
                    .font(.subheadline).fontWeight(.semibold)
                    .foregroundColor(EmberColors.cream)
                Text("\(meal.payload.items.count) item\(meal.payload.items.count == 1 ? "" : "s") · \(Int(meal.payload.totalCalories)) cal · \(meal.sentAt.formatted(.relative(presentation: .named)))")
                    .font(.caption)
                    .foregroundColor(EmberColors.cream.opacity(0.6))
            }
            Spacer()
            Image(systemName: "chevron.right")
                .font(.caption)
                .foregroundColor(EmberColors.cream.opacity(0.4))
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 14).fill(EmberColors.ember.opacity(0.08)))
        .contentShape(Rectangle())
    }
}

struct SharedMealDetailSheet: View {
    let meal: IncomingSharedMeal
    var onAdded: (Int) -> Void = { _ in }
    @EnvironmentObject var friendsManager: FriendsManager
    @EnvironmentObject var foodDataManager: FoodDataManager
    @Environment(\.dismiss) private var dismiss
    @State private var slot: MealType
    @State private var multiplier: Double = 1
    @State private var confirmDismiss = false

    private static let multipliers: [(String, Double)] = [("½", 0.5), ("1", 1), ("1½", 1.5), ("2", 2)]

    init(meal: IncomingSharedMeal, onAdded: @escaping (Int) -> Void = { _ in }) {
        self.meal = meal
        self.onAdded = onAdded
        _slot = State(initialValue: MealType(rawValue: meal.payload.mealName) ?? .dinner)
    }

    var body: some View {
        NavigationView {
            Form {
                Section {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(meal.headline).font(.headline)
                        Text(meal.payload.mealDate.formatted(date: .abbreviated, time: .omitted))
                            .font(.caption).foregroundColor(.secondary)
                        if !meal.payload.note.isEmpty {
                            Text("“\(meal.payload.note)”").font(.subheadline).padding(.top, 4)
                        }
                    }
                }
                Section("Items") {
                    ForEach(Array(meal.payload.items.enumerated()), id: \.offset) { _, item in
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(item.name)
                                Text(item.amountLabel).font(.caption).foregroundColor(.secondary)
                            }
                            Spacer()
                            Text("\(Int((item.calories * multiplier).rounded())) cal").foregroundColor(.secondary)
                        }
                    }
                }
                Section("Totals\(multiplier == 1 ? "" : " (×\(multiplierLabel))")") {
                    totalRow("Calories", meal.payload.totalCalories, "cal")
                    totalRow("Protein", meal.payload.totalProtein, "g")
                    totalRow("Carbs", meal.payload.totalCarbs, "g")
                    totalRow("Fat", meal.payload.totalFat, "g")
                    totalRow("Sodium", meal.payload.totalSodium, "mg")
                }
                Section("Add to my log") {
                    Picker("Meal", selection: $slot) {
                        ForEach(MealType.allCases) { Text($0.sectionTitle).tag($0) }
                    }
                    Picker("Portion", selection: $multiplier) {
                        ForEach(Self.multipliers, id: \.1) { Text($0.0).tag($0.1) }
                    }
                    .pickerStyle(.segmented)
                    Button {
                        AnalyticsService.track("SharedMeal.addToLog")
                        addToLog()
                    } label: {
                        HStack { Spacer(); Text("Add to my log").fontWeight(.semibold); Spacer() }
                    }
                }
                Section {
                    Button(role: .destructive) { confirmDismiss = true } label: {
                        HStack { Spacer(); Text("Dismiss"); Spacer() }
                    }
                }
            }
            .navigationTitle("Shared with you")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() } } }
            .confirmationDialog("Dismiss this shared meal?", isPresented: $confirmDismiss, titleVisibility: .visible) {
                Button("Dismiss", role: .destructive) {
                    AnalyticsService.track("SharedMeal.dismiss")
                    friendsManager.markMealHandled(meal.id)
                    dismiss()
                }
            }
        }
    }

    private var multiplierLabel: String { Self.multipliers.first { $0.1 == multiplier }?.0 ?? "\(multiplier)" }

    private func totalRow(_ title: String, _ value: Double, _ unit: String) -> some View {
        HStack {
            Text(title)
            Spacer()
            Text("\(Int((value * multiplier).rounded())) \(unit)").foregroundColor(.secondary)
        }
    }

    private func addToLog() {
        let now = Date()
        for (i, item) in meal.payload.items.enumerated() {
            let entry = item.makeEntry(mealType: slot, multiplier: multiplier, timestamp: now.addingTimeInterval(Double(i) * 0.001))
            foodDataManager.addFoodEntry(entry)
        }
        friendsManager.markMealHandled(meal.id)
        onAdded(meal.payload.items.count)
        dismiss()
    }
}
