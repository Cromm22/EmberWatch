import PhotosUI
import SwiftUI
import UIKit

// MARK: - Editable draft

struct FoodScanDraft: Identifiable, Equatable {
    let id: UUID
    var name: String
    var estimatedPortion: String
    var grams: Double
    var calories: Double
    var proteinG: Double
    var carbsG: Double
    var fatG: Double
    var sodiumMg: Double
    var confidence: Double
    var isIncluded: Bool
    let baselineGrams: Double
    let baselineCalories: Double
    let baselineProteinG: Double
    let baselineCarbsG: Double
    let baselineFatG: Double
    let baselineSodiumMg: Double

    init(item: FoodScanAPIItem) {
        let grams = max(item.grams, 0)
        id = UUID()
        name = item.name
        estimatedPortion = item.estimatedPortion
        self.grams = grams
        calories = item.calories
        proteinG = item.proteinG
        carbsG = item.carbsG
        fatG = item.fatG
        sodiumMg = item.sodiumMg
        confidence = item.confidence
        isIncluded = true
        baselineGrams = grams > 0 ? grams : 1
        baselineCalories = item.calories
        baselineProteinG = item.proteinG
        baselineCarbsG = item.carbsG
        baselineFatG = item.fatG
        baselineSodiumMg = item.sodiumMg
    }

    mutating func applyGrams(_ newGrams: Double) {
        let clamped = max(newGrams, 0)
        grams = clamped
        let scale = clamped / baselineGrams
        calories = baselineCalories * scale
        proteinG = baselineProteinG * scale
        carbsG = baselineCarbsG * scale
        fatG = baselineFatG * scale
        sodiumMg = baselineSodiumMg * scale
    }
}

// MARK: - Sheet

struct FoodScanSheet: View {
    @Binding var isPresented: Bool
    var initialMealType: MealType = MealType.suggested()
    var showsManualFallbackForm: Bool = true
    var onLogged: (() -> Void)? = nil

    @EnvironmentObject private var foodDataManager: FoodDataManager
    @EnvironmentObject private var emberTalkManager: EmberTalkManager

    @State private var phase: Phase = .capture
    @State private var capturedImage: UIImage?
    @State private var drafts: [FoodScanDraft] = []
    @State private var selectedMealType: MealType
    @State private var pendingError: FoodScanError?
    @State private var showError = false
    @State private var showCamera = false
    @State private var analyzeTask: Task<Void, Never>?

    private enum Phase: Equatable {
        case capture
        case analyzing
        case results
        case manual
    }

    init(
        isPresented: Binding<Bool>,
        initialMealType: MealType = MealType.suggested(),
        showsManualFallbackForm: Bool = true,
        onLogged: (() -> Void)? = nil
    ) {
        self._isPresented = isPresented
        self.initialMealType = initialMealType
        self.showsManualFallbackForm = showsManualFallbackForm
        self.onLogged = onLogged
        self._selectedMealType = State(initialValue: initialMealType)
    }

    var body: some View {
        Group {
            switch phase {
            case .capture:
                FoodScanCaptureView(
                    onImage: { beginAnalysis($0) },
                    onTakePhoto: { showCamera = true },
                    onCancel: { isPresented = false },
                    extraNote: "Taking a picture of food on a scale will return more accurate results.",
                    accessoryImageName: "ScanFoodScaleIcon"
                )
            case .analyzing:
                FoodScanAnalyzingView(
                    image: capturedImage,
                    onCancel: {
                        analyzeTask?.cancel()
                        isPresented = false
                    }
                )
            case .results:
                if let capturedImage {
                    FoodScanResultsView(
                        image: capturedImage,
                        drafts: $drafts,
                        selectedMealType: $selectedMealType,
                        onCancel: { isPresented = false },
                        onAdd: { addIncludedItems() }
                    )
                } else {
                    FoodScanCaptureView(
                        onImage: { beginAnalysis($0) },
                        onTakePhoto: { showCamera = true },
                        onCancel: { isPresented = false },
                        extraNote: "Taking a picture of food on a scale will return more accurate results.",
                        accessoryImageName: "ScanFoodScaleIcon"
                    )
                }
            case .manual:
                AddFoodView(
                    isPresented: $isPresented,
                    initialMealType: selectedMealType,
                    showsScanButton: false
                )
                .environmentObject(foodDataManager)
                .environmentObject(emberTalkManager)
            }
        }
        .alert(
            pendingError?.alertTitle ?? "Scan failed",
            isPresented: $showError,
            presenting: pendingError
        ) { _ in
            Button("Enter manually") {
                goManual()
            }
            Button("OK", role: .cancel) {
                phase = .capture
            }
        } message: { error in
            Text(error.alertMessage)
        }
        .fullScreenCover(isPresented: $showCamera) {
            CameraImagePicker(
                onImage: { image in
                    showCamera = false
                    beginAnalysis(image)
                },
                onCancel: {
                    showCamera = false
                }
            )
            .ignoresSafeArea()
        }
        .interactiveDismissDisabled(phase == .analyzing)
        .onDisappear {
            analyzeTask?.cancel()
        }
    }

