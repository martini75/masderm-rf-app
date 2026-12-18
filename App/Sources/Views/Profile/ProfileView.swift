import SwiftUI
import SwiftData
import Brand
import DeviceKnowledge

struct ProfileView: View {
    @Environment(\.brand) private var brand
    @Environment(\.modelContext) private var context
    @Query private var profiles: [UserProfile]
    @Query private var devices: [DeviceRecord]
    @State private var confirmDelete = false

    var body: some View {
        NavigationStack {
            Form {
                if let p = profiles.first {
                    Section("Tú") {
                        LabeledContent("Nombre", value: p.name)
                        LabeledContent("Objetivos", value: p.goals.map(\.title).joined(separator: ", "))
                        LabeledContent("Hora habitual", value: "\(p.preferredHour):00")
                        if p.needsContraindicationRecheck {
                            Text("Han pasado 6 meses: revisa el cuestionario de seguridad.").foregroundStyle(brand.coralDeep)
                        }
                    }
                }
                if let d = devices.first {
                    Section("Tu aparato") {
                        LabeledContent("Modelo", value: DeviceSpec.model)
                        DatePicker("Fecha de compra", selection: Binding(
                            get: { d.purchaseDate ?? .now }, set: { d.purchaseDate = $0 }), displayedComponents: .date)
                        TextField("Número de serie (opcional)", text: Binding(
                            get: { d.serialNumber ?? "" }, set: { d.serialNumber = $0.isEmpty ? nil : $0 }))
                        Button("He cargado el aparato") {
                            d.usedSecondsSinceCharge = 0
                            d.lastChargeAt = .now
                            context.insert(ChargeEvent())
                        }
                    }
                }
                Section("Ayuda") {
                    Link("Escribir a \(brand.config.supportEmail)", destination: URL(string: "mailto:\(brand.config.supportEmail)")!)
                    Link("Tienda \(brand.config.brandName)", destination: brand.config.shopURL)
                }
                VersionSection(updates: UpdateCenter.shared)
                Section("Privacidad") {
                    Text("Tus datos y fotos se quedan en tu iPhone. Sin analítica de terceros.")
                    Button("Borrar todos mis datos", role: .destructive) { confirmDelete = true }
                }
                Section { LegalNotice() }
            }
            .navigationTitle("Perfil")
            .confirmationDialog("¿Borrar todos tus datos?", isPresented: $confirmDelete, titleVisibility: .visible) {
                Button("Borrar todo", role: .destructive) { deleteAll() }
            }
        }
    }

    private func deleteAll() {
        for type in AppSchema.models { try? context.delete(model: type) }
        try? context.save()
    }
}
