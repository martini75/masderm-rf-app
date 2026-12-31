import SwiftUI
import Brand
import PlanEngine

extension PlanProgress {
    var statusText: String {
        switch status {
        case .notStarted: "Sin empezar"
        case .active: completedRounds > 0 ? "En curso, \(completedRounds + 1).ª vez" : "En curso"
        case .paused: "En pausa"
        case .completed: "Completado"
        }
    }
}

/// Anillo de un plan: se llena con cada sesión hecha y se cierra al completarlo.
struct PlanRing: View {
    @Environment(\.brand) private var brand
    let progress: PlanProgress

    var body: some View {
        ZStack {
            CoralRing(progress: progress.fraction, glow: false, lineWidth: 6, track: brand.coralSoft.opacity(0.3))
                .padding(3)
            if progress.status == .completed {
                Image(systemName: "checkmark").font(.headline).foregroundStyle(brand.coral)
            } else if progress.done > 0 {
                Text("\(progress.done)").font(brand.font(.callout, weight: .semibold)).foregroundStyle(brand.ink)
            }
        }
        // El número tiene que caber dentro del anillo.
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(progress.statusText), \(progress.done) de \(progress.target) sesiones")
    }
}

/// Un anillo por plan, para ver de un vistazo cuáles se están completando y cuáles no.
struct PlanRingsGrid: View {
    @Environment(\.brand) private var brand
    /// Todos los planes empezados, el actual primero.
    let plans: [Plan]
    /// Días de tratamiento elegidos, para enseñar la rutina de cada plan.
    let sessionDays: Set<Int>

    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 76), spacing: 6, alignment: .top)], spacing: 18) {
            ForEach(PlanTemplate.all) { template in
                let progress = PlanProgress(of: template.id, in: plans)
                NavigationLink {
                    PlanDetailView(template: template, sessionDays: sessionDays)
                } label: {
                    VStack(spacing: 6) {
                        PlanRing(progress: progress).frame(width: 62, height: 62)
                        Text(template.name)
                            .font(brand.font(.caption, weight: progress.isCurrent ? .semibold : .regular))
                            .foregroundStyle(brand.ink)
                            // «Mantenimiento» se encoge un poco en vez de partirse con un guion.
                            .lineLimit(template.name.contains(" ") ? 2 : 1)
                            .minimumScaleFactor(0.8)
                        Text(progress.statusText)
                            .font(brand.font(.caption2))
                            .foregroundStyle(progress.status == .active ? brand.coralDeep : brand.inkSecondary)
                    }
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity)
                }
                .buttonStyle(.plain)
                .accessibilityElement(children: .ignore)
                .accessibilityAddTraits(.isButton)
                .accessibilityLabel("\(template.name): \(progress.statusText), \(progress.done) de \(progress.target) sesiones")
                .accessibilityIdentifier("plan.ring.\(template.id.rawValue)")
            }
        }
        Text("Cada sesión de tratamiento llena un poco el anillo de su plan; las noches de COOL se apuntan aparte. Si cambias de plan, lo hecho se guarda en su anillo.")
            .font(brand.font(.footnote)).foregroundStyle(brand.inkSecondary)
    }
}