    private func beginAnalysis(_ image: UIImage) {
        analyzeTask?.cancel()
        capturedImage = image
        phase = .analyzing

        if !FoodScanService.isConfigured {
            pendingError = .missingAPIKey
            showError = true
            return
        }
        guard let jpeg = FoodScanJPEG.prepare(image) else {
            pendingError = .imageEncodingFailed
            showError = true
            return
        }

        analyzeTask = Task { @MainActor in
            do {
                let result = try await FoodScanService.analyze(jpegData: jpeg)
                guard !Task.isCancelled else { return }
                drafts = result.items.map { FoodScanDraft(item: $0) }
                phase = .results
            } catch is CancellationError {
                return
            } catch {
                guard !Task.isCancelled else { return }
                pendingError = FoodScanError.from(error)
                showError = true
            }
        }
    }

    private func goManual() {
        if showsManualFallbackForm {
            phase = .manual
        } else {
            isPresented = false
        }
    }

    private func addIncludedItems() {
        let included = drafts.filter { $0.isIncluded && !$0.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
        guard !included.isEmpty else { return }
        for draft in included {
            foodDataManager.addFoodEntry(makeFoodEntry(from: draft))
        }
        emberTalkManager.showFoodPhrase()
        onLogged?()
        isPresented = false
    }

    private func makeFoodEntry(from draft: FoodScanDraft) -> FoodEntry {
        let servingValue = draft.grams
        let loggedUnit: String
        let loggedQuantity: Double
        if servingValue > 0 {
            loggedUnit = FoodAmountUnit.grams.rawValue
            loggedQuantity = servingValue
        } else {
            loggedUnit = FoodAmountUnit.servings.rawValue
            loggedQuantity = 1.0
        }
        let cupWeight = FoodCupWeight.resolve(foodName: draft.name)
        return FoodEntry(
            name: draft.name,
            calories: draft.calories,
            protein: draft.proteinG,
            carbs: draft.carbsG,
            fat: draft.fatG,
            sodium: draft.sodiumMg,
            mealType: selectedMealType.rawValue,
            servings: 1.0,
            caloriesPerServing: draft.calories,
            proteinPerServing: draft.proteinG,
            carbsPerServing: draft.carbsG,
            fatPerServing: draft.fatG,
            sodiumPerServing: draft.sodiumMg,
            servingSizeGrams: servingValue,
            amountUnit: loggedUnit,
            amountQuantity: loggedQuantity,
            gramsPerCup: cupWeight.grams,
            gramsPerCupIsEstimated: cupWeight.isEstimated
        )
    }
}

// MARK: - Capture

private struct FoodScanCaptureView: View {
    let onImage: (UIImage) -> Void
    let onTakePhoto: () -> Void
    let onCancel: () -> Void
    var title: String = "Scan Food"
    var message: String = "Take a photo of your meal or choose one from Photos. We’ll estimate the items and macros."
    var extraNote: String? = nil
    var footnote: String = "Estimates may be inaccurate"
    var iconName: String = "camera.viewfinder"
    var accessoryImageName: String? = nil

    @State private var photoItem: PhotosPickerItem?
    @State private var loadFailed = false

    private var cameraAvailable: Bool {
        UIImagePickerController.isSourceTypeAvailable(.camera)
    }

