import SwiftUI
import XCTest
@testable import OkTally

/// O tamanho em que a pessoa lê o app: um para a tela do Mac, outro para os monitores.
@MainActor
final class TextSizeTests: XCTestCase {
    private func zoom(_ size: TextSize) -> Zoom { Zoom(factor: size.factor) }

    func test_twoSmaller_theUsual_andOneBigger() {
        let factors = TextSize.allCases.map(\.factor)
        XCTAssertEqual(factors, factors.sorted(), "do menor para o maior, na ordem em que aparecem")
        XCTAssertEqual(factors.filter { $0 < 1 }.count, 2)
        XCTAssertEqual(factors.filter { $0 > 1 }.count, 1)
        XCTAssertEqual(TextSize.normal.factor, 1)
    }

    /// O tamanho de sempre é o desenho aprovado, e nem as medidas quebradas podem mudar.
    func test_theUsualSize_changesNothing() {
        for points in [0.5, 1, 7.5, 12.5, 492, -7] as [CGFloat] { XCTAssertEqual(Zoom()(points), points) }
        XCTAssertEqual(OkFont.width(of: "Codex Pessoal", 12.5, Zoom()), OkFont.width(of: "Codex Pessoal", 12.5))
    }

    /// Num monitor comum, uma borda em meio ponto sai borrada.
    func test_otherSizes_stayOnWholePoints() {
        for size in TextSize.allCases where size != .normal {
            for points in [7, 12.5, 30, 76, 684, -8] as [CGFloat] {
                let scaled = zoom(size)(points)
                XCTAssertEqual(scaled, scaled.rounded())
                XCTAssertEqual(scaled, points * size.factor, accuracy: 0.5)
            }
        }
    }

    func test_lettersFollowTheSize() {
        let text = "Claude e Devin acabam antes de renovar."
        let widths = TextSize.allCases.map { OkFont.width(of: text, 13, zoom($0)) }
        XCTAssertEqual(widths, widths.sorted())
        XCTAssertEqual(Set(widths).count, 4)
    }

    // MARK: - Uma escolha por tipo de tela

    func test_theMacAndTheMonitors_eachKeepTheirOwn_evenAfterARelaunch() {
        let defaults = UserDefaults.forTest()
        func display() -> Display { Display(preferences: PreferencesStore(store: defaults, secretStore: FakeSecretStore())) }
        XCTAssertEqual(ScreenKind.allCases.map(display().textSize), [.normal, .normal], "ninguém escolheu ainda")

        display().setTextSize(.small, on: .mac)
        let reopened = display()
        XCTAssertEqual(reopened.textSize(on: .mac), .small)
        XCTAssertEqual(reopened.textSize(on: .monitor), .normal)
        XCTAssertEqual(reopened.zoom(on: .mac), zoom(.small))
    }

