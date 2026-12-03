import Foundation

/// A store's opening hours, set in the web portal. Stored in Firestore as
/// `hours: { "1": [{open, close}, …], …, "7": […] }`: ISO weekday (1 = Monday) → up to two
/// ranges in minutes after midnight, Manila time. firestore.rules (`openInHours`) checks the
/// same shape when an order is placed, so keep the two in step.
nonisolated struct WeeklyHours: Codable, Hashable, Sendable {
    nonisolated struct Range: Codable, Hashable, Sendable {
        /// Minutes after midnight, 0–1439.
        var open: Int
        /// Minutes after midnight, after `open`, at most 1440 (midnight).
        var close: Int

        func contains(minute: Int) -> Bool { open <= minute && minute < close }
    }

    /// The most ranges a day can have; the rules check only this many.
    static let maxRangesPerDay = 2

    /// Manila has no daylight saving, so the rules use a fixed UTC+8.
    static let timeZone = TimeZone(secondsFromGMT: 8 * 3600)!

    /// ISO weekday (1 = Monday … 7 = Sunday) → that day's ranges. A missing day is closed.
    var days: [Int: [Range]]

    init(days: [Int: [Range]]) {
        self.days = days
    }

    init(from decoder: Decoder) throws {
        let raw = try decoder.singleValueContainer().decode([String: [Range]].self)
        days = Dictionary(uniqueKeysWithValues: raw.compactMap { key, ranges in Int(key).map { ($0, ranges) } })
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(Dictionary(uniqueKeysWithValues: days.map { (String($0.key), $0.value) }))
    }

    func isOpen(at date: Date) -> Bool {
        let (weekday, minute) = Self.weekdayAndMinute(of: date)
        return ranges(on: weekday).contains { $0.contains(minute: minute) }
    }

    /// When the store next opens after `date`, within the coming week, or nil if it never does.
    func nextOpening(after date: Date) -> Date? {
        let (weekday, minute) = Self.weekdayAndMinute(of: date)
        let startOfDay = Self.calendar.startOfDay(for: date)
        for offset in 0...7 {
            let day = (weekday - 1 + offset) % 7 + 1
            let opens = ranges(on: day).map(\.open).filter { offset > 0 || $0 > minute }.min()
            if let opens {
                return Self.calendar.date(byAdding: .minute, value: offset * 24 * 60 + opens, to: startOfDay)
            }
        }
        return nil
    }

    /// e.g. "Opens at 10:00" today, or "Opens Tue 10:00" on a later day (24-hour, Manila time).
    func nextOpeningText(after date: Date) -> String? {
        guard let opening = nextOpening(after: date) else { return nil }
        let (weekday, minute) = Self.weekdayAndMinute(of: opening)
        let time = String(format: "%02d:%02d", minute / 60, minute % 60)
        if Self.calendar.isDate(opening, inSameDayAs: date) { return "Opens at \(time)" }
        return "Opens \(Self.weekdayNames[weekday - 1]) \(time)"
    }

    private static let weekdayNames = ["Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun"]

    private func ranges(on weekday: Int) -> [Range] {
        Array((days[weekday] ?? []).prefix(Self.maxRangesPerDay))
    }

    private static var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        return calendar
    }

    /// ISO weekday (1 = Monday) and minute of the day, in Manila time.
    static func weekdayAndMinute(of date: Date) -> (weekday: Int, minute: Int) {
        let parts = calendar.dateComponents([.weekday, .hour, .minute], from: date)
        // Calendar weekdays run 1 = Sunday … 7 = Saturday.
        let iso = (parts.weekday! + 5) % 7 + 1
        return (iso, parts.hour! * 60 + parts.minute!)
    }
}