    var body: some View {
        NavigationView {
            ZStack {
                EmberColors.dusk.ignoresSafeArea()
                VStack(spacing: 20) {
                    if let accessoryImageName {
                        HStack(alignment: .center, spacing: 16) {
                            Image(systemName: iconName)
                                .font(.system(size: 48))
                                .foregroundColor(EmberColors.ember)
                            Image(accessoryImageName)
                                .resizable()
                                .scaledToFit()
                                .frame(width: 48, height: 48)
                        }
                    } else {
                        Image(systemName: iconName)
                            .font(.system(size: 48))
                            .foregroundColor(EmberColors.ember)
                    }
                    Text(title)
                        .font(.title2)
                        .fontWeight(.semibold)
                        .foregroundColor(EmberColors.cream)
                    VStack(spacing: 8) {
                        Text(message)
                            .font(.subheadline)
                            .foregroundColor(EmberColors.cream.opacity(0.7))
                            .multilineTextAlignment(.center)
                        if let extraNote {
                            Text(extraNote)
                                .font(.subheadline)
                                .foregroundColor(EmberColors.cream.opacity(0.7))
                                .multilineTextAlignment(.center)
                        }
                    }
                    .padding(.horizontal, 24)

                    if cameraAvailable {
                        Button(action: onTakePhoto) {
                            FoodScanActionLabel(title: "Take Photo", systemImage: "camera.fill", filled: true)
                        }
                    }

                    PhotosPicker(selection: $photoItem, matching: .images) {
                        FoodScanActionLabel(
                            title: "Choose from Photos",
                            systemImage: "photo.on.rectangle",
                            filled: !cameraAvailable
                        )
                    }

                    Text(footnote)
                        .font(.caption)
                        .foregroundColor(EmberColors.cream.opacity(0.45))
                }
                .padding()
            }
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbarColorScheme(.light, for: .navigationBar)
            .toolbarBackground(EmberColors.dusk, for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("Cancel", action: onCancel)
                        .foregroundColor(EmberColors.cream)
                }
            }
            .onChange(of: photoItem) { _, newItem in
                Task { await loadPickedPhoto(newItem) }
            }
            .alert("Couldn't use that photo", isPresented: $loadFailed) {
                Button("OK", role: .cancel) {}
            } message: {
                Text("Try another photo, or take a new one.")
            }
        }
        .navigationViewStyle(.stack)
    }

    @MainActor
    private func loadPickedPhoto(_ item: PhotosPickerItem?) async {
        guard let item else { return }
        do {
            guard let data = try await item.loadTransferable(type: Data.self),
                  let image = UIImage(data: data) else {
                loadFailed = true
                return
            }
            onImage(image)
        } catch {
            loadFailed = true
        }
    }
}

private struct FoodScanActionLabel: View {
    let title: String
    let systemImage: String
    let filled: Bool

    var body: some View {
        HStack {
            Image(systemName: systemImage)
                .font(.title3)
            Text(title)
                .font(.headline)
        }
        .foregroundColor(EmberColors.cream)
        .frame(maxWidth: .infinity)
        .padding()
        .background {
            if filled {
                RoundedRectangle(cornerRadius: 16)
                    .fill(EmberColors.ember)
            } else {
                RoundedRectangle(cornerRadius: 16)
                    .strokeBorder(EmberColors.ember, lineWidth: 2)
                    .background(
                        RoundedRectangle(cornerRadius: 16)
                            .fill(EmberColors.lightPlum)
                    )
            }
        }
    }
}

// MARK: - Camera wrapper

struct CameraImagePicker: UIViewControllerRepresentable {
    var onImage: (UIImage) -> Void
    var onCancel: () -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(onImage: onImage, onCancel: onCancel)
    }

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()
        picker.sourceType = .camera
        picker.delegate = context.coordinator
        picker.allowsEditing = false
        picker.cameraCaptureMode = .photo
        return picker
    }

    func updateUIViewController(_ uiViewController: UIImagePickerController, context: Context) {
        context.coordinator.onImage = onImage
        context.coordinator.onCancel = onCancel
    }

    final class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        var onImage: (UIImage) -> Void
        var onCancel: () -> Void

        init(onImage: @escaping (UIImage) -> Void, onCancel: @escaping () -> Void) {
            self.onImage = onImage
            self.onCancel = onCancel
        }

        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
            onCancel()
        }

        func imagePickerController(
            _ picker: UIImagePickerController,
            didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]
        ) {
            if let image = info[.originalImage] as? UIImage {
                onImage(image)
            } else {
                onCancel()
            }
        }
    }
}

