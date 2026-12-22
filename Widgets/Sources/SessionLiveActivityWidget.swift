import SwiftUI
import WidgetKit
import ActivityKit
import Brand
import DeviceKnowledge
import SessionPlayer

/// Live Activity del temporizador: pantalla bloqueada, Dynamic Island y StandBy.
struct SessionLiveActivityWidget: Widget {
    /// La extensión no lee brand.json de la app: usa la paleta por defecto.
    private let brand = BrandTheme(config: .fallback)

    var body: some WidgetConfiguration {
        ActivityConfiguration(for: SessionActivityAttributes.self) { context in
            LockScreenView(context: context, brand: brand)
                .activityBackgroundTint(brand.surface)
                .activitySystemActionForegroundColor(brand.coral)
        } dynamicIsland: { context in
            let view = LiveView(state: context.state, isStale: context.isStale)
            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(view.functionName).font(.title3.weight(.light)).tracking(2)
                        if let level = view.levelText { Text(level).font(.caption2).foregroundStyle(.secondary) }
                    }
                    .padding(.leading, 4)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    CountdownText(view: view).font(.title2.weight(.light).monospacedDigit())
                        .foregroundStyle(brand.coral)
                        .padding(.trailing, 4)
                }
                DynamicIslandExpandedRegion(.center) {
                    Text(context.state.progressText).font(.caption).foregroundStyle(.secondary)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    VStack(spacing: 6) {
                        ProgressBar(view: view, tint: brand.coral)
                        Text(view.instruction).font(.caption).multilineTextAlignment(.center)
                            .lineLimit(2)
                    }
                }
            } compactLeading: {
                Text(view.functionName).font(.caption.weight(.semibold)).foregroundStyle(brand.coral)
            } compactTrailing: {
                CountdownText(view: view).font(.caption.monospacedDigit()).frame(maxWidth: 44)
            } minimal: {
                if view.isCounting {
                    ProgressView(timerInterval: view.interval, countsDown: true) { EmptyView() } currentValueLabel: { EmptyView() }
                        .progressViewStyle(.circular).tint(brand.coral)
                } else {
                    Image(systemName: view.symbol).foregroundStyle(brand.coral)
                }
            }
            .keylineTint(brand.coral)
        }
    }
}

/// Lo que se ve según el estado y si la cuenta atrás ya llegó a 0 sin que la app lo sepa.
struct LiveView {
    let state: LiveSessionState
    let isStale: Bool

    /// Con la app en segundo plano iOS no la despierta al acabar la función:
    /// cuando la fecha caduca, se deduce el paso siguiente.
    var effectiveStage: LiveSessionState.Stage {
        guard isStale else { return state.stage }
        switch state.stage {
        case .running: return state.index + 1 < state.total ? .awaitingButton : .finished
        case .awaitingButton: return .deviceOff
        default: return state.stage
        }
    }

    var isCounting: Bool { !isStale && (state.stage == .running || state.stage == .awaitingButton) }
    var interval: ClosedRange<Date> { state.countdownStart...max(state.countdownStart, state.countdownEnd) }

    var functionName: String { state.function.displayName }
    var levelText: String? { state.level.map { "Nivel \($0)" } }

    var instruction: String {
        if !isStale { return state.instruction }
        switch effectiveStage {
        case .awaitingButton where state.turnOffAtEnd:
            return "\(state.function.displayName) completada. Apaga el aparato y abre la app para seguir."
        case .awaitingButton: return "\(state.function.displayName) ha terminado. Pulsa el botón del aparato y abre la app."
        case .deviceOff: return "El aparato se ha apagado solo. Enciéndelo y abre la app para seguir."
        case .finished: return "Sesión terminada. Abre la app para registrar cómo ha ido."
        case .running, .paused: return state.instruction
        }
    }

    var caption: String {
        switch effectiveStage {
        case .running: "restante"
        case .awaitingButton: "para el apagado"
        case .deviceOff: "aparato apagado"
        case .paused: "en pausa"
        case .finished: "terminada"
        }
    }

    var symbol: String {
        switch effectiveStage {
        case .running: "waveform"
        case .awaitingButton: "hand.tap"
        case .deviceOff: "power"
        case .paused: "pause.fill"
        case .finished: "checkmark"
        }
    }
}

private struct CountdownText: View {
    let view: LiveView
    var body: some View {
        if view.isCounting {
            Text(timerInterval: view.interval, countsDown: true)
                .multilineTextAlignment(.trailing)
        } else {
            Image(systemName: view.symbol)
        }
    }
}

private struct ProgressBar: View {
    let view: LiveView
    let tint: Color
    var body: some View {
        if view.isCounting {
            ProgressView(timerInterval: view.interval, countsDown: view.state.stage == .awaitingButton) {
                EmptyView()
            } currentValueLabel: {
                EmptyView()
            }
            .tint(tint)
        }
    }
}

private struct LockScreenView: View {
    let context: ActivityViewContext<SessionActivityAttributes>
    let brand: BrandTheme

    var body: some View {
        let view = LiveView(state: context.state, isStale: context.isStale)
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("\(context.attributes.sessionName.uppercased()) · \(context.state.progressText)")
                        .font(.caption2).tracking(1.5).foregroundStyle(brand.inkSecondary)
                    HStack(spacing: 8) {
                        Text(view.functionName).font(.system(size: 30, weight: .light)).tracking(3)
                            .foregroundStyle(brand.ink)
                        if let level = view.levelText {
                            Text(level).font(.caption.weight(.medium))
                                .padding(.horizontal, 8).padding(.vertical, 2)
                                .background(brand.coralSoft, in: Capsule())
                                .foregroundStyle(brand.coralDeep)
                        }
                    }
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 0) {
                    CountdownText(view: view)
                        .font(.system(size: 34, weight: .light).monospacedDigit())
                        .foregroundStyle(brand.coral)
                    Text(view.caption).font(.caption2).foregroundStyle(brand.inkSecondary)
                }
            }
            ProgressBar(view: view, tint: brand.coral)
            Text(view.instruction).font(.footnote).foregroundStyle(brand.ink).lineLimit(2)
        }
        .padding(16)
    }
}
