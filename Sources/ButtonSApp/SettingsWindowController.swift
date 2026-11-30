import AppKit
import SwiftUI

/// Окно настроек — единственный интерфейс приложения.
///
/// Значка в строке меню больше нет: Button-S ведёт себя как обычное
/// приложение и живёт в Dock. Окно создаётся один раз и переиспользуется,
/// чтобы повторное открытие не плодило копии.
@MainActor
final class SettingsWindowController {
    private let controller: AppController
    private var window: NSWindow?

    init(controller: AppController) {
        self.controller = controller
    }

    /// Показывает окно настроек, создавая его при первом обращении.
    func show() {
        if window == nil { build() }
        window?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    private func build() {
        let hosting = NSHostingController(rootView: SettingsView(controller: controller))
        let window = NSWindow(contentViewController: hosting)
        window.title = "Button-S — настройки"
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        window.styleMask = [.titled, .closable, .miniaturizable, .fullSizeContentView]
        window.isMovableByWindowBackground = true
        window.isReleasedWhenClosed = false
        window.center()
        self.window = window
    }
}