// MARK: - Analyzing

private struct FoodScanAnalyzingView: View {
    let image: UIImage?
    let onCancel: () -> Void

    var body: some View {
        NavigationView {
            ZStack {
                EmberColors.dusk.ignoresSafeArea()
                VStack(spacing: 20) {
                    if let image {
                        Image(uiImage: image)
                            .resizable()
                            .scaledToFit()
                            .frame(maxHeight: 360)
                            .clipShape(RoundedRectangle(cornerRadius: 16))
                            .padding(.horizontal, 24)
                    }
                    ProgressView()
                        .tint(EmberColors.ember)
                        .scaleEffect(1.2)
                    Text("Analyzing…")
                        .font(.headline)
                        .foregroundColor(EmberColors.cream)
                    Text("Estimating items and macros from your photo.")
                        .font(.subheadline)
                        .foregroundColor(EmberColors.cream.opacity(0.65))
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 32)
                }
            }
            .navigationTitle("Scan Food")
            .navigationBarTitleDisplayMode(.inline)
            .toolbarColorScheme(.light, for: .navigationBar)
            .toolbarBackground(EmberColors.dusk, for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("Cancel", action: onCancel)
                        .foregroundColor(EmberColors.cream)
                }
            }
        }
        .navigationViewStyle(.stack)
    }
}

// MARK: - Results

private struct FoodScanResultsView: View {
    let image: UIImage
    @Binding var drafts: [FoodScanDraft]
    @Binding var selectedMealType: MealType
    let onCancel: () -> Void
    let onAdd: () -> Void

    private var included: [FoodScanDraft] {
        drafts.filter(\.isIncluded)
    }

    private var canAdd: Bool {
        included.contains { !$0.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    }

    var body: some View {
        NavigationView {
            ZStack {
                EmberColors.dusk.ignoresSafeArea()
                ScrollView {
                    VStack(spacing: 16) {
                        FoodScanResultsHeader(image: image, includedCount: included.count)
                        ForEach($drafts) { $draft in
                            FoodScanItemRow(draft: $draft)
                        }
                        FoodScanMealPicker(selectedMealType: $selectedMealType)
                        FoodScanTotalsCard(drafts: included)
                        Text("Estimates may be inaccurate")
                            .font(.caption)
                            .foregroundColor(EmberColors.cream.opacity(0.45))
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, 4)
                        Button(action: onAdd) {
                            Text("Add to log")
                                .font(.headline)
                                .foregroundColor(EmberColors.cream)
                                .frame(maxWidth: .infinity)
                                .padding()
                                .background(
                                    RoundedRectangle(cornerRadius: 16)
                                        .fill(canAdd ? EmberColors.ember : EmberColors.ember.opacity(0.4))
                                )
                        }
                        .disabled(!canAdd)
                    }
                    .padding()
                }
            }
            .navigationTitle("Scan Results")
            .navigationBarTitleDisplayMode(.inline)
            .toolbarColorScheme(.light, for: .navigationBar)
            .toolbarBackground(EmberColors.dusk, for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("Cancel", action: onCancel)
                        .foregroundColor(EmberColors.cream)
                }
            }
        }
        .navigationViewStyle(.stack)
        .presentationBackground(EmberColors.dusk)
    }
}

private struct FoodScanResultsHeader: View {
    let image: UIImage
    let includedCount: Int

    var body: some View {
        HStack(spacing: 14) {
            Image(uiImage: image)
                .resizable()
                .scaledToFill()
                .frame(width: 72, height: 72)
                .clipShape(RoundedRectangle(cornerRadius: 12))
            VStack(alignment: .leading, spacing: 4) {
                Text("Detected items")
                    .font(.headline)
                    .foregroundColor(EmberColors.cream)
                Text(includedCount == 1 ? "1 item included" : "\(includedCount) items included")
                    .font(.subheadline)
                    .foregroundColor(EmberColors.cream.opacity(0.65))
            }
            Spacer()
        }
        .padding()
        .background(
            RoundedRectangle(cornerRadius: 16)
                .fill(EmberColors.lightPlum)
        )
    }
}

