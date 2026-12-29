import SwiftUI
import AppKit
import AirNetCore

final class AirNetAppDelegate: NSObject, NSApplicationDelegate {
    weak var store: AirNetStore?
    var openMainWindowHandler: (() -> Void)?
    private var windowCloseObserver: NSObjectProtocol?
    private var windowKeyObserver: NSObjectProtocol?

    func applicationDidFinishLaunching(_ notification: Notification) {
        if let icon = BrandIcon.appIconNSImage() {
            NSApplication.shared.applicationIconImage = icon
        }

        windowCloseObserver = NotificationCenter.default.addObserver(
            forName: NSWindow.willCloseNotification,
            object: nil,
            queue: .main
        ) { [weak self] notification in
            guard let closingWindow = notification.object as? NSWindow,
                  self?.isMainAppWindow(closingWindow) == true else {
                return
            }
            // Wait until the closing window finishes tearing down, then hide from Dock if none remain
            DispatchQueue.main.async {
                self?.syncDockVisibility(excluding: closingWindow)
            }
        }

        windowKeyObserver = NotificationCenter.default.addObserver(
            forName: NSWindow.didBecomeKeyNotification,
            object: nil,
            queue: .main
        ) { [weak self] notification in
            guard let window = notification.object as? NSWindow,
                  self?.isMainAppWindow(window) == true else {
                return
            }
            if NSApp.activationPolicy() != .regular {
                NSApp.setActivationPolicy(.regular)
            }
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        if let obs = windowCloseObserver {
            NotificationCenter.default.removeObserver(obs)
        }
        if let obs = windowKeyObserver {
            NotificationCenter.default.removeObserver(obs)
        }
        MainActor.assumeIsolated {
            store?.cleanupOnQuit()
        }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        // Keep running in the top-right macOS menu bar after all windows close
        false
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if !flag {
            presentMainWindow()
        }
        return true
    }

    func presentMainWindow() {
        NSApp.setActivationPolicy(.regular)
        if let existing = NSApp.windows.first(where: { isMainAppWindow($0) && $0.isVisible }) {
            existing.makeKeyAndOrderFront(nil)
        } else {
            openMainWindowHandler?()
        }
        DispatchQueue.main.async {
            NSApp.activate(ignoringOtherApps: true)
            if let existing = NSApp.windows.first(where: { self.isMainAppWindow($0) }) {
                existing.makeKeyAndOrderFront(nil)
            }
        }
    }

    private func isMainAppWindow(_ window: NSWindow) -> Bool {
        guard !(window is NSPanel) else { return false }
        let className = NSStringFromClass(type(of: window))
        if className.contains("StatusBar") || className.contains("MenuBarExtra") {
            return false
        }
        return window.canBecomeMain && window.styleMask.contains(.titled)
    }

    private func syncDockVisibility(excluding closingWindow: NSWindow? = nil) {
        let hasVisibleMainWindow = NSApp.windows.contains { window in
            guard window !== closingWindow else { return false }
            return isMainAppWindow(window) && window.isVisible
        }
        let targetPolicy: NSApplication.ActivationPolicy = hasVisibleMainWindow ? .regular : .accessory
        if NSApp.activationPolicy() != targetPolicy {
            NSApp.setActivationPolicy(targetPolicy)
        }
    }
}

@main
struct AirNetApp: App {
    @NSApplicationDelegateAdaptor(AirNetAppDelegate.self) private var appDelegate
    @State private var store = AirNetStore()
    @Environment(\.openWindow) private var openWindow

    var body: some Scene {
        Window("AirNet", id: "main") {
            MainWindowView(store: store)
                .frame(minWidth: 920, minHeight: 620)
                .task {
                    appDelegate.store = store
                    appDelegate.openMainWindowHandler = { [openWindow] in
                        openWindow(id: "main")
                    }
                    await store.bootstrapOnLaunch()
                }
        }
        .windowStyle(.titleBar)
        .defaultSize(width: 1080, height: 720)

        MenuBarExtra {
            MenuBarView(store: store) {
                appDelegate.openMainWindowHandler = { [openWindow] in
                    openWindow(id: "main")
                }
                appDelegate.presentMainWindow()
            }
        } label: {
            menuBarIconLabel
        }
        .menuBarExtraStyle(.window)
    }

    @ViewBuilder
    private var menuBarIconLabel: some View {
        if let icon = BrandIcon.menuBarNSImage(dimmed: !store.isCoreRunning) {
            Image(nsImage: icon)
        } else {
            Image(systemName: menuBarFallbackSymbol)
        }
    }

    private var menuBarFallbackSymbol: String {
        if !store.isCoreRunning {
            return "network.slash"
        }
        if store.settings.tunEnabled {
            return "shield.lefthalf.filled"
        }
        if store.settings.systemProxyEnabled {
            return "globe.americas.fill"
        }
        return "network"
    }
}