    func test_aSizeThatNoLongerExists_isTheUsualOne() {
        let defaults = UserDefaults.forTest()
        defaults.set(#"{"mac":"gigante","projetor":"small"}"#, forKey: "textSizes")
        let store = PreferencesStore(store: defaults, secretStore: FakeSecretStore())
        XCTAssertEqual(store.textSizes, [:])
    }

    // MARK: - Tudo cresce junto

    private func fitting(_ view: some View) -> CGSize {
        let host = NSHostingView(rootView: view)
        host.layoutSubtreeIfNeeded()
        return host.fittingSize
    }

    func test_theMenuAndTheOpenIsland_followTheScreenTheyAreOn() async throws {
        let model = try await DemoData.model(), moment = Moment(now: DemoData.now)
        model.display.setTextSize(.smallest, on: .mac)
        model.display.setTextSize(.large, on: .monitor)
        func menu(_ screen: ScreenKind) -> CGSize { fitting(MenuView(appModel: model, screen: screen, fixedNow: DemoData.now)) }
        XCTAssertEqual(menu(.mac), CGSize(width: 418, height: 578))
        XCTAssertEqual(menu(.monitor), CGSize(width: 551, height: 762))

        func island(_ screen: ScreenKind) -> CGFloat {
            fitting(IslandOpen(appModel: model, moment: moment, open: { _ in }, adjust: {}).zoomed(model, on: screen)).width
        }
        XCTAssertEqual(island(.mac), 581)
        XCTAssertEqual(island(.monitor), 766)
    }

    func test_theClosedIsland_followsToo() async throws {
        let model = try await DemoData.model(), moment = Moment(now: DemoData.now)
        func height(_ size: TextSize) -> CGFloat {
            model.display.setTextSize(size, on: .monitor)
            return fitting(IslandPill(appModel: model, moment: moment).zoomed(model, on: .monitor)).height
        }
        XCTAssertEqual(TextSize.allCases.map(height), [31, 33, 36, 40])
    }

    /// Uma tela longe de tudo, para nada aparecer à vista de quem roda os testes.
    private final class FarScreen: NSScreen {
        override var frame: NSRect { NSRect(x: -30_000, y: -30_000, width: 3440, height: 1440) }
        override var deviceDescription: [NSDeviceDescriptionKey: Any] { [:] }
    }

    /// A ilha é uma janela do tamanho exato do que mostra: se ela não acompanhasse, sairia cortada.
    func test_theIslandAlreadyOnScreen_resizesAtOnce() async throws {
        let model = try await DemoData.model(), screen = FarScreen()
        let island = NotchIslandPanel(appModel: model, preferences: PreferencesStore(store: UserDefaults.forTest(), secretStore: FakeSecretStore()),
                                      onOpen: { _, _ in }, onAdjust: {}, onExpand: {}, onMove: {})
        island.show(on: screen)
        defer { island.close() }
        // Ela se ajusta no giro seguinte da fila principal, que só anda se o teste a soltar.
        func height() async throws -> CGFloat {
            try await Task.sleep(for: .milliseconds(200))
            return screen.frame.maxY - (try XCTUnwrap(island.anchorBottomY))
        }
        var tall = try await height()
        XCTAssertEqual(tall, 36, accuracy: 0.5)
        model.display.setTextSize(.large, on: .monitor)
        tall = try await height()
        XCTAssertEqual(tall, 40, accuracy: 0.5)
        XCTAssertEqual(island.closedBottomY.map { screen.frame.maxY - $0 }, 40, "o menu se pendura embaixo dela")
        model.display.setTextSize(.smallest, on: .monitor)
        tall = try await height()
        XCTAssertEqual(tall, 31, accuracy: 0.5)
        // A escolha do Mac não mexe na ilha do monitor.
        model.display.setTextSize(.large, on: .mac)
        tall = try await height()
        XCTAssertEqual(tall, 31, accuracy: 0.5)
    }

    /// Com letras maiores a janela mínima também cresce: nela tudo cabia por pouco.
    func test_aWindowTooSmallForTheLetters_grows() {
        let window = WindowController.frame(EmptyView())
        WindowController.fit(window, Zoom())
        window.setFrame(CGRect(origin: .zero, size: window.minSize), display: false)
        XCTAssertEqual(window.frame.width, 980)

        WindowController.fit(window, zoom(.large))
        let grown = window.frame.size
        XCTAssertEqual(grown.width, 1098)
        XCTAssertEqual(grown, window.minSize)
        // Letras menores deixam puxar a janela para menos, e não a encolhem sozinhas.
        WindowController.fit(window, zoom(.smallest))
        XCTAssertEqual(window.frame.size, grown)
        XCTAssertEqual(window.minSize.width, 833)
    }

    /// Uma cota cheia tem um algarismo a mais do que a coluna comporta, e saía como "10" em cima de "0".
    func test_aFullQuota_staysOnOneLine() {
        for size in TextSize.allCases {
            for (points, width) in [(15.5, 27), (13.5, 23)] as [(CGFloat, CGFloat)] {
                func column(_ text: String) -> CGSize { fitting(ColumnNumber(text: text, size: points, width: width).environment(\.zoom, zoom(size))) }
                XCTAssertEqual(column("100"), column("99"), "\(size) \(points)")
            }
        }
    }

    // MARK: - A escolha nos Ajustes

    /// Cliques de verdade, de ponta a ponta da linha.
    func test_clickingALetter_changesOnlyTheScreenItIsOn() async throws {
        let model = try await DemoData.model(), size = CGSize(width: 470, height: 80)
        let window = NSWindow(contentRect: CGRect(origin: .zero, size: size), styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.alphaValue = 0
        window.contentView = NSHostingView(rootView: TextSizeRow(display: model.display).zoomed(model, on: .mac).frame(width: size.width, height: size.height))
        window.orderFrontRegardless()
        defer { window.orderOut(nil) }
        var reached: [TextSize] = []
        for x in stride(from: 5, to: size.width, by: 10) {
            model.display.setTextSize(.normal, on: .mac)
            RunLoop.main.run(until: Date().addingTimeInterval(0.02))
            window.click(at: CGPoint(x: x, y: size.height / 2))
            RunLoop.main.run(until: Date().addingTimeInterval(0.02))
            let chosen = model.display.textSize(on: .mac)
            if chosen != reached.last { reached.append(chosen) }
        }
        XCTAssertEqual(reached, [.normal, .smallest, .small, .normal, .large], "antes das letras nada muda; nelas, da menor para a maior")
        XCTAssertEqual(model.display.textSize(on: .monitor), .normal)
    }
}
