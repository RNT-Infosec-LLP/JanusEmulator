import SwiftUI

struct RootView: View {
    @Environment(PipelineEngine.self) private var engine
    @State private var selectedStep: String?
    @State private var didCheck = false

    var body: some View {
        VStack(spacing: Janus.Space.xl) {
            HeaderView()
            HStack(alignment: .top, spacing: Janus.Space.xl) {
                PipelineView(selectedStep: $selectedStep)
                    .frame(width: 400)
                VStack(spacing: Janus.Space.xl) {
                    EmulatorControlCard()
                    LogConsole(filter: selectedStep, clearFilter: { selectedStep = nil })
                }
            }
            .frame(maxHeight: .infinity)
            FooterView()
        }
        .padding(.horizontal, Janus.Space.xxl)
        .padding(.top, Janus.Space.xxl + 4)   // room for the traffic lights
        .padding(.bottom, Janus.Space.m)
        .background(Janus.Palette.bg)
        .fontDesign(.rounded)
        .task {
            guard !didCheck else { return }
            didCheck = true
            await engine.checkAll()
        }
    }
}
