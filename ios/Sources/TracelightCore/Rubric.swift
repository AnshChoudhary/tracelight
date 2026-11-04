import Foundation

/// Grading rubric, exactly as the brief (section 6). Port of tracelight/rubric.py.
/// Start at 100 and subtract. A >= 85, B 70-84, C 55-69, D 40-54, F < 40. We rate risk; we never call an app safe.
public enum Rubric {
    public static let signals: [String: [Int]] = [
        "ad_sdk": [10], "ad_sdk_many": [25], "label_tracking": [10], "sensitive_data": [10, 11, 12, 13, 14, 15],
        "fine_or_breach_recent": [15], "fine_or_breach_old": [5], "inadequate_transfer": [15], "says_vs_does": [20],
    ]

    public struct Signal: Codable, Equatable {
        public let code: String
        public let points: Int
        public init(code: String, points: Int) { self.code = code; self.points = points }
    }

    public enum RubricError: Error, Equatable {
        case unknownSignal(String)
        case pointsNotAllowed(String, Int)
        case exclusive
    }

    public static func grade(_ score: Int) -> String {
        if score >= 85 { return "A" }
        if score >= 70 { return "B" }
        if score >= 55 { return "C" }
        if score >= 40 { return "D" }
        return "F"
    }

    public static func score(_ list: [Signal]) throws -> (score: Int, grade: String) {
        var seen = Set<String>()
        var total = 0
        for s in list {
            guard let allowed = signals[s.code] else { throw RubricError.unknownSignal(s.code) }
            guard allowed.contains(s.points) else { throw RubricError.pointsNotAllowed(s.code, s.points) }
            seen.insert(s.code)
            total += s.points
        }
        if seen.contains("ad_sdk") && seen.contains("ad_sdk_many") { throw RubricError.exclusive }
        let value = max(0, 100 - total)
        return (value, grade(value))
    }
}
