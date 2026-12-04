import AppKit
import Darwin
import SwiftUI

@main
struct AGYSwitchApp: App {
    @State private var store: AppStore

    init() {
        if CommandLine.arguments.contains("--status") {
            print(StatusReporter.runBlocking())
            exit(EXIT_SUCCESS)
        }
        _store = State(initialValue: AppStore())
        NSApplication.shared.setActivationPolicy(.accessory)
    }

    var body: some Scene {
        MenuBarExtra {
            MenuView()
                .environment(store)
        } label: {
            Image(systemName: store.isBusy ? "arrow.triangle.2.circlepath" : "arrow.left.arrow.right")
                .accessibilityLabel("AGY Switch")
        }
        .menuBarExtraStyle(.window)
    }
}