private struct FoodScanMealPicker: View {
    @Binding var selectedMealType: MealType

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Meal")
                .font(.headline)
                .foregroundColor(EmberColors.cream)
            Picker("Meal", selection: $selectedMealType) {
                ForEach(MealType.allCases, id: \.self) { type in
                    Text(type.rawValue).tag(type)
                }
            }
            .pickerStyle(.segmented)
            .colorMultiply(EmberColors.ember)
        }
        .padding()
        .background(
            RoundedRectangle(cornerRadius: 16)
                .fill(EmberColors.lightPlum)
        )
    }
}

private struct FoodScanTotalsCard: View {
    let drafts: [FoodScanDraft]

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Included totals")
                .font(.headline)
                .foregroundColor(EmberColors.cream)
            HStack {
                FoodScanMacroChip(label: "Cal", value: "\(Int(drafts.reduce(0) { $0 + $1.calories }))")
                FoodScanMacroChip(label: "P", value: "\(Int(drafts.reduce(0) { $0 + $1.proteinG }))g")
                FoodScanMacroChip(label: "C", value: "\(Int(drafts.reduce(0) { $0 + $1.carbsG }))g")
                FoodScanMacroChip(label: "F", value: "\(Int(drafts.reduce(0) { $0 + $1.fatG }))g")
                FoodScanMacroChip(label: "Na", value: "\(Int(drafts.reduce(0) { $0 + $1.sodiumMg }))mg")
            }
        }
        .padding()
        .background(
            RoundedRectangle(cornerRadius: 16)
                .fill(EmberColors.lightPlum)
        )
    }
}

private struct FoodScanMacroChip: View {
    let label: String
    let value: String

    var body: some View {
        VStack(spacing: 2) {
            Text(label)
                .font(.caption2)
                .foregroundColor(EmberColors.cream.opacity(0.55))
            Text(value)
                .font(.caption)
                .fontWeight(.semibold)
                .foregroundColor(EmberColors.cream)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity)
    }
}

