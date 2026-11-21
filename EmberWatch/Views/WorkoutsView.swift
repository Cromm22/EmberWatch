import SwiftUI
import HealthKit

enum WorkoutFlamePhase {
    case idle
    case growing
    case glowing
    case blazing
    
    init(calories: Double) {
        switch calories {
        case ..<800:
            self = .idle
        case 800..<1200:
            self = .growing
        case 1200..<2000:
            self = .glowing
        default:
            self = .blazing
        }
    }
    
    var scale: CGFloat {
        switch self {
        case .idle: return 1.0
        case .growing: return 1.2
        case .glowing: return 1.5
        case .blazing: return 2.0
        }
    }
    
    var showsGlow: Bool {
        switch self {
        case .idle, .growing: return false
        case .glowing, .blazing: return true
        }
    }
    
    var pulses: Bool {
        self == .blazing
    }
}

private struct QuickAddExercise: Identifiable, Hashable {
    let id: String
    let name: String
    let type: HKWorkoutActivityType
    let icon: String
}

/// Which primary metric field (besides time + calories) a Quick Add drawer shows.
private enum QuickAddMetricField {
    case none
    case distanceMiles
    case laps
    case distanceMiKm
}

struct WorkoutsView: View {
    @EnvironmentObject var healthKitManager: HealthKitManager
    @EnvironmentObject var levelManager: LevelManager
    @EnvironmentObject var emberTalkManager: EmberTalkManager
    @State private var flamePulse = false
    @StateObject private var speechRecognizer = SpeechRecognizer()
    
    /// Only one Quick Add drawer open at a time.
    @State private var expandedQuickAddID: String? = nil
    @State private var distanceText = ""
    @State private var timeText = "30"
    @State private var caloriesText = ""
    /// Persisted mi/km preference for rowing Quick Add drawers.
    @AppStorage("emberwatch.rowingDistanceUnit") private var rowingUnitRaw: String = WorkoutDistanceUnit.miles.rawValue
    @FocusState private var focusedQuickField: QuickAddField?
    
    /// Workout to edit
    @State private var workoutToEdit: WorkoutData?
    @State private var showingHealthConnect = false
    @State private var showingCopyFrom = false
    @State private var copyToastMessage: String?
    @ObservedObject private var workoutFavorites = WorkoutFavoritesStore.shared
    
    private enum QuickAddField: Hashable {
        case distance, time, calories
    }
    
    private var rowingUnit: WorkoutDistanceUnit {
        get { WorkoutDistanceUnit(rawValue: rowingUnitRaw) ?? .miles }
        nonmutating set { rowingUnitRaw = newValue.rawValue }
    }
    
    private let quickAddExercises: [QuickAddExercise] = [
        QuickAddExercise(id: "outdoor-walk", name: "Outdoor walk", type: .walking, icon: "figure.walk"),
        QuickAddExercise(id: "indoor-walk", name: "Indoor walk", type: .walking, icon: "figure.walk"),
        QuickAddExercise(id: "strength", name: "Functional strength training", type: .functionalStrengthTraining, icon: "dumbbell.fill"),
        QuickAddExercise(id: "pool-swim", name: "Pool swim", type: .swimming, icon: "figure.pool.swim"),
        QuickAddExercise(id: "hiit", name: "High intensity interval training", type: .highIntensityIntervalTraining, icon: "bolt.fill"),
        QuickAddExercise(id: "outdoor-cycle", name: "Outdoor cycle", type: .cycling, icon: "bicycle"),
        QuickAddExercise(id: "other", name: "Other", type: .other, icon: "ellipsis.circle"),
        QuickAddExercise(id: "elliptical", name: "Elliptical", type: .elliptical, icon: "figure.elliptical"),
        QuickAddExercise(id: "indoor-run", name: "Indoor run", type: .running, icon: "figure.run"),
        QuickAddExercise(id: "outdoor-run", name: "Outdoor run", type: .running, icon: "figure.run"),
        QuickAddExercise(id: "outdoor-rowing", name: "Outdoor rowing", type: .rowing, icon: "figure.rower"),
        QuickAddExercise(id: "open-water-swim", name: "Open water swim", type: .swimming, icon: "figure.open.water.swim"),
        QuickAddExercise(id: "indoor-cycle", name: "Indoor cycle", type: .cycling, icon: "figure.indoor.cycle"),
        QuickAddExercise(id: "triathlon", name: "Triathlon", type: .swimBikeRun, icon: "figure.mixed.cardio"),
        QuickAddExercise(id: "hiking", name: "Hiking", type: .hiking, icon: "figure.hiking"),
        QuickAddExercise(id: "stair-stepper", name: "Stair stepper", type: .stairClimbing, icon: "figure.stairs"),
        QuickAddExercise(id: "indoor-rowing", name: "Indoor rowing", type: .rowing, icon: "figure.rower"),
        QuickAddExercise(id: "yoga", name: "Yoga", type: .yoga, icon: "figure.yoga")
    ]
    
    private var flamePhase: WorkoutFlamePhase {
        WorkoutFlamePhase(calories: healthKitManager.totalCaloriesBurned)
    }
    
