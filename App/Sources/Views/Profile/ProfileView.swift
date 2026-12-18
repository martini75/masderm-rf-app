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
                        LabeledContent("Hora habitual", value: String(format: "%d:%02d", p.preferredHour, p.preferredMinute))
                        if p.needsContraindicationRecheck {
                            Text("Han pasado 6 meses: revisa el cuestionario de seguridad.").foregroundStyle(brand.coralDeep)
                        }
                    }
                }
                if let p = profiles.first {
                    RemindersSection(profile: p)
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

/// Activar los recordatorios y elegir la hora.
private struct RemindersSection: View {
    @Environment(\.brand) private var brand
    @Environment(\.openURL) private var openURL
    @Bindable var profile: UserProfile
    @State private var denied = false

    var body: some View {
        Section {
            Toggle("Recordarme las sesiones", isOn: $profile.remindersEnabled)
            if profile.remindersEnabled {
                DatePicker("Hora", selection: time, displayedComponents: .hourAndMinute)
            }
            if denied {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Las notificaciones están desactivadas para la app.")
                        .foregroundStyle(brand.coralDeep)
                    Button("Abrir Ajustes") {
                        if let url = URL(string: UIApplication.openNotificationSettingsURLString) { openURL(url) }
                    }
                }
            }
        } header: {
            Text("Recordatorios")
        } footer: {
            Text("Te avisamos solo los días que toca sesión según tu plan. Durante la sesión, la cuenta atrás se ve en la pantalla bloqueada y te avisamos a los 2 minutos y cuando toca pulsar el botón.")
        }
        .onChange(of: profile.remindersEnabled) { _, on in
            guard on else { return }
            Task { await checkPermission() }
        }
        .task {
            if profile.remindersEnabled { await checkPermission() }
        }
    }

    /// Pide permiso la primera vez. Si la usuaria lo deniega, apaga el interruptor.
    private func checkPermission() async {
        let allowed = await NotificationService.shared.requestAuthorization()
        denied = !allowed
        if !allowed { profile.remindersEnabled = false }
    }

    private var time: Binding<Date> {
        Binding(
            get: {
                Calendar.current.date(bySettingHour: profile.preferredHour, minute: profile.preferredMinute,
                                      second: 0, of: .now) ?? .now
            },
            set: { date in
                let c = Calendar.current.dateComponents([.hour, .minute], from: date)
                profile.preferredHour = c.hour ?? 21
                profile.preferredMinute = c.minute ?? 0
            })
    }
}