private struct FoodScanItemRow: View {
    @Binding var draft: FoodScanDraft
    @State private var gramsText: String = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .center, spacing: 10) {
                Button {
                    draft.isIncluded.toggle()
                } label: {
                    Image(systemName: draft.isIncluded ? "checkmark.circle.fill" : "circle")
                        .font(.title2)
                        .foregroundColor(draft.isIncluded ? EmberColors.ember : EmberColors.cream.opacity(0.35))
                }
                .accessibilityLabel(draft.isIncluded ? "Exclude \(draft.name)" : "Include \(draft.name)")

                TextField("Food name", text: $draft.name)
                    .foregroundColor(EmberColors.cream)
                    .font(.headline)
                    .disabled(!draft.isIncluded)

                if draft.confidence < 0.5 {
                    Text("Low confidence")
                        .font(.caption2)
                        .foregroundColor(EmberColors.cream.opacity(0.5))
                }
            }

            if !draft.estimatedPortion.isEmpty {
                Text(draft.estimatedPortion)
                    .font(.caption)
                    .foregroundColor(EmberColors.cream.opacity(0.55))
            }

            gramsEditor

            HStack {
                FoodScanMacroChip(label: "Cal", value: "\(Int(draft.calories))")
                FoodScanMacroChip(label: "P", value: "\(Int(draft.proteinG))g")
                FoodScanMacroChip(label: "C", value: "\(Int(draft.carbsG))g")
                FoodScanMacroChip(label: "F", value: "\(Int(draft.fatG))g")
                FoodScanMacroChip(label: "Na", value: "\(Int(draft.sodiumMg))mg")
            }
            .opacity(draft.isIncluded ? 1 : 0.45)
        }
        .padding()
        .background(
            RoundedRectangle(cornerRadius: 16)
                .fill(EmberColors.lightPlum)
        )
        .onAppear {
            gramsText = formattedGrams(draft.grams)
        }
    }

    private var gramsEditor: some View {
        HStack(spacing: 10) {
            Text("Portion")
                .font(.subheadline)
                .foregroundColor(EmberColors.cream.opacity(0.7))
            Spacer()
            Button {
                adjustGrams(-10)
            } label: {
                Image(systemName: "minus.circle.fill")
                    .font(.title3)
                    .foregroundColor(EmberColors.ember)
            }
            .disabled(!draft.isIncluded)
            .accessibilityLabel("Decrease grams")

            TextField("g", text: $gramsText)
                .keyboardType(.decimalPad)
                .multilineTextAlignment(.center)
                .foregroundColor(EmberColors.cream)
                .frame(width: 72)
                .padding(.vertical, 6)
                .background(
                    RoundedRectangle(cornerRadius: 8)
                        .fill(EmberColors.dusk)
                )
                .disabled(!draft.isIncluded)
                .onSubmit { commitGrams() }
                .onChange(of: gramsText) { _, _ in
                    commitGramsLive()
                }

            Text("g")
                .font(.subheadline)
                .foregroundColor(EmberColors.cream.opacity(0.7))

            Button {
                adjustGrams(10)
            } label: {
                Image(systemName: "plus.circle.fill")
                    .font(.title3)
                    .foregroundColor(EmberColors.ember)
            }
            .disabled(!draft.isIncluded)
            .accessibilityLabel("Increase grams")
        }
    }

    private func adjustGrams(_ delta: Double) {
        draft.applyGrams(max(draft.grams + delta, 1))
        gramsText = formattedGrams(draft.grams)
    }

    private func commitGrams() {
        let parsed = Double(gramsText.replacingOccurrences(of: ",", with: "."))
        if let parsed, parsed >= 0 {
            draft.applyGrams(parsed)
            gramsText = formattedGrams(draft.grams)
        } else {
            gramsText = formattedGrams(draft.grams)
        }
    }

    private func commitGramsLive() {
        guard let parsed = Double(gramsText.replacingOccurrences(of: ",", with: ".")), parsed >= 0 else {
            return
        }
        if abs(parsed - draft.grams) > 0.001 {
            draft.applyGrams(parsed)
        }
    }

    private func formattedGrams(_ value: Double) -> String {
        if abs(value - value.rounded()) < 0.05 {
            return String(Int(value.rounded()))
        }
        return String(format: "%.1f", value)
    }
}


// MARK: - Scan Label (Nutrition / Supplement Facts)

struct ScanLabelSheet: View {
    @Binding var isPresented: Bool
    var initialMealType: MealType = MealType.suggested()

    @EnvironmentObject private var foodDataManager: FoodDataManager
    @EnvironmentObject private var emberTalkManager: EmberTalkManager

    @State private var phase: Phase = .capture
    @State private var capturedImage: UIImage?
    @State private var showCamera = false
    @State private var didAutoOpenCamera = false
    @State private var pendingError: FoodScanError?
    @State private var showError = false
    @State private var task: Task<Void, Never>?
    @State private var usedAI = false

    @State private var name = ""
    @State private var servingText = ""
    @State private var servingGrams = ""
    @State private var servingsPerContainer = ""
    @State private var calories = ""
    @State private var protein = ""
    @State private var carbs = ""
    @State private var sugars = ""
    @State private var fiber = ""
    @State private var fat = ""
    @State private var satFat = ""
    @State private var sodium = ""
    @State private var servingsEaten = "1"
    @State private var mealType: MealType = MealType.suggested()
    @State private var didApplyMeal = false

    private enum Phase { case capture, analyzing, review }

    var body: some View {
        Group {
            switch phase {
            case .capture:
                FoodScanCaptureView(
                    onImage: { begin($0) },
                    onTakePhoto: { showCamera = true },
                    onCancel: { isPresented = false },
                    title: "Scan Label",
                    message: "Photograph a Nutrition Facts or Supplement Facts label, or choose one from Photos. We’ll read it and save it as your own food.",
                    footnote: "Check the values before saving",
                    iconName: "text.viewfinder"
                )
            case .analyzing:
                FoodScanAnalyzingView(image: capturedImage, onCancel: {
                    task?.cancel()
                    isPresented = false
                })
            case .review:
                reviewForm
            }
        }
        .alert(
            pendingError?.alertTitle ?? "Scan failed",
            isPresented: $showError,
            presenting: pendingError
        ) { _ in
            Button("Enter manually") {
                fill(NutritionLabelResult())
                phase = .review
            }
            Button("OK", role: .cancel) { phase = .capture }
        } message: { error in
            Text(error.alertMessage)
        }
        .fullScreenCover(isPresented: $showCamera) {
            CameraImagePicker(
                onImage: { image in
                    showCamera = false
                    begin(image)
                },
                onCancel: { showCamera = false }
            )
            .ignoresSafeArea()
        }
        .onAppear {
            if !didApplyMeal {
                mealType = initialMealType
                didApplyMeal = true
            }
            guard !didAutoOpenCamera, UIImagePickerController.isSourceTypeAvailable(.camera) else { return }
            didAutoOpenCamera = true
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { showCamera = true }
        }
        .interactiveDismissDisabled(phase == .analyzing)
        .onDisappear { task?.cancel() }
    }

