import SwiftUI
import SwiftData
import Charts
import Brand
import DeviceKnowledge
import PlanEngine

/// Seguimiento: lo que el aparato no registra. Días con el plan, historial, minutos por función y diario de piel.
struct ProgressScreen: View {
    @Environment(\.brand) private var brand
    @Environment(\.modelContext) private var context
    @Query(sort: \SessionLog.date, order: .reverse) private var logs: [SessionLog]
    @Query(sort: \SkinCheck.date) private var checks: [SkinCheck]
    @Query(sort: \StoredPlan.createdAt, order: .reverse) private var plans: [StoredPlan]
    @Query private var profiles: [UserProfile]
    @State private var showSkinCheck = false
    @State private var showComparison = false

    private var journey: SkinJourney? {
        SkinJourney(plans: plans.compactMap(\.plan), records: checks.map(\.record), tonight: .tonight)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    SectionTitle("Tus planes")
                    PlanRingsGrid(plans: plans.compactMap(\.plan),
                                  sessionDays: Set(profiles.first?.preferredWeekdays ?? []))
                    if let plan = plans.first?.plan { planProgress(plan) }

                    SectionTitle("Minutos por función")
                    if logs.isEmpty {
                        Text("Aún no hay sesiones. Tu primera sesión aparecerá aquí.")
                            .font(brand.font(.callout)).foregroundStyle(brand.inkSecondary)
                    } else {
                        Chart(minutesByFunction) { item in
                            BarMark(x: .value("Función", item.function.displayName), y: .value("Minutos", item.minutes))
                                .foregroundStyle(item.function.usesRadiofrequency ? brand.coral : brand.coralSoft)
                        }
                        .frame(height: 180)
                    }

                    HStack {
                        SectionTitle("Diario de piel")
                        Spacer()
                        Button("Añadir") { showSkinCheck = true }.font(brand.font(.footnote, weight: .semibold))
                            .disabled(journey == nil)
                    }
                    if let journey, skinPoints(journey).count >= 4 {
                        Chart(skinPoints(journey)) { p in
                            LineMark(x: .value("Fecha", p.date), y: .value("Valor", p.value))
                                .foregroundStyle(by: .value("Escala", p.scale.title))
                        }
                        .chartForegroundStyleScale(domain: journey.template.skinScales.map(\.title), range: [brand.coral, brand.ink])
                        .chartYScale(domain: 1...5)
                        .frame(height: 180)
                        if journey.canCompare {
                            Button("Ver antes y ahora") { showComparison = true }
                                .buttonStyle(.brandSecondary)
                                .accessibilityIdentifier("progress.compare")
                        }
                    } else {
                        Text("Valora tu piel al empezar el plan y en las semanas 4, 8 y 12 para ver tu evolución.")
                            .font(brand.font(.callout)).foregroundStyle(brand.inkSecondary)
                    }

                    SectionTitle("Historial")
                    ForEach(logs) { log in
                        VStack(alignment: .leading, spacing: 4) {
                            HStack {
                                Text(log.recipeName).font(brand.font(.body, weight: .semibold))
                                Spacer()
                                Text(log.date.formatted(date: .abbreviated, time: .omitted)).font(brand.font(.footnote))
                            }
                            Text(log.runs.map { "\($0.function.displayName)\($0.level.map { " N\($0)" } ?? "")" }.joined(separator: " · "))
                                .font(brand.font(.footnote)).foregroundStyle(brand.inkSecondary)
                            if log.isPartial {
                                BrandTag("Parcial · \((log.totalSeconds + 30) / 60) de \(log.plannedSeconds / 60) min")
                            }
                            if log.hasIrritation { BrandTag("Irritación") }
                        }
                        .padding(.vertical, 6)
                        Divider()
                    }
                }
                .padding(20)
            }
            .navigationTitle("Progreso")
            .sheet(isPresented: $showSkinCheck) { SkinReviewSheet() }
            .sheet(isPresented: $showComparison) { SkinReviewSheet(showsResult: true) }
        }
    }

    /// Días que lleva con el plan actual, desde la primera noche en que hizo algo de él (no desde que lo eligió).
    private func planProgress(_ plan: Plan) -> some View {
        let template = PlanTemplate.template(plan.templateID)
        let totalDays = plan.dayCount
        let day = plan.dayNumber(on: .tonight) ?? 0
        // Lo mismo que cuenta el anillo: también lo hecho si el plan se dejó y se ha retomado.
        let started = plans.compactMap(\.plan)
        let progress = PlanProgress(of: plan.templateID, in: started)
        let elsewhere = PlanTemplateID.allCases
            .filter { $0 != plan.templateID && $0 != .coolOnly }
            .reduce(0) { $0 + PlanProgress(of: $1, in: started).totalDone }
        return VStack(alignment: .leading, spacing: 10) {
            SectionTitle("Días con tu plan")
            Text(template.name).font(brand.font(.headline, weight: .semibold))
            StatRow {
                StatBox(value: day == 0 ? "—" : "\(day)", label: day == 1 ? "día de \(totalDays)" : "días de \(totalDays)")
                StatBox(value: day == 0 ? "—" : "\((day + 6) / 7)", label: "semana de \((totalDays + 6) / 7)")
                StatBox(value: "\(progress.done)", label: "de \(progress.target) sesiones")
            }
            ProgressView(value: Double(day), total: Double(max(totalDays, 1))).tint(brand.coral)
            if day == 0 {
                Text(progress.done > 0
                     ? "Aún no has retomado este plan. Los días contarán desde la primera noche que hagas lo que toca."
                     : "Aún no has empezado este plan. El día 1 será la primera noche que hagas lo que toca.")
                    .font(brand.font(.footnote)).foregroundStyle(brand.inkSecondary)
                    .accessibilityIdentifier("progress.notStarted")
            }
            if progress.coolNights > 0 {
                Text(progress.coolNights == 1 ? "También has hecho 1 noche de COOL con este plan."
                                              : "También has hecho \(progress.coolNights) noches de COOL con este plan.")
                    .font(brand.font(.footnote)).foregroundStyle(brand.inkSecondary)
                    .accessibilityIdentifier("progress.cool")
            }
            if elsewhere > 0 {
                Text(elsewhere == 1 ? "Con otros planes llevas 1 sesión de tratamiento."
                                    : "Con otros planes llevas \(elsewhere) sesiones de tratamiento.")
                    .font(brand.font(.footnote)).foregroundStyle(brand.inkSecondary)
                    .accessibilityIdentifier("progress.elsewhere")
            }
            if let weeks = template.recommendedWeeks {
                Text("Para obtener mejores resultados, mantén el plan entre \(weeks.lowerBound) y \(weeks.upperBound) semanas.")
                    .font(brand.font(.footnote)).foregroundStyle(brand.inkSecondary)
            }
        }
    }

    private struct SkinPoint: Identifiable {
        let date: Date
        let scale: SkinScale
        let value: Int
        var id: String { "\(date.timeIntervalSince1970)-\(scale.rawValue)" }
    }

    /// Los registros que contestan a las preguntas del plan actual.
    private func skinPoints(_ journey: SkinJourney) -> [SkinPoint] {
        let scales = journey.template.skinScales
        return checks.flatMap { check in
            let scores = check.record.scores
            return scales.allSatisfy { scores[$0] != nil }
                ? scales.map { SkinPoint(date: check.date, scale: $0, value: scores[$0] ?? 0) } : []
        }
    }

    private struct FunctionMinutes: Identifiable {
        let function: DeviceFunction
        let minutes: Int
        var id: String { function.rawValue }
    }

    private var minutesByFunction: [FunctionMinutes] {
        let runs = logs.flatMap(\.runs)
        return DeviceFunction.allCases.map { f in
            FunctionMinutes(function: f, minutes: runs.filter { $0.function == f }.reduce(0) { $0 + $1.seconds } / 60)
        }
    }
}
