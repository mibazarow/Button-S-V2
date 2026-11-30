import AppKit
import SwiftUI
import ButtonSCore
import ButtonSMac

/// Точка входа: обычное приложение в Dock, без значка в строке меню.
///
/// `NSApplication` запускается напрямую, чтобы не создавать лишних сцен.
/// Меню приложения строим руками: без него не работают ⌘Q, ⌘C/⌘V в полях
/// настроек и стандартные пункты «О программе» / «Скрыть».
@main
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var controller: AppController?
    private var settings: SettingsWindowController?
    private var pauseItem: NSMenuItem?

    static func main() {
        let app = NSApplication.shared
        let delegate = AppDelegate()
        app.delegate = delegate
        // Обычная иконка в Dock; строка меню приложению больше не нужна.
        app.setActivationPolicy(.regular)
        app.run()
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        let controller = AppController()
        self.controller = controller
        let settings = SettingsWindowController(controller: controller)
        self.settings = settings

        NSApp.mainMenu = makeMainMenu()
        controller.start()
        settings.show()

        if !Accessibility.isTrusted() {
            controller.requestPermissions()
        } else {
            // Микрофон — отдельное разрешение, его мог никто не спрашивать.
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) {
                controller.requestMicrophoneIfNeeded()
            }
        }
    }

    /// Клик по иконке в Dock снова показывает настройки.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        settings?.show()
        return true
    }

    func applicationWillTerminate(_ notification: Notification) {
        controller?.stop()
    }

    // MARK: - Меню

    private func makeMainMenu() -> NSMenu {
        let mainMenu = NSMenu()

        let appItem = NSMenuItem()
        mainMenu.addItem(appItem)
        appItem.submenu = makeAppMenu()

        let editItem = NSMenuItem()
        mainMenu.addItem(editItem)
        editItem.submenu = makeEditMenu()

        let windowItem = NSMenuItem()
        mainMenu.addItem(windowItem)
        windowItem.submenu = makeWindowMenu()

        return mainMenu
    }

    private func makeAppMenu() -> NSMenu {
        let menu = NSMenu(title: "Button-S")

        menu.addItem(withTitle: "О программе Button-S",
                     action: #selector(NSApplication.orderFrontStandardAboutPanel(_:)),
                     keyEquivalent: "")
        menu.addItem(.separator())

        let settingsItem = NSMenuItem(title: "Настройки…",
                                      action: #selector(openSettings),
                                      keyEquivalent: ",")
        settingsItem.target = self
        menu.addItem(settingsItem)
        menu.addItem(.separator())

        let pause = NSMenuItem(title: "Пауза",
                               action: #selector(togglePause),
                               keyEquivalent: "p")
        pause.target = self
        menu.addItem(pause)
        pauseItem = pause

        let convert = NSMenuItem(title: "Сменить раскладку выделенного",
                                 action: #selector(convertSelection),
                                 keyEquivalent: "l")
        convert.target = self
        menu.addItem(convert)
        menu.addItem(.separator())

        menu.addItem(withTitle: "Скрыть Button-S",
                     action: #selector(NSApplication.hide(_:)),
                     keyEquivalent: "h")
        let hideOthers = NSMenuItem(title: "Скрыть остальные",
                                    action: #selector(NSApplication.hideOtherApplications(_:)),
                                    keyEquivalent: "h")
        hideOthers.keyEquivalentModifierMask = [.command, .option]
        menu.addItem(hideOthers)
        menu.addItem(withTitle: "Показать все",
                     action: #selector(NSApplication.unhideAllApplications(_:)),
                     keyEquivalent: "")
        menu.addItem(.separator())
        menu.addItem(withTitle: "Выйти из Button-S",
                     action: #selector(NSApplication.terminate(_:)),
                     keyEquivalent: "q")

        return menu
    }

    private func makeEditMenu() -> NSMenu {
        let menu = NSMenu(title: "Правка")
        menu.addItem(withTitle: "Отменить", action: Selector(("undo:")), keyEquivalent: "z")
        let redo = NSMenuItem(title: "Повторить", action: Selector(("redo:")), keyEquivalent: "z")
        redo.keyEquivalentModifierMask = [.command, .shift]
        menu.addItem(redo)
        menu.addItem(.separator())
        menu.addItem(withTitle: "Вырезать", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        menu.addItem(withTitle: "Копировать", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        menu.addItem(withTitle: "Вставить", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        menu.addItem(withTitle: "Выбрать все", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        return menu
    }

    private func makeWindowMenu() -> NSMenu {
        let menu = NSMenu(title: "Окно")
        menu.addItem(withTitle: "Свернуть",
                     action: #selector(NSWindow.performMiniaturize(_:)),
                     keyEquivalent: "m")
        menu.addItem(withTitle: "Закрыть",
                     action: #selector(NSWindow.performClose(_:)),
                     keyEquivalent: "w")
        return menu
    }

    // MARK: - Действия

    @objc private func openSettings() {
        settings?.show()
    }

    @objc private func togglePause() {
        guard let controller else { return }
        controller.isPaused.toggle()
        pauseItem?.title = controller.isPaused ? "Продолжить" : "Пауза"
    }

    @objc private func convertSelection() {
        controller?.convertSelection()
    }
}