    var body: some View {
        NavigationView {
            ZStack {
                EmberColors.dusk
                    .ignoresSafeArea()
                
                ScrollView {
                    VStack(spacing: 20) {
                        caloriesSummaryCard
                        activityHeader
                        
                        if healthKitManager.workouts.isEmpty && !healthKitManager.isLoading {
                            emptyStateView
                        } else {
                            workoutsList
                        }
                        
                        quickAddSection
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 8)
                    .padding(.bottom, 16)
                }
            }
            .overlay(alignment: .bottom) {
                VStack(spacing: 10) {
                    if let copyToastMessage {
                        Text(copyToastMessage)
                            .font(.subheadline)
                            .fontWeight(.medium)
                            .foregroundColor(EmberColors.cream)
                            .padding(.horizontal, 16)
                            .padding(.vertical, 10)
                            .background(
                                Capsule()
                                    .fill(EmberColors.dusk2.opacity(0.95))
                                    .overlay(
                                        Capsule()
                                            .strokeBorder(EmberColors.ember.opacity(0.45), lineWidth: 1)
                                    )
                            )
                            .transition(.move(edge: .bottom).combined(with: .opacity))
                            .allowsHitTesting(false)
                    }
                    if let banner = levelManager.levelUpBanner {
                        CelebrationToastAnchor {
                            CelebrationToastCard(
                                accent: EmberColors.gold,
                                secondaryAccent: EmberColors.ember
                            ) {
                                Text(banner)
                                    .font(.headline)
                                    .foregroundColor(EmberColors.ink)
                                    .multilineTextAlignment(.leading)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                            }
                        }
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                    }
                }
            }
            .animation(.spring(response: 0.35, dampingFraction: 0.85), value: levelManager.levelUpBanner)
            .navigationTitle("Workouts")
            .navigationBarTitleDisplayMode(.inline)
            .toolbarColorScheme(.light, for: .navigationBar)
            .toolbarBackground(EmberColors.dusk, for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button {
                        showingHealthConnect = true; AnalyticsService.track("Workouts.healthConnect", opensScreen: true)
                    } label: {
                        Image(systemName: healthKitManager.authorizationStatus == .authorized
                              ? "heart.circle.fill"
                              : "heart.circle")
                            .foregroundColor(EmberColors.ember)
                    }
                    .accessibilityLabel("Apple Health")
                }
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("Done") {
                        focusedQuickField = nil
                    }
                    .foregroundColor(EmberColors.ember)
                }
            }
            .onAppear {
                healthKitManager.fetchTodayWorkouts()
                updateFlamePulse()
                observeLoggedWorkouts()
            }
            .onChange(of: healthKitManager.totalCaloriesBurned) { _, _ in
                updateFlamePulse()
                observeLoggedWorkouts()
            }
            .onChange(of: healthKitManager.workouts.map(\.id)) { _, _ in
                observeLoggedWorkouts()
            }
            .refreshable {
                healthKitManager.fetchTodayWorkouts()
                observeLoggedWorkouts()
            }
            .speechPermissionAlert(speechRecognizer)
            .onChange(of: speechRecognizer.completedTranscript) { _, spoken in
                if !spoken.isEmpty {
                    applySpokenWorkout(spoken)
                }
            }
            .onDisappear {
                speechRecognizer.stopListening()
            }
            .sheet(isPresented: Binding(
                get: { workoutToEdit != nil },
                set: { if !$0 { workoutToEdit = nil } }
            )) {
                if let workout = workoutToEdit {
                    EditWorkoutView(workout: workout, isPresentedWorkout: $workoutToEdit)
                        .environmentObject(healthKitManager)
                }
            }
            .sheet(isPresented: $showingHealthConnect, onDismiss: { AnalyticsService.endScreen("Workouts.healthConnect") }) {
                HealthConnectView(showsDismissButton: true)
                    .environmentObject(healthKitManager)
            }
            .sheet(isPresented: $showingCopyFrom, onDismiss: { AnalyticsService.endScreen("Workouts.copyFrom") }) {
                CopyWorkoutsSheet { count in
                    showCopyToast(count == 0 ? "Nothing to copy" : "Copied \(count) workout\(count == 1 ? "" : "s")")
                }
                .environmentObject(healthKitManager)
                .environmentObject(levelManager)
                .presentationDetents([.medium, .large])
            }
        }
        .navigationViewStyle(.stack)
    }
    
    /// Read-only XP hook after HealthKit/local workouts are already in `healthKitManager.workouts`.
    private func observeLoggedWorkouts() {
        levelManager.observeWorkouts(healthKitManager.workouts)
    }

    private func showCopyToast(_ message: String) {
        withAnimation(.easeInOut(duration: 0.2)) {
            copyToastMessage = message
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.6) {
            withAnimation(.easeInOut(duration: 0.25)) {
                if copyToastMessage == message {
                    copyToastMessage = nil
                }
            }
        }
    }

    private func logFavorite(_ favorite: FavoriteWorkout) {
        healthKitManager.addLocalWorkout(favorite.asLocalWorkout)
        observeLoggedWorkouts()
        emberTalkManager.showWorkoutPhrase()
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        AnalyticsService.track("Workouts.favoriteLog")
    }
    
    private func updateFlamePulse() {
        if flamePhase.pulses {
            withAnimation(.easeInOut(duration: 1.2).repeatForever(autoreverses: true)) {
                flamePulse = true
            }
        } else {
            withAnimation(.easeInOut(duration: 0.35)) {
                flamePulse = false
            }
        }
    }
    
    // MARK: - Quick Add field matrix
    
    private func metricField(for exercise: QuickAddExercise) -> QuickAddMetricField {
        switch exercise.id {
        case "strength", "hiit", "elliptical", "stair-stepper", "yoga":
            return .none
        case "pool-swim", "open-water-swim":
            return .laps
        case "outdoor-rowing", "indoor-rowing":
            return .distanceMiKm
        default:
            return .distanceMiles
        }
    }
    
    // MARK: - Quick Add (accordion drawers)
    
    private var quickAddSection: some View {
        VStack(spacing: 12) {
            HStack(alignment: .center, spacing: 8) {
                Text("Quick Add")
                    .font(.headline)
                    .foregroundColor(EmberColors.cream)
                    .frame(maxWidth: .infinity, alignment: .leading)
                
                SpeechMicButton(recognizer: speechRecognizer, accessibilityName: "Dictate workout")
            }
            .padding(.horizontal, 4)
            
            if speechRecognizer.isListening {
                Text(speechRecognizer.transcript.isEmpty ? "Listening…" : speechRecognizer.transcript)
                    .font(.subheadline)
                    .foregroundColor(EmberColors.cream.opacity(0.7))
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 4)
            }
            
            if !workoutFavorites.favorites.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Favorites")
                        .font(.subheadline)
                        .fontWeight(.semibold)
                        .foregroundColor(EmberColors.cream.opacity(0.85))
                        .padding(.horizontal, 4)

                    ForEach(workoutFavorites.favorites) { favorite in
                        FavoriteWorkoutRow(favorite: favorite) {
                            logFavorite(favorite)
                        }
                    }
                }
                .padding(.bottom, 4)
            }

            VStack(spacing: 10) {
                ForEach(quickAddExercises) { exercise in
                    quickAddRow(exercise)
                }
            }
        }
    }
    
    private func applySpokenWorkout(_ spoken: String) {
        guard let parsed = SpokenWorkoutParser.parse(spoken) else { return }
        var exerciseID = parsed.exerciseID
        var found = false
        for exercise in quickAddExercises {
            if exercise.id == exerciseID {
                found = true
                break
            }
        }
        if !found {
            exerciseID = "other"
        }
        
        focusedQuickField = nil
        withAnimation(.easeInOut(duration: 0.28)) {
            expandedQuickAddID = exerciseID
            distanceText = ""
            timeText = String(parsed.minutes)
            if let calories = parsed.calories {
                caloriesText = String(Int(calories.rounded()))
            } else {
                caloriesText = ""
            }
        }
    }
    
    private func quickAddRow(_ exercise: QuickAddExercise) -> some View {
        let isExpanded = expandedQuickAddID == exercise.id
        
        return VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 0) {
                Button {
                    toggleQuickAdd(exercise)
                } label: {
                    HStack(spacing: 14) {
                        Image(systemName: exercise.icon)
                            .font(.title2)
                            .foregroundColor(EmberColors.ember)
                            .frame(width: 44, height: 44)
                            .background(
                                Circle()
                                    .fill(EmberColors.dusk)
                            )

                        Text(exercise.name)
                            .font(.headline)
                            .foregroundColor(EmberColors.cream)
                            .multilineTextAlignment(.leading)
                            .frame(maxWidth: .infinity, alignment: .leading)

                        Image(systemName: isExpanded ? "chevron.up" : "chevron.down")
                            .font(.subheadline.weight(.semibold))
                            .foregroundColor(EmberColors.cream.opacity(0.5))
                    }
                    .padding(.leading, 14)
                    .padding(.vertical, 12)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)

                FavoriteStarButton(isOn: workoutFavorites.isFavorite(favoriteTarget(for: exercise))) {
                    workoutFavorites.toggle(favoriteTarget(for: exercise))
                }
                .padding(.trailing, 10)
            }
            
            if isExpanded {
                quickAddDrawer(for: exercise)
                    .padding(.horizontal, 14)
                    .padding(.bottom, 14)
                    .transition(
                        .asymmetric(
                            insertion: .opacity.combined(with: .move(edge: .top)),
                            removal: .opacity
                        )
                    )
            }
        }
        .background(
            RoundedRectangle(cornerRadius: 16)
                .fill(EmberColors.lightPlum)
                .overlay(
                    RoundedRectangle(cornerRadius: 16)
                        .stroke(
                            isExpanded ? EmberColors.ember.opacity(0.45) : Color.clear,
                            lineWidth: 1
                        )
                )
        )
        .animation(.easeInOut(duration: 0.28), value: isExpanded)
    }
    
    private func quickAddDrawer(for exercise: QuickAddExercise) -> some View {
        let metric = metricField(for: exercise)
        
        return VStack(alignment: .leading, spacing: 12) {
            Divider()
                .background(EmberColors.cream.opacity(0.2))
            
            switch metric {
            case .none:
                EmptyView()
            case .distanceMiles:
                drawerField(
                    title: "Distance",
                    unit: "mi",
                    placeholder: "0",
                    text: $distanceText,
                    keyboard: .decimalPad,
                    field: .distance
                )
            case .laps:
                drawerField(
                    title: "Laps",
                    unit: "laps",
                    placeholder: "0",
                    text: $distanceText,
                    keyboard: .numberPad,
                    field: .distance
                )
            case .distanceMiKm:
                drawerFieldWithUnitToggle(
                    title: "Distance",
                    placeholder: "0",
                    text: $distanceText,
                    field: .distance
                )
            }
            
            drawerField(
                title: "Time",
                unit: "min",
                placeholder: "30",
                text: $timeText,
                keyboard: .numberPad,
                field: .time
            )
            
            drawerField(
                title: "Calories burned",
                unit: "cal",
                placeholder: "0",
                text: $caloriesText,
                keyboard: .numberPad,
                field: .calories
            )
            
            Button {
                logQuickAdd(exercise)
            } label: {
                Text("Log")
                    .font(.headline)
                    .foregroundColor(EmberColors.cream)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 14)
                    .background(
                        RoundedRectangle(cornerRadius: 12)
                            .fill(canLogQuickAdd(for: exercise) ? EmberColors.ember : EmberColors.ember.opacity(0.35))
                    )
            }
            .buttonStyle(.plain)
            .disabled(!canLogQuickAdd(for: exercise))
            .padding(.top, 4)

            FavoriteToggleCapsule(isOn: workoutFavorites.isFavorite(makeQuickAddWorkout(exercise))) {
                workoutFavorites.toggle(makeQuickAddWorkout(exercise))
            }
            .frame(maxWidth: .infinity)
        }
    }
    
    private func drawerField(
        title: String,
        unit: String,
        placeholder: String,
        text: Binding<String>,
        keyboard: UIKeyboardType,
        field: QuickAddField
    ) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.caption)
                .fontWeight(.semibold)
                .foregroundColor(EmberColors.cream.opacity(0.7))
            
            HStack(spacing: 8) {
                TextField(placeholder, text: text)
                    .keyboardType(keyboard)
                    .focused($focusedQuickField, equals: field)
                    .foregroundColor(EmberColors.cream)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 10)
                    .background(
                        RoundedRectangle(cornerRadius: 10)
                            .fill(EmberColors.dusk)
                    )
                
                Text(unit)
                    .font(.subheadline.weight(.medium))
                    .foregroundColor(EmberColors.cream.opacity(0.55))
                    .frame(minWidth: 40, alignment: .leading)
            }
        }
    }
    
    /// Distance field with mi / km segmented toggle (rowing). Preference persists via AppStorage.
    private func drawerFieldWithUnitToggle(
        title: String,
        placeholder: String,
        text: Binding<String>,
        field: QuickAddField
    ) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.caption)
                .fontWeight(.semibold)
                .foregroundColor(EmberColors.cream.opacity(0.7))
            
            HStack(spacing: 8) {
                TextField(placeholder, text: text)
                    .keyboardType(.decimalPad)
                    .focused($focusedQuickField, equals: field)
                    .foregroundColor(EmberColors.cream)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 10)
                    .background(
                        RoundedRectangle(cornerRadius: 10)
                            .fill(EmberColors.dusk)
                    )
                
                Picker("Unit", selection: Binding(
                    get: { rowingUnit },
                    set: { rowingUnit = $0 }
                )) {
                    Text("mi").tag(WorkoutDistanceUnit.miles)
                    Text("km").tag(WorkoutDistanceUnit.kilometers)
                }
                .pickerStyle(.segmented)
                .frame(width: 100)
            }
        }
    }
    
    private func canLogQuickAdd(for exercise: QuickAddExercise) -> Bool {
        let minutes = Int(timeText.trimmingCharacters(in: .whitespacesAndNewlines)) ?? 0
        let caloriesOK: Bool = {
            let trimmed = caloriesText.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmed.isEmpty { return true } // blank → 0
            return Double(trimmed) != nil
        }()
        let metric = metricField(for: exercise)
        let distanceOK: Bool = {
            if metric == .none { return true }
            let trimmed = distanceText.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmed.isEmpty { return true }
            return Double(trimmed) != nil
        }()
        return minutes > 0 && caloriesOK && distanceOK
    }
    
    private func toggleQuickAdd(_ exercise: QuickAddExercise) {
        focusedQuickField = nil
        withAnimation(.easeInOut(duration: 0.28)) {
            if expandedQuickAddID == exercise.id {
                expandedQuickAddID = nil
            } else {
                expandedQuickAddID = exercise.id
                resetQuickAddFields()
            }
        }
    }
    
    private func resetQuickAddFields() {
        distanceText = ""
        timeText = "30"
        caloriesText = ""
    }
    
    private func templateWorkout(for exercise: QuickAddExercise) -> WorkoutData {
        WorkoutData(
            workoutType: exercise.type,
            duration: TimeInterval(30 * 60),
            caloriesBurned: 0,
            startDate: Date(),
            customName: exercise.name.capitalizedWordsPreservingAcronyms,
            isLocal: true
        )
    }

    private func favoriteTarget(for exercise: QuickAddExercise) -> WorkoutData {
        expandedQuickAddID == exercise.id ? makeQuickAddWorkout(exercise) : templateWorkout(for: exercise)
    }

    private func makeQuickAddWorkout(_ exercise: QuickAddExercise) -> WorkoutData {
        let minutes = max(1, Int(timeText.trimmingCharacters(in: .whitespacesAndNewlines)) ?? 30)
        let caloriesTrimmed = caloriesText.trimmingCharacters(in: .whitespacesAndNewlines)
        let calories = Double(caloriesTrimmed) ?? 0

        let metric = metricField(for: exercise)
        let distanceTrimmed = distanceText.trimmingCharacters(in: .whitespacesAndNewlines)
        let rawDistance = Double(distanceTrimmed).flatMap { $0 > 0 ? $0 : nil }

        let distanceValue: Double?
        let unit: WorkoutDistanceUnit
        switch metric {
        case .none:
            distanceValue = nil
            unit = .miles
        case .distanceMiles:
            distanceValue = rawDistance
            unit = .miles
        case .laps:
            distanceValue = rawDistance
            unit = .laps
        case .distanceMiKm:
            distanceValue = rawDistance
            unit = rowingUnit
        }

        return WorkoutData(
            workoutType: exercise.type,
            duration: TimeInterval(minutes * 60),
            caloriesBurned: max(0, calories),
            startDate: Date(),
            customName: exercise.name.capitalizedWordsPreservingAcronyms,
            distanceMiles: distanceValue,
            distanceUnit: unit,
            isLocal: true
        )
    }

    private func logQuickAdd(_ exercise: QuickAddExercise) {
        focusedQuickField = nil

        // Local list only — does not write HealthKit / Active Energy.
        healthKitManager.addLocalWorkout(makeQuickAddWorkout(exercise))
        // XP observer only — does not change the local workout list or HealthKit.
        levelManager.observeWorkouts(healthKitManager.workouts)

        emberTalkManager.showWorkoutPhrase()

        withAnimation(.easeInOut(duration: 0.28)) {
            expandedQuickAddID = nil
            resetQuickAddFields()
        }

        UINotificationFeedbackGenerator().notificationOccurred(.success)
    }
    
    // MARK: - Summary / list

    private var activityHeader: some View {
        HStack(spacing: 8) {
            Text("Today's activity")
                .font(.title3)
                .fontWeight(.semibold)
                .foregroundColor(EmberColors.cream)
            Spacer()
            Button {
                showingCopyFrom = true
                AnalyticsService.track("Workouts.copyFrom", opensScreen: true)
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "calendar.badge.clock")
                    Text("Copy")
                }
                .font(.subheadline.weight(.semibold))
                .foregroundColor(EmberColors.ember)
            }
            .accessibilityLabel("Copy workouts from a previous day")
        }
        .padding(.horizontal, 4)
    }
    
    private var caloriesSummaryCard: some View {
        VStack(spacing: 8) {
            Image(systemName: "flame.fill")
                .font(.system(size: 40))
                .foregroundColor(EmberColors.ember)
                .scaleEffect(flamePhase.scale * (flamePulse ? 1.08 : 1.0))
                .shadow(
                    color: flamePhase.showsGlow
                        ? EmberColors.ember.opacity(flamePulse ? 0.85 : 0.55)
                        : .clear,
                    radius: flamePhase.showsGlow ? (flamePulse ? 22 : 14) : 0
                )
                .shadow(
                    color: flamePhase.showsGlow
                        ? Color.orange.opacity(flamePulse ? 0.45 : 0.25)
                        : .clear,
                    radius: flamePhase.showsGlow ? (flamePulse ? 32 : 20) : 0
                )
                .animation(.easeInOut(duration: 0.45), value: flamePhase.scale)
                .animation(.easeInOut(duration: 0.45), value: flamePhase.showsGlow)
            
            if healthKitManager.isLoading {
                ProgressView()
                    .tint(EmberColors.cream)
            } else {
                Text("\(Int(healthKitManager.totalCaloriesBurned))")
                    .font(.system(size: 56, weight: .bold, design: .rounded))
                    .foregroundColor(EmberColors.cream)
                
                Text("calories burned")
                    .font(.subheadline)
                    .foregroundColor(EmberColors.cream.opacity(0.7))
                
                if healthKitManager.exerciseMinutes > 0 {
                    Text("\(Int(healthKitManager.exerciseMinutes)) min exercise")
                        .font(.caption)
                        .foregroundColor(EmberColors.cream.opacity(0.6))
                }
                
                if !healthKitManager.workouts.isEmpty {
                    Text("\(healthKitManager.workouts.count) workout\(healthKitManager.workouts.count == 1 ? "" : "s")")
                        .font(.caption)
                        .foregroundColor(EmberColors.cream.opacity(0.6))
                }
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 32)
        .background(
            RoundedRectangle(cornerRadius: 20)
                .fill(EmberColors.lightPlum)
        )
    }
    
    private var workoutsList: some View {
        VStack(alignment: .leading, spacing: 12) {
            ForEach(healthKitManager.workouts) { workout in
                WorkoutDetailRow(
                    workout: workout,
                    isFavorite: workoutFavorites.isFavorite(workout),
                    onToggleFavorite: { workoutFavorites.toggle(workout) }
                ) {
                    workoutToEdit = workout
                }
                .contextMenu {
                    Button {
                        workoutFavorites.toggle(workout)
                    } label: {
                        Label(
                            workoutFavorites.isFavorite(workout) ? "Remove from Favorites" : "Add to Favorites",
                            systemImage: workoutFavorites.isFavorite(workout) ? "star.slash" : "star"
                        )
                    }
                }
                .swipeActions(edge: .leading, allowsFullSwipe: false) {
                    Button {
                        workoutFavorites.toggle(workout)
                    } label: {
                        Label(
                            workoutFavorites.isFavorite(workout) ? "Unfavorite" : "Favorite",
                            systemImage: workoutFavorites.isFavorite(workout) ? "star.slash" : "star.fill"
                        )
                    }
                    .tint(EmberColors.gold)
                }
                .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                    Button(role: .destructive) {
                        healthKitManager.deleteWorkout(workout) { success, error in
                            if !success {
                                print("Failed to delete workout: \(error?.localizedDescription ?? "unknown error")")
                            }
                        }
                    } label: {
                        Label("Delete", systemImage: "trash")
                    }
                    .tint(Color(red: 0.86, green: 0.22, blue: 0.27))
                }
            }
        }
    }
    
    private var emptyStateView: some View {
        VStack(spacing: 16) {
            Image(systemName: emptyStateSymbol)
                .font(.system(size: 60))
                .foregroundColor(EmberColors.cream.opacity(0.5))
            
            Text(emptyStateTitle)
                .font(.title3)
                .foregroundColor(EmberColors.cream.opacity(0.7))
                .multilineTextAlignment(.center)
            
            Text(emptyStateSubtitle)
                .font(.subheadline)
                .foregroundColor(EmberColors.cream.opacity(0.5))
                .multilineTextAlignment(.center)
                .padding(.horizontal, 24)
            
            if healthKitManager.authorizationStatus != .authorized {
                Button {
                    if healthKitManager.authorizationStatus == .denied {
                        healthKitManager.openHealthSettings()
                    } else {
                        healthKitManager.requestAuthorization()
                    }
                } label: {
                    HStack {
                        Image(systemName: healthKitManager.authorizationStatus == .denied ? "gear" : "heart.circle.fill")
                        Text(healthKitManager.authorizationStatus == .denied ? "Open Health Settings" : "Allow Health Access")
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
                .padding(.horizontal, 24)
                .padding(.top, 4)
                
                Button("Apple Health details") {
                    showingHealthConnect = true; AnalyticsService.track("Workouts.healthConnect", opensScreen: true)
                }
                .font(.subheadline.weight(.semibold))
                .foregroundColor(EmberColors.ember)
            } else {
                Button("Not seeing your device's data?") {
                    showingHealthConnect = true; AnalyticsService.track("Workouts.healthConnect", opensScreen: true)
                }
                .font(.subheadline.weight(.semibold))
                .foregroundColor(EmberColors.ember)
            }
        }
        .padding(.top, 16)
    }
    
    private var emptyStateSymbol: String {
        switch healthKitManager.authorizationStatus {
        case .authorized: return "figure.walk"
        case .denied: return "heart.slash"
        case .notDetermined: return "heart.circle"
        }
    }
    
    private var emptyStateTitle: String {
        switch healthKitManager.authorizationStatus {
        case .authorized: return "No workouts today"
        case .denied: return "Health access is off"
        case .notDetermined: return "Connect Apple Health"
        }
    }
    
    private var emptyStateSubtitle: String {
        switch healthKitManager.authorizationStatus {
        case .authorized:
            return "Workouts from your watch or fitness tracker appear here after they sync to Apple Health."
        case .denied:
            return "Settings → Health → Data Access & Devices → Tevle → turn on Workouts, Active Energy, and Exercise Minutes."
        case .notDetermined:
            return "Allow Health access so Tevle can read workouts and Move calories from your watch or fitness tracker."
        }
    }
}

private extension String {
    /// Title-style capitalize while keeping Chris’s Quick Add labels / acronyms readable.
    var capitalizedWordsPreservingAcronyms: String {
        let lower = self
        if lower.localizedCaseInsensitiveContains("High intensity interval")
            || lower.localizedCaseInsensitiveContains("High intensity hit interval") {
            return "High Intensity Interval Training"
        }
        if lower.localizedCaseInsensitiveContains("Functional strength") {
            return "Functional Strength Training"
        }
        if lower.localizedCaseInsensitiveContains("Open water swim") {
            return "Open Water Swim"
        }
        return lower.split(separator: " ").map { part -> String in
            let s = String(part)
            if s.uppercased() == "HIIT" { return "HIIT" }
            return s.prefix(1).uppercased() + s.dropFirst().lowercased()
        }.joined(separator: " ")
    }
}

struct WorkoutDetailRow: View {
    let workout: WorkoutData
    var isFavorite: Bool = false
    var onToggleFavorite: (() -> Void)? = nil
    var onTap: (() -> Void)? = nil
    
    var body: some View {
        content
            .accessibilityHint(workout.isLocal ? "Tap to edit. Swipe left to delete." : "Swipe left to delete.")
    }
    
    private var content: some View {
        VStack(spacing: 0) {
            HStack(spacing: 16) {
                HStack(spacing: 16) {
                    Image(systemName: workout.iconName)
                        .font(.title2)
                        .foregroundColor(EmberColors.ember)
                        .frame(width: 44, height: 44)
                        .background(
                            Circle()
                                .fill(EmberColors.dusk)
                        )

                    VStack(alignment: .leading, spacing: 4) {
                        Text(workout.displayName)
                            .font(.headline)
                            .foregroundColor(EmberColors.cream)

                        HStack(spacing: 6) {
                            Text(workout.formattedStartTime)
                                .font(.caption)
                                .foregroundColor(EmberColors.cream.opacity(0.6))
                            if workout.isLocal {
                                Text("· Quick Add")
                                    .font(.caption)
                                    .foregroundColor(EmberColors.ember.opacity(0.85))
                            } else if let sourceName = workout.sourceName, !sourceName.isEmpty {
                                Text("· \(sourceName)")
                                    .font(.caption)
                                    .foregroundColor(EmberColors.cream.opacity(0.6))
                                    .lineLimit(1)
                            }
                        }
                    }

                    Spacer(minLength: 0)
                }
                .contentShape(Rectangle())
                .onTapGesture {
                    if workout.isLocal {
                        onTap?()
                    }
                }

                FavoriteStarButton(isOn: isFavorite) {
                    onToggleFavorite?()
                }

                if workout.isLocal {
                    Image(systemName: "chevron.right")
                        .font(.caption2)
                        .foregroundColor(EmberColors.cream.opacity(0.35))
                }
            }
            .padding()
            
            Divider()
                .background(EmberColors.cream.opacity(0.2))
            
            HStack(spacing: 0) {
                WorkoutStatItem(icon: "clock.fill", label: "Duration", value: workout.formattedDuration)
                
                Divider()
                    .background(EmberColors.cream.opacity(0.2))
                    .frame(height: 40)
                
                WorkoutStatItem(icon: "flame.fill", label: "Calories", value: "\(Int(workout.caloriesBurned)) cal")
                
                if let distance = workout.formattedDistance {
                    Divider()
                        .background(EmberColors.cream.opacity(0.2))
                        .frame(height: 40)
                    
                    WorkoutStatItem(
                        icon: workout.distanceUnit == .laps ? "water.waves" : "figure.walk",
                        label: workout.distanceUnit.statLabel,
                        value: distance
                    )
                }
            }
            .padding()
            .contentShape(Rectangle())
            .onTapGesture {
                if workout.isLocal {
                    onTap?()
                }
            }
        }
        .background(
            RoundedRectangle(cornerRadius: 16)
                .fill(EmberColors.lightPlum)
        )
    }
}

// MARK: - Edit Workout View

struct EditWorkoutView: View {
    let workout: WorkoutData
    @Binding var isPresentedWorkout: WorkoutData?
    @EnvironmentObject var healthKitManager: HealthKitManager
    
    @State private var timeMinutes: String = ""
    @State private var calories: String = ""
    @State private var distance: String = ""
    @State private var distanceUnit: WorkoutDistanceUnit = .miles
    
    private var showsDistanceField: Bool {
        workout.distanceMiles != nil
    }
    
    var body: some View {
        NavigationView {
            ZStack {
                EmberColors.dusk
                    .ignoresSafeArea()
                
                ScrollView {
                    VStack(spacing: 24) {
                        VStack(spacing: 12) {
                            Image(systemName: workout.iconName)
                                .font(.system(size: 40))
                                .foregroundColor(EmberColors.ember)
                            
                            Text(workout.displayName)
                                .font(.title2)
                                .fontWeight(.semibold)
                                .foregroundColor(EmberColors.cream)
                                .multilineTextAlignment(.center)
                            
                            Text(workout.formattedStartTime)
                                .font(.subheadline)
                                .foregroundColor(EmberColors.cream.opacity(0.7))
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 24)
                        .background(
                            RoundedRectangle(cornerRadius: 16)
                                .fill(EmberColors.lightPlum)
                        )
                        
                        VStack(spacing: 16) {
                            Text("Workout Details")
                                .font(.headline)
                                .foregroundColor(EmberColors.cream)
                                .frame(maxWidth: .infinity, alignment: .leading)
                            
                            editField(
                                title: "Time",
                                unit: "min",
                                placeholder: "30",
                                text: $timeMinutes
                            )
                            
                            editField(
                                title: "Calories burned",
                                unit: "cal",
                                placeholder: "0",
                                text: $calories
                            )
                            
                            if showsDistanceField {
                                if workout.distanceUnit == .laps {
                                    editField(
                                        title: "Laps",
                                        unit: "laps",
                                        placeholder: "0",
                                        text: $distance
                                    )
                                } else {
                                    editFieldWithUnitToggle(
                                        title: "Distance",
                                        placeholder: "0",
                                        text: $distance,
                                        unit: $distanceUnit
                                    )
                                }
                            }
                        }
                        .padding()
                        .background(
                            RoundedRectangle(cornerRadius: 16)
                                .fill(EmberColors.lightPlum)
                        )
                    }
                    .padding()
                }
            }
            .navigationTitle("Edit Workout")
            .navigationBarTitleDisplayMode(.inline)
            .toolbarColorScheme(.light, for: .navigationBar)
            .toolbarBackground(EmberColors.dusk, for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("Cancel") {
                        isPresentedWorkout = nil
                    }
                    .foregroundColor(EmberColors.cream)
                }
                
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Save") {
                        saveWorkout()
                    }
                    .foregroundColor(EmberColors.ember)
                    .fontWeight(.semibold)
                    .disabled(!isValid)
                }
            }
            .onAppear {
                loadWorkoutData()
            }
        }
    }
    
    private func editField(
        title: String,
        unit: String,
        placeholder: String,
        text: Binding<String>
    ) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.caption)
                .fontWeight(.semibold)
                .foregroundColor(EmberColors.cream.opacity(0.7))
            
            HStack(spacing: 8) {
                TextField(placeholder, text: text)
                    .keyboardType(.decimalPad)
                    .foregroundColor(EmberColors.cream)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 10)
                    .background(
                        RoundedRectangle(cornerRadius: 10)
                            .fill(EmberColors.dusk)
                    )
                
                Text(unit)
                    .font(.subheadline.weight(.medium))
                    .foregroundColor(EmberColors.cream.opacity(0.55))
                    .frame(minWidth: 40, alignment: .leading)
            }
        }
    }
    
    private func editFieldWithUnitToggle(
        title: String,
        placeholder: String,
        text: Binding<String>,
        unit: Binding<WorkoutDistanceUnit>
    ) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.caption)
                .fontWeight(.semibold)
                .foregroundColor(EmberColors.cream.opacity(0.7))
            
            HStack(spacing: 8) {
                TextField(placeholder, text: text)
                    .keyboardType(.decimalPad)
                    .foregroundColor(EmberColors.cream)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 10)
                    .background(
                        RoundedRectangle(cornerRadius: 10)
                            .fill(EmberColors.dusk)
                    )
                
                Picker("Unit", selection: unit) {
                    Text("mi").tag(WorkoutDistanceUnit.miles)
                    Text("km").tag(WorkoutDistanceUnit.kilometers)
                }
                .pickerStyle(.segmented)
                .frame(width: 100)
            }
        }
    }
    
    private var isValid: Bool {
        guard let mins = Int(timeMinutes), mins > 0 else { return false }
        guard let cals = Double(calories), cals >= 0 else { return false }
        if showsDistanceField {
            let distTrimmed = distance.trimmingCharacters(in: .whitespacesAndNewlines)
            if !distTrimmed.isEmpty {
                guard let _ = Double(distTrimmed) else { return false }
            }
        }
        return true
    }
    
    private func loadWorkoutData() {
        timeMinutes = "\(Int(workout.duration / 60))"
        calories = "\(Int(workout.caloriesBurned))"
        if let dist = workout.distanceMiles, dist > 0 {
            if workout.distanceUnit == .laps {
                distance = "\(Int(dist))"
            } else {
                distance = String(format: "%.2f", dist)
            }
        }
        distanceUnit = workout.distanceUnit
    }
    
    private func saveWorkout() {
        guard let mins = Int(timeMinutes), mins > 0 else { return }
        guard let cals = Double(calories), cals >= 0 else { return }
        
        let distTrimmed = distance.trimmingCharacters(in: .whitespacesAndNewlines)
        let distValue: Double? = distTrimmed.isEmpty ? nil : Double(distTrimmed)
        
        let updatedWorkout = WorkoutData(
            id: workout.id,
            workoutType: workout.workoutType,
            duration: TimeInterval(mins * 60),
            caloriesBurned: cals,
            startDate: workout.startDate,
            customName: workout.customName,
            distanceMiles: distValue,
            distanceUnit: workout.distanceUnit == .laps ? .laps : distanceUnit,
            isLocal: workout.isLocal,
            sourceName: workout.sourceName
        )
        
        healthKitManager.updateLocalWorkout(updatedWorkout)
        isPresentedWorkout = nil
    }
}

