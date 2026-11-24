import Foundation
import SwiftUI

/// Coaching tone used in Ember chat and weekly review. Not an onboarding flow.
enum CoachingStyle: String, CaseIterable, Identifiable {
    case gentle
    case direct
    case practical
    case energetic

    var id: String { rawValue }

    var title: String {
        switch self {
        case .gentle: return "Gentle and supportive"
        case .direct: return "Direct and accountable"
        case .practical: return "Practical and data-driven"
        case .energetic: return "Energetic and motivational"
        }
    }

    var promptHint: String {
        switch self {
        case .gentle:
            return "Be warm, patient, and reassuring. Soften hard days. Never scold."
        case .direct:
            return "Be clear and honest. Name the gap, then one next step. Stay kind, not harsh."
        case .practical:
            return "Lead with numbers and a concrete next action. Keep humor light."
        case .energetic:
            return "Be upbeat and motivating. Celebrate effort. Keep jokes gentle."
        }
    }

    static let storageKey = "tevle.coachingStyle"

    static var current: CoachingStyle {
        let raw = UserDefaults.standard.string(forKey: storageKey) ?? CoachingStyle.gentle.rawValue
        return CoachingStyle(rawValue: raw) ?? .gentle
    }
}

struct CoachingStylePickerView: View {
    @AppStorage(CoachingStyle.storageKey) private var stored = CoachingStyle.gentle.rawValue
    var showsHeader: Bool = true

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            if showsHeader {
                Text("Choose your coaching style")
                    .font(.system(size: 26, weight: .bold, design: .rounded))
                    .foregroundColor(TevlePalette.ink)
                Text("Ember will match this tone in chat and weekly reviews.")
                    .font(.subheadline)
                    .foregroundColor(TevlePalette.secondary)
            }
            VStack(spacing: 10) {
                ForEach(CoachingStyle.allCases) { style in
                    Button {
                        stored = style.rawValue
                    } label: {
                        HStack(spacing: 12) {
                            TevleCheckCircle(filled: stored == style.rawValue)
                            Text(style.title)
                                .font(.system(size: 16, weight: .medium, design: .rounded))
                                .foregroundColor(TevlePalette.ink)
                            Spacer()
                        }
                        .padding(14)
                        .background(
                            RoundedRectangle(cornerRadius: 16, style: .continuous)
                                .fill(stored == style.rawValue ? TevlePalette.sageSoft.opacity(0.55) : TevlePalette.card)
                                .overlay(
                                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                                        .strokeBorder(
                                            stored == style.rawValue ? TevlePalette.sage.opacity(0.35) : TevlePalette.cardBorder,
                                            lineWidth: 1
                                        )
                                )
                        )
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }
}
