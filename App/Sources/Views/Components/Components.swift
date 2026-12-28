import SwiftUI
import Brand
import DeviceKnowledge
import PlanEngine

/// Ilustración de rostro en línea fina negra, con la zona de la función en coral
/// y las trayectorias ascendentes y circulares animadas. Zonas prohibidas sombreadas.
struct FaceZoneView: View {
    @Environment(\.brand) private var brand
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let function: DeviceFunction

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30, paused: reduceMotion)) { timeline in
            let t = timeline.date.timeIntervalSinceReferenceDate
            face(phase: reduceMotion ? 0 : CGFloat((sin(t * 2) + 1) / 2))
        }
        .aspectRatio(0.8, contentMode: .fit)
        .accessibilityLabel("Zona: \(function.zone.displayName). Movimientos ascendentes y circulares.")
    }

    private func face(phase: CGFloat) -> some View {
        Canvas { ctx, size in
            let w = size.width, h = size.height
            let face = Path(ellipseIn: CGRect(x: w * 0.22, y: h * 0.06, width: w * 0.56, height: h * 0.72))
            // Cuello
            var neck = Path()
            neck.move(to: CGPoint(x: w * 0.38, y: h * 0.74)); neck.addLine(to: CGPoint(x: w * 0.36, y: h * 0.98))
            neck.move(to: CGPoint(x: w * 0.62, y: h * 0.74)); neck.addLine(to: CGPoint(x: w * 0.64, y: h * 0.98))

            // Zona activa
            let zone: Path = switch function.zone {
            case .eyeContour:
                Path { p in
                    p.addEllipse(in: CGRect(x: w * 0.30, y: h * 0.33, width: w * 0.16, height: h * 0.08))
                    p.addEllipse(in: CGRect(x: w * 0.54, y: h * 0.33, width: w * 0.16, height: h * 0.08))
                }
            case .neckAndJaw:
                Path { p in
                    p.addRoundedRect(in: CGRect(x: w * 0.25, y: h * 0.55, width: w * 0.5, height: h * 0.42),
                                     cornerSize: CGSize(width: 30, height: 30))
                }
            default:
                Path { p in
                    p.addEllipse(in: CGRect(x: w * 0.22, y: h * 0.06, width: w * 0.56, height: h * 0.72))
                    if function.zone == .faceAndNeck {
                        p.addRect(CGRect(x: w * 0.36, y: h * 0.74, width: w * 0.28, height: h * 0.24))
                    }
                }
            }
            ctx.fill(zone, with: .color(brand.coral.opacity(0.18)))

            // Zonas prohibidas: boca, párpados/globo ocular, nuez.
            let forbidden = Path { p in
                p.addEllipse(in: CGRect(x: w * 0.42, y: h * 0.58, width: w * 0.16, height: h * 0.05))
                p.addEllipse(in: CGRect(x: w * 0.33, y: h * 0.34, width: w * 0.10, height: h * 0.04))
                p.addEllipse(in: CGRect(x: w * 0.57, y: h * 0.34, width: w * 0.10, height: h * 0.04))
                p.addEllipse(in: CGRect(x: w * 0.46, y: h * 0.84, width: w * 0.08, height: h * 0.05))
            }
            ctx.fill(forbidden, with: .color(brand.ink.opacity(0.25)))

            ctx.stroke(face, with: .color(brand.ink), lineWidth: 1)
            ctx.stroke(neck, with: .color(brand.ink), lineWidth: 1)

            // Trayectorias ascendentes
            for x: CGFloat in [0.32, 0.68] {
                var arrow = Path()
                let y0: CGFloat = h * (0.62 - 0.05 * phase)
                let y1: CGFloat = h * (0.30 - 0.05 * phase)
                let midY: CGFloat = (y0 + y1) / 2
                arrow.move(to: CGPoint(x: w * x, y: y0))
                arrow.addQuadCurve(to: CGPoint(x: w * (x < 0.5 ? x - 0.04 : x + 0.04), y: y1),
                                   control: CGPoint(x: w * (x < 0.5 ? x - 0.08 : x + 0.08), y: midY))
                ctx.stroke(arrow, with: .color(brand.coral), style: StrokeStyle(lineWidth: 2, lineCap: .round, dash: [4, 4]))
            }
        }
    }
}

/// Anillo de progreso coral con un brillo que recuerda a la LED roja.
struct CoralRing: View {
    @Environment(\.brand) private var brand
    let progress: Double
    let glow: Bool
    var lineWidth: CGFloat = 14
    var track: Color?

    var body: some View {
        ZStack {
            Circle().stroke(track ?? brand.surfaceMuted, lineWidth: lineWidth)
            Circle()
                .trim(from: 0, to: progress)
                .stroke(brand.coral, style: StrokeStyle(lineWidth: lineWidth, lineCap: .butt))
                .rotationEffect(.degrees(-90))
                .shadow(color: glow ? brand.coral.opacity(0.7) : .clear, radius: 12)
        }
        .animation(.linear(duration: 0.5), value: progress)
    }
}

/// Fila de cajas con la misma altura: todas crecen hasta la más alta, también con letra grande.
struct StatRow<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        HStack(spacing: 12) { content }
            .fixedSize(horizontal: false, vertical: true)
    }
}

/// Caja con una cifra y su explicación. Va dentro de `StatRow`.
struct StatBox: View {
    @Environment(\.brand) private var brand
    let value: String
    let label: String

    var body: some View {
        VStack(alignment: .leading) {
            Text(value).font(brand.font(.title, weight: .light))
            Text(label).font(brand.font(.caption)).foregroundStyle(brand.inkSecondary)
        }
        .padding(12)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(brand.surfaceMuted)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(value) \(label)")
        .accessibilityIdentifier("stat.box")
    }
}

struct DayKindLegend: View {
    @Environment(\.brand) private var brand
    var body: some View {
        HStack(spacing: 14) {
            legend(brand.coral, "Sesión")
            legend(brand.coralSoft.opacity(0.35), "Solo COOL")
            legend(brand.ink, "Hecha")
            legend(brand.inkSecondary.opacity(0.3), "Aplazada")
        }
        .font(brand.font(.caption))
    }
    private func legend(_ c: Color, _ t: String) -> some View {
        HStack(spacing: 4) { Rectangle().fill(c).frame(width: 10, height: 10); Text(t) }
    }
}

struct LegalNotice: View {
    @Environment(\.brand) private var brand
    var body: some View {
        if !brand.config.isOfficial {
            Text(UsageGuide.legalNotice)
                .font(brand.font(.caption2))
                .foregroundStyle(brand.inkSecondary)
                .multilineTextAlignment(.center)
                .padding(.vertical, 8)
        }
    }
}

extension SessionRecipe {
    var functionsSummary: String { blocks.map(\.function.displayName).joined(separator: " · ") }
}