struct WorkoutStatItem: View {
    let icon: String
    let label: String
    let value: String
    
    var body: some View {
        HStack {
            Spacer()
            
            VStack(spacing: 8) {
                Image(systemName: icon)
                    .font(.title3)
                    .foregroundColor(EmberColors.ember)
                
                Text(value)
                    .font(.title3)
                    .fontWeight(.bold)
                    .foregroundColor(EmberColors.cream)
                
                Text(label)
                    .font(.caption)
                    .foregroundColor(EmberColors.cream.opacity(0.7))
            }
            
            Spacer()
        }
    }
}

/// One-tap re-log of a saved type / duration / calories snapshot.
struct FavoriteWorkoutRow: View {
    let favorite: FavoriteWorkout
    var onLog: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            Button {
                WorkoutFavoritesStore.shared.remove(favorite)
            } label: {
                Image(systemName: "star.fill")
                    .font(.caption)
                    .foregroundColor(EmberColors.gold)
                    .frame(width: 24, height: 24)
                    .background(Circle().fill(EmberColors.dusk))
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Remove \(favorite.displayName) from favorites")

            Button(action: onLog) {
                HStack(spacing: 10) {
                    Image(systemName: favorite.iconName)
                        .font(.caption)
                        .foregroundColor(EmberColors.ember)
                        .frame(width: 24, height: 24)
                        .background(Circle().fill(EmberColors.dusk))
                    VStack(alignment: .leading, spacing: 2) {
                        Text(favorite.displayName)
                            .font(.subheadline)
                            .fontWeight(.medium)
                            .foregroundColor(EmberColors.cream)
                            .lineLimit(1)
                        Text(favoriteDetail)
                            .font(.caption)
                            .foregroundColor(EmberColors.cream.opacity(0.65))
                            .lineLimit(1)
                    }
                    Spacer(minLength: 4)
                    Image(systemName: "plus.circle.fill")
                        .font(.body)
                        .foregroundColor(EmberColors.ember)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Log favorite \(favorite.displayName), \(favorite.formattedDuration)")
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(RoundedRectangle(cornerRadius: 12).fill(EmberColors.lightPlum))
        .contextMenu {
            Button(role: .destructive) {
                WorkoutFavoritesStore.shared.remove(favorite)
            } label: {
                Label("Remove from Favorites", systemImage: "star.slash")
            }
        }
    }

    private var favoriteDetail: String {
        var parts = [favorite.formattedDuration, "\(Int(favorite.caloriesBurned)) cal"]
        if let distance = favorite.asLocalWorkout.formattedDistance {
            parts.append(distance)
        }
        return parts.joined(separator: " · ")
    }
}

private struct CopyDayOption: Identifiable, Hashable {
    let day: Date
    let workoutCount: Int
    var id: Date { day }
}

/// Copy previous-day workouts onto today as manual entries (not HealthKit writes).
struct CopyWorkoutsSheet: View {
    var onDone: (Int) -> Void
    @EnvironmentObject var healthKitManager: HealthKitManager
    @EnvironmentObject var levelManager: LevelManager
    @Environment(\.dismiss) private var dismiss

    @State private var selectedDay: Date
    @State private var grouped: [Date: [WorkoutData]] = [:]
    @State private var selectedIDs: Set<UUID> = []
    @State private var isLoading = true

    private let calendar = Calendar.current

    init(onDone: @escaping (Int) -> Void) {
        self.onDone = onDone
        let yesterday = Calendar.current.date(
            byAdding: .day,
            value: -1,
            to: Calendar.current.startOfDay(for: Date())
        ) ?? Date()
        _selectedDay = State(initialValue: yesterday)
    }

    private var yesterday: Date {
        calendar.date(byAdding: .day, value: -1, to: calendar.startOfDay(for: Date())) ?? Date()
    }

    private var workoutsForSelectedDay: [WorkoutData] {
        grouped[calendar.startOfDay(for: selectedDay)] ?? []
    }

    private var dayOptions: [CopyDayOption] {
        let yesterdayStart = calendar.startOfDay(for: yesterday)
        var options = [CopyDayOption(day: yesterdayStart, workoutCount: grouped[yesterdayStart]?.count ?? 0)]
        let others = grouped.keys
            .filter { !calendar.isDate($0, inSameDayAs: yesterdayStart) }
            .sorted(by: >)
        for day in others {
            options.append(CopyDayOption(day: day, workoutCount: grouped[day]?.count ?? 0))
        }
        return options
    }

    var body: some View {
        NavigationView {
            ZStack {
                EmberColors.dusk
                    .ignoresSafeArea()

                VStack(spacing: 14) {
                    dayPicker
                    workoutList
                    footnote
                    copyButton
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 12)
            }
            .navigationTitle("Copy from")
            .navigationBarTitleDisplayMode(.inline)
            .toolbarColorScheme(.light, for: .navigationBar)
            .toolbarBackground(EmberColors.dusk, for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Close") { dismiss() }
                        .foregroundColor(EmberColors.ember)
                }
            }
            .onAppear(perform: load)
            .onChange(of: selectedDay) { _, day in
                selectedIDs = Set((grouped[calendar.startOfDay(for: day)] ?? []).map(\.id))
            }
        }
        .navigationViewStyle(.stack)
    }

    private var dayPicker: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(dayOptions) { option in
                    let isSelected = calendar.isDate(option.day, inSameDayAs: selectedDay)
                    Button {
                        selectedDay = option.day
                    } label: {
                        VStack(spacing: 2) {
                            Text(dayTitle(option.day))
                                .font(.subheadline.weight(.semibold))
                            Text(option.workoutCount == 0 ? "None" : "\(option.workoutCount)")
                                .font(.caption2)
                        }
                        .foregroundColor(isSelected ? EmberColors.ink : EmberColors.cream)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 8)
                        .background(
                            Capsule()
                                .fill(isSelected ? EmberColors.ember : EmberColors.lightPlum)
                        )
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.vertical, 4)
        }
        .accessibilityLabel("Choose a previous day")
    }

    private var workoutList: some View {
        Group {
            if isLoading {
                Spacer()
                ProgressView()
                    .tint(EmberColors.ember)
                Spacer()
            } else if workoutsForSelectedDay.isEmpty {
                Spacer()
                VStack(spacing: 8) {
                    Image(systemName: "figure.walk")
                        .font(.system(size: 36))
                        .foregroundColor(EmberColors.cream.opacity(0.4))
                    Text("No workouts on this day")
                        .font(.subheadline)
                        .foregroundColor(EmberColors.cream.opacity(0.6))
                    Text("Pick another recent day, or log a Quick Add to copy later.")
                        .font(.caption)
                        .foregroundColor(EmberColors.cream.opacity(0.45))
                        .multilineTextAlignment(.center)
                }
                .padding(.horizontal, 24)
                Spacer()
            } else {
                HStack {
                    Text("\(workoutsForSelectedDay.count) workout\(workoutsForSelectedDay.count == 1 ? "" : "s")")
                        .font(.subheadline)
                        .foregroundColor(EmberColors.cream.opacity(0.7))
                    Spacer()
                    Button(selectedIDs.count == workoutsForSelectedDay.count ? "Deselect all" : "Select all") {
                        if selectedIDs.count == workoutsForSelectedDay.count {
                            selectedIDs.removeAll()
                        } else {
                            selectedIDs = Set(workoutsForSelectedDay.map(\.id))
                        }
                    }
                    .font(.subheadline.weight(.semibold))
                    .foregroundColor(EmberColors.ember)
                }

                ScrollView {
                    VStack(spacing: 8) {
                        ForEach(workoutsForSelectedDay) { workout in
                            copyRow(workout)
                        }
                    }
                }
            }
        }
    }

    private func copyRow(_ workout: WorkoutData) -> some View {
        let isOn = selectedIDs.contains(workout.id)
        return Button {
            if isOn {
                selectedIDs.remove(workout.id)
            } else {
                selectedIDs.insert(workout.id)
            }
        } label: {
            HStack(spacing: 12) {
                Image(systemName: isOn ? "checkmark.circle.fill" : "circle")
                    .font(.title3)
                    .foregroundColor(isOn ? EmberColors.ember : EmberColors.cream.opacity(0.35))
                VStack(alignment: .leading, spacing: 2) {
                    Text(workout.displayName)
                        .font(.subheadline.weight(.semibold))
                        .foregroundColor(EmberColors.cream)
                    Text(copyRowDetail(workout))
                        .font(.caption)
                        .foregroundColor(EmberColors.cream.opacity(0.6))
                        .lineLimit(1)
                }
                Spacer(minLength: 0)
            }
            .padding(12)
            .background(
                RoundedRectangle(cornerRadius: 14)
                    .fill(EmberColors.lightPlum)
            )
        }
        .buttonStyle(.plain)
    }

    private func copyRowDetail(_ workout: WorkoutData) -> String {
        var parts = [workout.formattedDuration, "\(Int(workout.caloriesBurned)) cal"]
        if workout.isLocal {
            parts.append("Quick Add")
        } else if let source = workout.sourceName, !source.isEmpty {
            parts.append(source)
        }
        return parts.joined(separator: " · ")
    }

    private var footnote: some View {
        Text("Copies become manual entries for today. They are not written to Apple Health.")
            .font(.caption)
            .foregroundColor(EmberColors.cream.opacity(0.5))
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity)
    }

    private var copyButton: some View {
        let chosenCount = selectedIDs.count
        return Button {
            let chosen = workoutsForSelectedDay.filter { selectedIDs.contains($0.id) }
            let count = healthKitManager.copyWorkoutsAsLocal(chosen)
            levelManager.observeWorkouts(healthKitManager.workouts)
            AnalyticsService.track("Workouts.copyFromLog")
            onDone(count)
            dismiss()
        } label: {
            Text(chosenCount == 0 ? "Copy selected" : "Copy \(chosenCount) workout\(chosenCount == 1 ? "" : "s")")
                .font(.headline)
                .foregroundColor(EmberColors.ink)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 14)
                .background(
                    RoundedRectangle(cornerRadius: 14)
                        .fill(chosenCount == 0 ? EmberColors.ember.opacity(0.35) : EmberColors.ember)
                )
        }
        .buttonStyle(.plain)
        .disabled(chosenCount == 0)
    }

    private func dayTitle(_ day: Date) -> String {
        if calendar.isDate(day, inSameDayAs: yesterday) {
            return "Yesterday"
        }
        return day.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day())
    }

    private func load() {
        let end = calendar.startOfDay(for: Date())
        let start = calendar.date(byAdding: .day, value: -30, to: end) ?? end
        isLoading = true
        healthKitManager.fetchWorkouts(from: start, to: end) { rows in
            var map: [Date: [WorkoutData]] = [:]
            for row in rows {
                let day = calendar.startOfDay(for: row.startDate)
                map[day, default: []].append(row)
            }
            grouped = map
            selectedDay = yesterday
            selectedIDs = Set((map[calendar.startOfDay(for: yesterday)] ?? []).map(\.id))
            isLoading = false
        }
    }
}
