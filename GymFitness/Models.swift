//
//  Models.swift
//  GymFitness
//
//  Lightweight data models and utilities for pose angles and history.
//

import Foundation
import CoreGraphics
import Combine

enum ExerciseType: String, Codable, CaseIterable, Identifiable, Hashable {
    // Beginner-friendly
    case bodyweightSquat
    case wallSit
    case reverseLunge
    case kneePushUp
    case hipHingeDrill

    // Standard / intermediate
    case squat
    case deadlift
    case lunge
    case pushUp
    case benchPress

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .bodyweightSquat: return "Bodyweight Squat"
        case .wallSit: return "Wall Sit"
        case .reverseLunge: return "Reverse Lunge"
        case .kneePushUp: return "Knee Push-Up"
        case .hipHingeDrill: return "Hip-Hinge Drill"
        case .squat: return "Barbell Squat"
        case .deadlift: return "Deadlift"
        case .lunge: return "Forward Lunge"
        case .pushUp: return "Push-Up"
        case .benchPress: return "Bench Press"
        }
    }

    var isBeginner: Bool {
        switch self {
        case .bodyweightSquat, .wallSit, .reverseLunge, .kneePushUp, .hipHingeDrill:
            return true
        default:
            return false
        }
    }

    static var beginnerExercises: [ExerciseType] {
        allCases.filter { $0.isBeginner }
    }

    static var standardExercises: [ExerciseType] {
        allCases.filter { !$0.isBeginner }
    }
}

enum FormQuality: String, Codable {
    case good
    case warning
    case bad
}

struct AngleSample: Codable, Identifiable {
    let id: UUID
    let exercise: ExerciseType
    let timestamp: Date
    let jointName: String
    let angleDegrees: Double
    let quality: FormQuality

    init(id: UUID = UUID(),
         exercise: ExerciseType,
         timestamp: Date,
         jointName: String,
         angleDegrees: Double,
         quality: FormQuality) {
        self.id = id
        self.exercise = exercise
        self.timestamp = timestamp
        self.jointName = jointName
        self.angleDegrees = angleDegrees
        self.quality = quality
    }
}

struct WorkoutSummary: Codable, Identifiable {
    let id: UUID
    let date: Date
    let exercise: ExerciseType
    let averageScore: Double   // 0–100
    let samples: Int

    init(id: UUID = UUID(),
         date: Date,
         exercise: ExerciseType,
         averageScore: Double,
         samples: Int) {
        self.id = id
        self.date = date
        self.exercise = exercise
        self.averageScore = averageScore
        self.samples = samples
    }
}

private struct DayExerciseKey: Hashable {
    let day: Date
    let exercise: ExerciseType
}

final class HistoryStore: ObservableObject {
    @Published private(set) var samples: [AngleSample] = []

    static let shared = HistoryStore()
    private init() {
        load()
    }

    private let storageKey = "AngleSamples_v1"

    func addSample(_ sample: AngleSample) {
        samples.append(sample)
        persist()
    }

    func summaries(forLast days: Int = 7) -> [WorkoutSummary] {
        let calendar = Calendar.current
        let cutoff = calendar.date(byAdding: .day, value: -days + 1, to: Date()) ?? Date()
        let recent = samples.filter { $0.timestamp >= cutoff }

        let grouped = Dictionary(grouping: recent) { sample in
            DayExerciseKey(day: calendar.startOfDay(for: sample.timestamp), exercise: sample.exercise)
        }

        var results: [WorkoutSummary] = []

        for (key, groupSamples) in grouped {
            var totalScore: Double = 0
            for sample in groupSamples {
                totalScore += score(for: sample.quality)
            }
            let averageScore = groupSamples.isEmpty ? 0 : totalScore / Double(groupSamples.count)
            let summary = WorkoutSummary(
                date: key.day,
                exercise: key.exercise,
                averageScore: averageScore,
                samples: groupSamples.count
            )
            results.append(summary)
        }

        return results.sorted { $0.date > $1.date }
    }

    func currentStreakDays() -> Int {
        let calendar = Calendar.current
        let summaries = summaries(forLast: 30)
        let uniqueDays = Array(Set(summaries.map { calendar.startOfDay(for: $0.date) })).sorted(by: >)
        guard let today = uniqueDays.first, calendar.isDateInToday(today) else {
            return 0
        }

        var streak = 1
        var currentDay = today

        while true {
            guard let previous = calendar.date(byAdding: .day, value: -1, to: currentDay),
                  uniqueDays.contains(previous) else {
                break
            }
            streak += 1
            currentDay = previous
        }
        return streak
    }

    // MARK: - Persistence

    private func persist() {
        do {
            let data = try JSONEncoder().encode(samples)
            UserDefaults.standard.set(data, forKey: storageKey)
        } catch {
            print("HistoryStore persist error: \(error)")
        }
    }

    private func load() {
        guard let data = UserDefaults.standard.data(forKey: storageKey) else { return }
        do {
            samples = try JSONDecoder().decode([AngleSample].self, from: data)
        } catch {
            print("HistoryStore load error: \(error)")
            samples = []
        }
    }

    // MARK: - Helpers

    private func score(for quality: FormQuality) -> Double {
        switch quality {
        case .good: return 100
        case .warning: return 70
        case .bad: return 40
        }
    }
}

// MARK: - Geometry utilities

func angle(at vertex: CGPoint, from p1: CGPoint, to p2: CGPoint) -> Double {
    let v1 = CGVector(dx: p1.x - vertex.x, dy: p1.y - vertex.y)
    let v2 = CGVector(dx: p2.x - vertex.x, dy: p2.y - vertex.y)
    let dot = v1.dx * v2.dx + v1.dy * v2.dy
    let mag1 = sqrt(v1.dx * v1.dx + v1.dy * v1.dy)
    let mag2 = sqrt(v2.dx * v2.dx + v2.dy * v2.dy)
    guard mag1 > 0, mag2 > 0 else { return 0 }
    let cosValue = max(-1.0, min(1.0, dot / (mag1 * mag2)))
    return Double(acos(cosValue)) * 180.0 / .pi
}


