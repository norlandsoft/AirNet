import SwiftUI
import AppKit
import AirNetCore

final class AirNetAppDelegate: NSObject, NSApplicationDelegate {
    weak var store: AirNetStore?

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
            Label {
                Text("AirNet")
            } icon: {
                Image(systemName: menuBarSymbolName)
            }
        }
        .menuBarExtraStyle(.window)
    }

    private var menuBarSymbolName: String {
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
