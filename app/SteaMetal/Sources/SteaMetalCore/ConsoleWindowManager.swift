import AppKit
import SwiftUI

// MARK: - True Full-Screen Uninterrupted Console Mode Window Manager

/// Transitions the hosting macOS `NSWindow` cleanly into true full-screen presentation when
/// entering Console Mode, and restores normal Desktop window mode on exit. Automatically
/// no-ops under headless snapshots (`.prohibited`) and XCTest runs so tests never disrupt the host.
@MainActor
public final class ConsoleWindowManager {
    public static let shared = ConsoleWindowManager()

    public private(set) var isFullScreenPresentationActive: Bool = false
    private weak var hostedWindow: NSWindow?
    private var didEnterFullScreenForConsole: Bool = false

    private init() {}

    public var isInteractiveDesktopProcess: Bool {
        if NSClassFromString("XCTestCase") != nil {
            return false
        }
        let env = ProcessInfo.processInfo.environment
        if env["XCTestConfigurationFilePath"] != nil || env["XCTestBundlePath"] != nil {
            return false
        }
        guard let app: NSApplication = NSApp else {
            return false
        }
        return app.activationPolicy() == .regular
    }

    public func registerHostWindow(_ window: NSWindow?) {
        guard let window else { return }
        hostedWindow = window
        if !window.collectionBehavior.contains(.fullScreenPrimary) {
            window.collectionBehavior.insert(.fullScreenPrimary)
        }
    }

    public func syncConsoleModeFullScreen(isActive: Bool) {
        isFullScreenPresentationActive = isActive
        guard isInteractiveDesktopProcess else { return }

        guard let window = resolvePrimaryWindow() else { return }
        if !window.collectionBehavior.contains(.fullScreenPrimary) {
            window.collectionBehavior.insert(.fullScreenPrimary)
        }

        let currentlyFullScreen = window.styleMask.contains(.fullScreen)
        if isActive {
            NSApp.presentationOptions = [.autoHideMenuBar, .autoHideDock]
            NSCursor.setHiddenUntilMouseMoves(true)
            if !currentlyFullScreen {
                didEnterFullScreenForConsole = true
                window.toggleFullScreen(nil)
            }
        } else {
            NSApp.presentationOptions = []
            NSCursor.setHiddenUntilMouseMoves(false)
            if currentlyFullScreen && didEnterFullScreenForConsole {
                didEnterFullScreenForConsole = false
                window.toggleFullScreen(nil)
            }
        }
    }

    public func setCursorHiddenUntilMouseMoves(_ hidden: Bool) {
        guard isInteractiveDesktopProcess else { return }
        NSCursor.setHiddenUntilMouseMoves(hidden)
    }

    private func resolvePrimaryWindow() -> NSWindow? {
        if let hostedWindow {
            return hostedWindow
        }
        return NSApp.keyWindow ?? NSApp.mainWindow ?? NSApp.windows.first(where: { $0.isVisible })
    }
}

/// Zero-overhead AppKit bridge capturing the hosting `NSWindow` for seamless Console Mode full-screen transitions.
public struct ConsoleWindowBridgeView: NSViewRepresentable {
    public let isConsoleModeActive: Bool

    public init(isConsoleModeActive: Bool) {
        self.isConsoleModeActive = isConsoleModeActive
    }

    public func makeNSView(context: Context) -> NSView {
        let view = NSView(frame: .zero)
        DispatchQueue.main.async {
            ConsoleWindowManager.shared.registerHostWindow(view.window)
            ConsoleWindowManager.shared.syncConsoleModeFullScreen(isActive: isConsoleModeActive)
        }
        return view
    }

    public func updateNSView(_ nsView: NSView, context: Context) {
        DispatchQueue.main.async {
            ConsoleWindowManager.shared.registerHostWindow(nsView.window)
            ConsoleWindowManager.shared.syncConsoleModeFullScreen(isActive: isConsoleModeActive)
        }
    }
}
