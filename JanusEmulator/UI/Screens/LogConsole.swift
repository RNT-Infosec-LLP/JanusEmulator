import SwiftUI
import AppKit

struct LogConsole: View {
    @Environment(PipelineEngine.self) private var engine
    @Environment(\.isSnapshot) private var isSnapshot
    let filter: String?
    let clearFilter: () -> Void

    private var lines: [LogLine] {
        guard let filter else { return engine.log }
        return engine.log.filter { $0.stepID == filter }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Janus.Space.m) {
            HStack {
                SectionLabel(filterTitle)
                if filter != nil {
                    Button("Show all", action: clearFilter)
                        .buttonStyle(.plain)
                        .font(Janus.Font.caption)
                        .foregroundStyle(Janus.Palette.textSecondary)
                }
                Spacer()
                Button {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(lines.map(\.text).joined(separator: "\n"), forType: .string)
                } label: {
                    Image(systemName: "doc.on.doc")
                }
                .buttonStyle(.plain)
                .foregroundStyle(Janus.Palette.textSecondary)
                .help("Copy log")
            }

            if isSnapshot {
                logLines.frame(minHeight: 0, maxHeight: .infinity, alignment: .top).clipped()
                    .clay(.sunken, radius: Janus.Radius.pill, fill: Janus.Palette.surfaceSunken)
            } else {
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 3) {
                        if lines.isEmpty {
                            Text("Nothing here yet.")
                                .foregroundStyle(Janus.Palette.textTertiary)
                        }
                        ForEach(lines) { line in
                            row(line).id(line.id)
                        }
                    }
                    .font(Janus.Font.mono)
                    .lineSpacing(2)
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(Janus.Space.l)
                }
                .scrollIndicators(.automatic)
                .onChange(of: lines.last?.id) { _, id in
                    if let id { proxy.scrollTo(id, anchor: .bottom) }
                }
            }
            .frame(maxHeight: .infinity)
            .clay(.sunken, radius: Janus.Radius.pill, fill: Janus.Palette.surfaceSunken)
            }
        }
        .padding(Janus.Space.xl)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .clay(.raised, radius: Janus.Radius.card)
    }

    private var logLines: some View {
        VStack(alignment: .leading, spacing: 3) {
            ForEach(lines) { row($0) }
        }
        .font(Janus.Font.mono)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(Janus.Space.l)
    }

    private var filterTitle: String {
        guard let filter, let step = engine.steps.first(where: { $0.id == filter }) else { return "Log" }
        return "Log · \(step.title)"
    }

    @ViewBuilder private func row(_ line: LogLine) -> some View {
        switch line.kind {
        case .command:
            Text("$ " + line.text).foregroundStyle(Janus.Palette.textSecondary)
        case .error:
            HStack(alignment: .top, spacing: 8) {
                RoundedRectangle(cornerRadius: 1.5).fill(Janus.Palette.coral).frame(width: 3)
                Text(line.text).foregroundStyle(Janus.Palette.logText)
            }
        case .info:
            Text(line.text).foregroundStyle(Janus.Palette.textSecondary)
        case .output:
            Text(line.text).foregroundStyle(Janus.Palette.logText)
        }
    }
}
