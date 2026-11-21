import Foundation
import HealthKit

enum WorkoutDistanceUnit: String, Codable {
    case miles
    case kilometers
    case laps
    
    var shortLabel: String {
        switch self {
        case .miles: return "mi"
        case .kilometers: return "km"
        case .laps: return "laps"
        }
    }
    
    /// Badge / stat column title on the workout card.
    var statLabel: String {
        switch self {
        case .laps: return "Laps"
        case .miles, .kilometers: return "Distance"
        }
    }
}

struct WorkoutData: Identifiable {
    let id: UUID
    let workoutType: HKWorkoutActivityType
    let duration: TimeInterval
    let caloriesBurned: Double
    let startDate: Date
    /// Optional override when HK type alone is ambiguous (e.g. Indoor vs Outdoor walk).
    let customName: String?
    /// Numeric distance / laps when logged via Quick Add (optional).
    /// Interpreted with `distanceUnit` (miles, km, or lap count).
    let distanceMiles: Double?
    let distanceUnit: WorkoutDistanceUnit
    /// True for Tevle Quick Add / manual entries (not from HealthKit).
    let isLocal: Bool
    /// HealthKit source name (e.g. "Chris’s Apple Watch" or "Fitbit") when not local.
    let sourceName: String?
    
    init(
        id: UUID = UUID(),
        workoutType: HKWorkoutActivityType,
        duration: TimeInterval,
        caloriesBurned: Double,
        startDate: Date,
        customName: String? = nil,
        distanceMiles: Double? = nil,
        distanceUnit: WorkoutDistanceUnit = .miles,
        isLocal: Bool = false,
        sourceName: String? = nil
    ) {
        self.id = id
        self.workoutType = workoutType
        self.duration = duration
        self.caloriesBurned = caloriesBurned
        self.startDate = startDate
        self.customName = customName
        self.distanceMiles = distanceMiles
        self.distanceUnit = distanceUnit
        self.isLocal = isLocal
        self.sourceName = sourceName
    }
    
    var displayName: String {
        if let customName, !customName.isEmpty {
            return customName
        }
        switch workoutType {
        case .walking:
            return "Outdoor Walk"
        case .running:
            return "Outdoor Run"
        case .cycling:
            return "Outdoor Cycle"
        case .swimming:
            return "Pool Swim"
        case .functionalStrengthTraining:
            return "Functional Strength Training"
        case .highIntensityIntervalTraining:
            return "High Intensity Interval Training"
        case .traditionalStrengthTraining:
            return "Strength Training"
        case .yoga:
            return "Yoga"
        case .dance:
            return "Dance"
        case .elliptical:
            return "Elliptical"
        case .rowing:
            return "Rowing"
        case .stairs, .stairClimbing:
            return "Stair Stepper"
        case .hiking:
            return "Hiking"
        case .swimBikeRun:
            return "Triathlon"
        case .other:
            return "Other"
        default:
            return workoutType.name
        }
    }
    
    var iconName: String {
        switch workoutType {
        case .walking:
            return "figure.walk"
        case .running:
            return "figure.run"
        case .cycling:
            return "bicycle"
        case .swimming:
            return "figure.pool.swim"
        case .functionalStrengthTraining, .traditionalStrengthTraining:
            return "dumbbell.fill"
        case .highIntensityIntervalTraining:
            return "bolt.fill"
        case .yoga:
            return "figure.yoga"
        case .dance:
            return "figure.dance"
        case .elliptical:
            return "figure.elliptical"
        case .rowing:
            return "figure.rower"
        case .stairs, .stairClimbing:
            return "figure.stairs"
        case .hiking:
            return "figure.hiking"
        case .swimBikeRun:
            return "figure.mixed.cardio"
        case .other:
            return "ellipsis.circle"
        default:
            return "figure.mixed.cardio"
        }
    }
    
    var formattedDuration: String {
        let minutes = Int(duration / 60)
        if minutes < 60 {
            return "\(minutes) min"
        } else {
            let hours = minutes / 60
            let remainingMinutes = minutes % 60
            if remainingMinutes == 0 {
                return "\(hours) hr"
            }
            return "\(hours) hr \(remainingMinutes) min"
        }
    }
    
    var formattedStartTime: String {
        let formatter = DateFormatter()
        formatter.timeStyle = .short
        return formatter.string(from: startDate)
    }
    
    var formattedDistance: String? {
        guard let distanceMiles, distanceMiles > 0 else { return nil }
        switch distanceUnit {
        case .laps:
            let laps = Int(distanceMiles.rounded())
            return "\(laps) \(laps == 1 ? "lap" : "laps")"
        case .kilometers:
            if distanceMiles < 10 {
                return String(format: "%.2f km", distanceMiles)
            }
            return String(format: "%.1f km", distanceMiles)
        case .miles:
            if distanceMiles < 10 {
                return String(format: "%.2f mi", distanceMiles)
            }
            return String(format: "%.1f mi", distanceMiles)
        }
    }

