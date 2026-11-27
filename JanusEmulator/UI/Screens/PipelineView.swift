import SwiftUI

struct PipelineView: View {
    @Environment(PipelineEngine.self) private var engine
    @Environment(\.isSnapshot) private var isSnapshot
    @Binding var selectedStep: String?

    var body: some View {
        VStack(spacing: Janus.Space.l) {
            variantSwitch
                .padding(.horizontal, Janus.Space.xl)
                .padding(.top, Janus.Space.xl)

            let list = VStack(alignment: .leading, spacing: Janus.Space.m) {
                section(.prerequisites)
                section(.emulator).padding(.top, Janus.Space.s)
            }
            .padding(.horizontal, Janus.Space.xl)
            .padding(.vertical, Janus.Space.s)

            if isSnapshot {
                // ImageRenderer can't draw ScrollView content.
                list.frame(minHeight: 0, maxHeight: .infinity, alignment: .top).clipped()
            } else {
                ScrollView { list }.scrollIndicators(.never)
            }

            primaryButton
                .padding(.horizontal, Janus.Space.xl)
                .padding(.bottom, Janus.Space.xl)
        }
        .frame(maxHeight: .infinity)
        .clay(.raised, radius: Janus.Radius.card)
    }

    /// Rooted (Magisk) or stock emulator. Each is its own AVD; switching re-checks the steps.
    private var variantSwitch: some View {
        ClaySegmented(
            options: EmulatorVariant.allCases,
            selection: Binding(get: { engine.variant },
                               set: { v in Task { await engine.setVariant(v) } }),
            label: \.label,
            symbol: \.symbol
        )
        .disabled(engine.isRunning)
        .help("Rooted: Magisk, modules and root shell. Stock: plain Android, no root.")
    }

    private func section(_ group: StepGroup) -> some View {
        VStack(alignment: .leading, spacing: Janus.Space.m) {
            SectionLabel(group.rawValue)
            ForEach(engine.steps(in: group), id: \.id) { step in
                StepRow(step: step, status: engine.status(of: step), selected: selectedStep == step.id)
                    .onTapGesture {
                        withAnimation(.spring(response: 0.35, dampingFraction: 0.7)) {
                            selectedStep = selectedStep == step.id ? nil : step.id
                        }
                    }
            }
        }
    }

    @ViewBuilder private var primaryButton: some View {
        if engine.isRunning {
            Button("Cancel") { engine.cancel() }
                .buttonStyle(.claySecondary)
        } else if !engine.isReady {
            Button(engine.hasFailure ? "Retry" : "Set Up") { engine.setUp() }
                .buttonStyle(.clayPrimary)
                .keyboardShortcut(.defaultAction)
        }
    }
}

struct StepRow: View {
    let step: any PipelineStep
    let status: StepStatus
    let selected: Bool

    var body: some View {
        HStack(spacing: Janus.Space.m) {
            ClayIconWell(size: 36) {
                ZStack {
                    if let fill = wellFill { Circle().fill(fill).padding(4) }
                    statusGlyph
                }
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(step.title)
                    .font(Janus.Font.headline)
                    .foregroundStyle(Janus.Palette.textPrimary)
                Text(detail)
                    .font(Janus.Font.body)
                    .foregroundStyle(Janus.Palette.textSecondary)
                    .lineLimit(1)
                    .truncationMode(.tail)
            }
            Spacer(minLength: 0)
            Image(systemName: step.symbol)
                .font(.system(size: 13))
                .foregroundStyle(Janus.Palette.textTertiary)
        }
        .padding(.horizontal, Janus.Space.m)
        .frame(height: 56)
        .clay(selected ? .sunken : .raisedSmall, radius: Janus.Radius.pill,
              fill: selected ? Janus.Palette.surfaceSunken : Janus.Palette.surface)
        .overlay {
            if selected {
                RoundedRectangle(cornerRadius: Janus.Radius.pill, style: .continuous)
                    .inset(by: 1)
                    .stroke(Janus.Palette.cyan, lineWidth: 2)
            }
        }
        .contentShape(Rectangle())
        .animation(.spring(response: 0.35, dampingFraction: 0.7), value: status)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(step.title), \(accessibilityStatus)")
        .accessibilityAddTraits(.isButton)
    }

    private var detail: String {
        switch status {
        case .satisfied(let d?): d
        case .missing(let r), .needsUser(let r), .failed(let r), .blocked(let r): r
        default: step.subtitle
        }
    }

    private var wellFill: Color? {
        switch status {
        case .satisfied: Janus.Palette.mint
        case .running(let p): p == nil ? Janus.Palette.lavender : Janus.Palette.cyan
        case .needsUser: Janus.Palette.peach
        case .failed, .blocked: Janus.Palette.coral
        default: nil
        }
    }

    @ViewBuilder private var statusGlyph: some View {
        switch status {
        case .satisfied:
            Image(systemName: "checkmark").font(.system(size: 12, weight: .bold)).foregroundStyle(Janus.Palette.ink)
        case .running(let p):
            ClayProgressRing(progress: p, size: 20)
        case .checking:
            ProgressView().controlSize(.small)
        case .needsUser:
            Image(systemName: "hand.tap").font(.system(size: 12, weight: .bold)).foregroundStyle(Janus.Palette.ink)
        case .failed, .blocked:
            Image(systemName: "xmark").font(.system(size: 12, weight: .bold)).foregroundStyle(Janus.Palette.ink)
        case .missing, .unknown:
            Image(systemName: "circle.dotted").font(.system(size: 14)).foregroundStyle(Janus.Palette.textTertiary)
        }
    }

    private var accessibilityStatus: String {
        switch status {
        case .satisfied: "done"
        case .running(let p?): "in progress, \(Int(p * 100)) percent"
        case .running: "in progress"
        case .checking: "checking"
        case .needsUser(let r): "needs you: \(r)"
        case .failed(let r): "failed: \(r)"
        case .blocked(let r): "blocked: \(r)"
        case .missing: "not done yet"
        case .unknown: "not checked"
        }
    }
}
