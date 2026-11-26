import SwiftUI

/// Log-water sheet restored after the cream/sage redesign.
/// Pre-#181 Home logged water as 8 fl oz glasses on `waterCard`; this sheet
/// is that serving choice, reachable from every Log water entry point.
struct WaterLogView: View {
    @Binding var isPresented: Bool
    @EnvironmentObject var waterManager: WaterManager
    @EnvironmentObject var emberTalkManager: EmberTalkManager
    @State private var showingGoal = false

    private var ouncesPerGlass: Int { Int(WaterManager.ozPerGlass) }
    private var remainingGlasses: Int {
        max(0, waterManager.glassesGoal - waterManager.glassesLogged)
    }

    var body: some View {
        NavigationView {
            ZStack {
                TevleScreenBackground()
                ScrollView {
                    VStack(alignment: .leading, spacing: 20) {
                        servingChoice
                        progressCard
                        glassesGrid
                        goalRow
                    }
                    .padding(20)
                    .padding(.bottom, 24)
                }
            }
            .navigationTitle("Log water")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { isPresented = false }
                        .foregroundColor(TevlePalette.sage)
                }
            }
            .sheet(isPresented: $showingGoal, onDismiss: { AnalyticsService.endScreen("Home.waterGoal") }) {
                WaterGoalSettingsView(isPresented: $showingGoal)
                    .environmentObject(waterManager)
            }
        }
        .navigationViewStyle(.stack)
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }

    private var progressCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                Image(systemName: "drop.fill")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundColor(TevlePalette.sage)
                    .frame(width: 36, height: 36)
                    .background(Circle().fill(TevlePalette.sageSoft))
                VStack(alignment: .leading, spacing: 2) {
                    Text("Hydration")
                        .font(.system(size: 13, weight: .medium, design: .rounded))
                        .foregroundColor(TevlePalette.secondary)
                    Text("\(Int(waterManager.totalOz)) / \(Int(waterManager.goalOz)) fl oz")
                        .font(.system(size: 22, weight: .bold, design: .rounded))
                        .foregroundColor(TevlePalette.ink)
                        .monospacedDigit()
                }
                Spacer(minLength: 0)
            }
            Text("\(waterManager.glassesLogged) of \(waterManager.glassesGoal) glasses today")
                .font(.system(size: 14, weight: .medium, design: .rounded))
                .foregroundColor(TevlePalette.secondary)
            TevleThinBar(progress: waterManager.progress, color: TevlePalette.sageRing, height: 8)
        }
        .padding(16)
        .background(TevleCardBackground())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(Int(waterManager.totalOz)) of \(Int(waterManager.goalOz)) fluid ounces, \(waterManager.glassesLogged) of \(waterManager.glassesGoal) glasses")
    }

    private var servingChoice: some View {
        VStack(alignment: .leading, spacing: 12) {
            TevleSectionHeader(title: "Choose a serving")
            servingTile(
                ounces: ouncesPerGlass,
                glasses: 1,
                subtitle: "One glass",
                featured: true
            )
            servingTile(
                ounces: ouncesPerGlass * 2,
                glasses: 2,
                subtitle: "Two glasses",
                featured: false
            )
        }
    }

    private func servingTile(ounces: Int, glasses: Int, subtitle: String, featured: Bool) -> some View {
        let enabled = remainingGlasses >= glasses
        return Button {
            logServings(glasses: glasses)
        } label: {
            HStack(spacing: 14) {
                Image(systemName: "drop.fill")
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundColor(featured ? TevlePalette.card : TevlePalette.sage)
                    .frame(width: 44, height: 44)
                    .background(
                        Circle().fill(featured ? TevlePalette.sageMid : TevlePalette.sageSoft)
                    )
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 8) {
                        Text("\(ounces) oz")
                            .font(.system(size: 18, weight: .bold, design: .rounded))
                            .foregroundColor(featured ? TevlePalette.card : TevlePalette.ink)
                        if featured {
                            Text("Quick add")
                                .font(.system(size: 11, weight: .semibold, design: .rounded))
                                .foregroundColor(TevlePalette.sage)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 3)
                                .background(Capsule().fill(TevlePalette.card.opacity(0.92)))
                        }
                    }
                    Text(subtitle)
                        .font(.system(size: 13, weight: .medium, design: .rounded))
                        .foregroundColor(featured ? TevlePalette.card.opacity(0.85) : TevlePalette.secondary)
                }
                Spacer()
                Text("Add")
                    .font(.system(size: 14, weight: .semibold, design: .rounded))
                    .foregroundColor(featured ? TevlePalette.card : TevlePalette.sage)
            }
            .padding(16)
            .background(
                RoundedRectangle(cornerRadius: TevleRadius.tile, style: .continuous)
                    .fill(featured ? TevlePalette.sage : TevlePalette.card)
                    .shadow(color: Color.black.opacity(featured ? 0.10 : 0.06), radius: 10, y: 3)
            )
            .overlay(
                RoundedRectangle(cornerRadius: TevleRadius.tile, style: .continuous)
                    .strokeBorder(featured ? Color.clear : TevlePalette.cardBorder, lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .opacity(enabled ? 1 : 0.45)
        .accessibilityLabel("Log \(ounces) ounces, \(subtitle.lowercased())")
        .accessibilityHint(enabled
            ? "Adds \(glasses) glass\(glasses == 1 ? "" : "es") of water"
            : remainingGlasses == 0 ? "Water goal already reached" : "Not enough room for this serving")
    }

    private var glassesGrid: some View {
        VStack(alignment: .leading, spacing: 12) {
            TevleSectionHeader(title: "Today's glasses", subtitle: "\(ouncesPerGlass) oz each")
            let columns = Array(
                repeating: GridItem(.flexible(), spacing: 8),
                count: min(8, max(1, waterManager.glassesGoal))
            )
            LazyVGrid(columns: columns, spacing: 8) {
                ForEach(0..<waterManager.glassesGoal, id: \.self) { index in
                    WaterLogGlassView(
                        isFilled: index < waterManager.glassesLogged,
                        onTap: { handleGlassTap(index) }
                    )
                }
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(TevleCardBackground())
        }
    }

    private var goalRow: some View {
        Button {
            showingGoal = true
            AnalyticsService.track("Home.waterGoal", opensScreen: true)
        } label: {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Daily goal")
                        .font(.system(size: 15, weight: .semibold, design: .rounded))
                        .foregroundColor(TevlePalette.ink)
                    Text("\(Int(waterManager.goalOz)) fl oz · \(ouncesPerGlass) oz glasses")
                        .font(.system(size: 13, weight: .medium, design: .rounded))
                        .foregroundColor(TevlePalette.secondary)
                }
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(TevlePalette.secondary)
            }
            .padding(16)
            .background(TevleCardBackground(corner: 18))
        }
        .buttonStyle(.plain)
        .accessibilityHint("Opens daily water goal")
    }

    private func handleGlassTap(_ index: Int) {
        if index < waterManager.glassesLogged {
            waterManager.removeGlass()
        } else if index == waterManager.glassesLogged {
            logServings(glasses: 1)
        }
    }

    private func logServings(glasses: Int) {
        let before = waterManager.glassesLogged
        var added = 0
        for _ in 0..<max(0, glasses) {
            if waterManager.logGlass() {
                added += 1
            } else {
                break
            }
        }
        guard added > 0 else { return }
        AnalyticsService.track("Water.logServing")
        let after = waterManager.glassesLogged
        if (before + 1...after).contains(where: { $0 % 2 == 0 }) {
            emberTalkManager.showWaterPhrase()
        }
    }
}

private struct WaterLogGlassView: View {
    let isFilled: Bool
    let onTap: () -> Void

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 6)
                .fill(isFilled ? TevlePalette.sage : TevlePalette.track)
                .frame(width: 32, height: 40)
            VStack(spacing: 2) {
                RoundedRectangle(cornerRadius: 2)
                    .fill(isFilled ? TevlePalette.card : TevlePalette.card.opacity(0.7))
                    .frame(width: 24, height: 3)
                RoundedRectangle(cornerRadius: 3)
                    .fill(isFilled ? Color.white.opacity(0.9) : TevlePalette.card.opacity(0.45))
                    .frame(width: 20, height: 28)
            }
        }
        .contentShape(Rectangle())
        .highPriorityGesture(
            TapGesture().onEnded { _ in onTap() }
        )
        .accessibilityAddTraits(.isButton)
        .accessibilityLabel(isFilled ? "Filled water glass" : "Empty water glass")
        .accessibilityHint(isFilled ? "Removes one 8 ounce glass" : "Logs one 8 ounce glass")
    }
}
