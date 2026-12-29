import SwiftUI
import AppKit
import SteaMetalCore

@main
struct SteaMetalDesktopApp: App {
    @State private var model = AppFlowModel.makeLiveProductionModel(initialBeat: .splash)

    var body: some Scene {
        WindowGroup("SteaMetal") {
            RootFlowView(model: model)
                .frame(minWidth: 880, idealWidth: 1200, minHeight: 620, idealHeight: 780)
                .onAppear {
                    NSApp.activate()
                    DispatchQueue.main.async {
                        NSApp.windows.first(where: { $0.isVisible })?.makeKeyAndOrderFront(nil)
                    }
                    model.startBackgroundServices()
                }
        }
        .windowStyle(.hiddenTitleBar)
        .defaultSize(width: 1200, height: 780)
        .commands {
            CommandMenu("SteaMetal") {
                Button("Toggle Console Mode") {
                    model.toggleConsoleMode()
                }
                .keyboardShortcut("c", modifiers: [.command, .shift])

                Button("Sync Steam Library") {
                    model.triggerLibrarySync(durationMs: 0, showToast: true)
                }
                .keyboardShortcut("s", modifiers: [.command, .shift])

                Button("Check for Updates...") {
                    model.triggerConsoleUpdateRow()
                }
                .keyboardShortcut("u", modifiers: [.command, .shift])

                Divider()

                Button("Toggle Dark / Light") {
                    model.toggleAppearance()
                }
                .keyboardShortcut("l", modifiers: [.command, .shift])

                Button("Open Home Carousel") {
                    model.openHome()
                }
                .keyboardShortcut("h", modifiers: [.command, .shift])
            }
        }
    }
}
