import SwiftUI
import XCTest
@testable import OkTally

/// Cliques de verdade, numa janela igual à do app, fora da tela.
@MainActor
final class WindowTabsTests: XCTestCase {
    /// A tela de baixo já cobriu as abas uma vez: de Consumo não se saía mais.
    func testEveryTabCanBeReachedFromEveryOther() async throws {
        let model = try await DemoData.model(tokens: true), router = WindowRouter()
        let center = AccountsCenter(appModel: model, services: .forTest())
        let window = WindowController.frame(WindowView(appModel: model, router: router, center: center, fixedNow: DemoData.now))
        window.setFrame(CGRect(x: -20000, y: -20000, width: 1240, height: 840), display: true)
        window.orderFrontRegardless()
        defer { window.orderOut(nil) }
        for start in WindowTab.allCases {
            var reached: Set<WindowTab> = []
            for x in stride(from: 400.0, through: 840, by: 40) {
                router.tab = start
                settle()
                click(window, CGPoint(x: x, y: window.frame.height - 27))
                settle()
                reached.insert(router.tab)
            }
            XCTAssertEqual(reached, Set(WindowTab.allCases), "saindo de \(start.rawValue)")
        }
    }

    private func settle() { RunLoop.main.run(until: Date().addingTimeInterval(0.02)) }

    private func click(_ window: NSWindow, _ point: CGPoint) {
        for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
            guard let event = NSEvent.mouseEvent(with: type, location: point, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                                                 windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1) else { continue }
            window.sendEvent(event)
        }
    }
}
