import Foundation
import CoreGraphics
import AppKit

/// Вставка текста через `CGEvent` — без буфера обмена, без потери выделения.
///
/// Порт `platform/macos/inject.rs`: чанки по 16 UTF-16 юнитов, маркер в
/// `eventSourceUserData`, бэкспейсы с паузой, код клавиш как в оригинале.
public enum TextInjector {
    static let backspaceKey: CGKeyCode = 51
    static let returnKey: CGKeyCode = 36
    static let tabKey: CGKeyCode = 48
    static let chunkSize = 16

    /// Источник синтетических событий — реальный HID-поток, а не `nil`.
    ///
    /// С `keyboardEventSource: nil` событие уходит без источника, и macOS
    /// не прикладывает к нему состояние модификаторов. Нативные поля это
    /// прощают (флаги в событии всё равно есть), а SDL — нет: scrcpy читает
    /// модификаторы из собственного состояния клавиатуры, которого при
    /// событии без источника не обновляется. В итоге Cmd+V до зеркала
    /// доходит как «просто V» и вставка не срабатывает.
    ///
    /// Источник создаётся на каждый вызов: `CGEventSource` не `Sendable`,
    /// а держать его статиком в Swift 6 нельзя.
    static func makeSource() -> CGEventSource? {
        CGEventSource(stateID: .hidSystemState)
    }

    /// Ставит событие в поток ввода с меткой.
    static func post(_ event: CGEvent?) {
        guard let event else { return }
        event.setIntegerValueField(.eventSourceUserData, value: buttonSMagicMarker)
        event.post(tap: .cghidEventTap)
    }

    static func sendKey(_ code: CGKeyCode, flags: CGEventFlags = []) {
        let source = makeSource()
        if let down = CGEvent(keyboardEventSource: source, virtualKey: code, keyDown: true) {
            down.flags = flags
            post(down)
        }
        if let up = CGEvent(keyboardEventSource: source, virtualKey: code, keyDown: false) {
            up.flags = flags
            post(up)
        }
    }

    static func sendChunk(_ units: [UniChar]) {
        guard !units.isEmpty else { return }
        if let down = CGEvent(keyboardEventSource: nil, virtualKey: 0, keyDown: true) {
            down.keyboardSetUnicodeString(stringLength: units.count, unicodeString: units)
            post(down)
        }
        if let up = CGEvent(keyboardEventSource: nil, virtualKey: 0, keyDown: false) {
            post(up)
        }
    }

    /// Вставляет текст. Возвращает `false`, если система не дала доступ.
    @discardableResult
    public static func type(_ text: String) -> Bool {
        guard Accessibility.isTrusted() else { return false }
        guard !SecureInput.isActive else { return false }

        let units = Array(text.utf16)
        var index = 0
        while index < units.count {
            let end = min(index + chunkSize, units.count)
            sendChunk(Array(units[index..<end]))
            index = end
            Thread.sleep(forTimeInterval: 0.003)
        }
        return true
    }

    /// Удаляет `count` символов.
    @discardableResult
    public static func delete(count: Int) -> Bool {
        guard Accessibility.isTrusted() else { return false }
        guard !SecureInput.isActive else { return false }
        guard count > 0 else { return true }

        for _ in 0..<count {
            sendKey(backspaceKey)
            Thread.sleep(forTimeInterval: 0.002)
        }
        return true
    }

    /// Заменяет набранное: удаляет символы и печатает новое.
    @discardableResult
    public static func replace(deleteCount: Int, with text: String) -> Bool {
        guard !SecureInput.isActive else { return false }
        guard delete(count: deleteCount) else { return false }
        if !text.isEmpty {
            Thread.sleep(forTimeInterval: 0.008)
            guard type(text) else { return false }
        }
        return true
    }

    /// Копирует выделение (Cmd+C).
    @discardableResult
    public static func copySelection() -> Bool {
        guard Accessibility.isTrusted() else { return false }
        sendKey(8, flags: .maskCommand)
        return true
    }

    /// Вставляет из буфера обмена (Cmd+V).
    ///
    /// Модификатор нажимается отдельным событием, а не только флагом на `V`.
    /// Это важно для SDL-приложений (scrcpy): они узнают о зажатом Cmd по
    /// событию самой клавиши, а `flags` в событии `V` для них лишь украшение.
    /// Без отдельного нажатия Cmd зеркало получает «просто V» и вставка
    /// молча не срабатывает, хотя в нативных полях всё работает: им хватает
    /// флага на самом событии.
    @discardableResult
    public static func paste() -> Bool {
        guard Accessibility.isTrusted() else { return false }

        let source = makeSource()
        // Cmd вниз — теперь SDL знает, что модификатор зажат.
        if let cmdDown = CGEvent(keyboardEventSource: source, virtualKey: 55, keyDown: true) {
            cmdDown.flags = .maskCommand
            post(cmdDown)
        }
        Thread.sleep(forTimeInterval: 0.01)
        // V вниз/вверх с флагом Cmd.
        if let vDown = CGEvent(keyboardEventSource: source, virtualKey: 9, keyDown: true) {
            vDown.flags = .maskCommand
            post(vDown)
        }
        if let vUp = CGEvent(keyboardEventSource: source, virtualKey: 9, keyDown: false) {
            vUp.flags = .maskCommand
            post(vUp)
        }
        Thread.sleep(forTimeInterval: 0.01)
        // Cmd вверх — иначе модификатор останется зажатым для следующего ввода.
        if let cmdUp = CGEvent(keyboardEventSource: source, virtualKey: 55, keyDown: false) {
            cmdUp.flags = []
            post(cmdUp)
        }
        return true
    }
}

/// Чтение текста вокруг курсора через AXUIElement.
public enum AXContext {
    public struct Snapshot: Sendable {
        public let before: String
        public let selected: String
        public let after: String
    }

    /// Выделение целиком, если оно есть. Для хоткея «сменить раскладку».
    public static func selection() -> String? {
        guard let element = AXFocusedElement() else { return nil }
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, kAXSelectedTextAttribute as CFString, &value) == .success,
              let text = value as? String, !text.isEmpty else { return nil }
        return text
    }
}