    /// Identity for favorites: type, name, duration, calories, and distance.
    var snapshotKey: String {
        let name = (customName ?? "").trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let minutes = Int((duration / 60).rounded())
        let cals = Int(caloriesBurned.rounded())
        let dist = distanceMiles ?? 0
        return "\(workoutType.rawValue)|\(name)|\(minutes)|\(cals)|\(dist)|\(distanceUnit.rawValue)"
    }

    /// New manual entry on `day`, keeping the original time of day. Never writes HealthKit.
    func copiedAsLocal(onto day: Date, calendar: Calendar = .current) -> WorkoutData {
        let time = calendar.dateComponents([.hour, .minute, .second], from: startDate)
        let start = calendar.date(
            bySettingHour: time.hour ?? 12,
            minute: time.minute ?? 0,
            second: time.second ?? 0,
            of: day
        ) ?? day
        return WorkoutData(
            id: UUID(),
            workoutType: workoutType,
            duration: duration,
            caloriesBurned: caloriesBurned,
            startDate: start,
            customName: customName,
            distanceMiles: distanceMiles,
            distanceUnit: distanceUnit,
            isLocal: true,
            sourceName: nil
        )
    }
}

extension WorkoutData: Codable {
    private enum CodingKeys: String, CodingKey {
        case id, workoutType, duration, caloriesBurned, startDate
        case customName, distanceMiles, distanceUnit, isLocal, sourceName
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let rawType = try container.decode(UInt.self, forKey: .workoutType)
        self.init(
            id: try container.decode(UUID.self, forKey: .id),
            workoutType: HKWorkoutActivityType(rawValue: rawType) ?? .other,
            duration: try container.decode(TimeInterval.self, forKey: .duration),
            caloriesBurned: try container.decode(Double.self, forKey: .caloriesBurned),
            startDate: try container.decode(Date.self, forKey: .startDate),
            customName: try container.decodeIfPresent(String.self, forKey: .customName),
            distanceMiles: try container.decodeIfPresent(Double.self, forKey: .distanceMiles),
            distanceUnit: try container.decodeIfPresent(WorkoutDistanceUnit.self, forKey: .distanceUnit) ?? .miles,
            isLocal: try container.decodeIfPresent(Bool.self, forKey: .isLocal) ?? true,
            sourceName: try container.decodeIfPresent(String.self, forKey: .sourceName)
        )
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id, forKey: .id)
        try container.encode(workoutType.rawValue, forKey: .workoutType)
        try container.encode(duration, forKey: .duration)
        try container.encode(caloriesBurned, forKey: .caloriesBurned)
        try container.encode(startDate, forKey: .startDate)
        try container.encodeIfPresent(customName, forKey: .customName)
        try container.encodeIfPresent(distanceMiles, forKey: .distanceMiles)
        try container.encode(distanceUnit, forKey: .distanceUnit)
        try container.encode(isLocal, forKey: .isLocal)
        try container.encodeIfPresent(sourceName, forKey: .sourceName)
    }
}

/// Saved Quick Add snapshot: type, duration, calories, and optional distance.
struct FavoriteWorkout: Identifiable, Codable, Hashable {
    let id: UUID
    let snapshotKey: String
    let workoutTypeRaw: UInt
    let customName: String?
    let duration: TimeInterval
    let caloriesBurned: Double
    let distanceMiles: Double?
    let distanceUnit: WorkoutDistanceUnit

    init(id: UUID = UUID(), from workout: WorkoutData) {
        self.id = id
        self.snapshotKey = workout.snapshotKey
        self.workoutTypeRaw = workout.workoutType.rawValue
        self.customName = workout.customName ?? workout.displayName
        self.duration = workout.duration
        self.caloriesBurned = workout.caloriesBurned
        self.distanceMiles = workout.distanceMiles
        self.distanceUnit = workout.distanceUnit
    }

    var workoutType: HKWorkoutActivityType {
        HKWorkoutActivityType(rawValue: workoutTypeRaw) ?? .other
    }

    var asLocalWorkout: WorkoutData {
        WorkoutData(
            workoutType: workoutType,
            duration: duration,
            caloriesBurned: caloriesBurned,
            startDate: Date(),
            customName: customName,
            distanceMiles: distanceMiles,
            distanceUnit: distanceUnit,
            isLocal: true
        )
    }

    var displayName: String { asLocalWorkout.displayName }
    var iconName: String { asLocalWorkout.iconName }
    var formattedDuration: String { asLocalWorkout.formattedDuration }
}

extension HKWorkoutActivityType {
    var name: String {
        let typeString = String(describing: self)
        return typeString
            .replacingOccurrences(of: "HKWorkoutActivityType", with: "")
            .replacingOccurrences(of: "([A-Z])", with: " $1", options: .regularExpression)
            .trimmingCharacters(in: .whitespaces)
            .capitalized
    }
}
