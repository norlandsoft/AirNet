import SwiftUI
import AppKit
import AirNetCore

final class AirNetAppDelegate: NSObject, NSApplicationDelegate {
    weak var store: AirNetStore?

    func applicationDidFinishLaunching(_ notification: Notification) {
        if let icon = BrandIcon.appIconNSImage() {
            NSApplication.shared.applicationIconImage = icon
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        MainActor.assumeIsolated {
            store?.cleanupOnQuit()
        }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        // Keep running in the menu bar when main window is closed
        false
    }
}

@main
struct AirNetApp: App {
    @NSApplicationDelegateAdaptor(AirNetAppDelegate.self) private var appDelegate
    @State private var store = AirNetStore()

    var body: some Scene {
        WindowGroup("AirNet", id: "main") {
            MainWindowView(store: store)
                .frame(minWidth: 920, minHeight: 620)
                .task {
                    appDelegate.store = store
                    await store.bootstrapOnLaunch()
                }
        }
        .windowStyle(.titleBar)
        .defaultSize(width: 1080, height: 720)

        MenuBarExtra {
            MenuBarView(store: store)
        } label: {
            menuBarIconLabel
        }
        .menuBarExtraStyle(.window)
    }

    @ViewBuilder
    private var menuBarIconLabel: some View {
        if store.isCoreRunning, let icon = BrandIcon.menuBarNSImage() {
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
