import SwiftUI
import Brand

/// Banda «Hay una versión nueva»: lleva a TestFlight con un toque. Se puede cerrar, y no
/// vuelve a salir hasta que haya otra compilación más nueva.
struct UpdateBanner: View {
    @Environment(\.brand) private var brand
    @Environment(\.openURL) private var openURL
    let updates: UpdateCenter

    var body: some View {
        if updates.showsReleaseBanner, let release = updates.newRelease {
            HStack(spacing: 12) {
                Image(systemName: "arrow.down.app.fill").font(.title2).foregroundStyle(brand.coral)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Hay una versión nueva: \(release.version) (\(release.build))")
                        .font(brand.font(.subheadline, weight: .semibold))
                    Text(release.notes ?? "Toca para instalarla desde TestFlight.")
                        .font(brand.font(.footnote)).foregroundStyle(brand.inkSecondary)
                }
                Spacer(minLength: 0)
                Button {
                    updates.dismissedBuild = release.build
                } label: {
                    Image(systemName: "xmark").font(.footnote.weight(.semibold)).foregroundStyle(brand.inkSecondary)
                }
                .accessibilityLabel("Cerrar aviso")
            }
            .padding(12)
            .background(brand.surfaceMuted, in: RoundedRectangle(cornerRadius: brand.radius))
            .contentShape(Rectangle())
            .onTapGesture { openURL(release.url) }
            .padding(.horizontal, 16)
            .padding(.top, 4)
            .transition(.move(edge: .top).combined(with: .opacity))
            .accessibilityAddTraits(.isButton)
        }
    }
}

/// Perfil › Versión: qué compilación hay instalada y de cuándo es el contenido. Es lo que se
/// necesita saber cuando alguien dice «a mí me sale distinto».
struct VersionSection: View {
    @Environment(\.brand) private var brand
    @Environment(\.openURL) private var openURL
    let updates: UpdateCenter

    var body: some View {
        Section {
            LabeledContent("Versión", value: "\(updates.installedVersion) (\(updates.installedBuild))")
            LabeledContent("Contenido") {
                if let date = updates.contentUpdatedAt {
                    Text("Actualizado el \(date.formatted(date: .abbreviated, time: .shortened))")
                } else {
                    Text("El de la instalación")
                }
            }
            if let release = updates.newRelease {
                Button("Instalar la versión \(release.version) desde TestFlight") { openURL(release.url) }
            }
            Button {
                Task { await updates.checkNow() }
            } label: {
                HStack {
                    Text("Buscar actualizaciones")
                    if updates.isChecking { Spacer(); ProgressView() }
                }
            }
            .disabled(updates.isChecking)
        } header: {
            Text("Versión")
        } footer: {
            Text("El manual, los productos y la marca se actualizan solos. Las mejoras de la app llegan por TestFlight.")
        }
    }
}