    private func begin(_ image: UIImage) {
        task?.cancel()
        capturedImage = image
        phase = .analyzing
        task = Task { @MainActor in
            let lines = await NutritionLabelReader.recognizeLines(in: image)
            guard !Task.isCancelled else { return }
            let local = NutritionLabelReader.parse(lines: lines)
            if local.isConfident {
                usedAI = false
                fill(local)
                phase = .review
                return
            }
            guard FoodScanService.isConfigured else {
                if local.calories != nil || !local.servingSizeText.isEmpty {
                    fill(local)
                    phase = .review
                } else {
                    pendingError = .missingAPIKey
                    showError = true
                }
                return
            }
            guard let jpeg = FoodScanJPEG.prepare(image) else {
                pendingError = .imageEncodingFailed
                showError = true
                return
            }
            do {
                let label = try await FoodScanService.analyzeLabel(jpegData: jpeg)
                guard !Task.isCancelled else { return }
                usedAI = true
                fill(label)
                phase = .review
            } catch is CancellationError {
                return
            } catch {
                guard !Task.isCancelled else { return }
                pendingError = FoodScanError.from(error)
                showError = true
            }
        }
    }

    private func fill(_ r: NutritionLabelResult) {
        name = r.name
        servingText = r.servingSizeText
        servingGrams = Self.fmt(r.servingGrams)
        servingsPerContainer = Self.fmt(r.servingsPerContainer)
        calories = r.calories.map { Self.fmt($0, keepZero: true) } ?? ""
        protein = Self.fmt(r.proteinG)
        carbs = Self.fmt(r.carbsG)
        sugars = Self.fmt(r.sugarsG)
        fiber = Self.fmt(r.fiberG)
        fat = Self.fmt(r.fatG)
        satFat = Self.fmt(r.saturatedFatG)
        sodium = Self.fmt(r.sodiumMg)
    }

    private static func fmt(_ v: Double, keepZero: Bool = false) -> String {
        if v == 0 && !keepZero { return "" }
        return v == v.rounded() ? String(Int(v)) : String(format: "%.1f", v)
    }

    private static func num(_ s: String) -> Double {
        Double(s.replacingOccurrences(of: ",", with: ".").trimmingCharacters(in: .whitespaces)) ?? 0
    }

    private var isValid: Bool {
        !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && !calories.trimmingCharacters(in: .whitespaces).isEmpty
            && Self.num(servingsEaten) > 0
    }

    private var currentLabel: NutritionLabelResult {
        NutritionLabelResult(
            name: name.trimmingCharacters(in: .whitespacesAndNewlines),
            servingSizeText: servingText.trimmingCharacters(in: .whitespacesAndNewlines),
            servingGrams: Self.num(servingGrams),
            servingsPerContainer: Self.num(servingsPerContainer),
            calories: Self.num(calories),
            proteinG: Self.num(protein),
            carbsG: Self.num(carbs),
            sugarsG: Self.num(sugars),
            fiberG: Self.num(fiber),
            fatG: Self.num(fat),
            saturatedFatG: Self.num(satFat),
            sodiumMg: Self.num(sodium)
        )
    }

