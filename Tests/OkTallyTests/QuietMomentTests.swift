// Tests/OkTallyTests/QuietMomentTests.swift
import AppKit
import XCTest
@testable import OkTally

/// O que conta como "alguém está usando o OkTally". Com janelas de verdade: a regra é
/// sobre como o AppKit descreve cada uma, e um nível trocado em qualquer painel faria o
/// app reiniciar na cara de alguém ou nunca se atualizar.
@MainActor
final class QuietMomentTests: XCTestCase {
    private var windows: [NSWindow] = []

    override func tearDown() async throws {
        windows.forEach { $0.close() }
        windows = []
    }

    private func open(level: NSWindow.Level = .normal, alpha: CGFloat = 1) -> NSWindow {
        let window = NSWindow(contentRect: NSRect(x: -4000, y: -4000, width: 20, height: 20),
                              styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.level = level
        window.alphaValue = alpha
        window.orderFrontRegardless()
        windows.append(window)
        return window
    }

    func test_nothingOpen_isQuiet() {
        XCTAssertTrue(QuietMoment.isQuiet(windows: []))
    }

    func test_openWindow_isNotQuiet_untilItCloses() {
        let main = open()
        XCTAssertFalse(QuietMoment.isQuiet(windows: windows))
        main.orderOut(nil)
        XCTAssertTrue(QuietMoment.isQuiet(windows: windows), "o SwiftUI guarda a janela fechada em NSApp.windows")
    }

    func test_menuBarPopover_isNotQuiet() {
        // Nível medido no MenuBarExtra(.window) aberto, macOS 27.3.
        _ = open(level: NSWindow.Level(rawValue: 101))
        XCTAssertFalse(QuietMoment.isQuiet(windows: windows))
    }

    func test_statusItemAndInvisibleHelperWindow_doNotCount() {
        _ = open(level: .statusBar)
        _ = open(alpha: 0) // a janela do MiMo, invisível, onde o WebKit renova a sessão
        XCTAssertTrue(QuietMoment.isQuiet(windows: windows))
    }

    func test_islandAlwaysOnScreen_isQuiet_butItsPopoverIsNot() throws {
        let screen = try XCTUnwrap(NSScreen.main)
        let model = Self.emptyModel()
        let island = NotchIslandPanel(appModel: model, preferences: model.preferencesForTesting, onOpen: { _, _ in }, onAdjust: {}, onExpand: {}, onMove: {})
        let popover = NotchPopoverPanel(appModel: model, actions: AppActions())
        let before = Set(NSApplication.shared.windows)
        func ours() -> [NSWindow] { NSApplication.shared.windows.filter { !before.contains($0) } }

        island.show(on: screen)
        defer { island.close(); popover.close() }
        XCTAssertFalse(ours().filter(\.isVisible).isEmpty, "a ilha precisa estar na tela para o teste valer")
        XCTAssertTrue(QuietMoment.isQuiet(windows: ours()))

        popover.open(on: screen)
        XCTAssertFalse(QuietMoment.isQuiet(windows: ours()))
        popover.close()
        XCTAssertTrue(QuietMoment.isQuiet(windows: ours()))
    }

    private static func emptyModel() -> AppModel {
        let registry = PluginRegistry()
        let storage = FakeStorage()
        let scheduler = Scheduler(registry: registry, storage: storage, alertEngine: AlertEngine(),
                                  alertDispatcher: AlertDispatcher(sender: FakeNotificationSender()))
        return AppModel(registry: registry, scheduler: scheduler, storage: storage,
                        defaults: .forTest(),
                        preferences: PreferencesStore(store: FakeKeyValueStore(), secretStore: FakeSecretStore()))
    }
}
