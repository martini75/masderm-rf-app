import Foundation
import Testing
@testable import Reminders
@testable import PlanEngine
import DeviceKnowledge

@Suite("Recordatorios de sesión")
struct RemindersTests {
    var madrid: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "Europe/Madrid")!
        return c
    }

    let lunes = LocalDay(year: 2026, month: 12, day: 14)

    func plan(_ sessions: [ScheduledSession]) -> Plan {
        Plan(templateID: .official, start: lunes, end: lunes.adding(days: 27), sessions: sessions, isDraft: false)
    }

    func at(_ day: LocalDay, _ hour: Int, _ minute: Int = 0) -> Date {
        madrid.date(bySettingHour: hour, minute: minute, second: 0, of: day.date(calendar: madrid))!
    }

    @Test func desactivadosNoProgramanNada() {
        let p = plan([ScheduledSession(day: lunes, recipe: .officialA)])
        let r = ReminderPlanner.requests(for: p, preferences: .init(enabled: false, hour: 21), now: at(lunes, 8), calendar: madrid)
        #expect(r.isEmpty)
        #expect(ReminderPlanner.requests(for: nil, preferences: .init(enabled: true, hour: 21), now: .now).isEmpty)
    }

    @Test func unAvisoPorSesionPlanificadaALaHoraElegida() {
        let p = plan([
            ScheduledSession(day: lunes, recipe: .officialA),
            ScheduledSession(day: lunes.adding(days: 1), recipe: .coolOnly),
            ScheduledSession(day: lunes.adding(days: 2), recipe: .officialB),
        ])
        let r = ReminderPlanner.requests(for: p, preferences: .init(enabled: true, hour: 21, minute: 30),
                                         now: at(lunes, 8), calendar: madrid)
        #expect(r.map(\.day) == [lunes, lunes.adding(days: 1), lunes.adding(days: 2)])
        #expect(r[0].fireDate(calendar: madrid) == at(lunes, 21, 30))
        #expect(r[0].title == "Hoy toca la Sesión A")
        #expect(r[0].body == "RF, EYE, EMS, JAW y COOL · 20 min. Ten el aparato cargado y la cara limpia.")
        #expect(r[1].title == "Hoy toca solo COOL")
        #expect(r[0].id == "session-reminder-2026-12-14")
    }

    @Test func saltaHechasSaltadasYPasadas() {
        let p = plan([
            ScheduledSession(day: lunes.adding(days: -2), recipe: .officialA),
            ScheduledSession(day: lunes, recipe: .officialB),
            ScheduledSession(day: lunes.adding(days: 2), recipe: .officialA, status: .done),
            ScheduledSession(day: lunes.adding(days: 4), recipe: .officialB, status: .skipped),
            ScheduledSession(day: lunes.adding(days: 6), recipe: .officialA),
        ])
        // Son las 22:00 del lunes: el aviso de las 21:00 ya pasó.
        let r = ReminderPlanner.requests(for: p, preferences: .init(enabled: true, hour: 21), now: at(lunes, 22), calendar: madrid)
        #expect(r.map(\.day) == [lunes.adding(days: 6)])
    }

    @Test func avisoDeMadrugadaEsDeLaNocheAnterior() {
        let p = plan([ScheduledSession(day: lunes, recipe: .officialA)])
        let martes = lunes.adding(days: 1)
        let r = ReminderPlanner.requests(for: p, preferences: .init(enabled: true, hour: 0, minute: 30),
                                         now: at(martes, 0, 10), calendar: madrid)
        #expect(r.map(\.day) == [lunes])
        #expect(r.first?.fireDate(calendar: madrid) == at(martes, 0, 30))
    }

    @Test func respetaElLimiteDeNotificacionesDeIOS() {
        let sessions = (0..<200).map { ScheduledSession(day: lunes.adding(days: $0), recipe: .coolOnly) }
        let r = ReminderPlanner.requests(for: plan(sessions), preferences: .init(enabled: true, hour: 21),
                                         now: at(lunes, 8), calendar: madrid)
        #expect(r.count == ReminderPlanner.maxPending)
        #expect(r.first?.day == lunes)
    }

    @Test func horaFueraDeRangoSeAjusta() {
        let p = ReminderPreferences(enabled: true, hour: 30, minute: -5)
        #expect(p.hour == 23 && p.minute == 0)
    }

    @Test func posponerTreintaMinutosOUnaHora() {
        #expect(ReminderSnooze.allCases.map(\.minutes) == [30, 60])
        #expect(ReminderSnooze(actionID: ReminderSnooze.hour.actionID) == .hour)
        #expect(ReminderSnooze(actionID: "otra-cosa") == nil)
        #expect(ReminderSnooze.halfHour.seconds == 1800)
        // Con otro prefijo: reprogramar los recordatorios no borra el aviso pospuesto.
        #expect(!ReminderSnooze.id(for: lunes).hasPrefix(ReminderPlanner.idPrefix))
    }

    // MARK: Más tarde hoy

    @Test func masTardeHoyLlegaHastaLasCuatro() {
        let martes = lunes.adding(days: 1)
        let ahora = at(lunes, 21)
        #expect(LaterTonight.date(hour: 23, minute: 15, now: ahora, calendar: madrid) == at(lunes, 23, 15))
        #expect(LaterTonight.date(hour: 0, minute: 30, now: ahora, calendar: madrid) == at(martes, 0, 30))
        #expect(LaterTonight.date(hour: 4, minute: 0, now: ahora, calendar: madrid) == nil)
        #expect(LaterTonight.date(hour: 20, minute: 0, now: ahora, calendar: madrid) == nil)
        // De madrugada sigue siendo la misma noche.
        #expect(LaterTonight.date(hour: 1, minute: 0, now: at(martes, 0, 30), calendar: madrid) == at(martes, 1))
        #expect(LaterTonight.date(hour: 21, minute: 0, now: at(martes, 0, 30), calendar: madrid) == nil)
    }

    @Test func masTardeHoyProponeUnaHoraDespues() {
        let martes = lunes.adding(days: 1)
        #expect(LaterTonight.suggestion(now: at(lunes, 21), calendar: madrid) == at(lunes, 22))
        #expect(LaterTonight.suggestion(now: at(martes, 3, 30), calendar: madrid) == at(martes, 3, 59))
    }

    @Test func conAvisoMasTardeNoSuenaElHabitualDeEsaNoche() {
        let miercoles = lunes.adding(days: 2)
        let p = plan([ScheduledSession(day: lunes, recipe: .officialA), ScheduledSession(day: miercoles, recipe: .officialB)])
        let r = ReminderPlanner.requests(for: p, preferences: .init(enabled: true, hour: 21), now: at(lunes, 18),
                                         postponedNight: lunes, calendar: madrid)
        #expect(r.map(\.day) == [miercoles])
    }
}
