import SwiftUI
import XCTest
@testable import OkTally

/// "Ilha e barra" numa janela fora da tela, com cliques de verdade.
@MainActor
final class SurfacesScreenTests: XCTestCase {
    /// Sem a frase que a ilha tem embaixo das contas, elas ficavam com metade da largura, e o painel vinha
    /// para o meio da janela.
    func test_thePanel_staysPut_betweenTheIslandAndTheMenuBar() async throws {
        let model = try await DemoData.model(), center = AccountsCenter(appModel: model, services: .forTest())
        for width in [980, 1240, 1440, 1900] as [CGFloat] {
            let router = WindowRouter(), size = CGSize(width: width, height: 900)
            router.tab = .surfaces
            let host = NSHostingView(rootView: WindowView(appModel: model, router: router, center: center, fixedNow: DemoData.now).frame(width: size.width, height: size.height))
            let window = NSWindow(contentRect: CGRect(origin: CGPoint(x: -20000, y: -20000), size: size), styleMask: [.borderless], backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false
            window.contentView = host
            window.orderFrontRegardless()
            defer { window.orderOut(nil) }
            settle()
            let before = try panel(host)
            XCTAssertEqual(before.upperBound, width - 22, accuracy: 1, "encostado à direita, \(width)")

            window.click(at: CGPoint(x: 49 + OkFont.width(of: L("Ilha"), 13) + 24, y: size.height - 275))
            settle()
            // O clique chegou: agora é a barra que se ajusta.
            let picks = (model.display.island.picks, model.display.bar.picks)
            window.click(at: CGPoint(x: 80, y: size.height - 350))
            settle()
            XCTAssertEqual(model.display.island.picks, picks.0)
            XCTAssertNotEqual(model.display.bar.picks, picks.1)

            let after = try panel(host)
            XCTAssertEqual(after.lowerBound, before.lowerBound, accuracy: 1, "\(width)")
            XCTAssertEqual(after.upperBound, before.upperBound, accuracy: 1, "\(width)")
        }
    }

    private func settle() { RunLoop.main.run(until: Date().addingTimeInterval(0.4)) }

    /// De onde a onde vai o painel, perto do pé da janela, onde só ele aparece.
    private func panel(_ host: NSView) throws -> ClosedRange<CGFloat> {
        let picture = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: host.bounds))
        host.cacheDisplay(in: host.bounds, to: picture)
        let scale = CGFloat(picture.pixelsWide) / host.bounds.width, y = picture.pixelsHigh - Int(50 * scale), background = picture.colorAt(x: 1, y: y)
        let inside = (0..<picture.pixelsWide).filter { picture.colorAt(x: $0, y: y) != background }
        return CGFloat(try XCTUnwrap(inside.first)) / scale...CGFloat(try XCTUnwrap(inside.last) + 1) / scale
    }
}
