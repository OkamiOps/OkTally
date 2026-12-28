import SwiftUI

/// Como o app se mostra: tema, cores, ilha e barra. `AppModel` repassa as mudanças, então quem
/// observa o modelo já repinta.
@MainActor
final class Display: ObservableObject {
    enum Theme: String, CaseIterable {
        case automatic, dark, light
    }

    /// O que a cor das barras quer dizer.
    enum ColorsBy: String {
        /// De quem é a conta.
        case account
        /// Quanto resta, numa escala contínua.
        case left
    }

    private let preferences: PreferencesStore

    @Published var theme: Theme { didSet { preferences.theme = theme; applyTheme() } }
    @Published private(set) var textSizes: [ScreenKind: TextSize] { didSet { preferences.textSizes = textSizes } }
    @Published var colorsBy: ColorsBy { didSet { preferences.colorsBy = colorsBy } }
    @Published var paints: [String: AccountPaint] { didSet { preferences.accountPaints = paints } }
    @Published var island: SurfaceSetup { didSet { preferences.islandSetup = island } }
    @Published var bar: SurfaceSetup { didSet { preferences.barSetup = bar } }
    @Published var showsIsland: Bool { didSet { preferences.notchHUDEnabled = showsIsland; islandChanged?() } }
    @Published var islandOpensOnClick: Bool { didSet { preferences.islandOpensOnClick = islandOpensOnClick } }
    @Published var islandOnEveryScreen: Bool { didSet { preferences.islandOnEveryScreen = islandOnEveryScreen; islandChanged?() } }
    /// Os avisos também aparecem na ilha.
    @Published var islandTellsNews: Bool { didSet { preferences.islandTellsNews = islandTellsNews } }

    /// Quem cuida da janela da ilha.
    var islandChanged: (() -> Void)?
    /// Onde a ilha está na largura da tela dela, de 0 a 1. `nil` = não há ilha solta para mover.
    @Published var islandPlace: Double?
    var moveIslands: ((Double) -> Void)?

    init(preferences: PreferencesStore) {
        self.preferences = preferences
        theme = preferences.theme
        textSizes = preferences.textSizes
        colorsBy = preferences.colorsBy
        paints = preferences.accountPaints
        island = preferences.islandSetup
        bar = preferences.barSetup
        showsIsland = preferences.notchHUDEnabled
        islandOpensOnClick = preferences.islandOpensOnClick
        islandOnEveryScreen = preferences.islandOnEveryScreen
        islandTellsNews = preferences.islandTellsNews
    }

    func applyTheme() {
        NSApp?.appearance = switch theme {
        case .automatic: nil
        case .dark: NSAppearance(named: .darkAqua)
        case .light: NSAppearance(named: .aqua)
        }
    }

    func textSize(on screen: ScreenKind) -> TextSize { textSizes[screen] ?? .normal }
    func setTextSize(_ size: TextSize, on screen: ScreenKind) { textSizes[screen] = size }
    func zoom(on screen: ScreenKind) -> Zoom { Zoom(factor: textSize(on: screen).factor) }

    subscript(surface: Surface) -> SurfaceSetup {
        get { surface == .island ? island : bar }
        set { if surface == .island { island = newValue } else { bar = newValue } }
    }

    /// Esquece uma conta que saiu.
    func forget(_ ids: Set<String>) {
        if !ids.isDisjoint(with: paints.keys) { paints = paints.filter { !ids.contains($0.key) } }
        for surface in Surface.allCases where !ids.isDisjoint(with: self[surface].picks) {
            self[surface].picks.removeAll(where: ids.contains)
            self[surface].shortFor.subtract(ids)
        }
    }
}

enum Surface: String, CaseIterable {
    case island, bar
}