    private var reviewForm: some View {
        NavigationView {
            ZStack {
                EmberColors.dusk.ignoresSafeArea()
                Form {
                    Section {
                        row("Name", $name, keyboard: .default, placeholder: "e.g. Whey Protein")
                    } header: {
                        Text(usedAI ? "Read with AI, check values" : "Read on device, check values")
                    }
                    .listRowBackground(EmberColors.lightPlum)

                    Section("Serving") {
                        row("Serving size", $servingText, keyboard: .default, placeholder: "1 scoop (31g)")
                        row("Serving grams", $servingGrams, unit: "g")
                        row("Servings per container", $servingsPerContainer)
                    }
                    .listRowBackground(EmberColors.lightPlum)

                    Section("Per serving") {
                        row("Calories", $calories, unit: "kcal")
                        row("Protein", $protein, unit: "g")
                        row("Total carbs", $carbs, unit: "g")
                        row("Sugars", $sugars, unit: "g")
                        row("Fiber", $fiber, unit: "g")
                        row("Total fat", $fat, unit: "g")
                        row("Saturated fat", $satFat, unit: "g")
                        row("Sodium", $sodium, unit: "mg")
                    }
                    .listRowBackground(EmberColors.lightPlum)

                    Section("Log now") {
                        row("Servings eaten", $servingsEaten)
                        Picker("Meal", selection: $mealType) {
                            ForEach(MealType.allCases, id: \.self) { meal in
                                Text(meal.rawValue).tag(meal)
                            }
                        }
                        .foregroundColor(EmberColors.cream)
                    }
                    .listRowBackground(EmberColors.lightPlum)

                    Section {
                        Button {
                            save(log: true)
                        } label: {
                            FoodScanActionLabel(title: "Save & Log", systemImage: "checkmark.circle.fill", filled: true)
                        }
                        .disabled(!isValid)
                        Button {
                            save(log: false)
                        } label: {
                            FoodScanActionLabel(title: "Save to My Foods", systemImage: "tray.and.arrow.down", filled: false)
                        }
                        .disabled(!isValid)
                    }
                    .listRowBackground(Color.clear)
                }
                .scrollContentBackground(.hidden)
            }
            .navigationTitle("Review Label")
            .navigationBarTitleDisplayMode(.inline)
            .toolbarColorScheme(.light, for: .navigationBar)
            .toolbarBackground(EmberColors.dusk, for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("Cancel") { isPresented = false }
                        .foregroundColor(EmberColors.cream)
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Rescan") { phase = .capture }
                        .foregroundColor(EmberColors.ember)
                }
            }
        }
        .navigationViewStyle(.stack)
    }

    private func row(
        _ title: String,
        _ text: Binding<String>,
        keyboard: UIKeyboardType = .decimalPad,
        unit: String? = nil,
        placeholder: String = "0"
    ) -> some View {
        HStack {
            Text(title).foregroundColor(EmberColors.cream)
            Spacer()
            TextField(placeholder, text: text)
                .keyboardType(keyboard)
                .multilineTextAlignment(.trailing)
                .foregroundColor(EmberColors.cream)
                .frame(maxWidth: keyboard == .default ? 200 : 90)
            if let unit {
                Text(unit).foregroundColor(EmberColors.cream.opacity(0.6))
            }
        }
    }

    private func save(log: Bool) {
        let label = currentLabel
        let food = CustomFood(name: label.name.foodDisplayName, label: label)
        CustomFoodStore.shared.save(food)
        if log {
            let servings = Self.num(servingsEaten)
            let cal = label.calories ?? 0
            let cupWeight = FoodCupWeight.resolve(foodName: food.name)
            let entry = FoodEntry(
                name: food.name,
                calories: cal * servings,
                protein: label.proteinG * servings,
                carbs: label.carbsG * servings,
                fat: label.fatG * servings,
                sodium: label.sodiumMg * servings,
                mealType: mealType.rawValue,
                servings: servings,
                caloriesPerServing: cal,
                proteinPerServing: label.proteinG,
                carbsPerServing: label.carbsG,
                fatPerServing: label.fatG,
                sodiumPerServing: label.sodiumMg,
                servingSizeGrams: label.servingGrams,
                amountUnit: FoodAmountUnit.servings.rawValue,
                amountQuantity: servings,
                gramsPerCup: cupWeight.grams,
                gramsPerCupIsEstimated: cupWeight.isEstimated
            )
            foodDataManager.addFoodEntry(entry)
            emberTalkManager.showFoodPhrase()
        }
        isPresented = false
    }
}
