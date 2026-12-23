import Foundation
import PlanEngine

/// «Más tarde hoy»: volver a avisar esta misma noche a la hora que elija la usuaria.
public enum LaterTonight {
    /// Momento de esta noche con esa hora. nil si ya ha pasado o cae después de la hora de corte (04:00).
    public static func date(hour: Int, minute: Int, now: Date, calendar: Calendar = .current) -> Date? {
        let tonight = LocalDay.night(of: now, calendar: calendar)
        let day = hour < LocalDay.nightCutoffHour ? tonight.adding(days: 1) : tonight
        guard let date = calendar.date(bySettingHour: hour, minute: minute, second: 0, of: day.date(calendar: calendar)),
              date > now, LocalDay.night(of: date, calendar: calendar) == tonight else { return nil }
        return date
    }

    /// Hora que se propone al abrir: dentro de una hora, o lo más tarde posible si ya no queda una hora.
    public static func suggestion(now: Date, calendar: Calendar = .current) -> Date {
        let inAnHour = now.addingTimeInterval(3600)
        if LocalDay.night(of: inAnHour, calendar: calendar) == LocalDay.night(of: now, calendar: calendar) {
            return inAnHour
        }
        return date(hour: LocalDay.nightCutoffHour - 1, minute: 59, now: now, calendar: calendar) ?? now
    }
}
