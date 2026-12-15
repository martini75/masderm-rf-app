import SwiftUI
import SwiftData
import Charts
import Brand
import DeviceKnowledge

/// Seguimiento: lo que el aparato no registra. Historial, minutos por función y diario de piel.
struct ProgressScreen: View {
    @Environment(\.brand) private var brand
    @Environment(\.modelContext) private var context
    @Query(sort: \SessionLog.date, order: .reverse) private var logs: [SessionLog]
    @Query(sort: \SkinCheck.date) private var checks: [SkinCheck]
    @State private var showSkinCheck = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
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
                    }
                    if checks.count >= 2 {
                        Chart(checks) { c in
                            LineMark(x: .value("Fecha", c.date), y: .value("Firmeza", c.firmness))
                                .foregroundStyle(by: .value("Escala", "Firmeza"))
                            LineMark(x: .value("Fecha", c.date), y: .value("Luminosidad", c.radiance))
                                .foregroundStyle(by: .value("Escala", "Luminosidad"))
                        }
                        .chartForegroundStyleScale(["Firmeza": brand.coral, "Luminosidad": brand.ink])
                        .chartYScale(domain: 1...5)
                        .frame(height: 180)
                    } else {
                        Text("Valora tu piel una vez por semana para ver tu evolución.")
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
                            if log.hasIrritation { BrandTag("Irritación") }
                        }
                        .padding(.vertical, 6)
                        Divider()
                    }

                    SectionTitle("Experiencias reales")
                    ScrollView(.horizontal) {
                        HStack {
                            ForEach(brand.config.videos.filter { $0.placement.contains("progress") }) {
                                BrandVideoPlayer(video: $0).frame(width: 260)
                            }
                        }
                    }
                }
                .padding(20)
            }
            .navigationTitle("Progreso")
            .sheet(isPresented: $showSkinCheck) { SkinCheckForm() }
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

struct SkinCheckForm: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @State private var check = SkinCheck()

    var body: some View {
        NavigationStack {
            Form {
                Section(footer: Text("Autoevaluación de 1 a 5. Es tu percepción, no un diagnóstico.")) {
                    Stepper("Firmeza: \(check.firmness)", value: $check.firmness, in: 1...5)
                    Stepper("Arrugas: \(check.wrinkles)", value: $check.wrinkles, in: 1...5)
                    Stepper("Luminosidad: \(check.radiance)", value: $check.radiance, in: 1...5)
                    Stepper("Hidratación: \(check.hydration)", value: $check.hydration, in: 1...5)
                    Stepper("Irritación: \(check.irritation)", value: $check.irritation, in: 1...5)
                }
            }
            .navigationTitle("Diario de piel")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Guardar") { context.insert(check); try? context.save(); dismiss() }
                }
            }
        }
    }
}
