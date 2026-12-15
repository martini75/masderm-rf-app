import Foundation

/// Un día de calendario local, independiente de la hora y de la zona horaria.
/// Se guarda como número de días desde el 1 de enero de 2001 para que las cuentas sean exactas.
public struct LocalDay: Hashable, Comparable, Codable, Sendable, CustomStringConvertible {
    public let ordinal: Int

    public init(ordinal: Int) { self.ordinal = ordinal }

    public init(_ date: Date, calendar: Calendar = .current) {
        var utc = Calendar(identifier: .gregorian)
        utc.timeZone = TimeZone(identifier: "UTC")!
        let comps = calendar.dateComponents([.year, .month, .day], from: date)
        let start = utc.date(from: DateComponents(year: 2001, month: 1, day: 1))!
        let same = utc.date(from: comps)!
        ordinal = utc.dateComponents([.day], from: start, to: same).day!
    }

    public init(year: Int, month: Int, day: Int) {
        var utc = Calendar(identifier: .gregorian)
        utc.timeZone = TimeZone(identifier: "UTC")!
        self.init(utc.date(from: DateComponents(year: year, month: month, day: day))!, calendar: utc)
    }

    public func adding(days: Int) -> LocalDay { LocalDay(ordinal: ordinal + days) }

    public func days(to other: LocalDay) -> Int { other.ordinal - ordinal }

    /// 1 = lunes … 7 = domingo (el calendario del manual va de lunes a domingo).
    public var isoWeekday: Int {
        // El 1 de enero de 2001 fue lunes.
        ((ordinal % 7) + 7) % 7 + 1
    }

    public func date(calendar: Calendar = .current) -> Date {
        var utc = Calendar(identifier: .gregorian)
        utc.timeZone = TimeZone(identifier: "UTC")!
        let start = utc.date(from: DateComponents(year: 2001, month: 1, day: 1))!
        let d = utc.date(byAdding: .day, value: ordinal, to: start)!
        let comps = utc.dateComponents([.year, .month, .day], from: d)
        return calendar.date(from: comps)!
    }

    public func adding(months: Int) -> LocalDay {
        var utc = Calendar(identifier: .gregorian)
        utc.timeZone = TimeZone(identifier: "UTC")!
        let d = utc.date(byAdding: .month, value: months, to: date(calendar: utc))!
        return LocalDay(d, calendar: utc)
    }

    public static func < (lhs: LocalDay, rhs: LocalDay) -> Bool { lhs.ordinal < rhs.ordinal }

    public var description: String {
        var utc = Calendar(identifier: .gregorian)
        utc.timeZone = TimeZone(identifier: "UTC")!
        let c = utc.dateComponents([.year, .month, .day], from: date(calendar: utc))
        return String(format: "%04d-%02d-%02d", c.year!, c.month!, c.day!)
    }
}
