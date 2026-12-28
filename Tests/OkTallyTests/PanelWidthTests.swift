import SwiftUI
import XCTest
@testable import OkTally

/// O painel à direita, o menu e a ilha têm largura fixa. Uma linha que não quebra empurra tudo o que
/// está neles para fora, e nada avisa.
@MainActor
final class PanelWidthTests: XCTestCase {
    /// Quanto a view ocupa quando lhe oferecem esta largura.
    private struct Offer: Layout {
        let width: CGFloat
        let taken: (CGSize) -> Void

        func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
            let size = subviews.first?.sizeThatFits(ProposedViewSize(width: width, height: nil)) ?? .zero
            taken(size)
            return size
        }

        func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
            subviews.first?.place(at: bounds.origin, proposal: ProposedViewSize(width: width, height: nil))
        }
    }

    /// Em cada idioma e tamanho, o que sobra para o lado de fora de um painel desta largura.
    private func assertFits(_ panel: CGFloat, edge: CGFloat = SidePanelWidth.edge, _ model: AppModel, _ name: String, file: StaticString = #filePath, line: UInt = #line,
                            @ViewBuilder _ view: () -> some View) {
        defer { AppLanguage.current = .automatic() }
        for language in AppLanguage.allCases {
            AppLanguage.current = language
            for size in TextSize.allCases {
                model.display.setTextSize(size, on: .monitor)
                let zoom = Zoom(factor: size.factor), room = zoom(panel) - 2 * zoom(edge)
                var width: CGFloat = 0
                let offer = Offer(width: room, taken: { width = $0.width })
                _ = NSHostingView(rootView: offer { view() }.zoomed(model, on: .monitor)).fittingSize
                XCTAssertGreaterThan(width, 0, file: file, line: line)
                XCTAssertLessThanOrEqual(width, room + 0.5, "\(name), \(language.rawValue), \(size.rawValue)", file: file, line: line)
            }
        }
    }

    func test_theStepsToSignIn_fitThePanel_forEveryProvider() async throws {
        let model = try await DemoData.model(), center = AccountsCenter(appModel: model, services: .forTest())
        for kind in AccountKind.allCases {
            assertFits(SidePanelWidth.usual, model, kind.rawValue) { SignInSteps(appModel: model, center: center, id: kind.rawValue) }
        }
    }

    func test_theButtonsOnTheHorizon_fitThePanel() async throws {
        let model = try await DemoData.model()
        for isOnIsland in [true, false] {
            for warns in [true, false] {
                model.display.island.picks = isOnIsland ? ["claude"] : []
                if model.alerts.allows(.pace, "claude") != warns { model.alerts.toggle(.pace, for: "claude") }
                assertFits(HorizonPanel.width, model, "na ilha: \(isOnIsland), avisa: \(warns)") { HorizonActions(appModel: model, id: "claude") }
            }
        }
    }

    /// Com o nome delas e tudo: no menu falta pouco para não caber.
    func test_theSortOptions_fitTheMenuAndTheIsland() async throws {
        let model = try await DemoData.model()
        assertFits(MenuView.size.width, edge: 18, model, "menu") { SortTabs(appModel: model).fixedSize() }
        assertFits(IslandOpen.width, edge: 14 + 10, model, "ilha") { SortTabs(appModel: model).fixedSize() }
    }

    /// Quem acabou de arrastar uma conta e está olhando o futuro tem dois botões a mais nesta linha.
    func test_theLineAboveTheHorizon_fitsTheNarrowestWindow_withEveryButton() async throws {
        let model = try await DemoData.model()
        model.orderToRestore = (order: [], sort: .mine)
        assertFits(WindowController.smallest(Zoom()).width, edge: 22 + 10, model, "horizonte") { HorizonControls(appModel: model, range: .constant(.seven), time: .constant(20)) }
    }
}
