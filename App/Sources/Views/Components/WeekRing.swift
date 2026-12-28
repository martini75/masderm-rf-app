import SwiftUI
import Brand
import PlanEngine

/// Anillo de la semana: un tramo por sesión. Se cierra al hacer las que tocan y el lunes empieza de cero.
struct WeekRing: View {
    @Environment(\.brand) private var brand
    let week: WeekProgress

    var body: some View {
        ZStack {
            ForEach(0..<week.target, id: \.self) { i in
                let gap = week.target > 1 ? 0.012 : 0
                Circle()
                    .trim(from: Double(i) / Double(week.target) + gap, to: Double(i + 1) / Double(week.target) - gap)
                    .stroke(i < week.done ? brand.coral : brand.coralSoft.opacity(0.3),
                            style: StrokeStyle(lineWidth: 9, lineCap: .butt))
                    .rotationEffect(.degrees(-90))
            }
            if week.isComplete {
                Image(systemName: "checkmark").font(.title2).foregroundStyle(brand.coral)
            } else {
                Text("\(week.done)").font(brand.font(.title2, weight: .semibold)).foregroundStyle(brand.ink)
            }
        }
        .padding(5)
        .animation(.easeInOut(duration: 0.5), value: week.done)
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
        .accessibilityHidden(true)
    }
}

/// «Tu semana» en Hoy: el anillo y qué viene ahora. Al completarla invita a descansar, nunca a hacer más.
struct WeekCard: View {
    @Environment(\.brand) private var brand
    let week: WeekProgress
    let tonight: LocalDay

    var body: some View {
        HStack(spacing: 16) {
            WeekRing(week: week).frame(width: 76, height: 76)
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(brand.font(.headline, weight: .semibold)).foregroundStyle(brand.ink)
                Text(detail).font(brand.font(.callout)).foregroundStyle(brand.inkSecondary)
            }
            Spacer(minLength: 0)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(brand.surfaceMuted)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("today.week")
    }

    private var title: String {
        if week.isComplete { return "¡Semana completada!" }
        let unit = week.countsCool ? (week.target == 1 ? "noche" : "noches") : (week.target == 1 ? "sesión" : "sesiones")
        return "\(week.done) de \(week.target) \(unit)"
    }

    private var detail: String {
        guard let next = week.next else { return "Has llegado al final de tu plan." }
        let when: String = switch tonight.days(to: next) {
        case 0: "hoy"
        case 1: "mañana"
        case 2..<7: "el \(next.date().formatted(.dateTime.weekday(.wide)))"
        default: "el \(next.date().formatted(.dateTime.weekday(.wide).day().month(.wide)))"
        }
        if week.isComplete {
            return week.countsCool ? "La próxima noche de COOL es \(when)."
                                   : "Ahora toca descanso o COOL. La próxima sesión es \(when)."
        }
        return week.countsCool ? "Próxima noche de COOL: \(when)." : "Próxima sesión: \(when)."
    }
}
