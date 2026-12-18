import SwiftUI
import Brand
import PlanEngine

/// Nombres de los días de tratamiento para enseñarlos en la app.
enum SessionDaysText {
    static let weekdayNames = ["Lunes", "Martes", "Miércoles", "Jueves", "Viernes", "Sábado", "Domingo"]

    /// «lunes, miércoles y viernes».
    static func list(_ days: Set<Int>) -> String {
        let names = days.sorted().map { weekdayNames[$0 - 1].lowercased() }
        guard names.count > 1 else { return names.first ?? "" }
        return names.dropLast().joined(separator: ", ") + " y " + names.last!
    }
}

/// Elegir los días de tratamiento. Solo ofrece combinaciones de 3 días sin dos seguidos
/// (contando de domingo a lunes), así las sesiones siempre van en noches alternas.
struct SessionDaysPicker: View {
    @Environment(\.brand) private var brand
    @Binding var days: Set<Int>

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Picker("Días de tratamiento", selection: $days) {
                ForEach(SessionWeekdays.allValid, id: \.self) { option in
                    Text(SessionDaysText.list(option).capitalizedFirst).tag(option)
                }
            }
            .pickerStyle(.menu)
            .tint(brand.coral)
            .accessibilityIdentifier("plan.sessionDays")
            Text("Tres noches a la semana, nunca dos seguidas. El resto de días, COOL o descanso.")
                .font(brand.font(.footnote)).foregroundStyle(brand.inkSecondary)
        }
    }
}

extension String {
    /// Primera letra en mayúscula, el resto igual.
    var capitalizedFirst: String { prefix(1).uppercased() + dropFirst() }
}
