import SwiftUI

/// O tamanho em que a pessoa lê o app. Não é só a letra: as linhas, os gráficos e os painéis vão
/// junto, na mesma proporção. Sozinha, a letra maior sairia cortada de uma linha de altura fixa.
enum TextSize: String, CaseIterable {
    case smallest, small, normal, large

    var factor: CGFloat {
        switch self {
        case .smallest: return 0.85
        case .small: return 0.92
        case .normal: return 1
        case .large: return 1.12
        }
    }

    var name: String {
        switch self {
        case .smallest: return L("Bem menor")
        case .small: return L("Menor")
        case .normal: return L("Normal")
        case .large: return L("Maior")
        }
    }
}

/// Em que tipo de tela algo aparece. O que está bom num monitor pode ficar grande no notebook, e
/// ninguém quer trocar o tamanho toda vez que abre a tampa.
enum ScreenKind: String, CaseIterable {
    /// A tela do próprio Mac.
    case mac
    case monitor

    @MainActor
    init(_ screen: NSScreen?) {
        let number = screen?.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber
        self = number.map { CGDisplayIsBuiltin($0.uint32Value) != 0 } == true ? .mac : .monitor
    }

    /// Onde o mouse está: é nessa tela que o menu da barra acabou de ser aberto.
    @MainActor
    static var underMouse: ScreenKind {
        ScreenKind(NSScreen.screens.first { NSMouseInRect(NSEvent.mouseLocation, $0.frame, false) } ?? .main)
    }

    /// Este Mac tem tela própria, ligada agora ou debaixo da tampa fechada.
    @MainActor
    static var macHasScreen: Bool { hasLid || NSScreen.screens.contains { ScreenKind($0) == .mac } }

    private static let hasLid: Bool = {
        let power = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("IOPMrootDomain"))
        defer { IOObjectRelease(power) }
        return IORegistryEntryCreateCFProperty(power, "AppleClamshellState" as CFString, kCFAllocatorDefault, 0) != nil
    }()
}

/// Leva uma medida do desenho para o tamanho escolhido: `zoom(30)`.
///
/// Letras, ícones e os controles do app já fazem isso sozinhos. O resto (alturas, larguras,
/// respiros) passa por aqui, menos os fios de 1 ponto e os cantos.
struct Zoom: Equatable {
    var factor: CGFloat = 1
    /// Só pontos inteiros: num monitor comum, uma borda em meio ponto sai borrada. A prévia da ilha
    /// cresce aos poucos com a janela, e nela o arredondamento apareceria como um tremor.
    var snaps = true

    func callAsFunction(_ points: CGFloat) -> CGFloat {
        if factor == 1 { return points }
        return snaps ? (points * factor).rounded() : points * factor
    }
}

extension EnvironmentValues {
    @Entry var zoom = Zoom()
    /// A tela em que esta view está, para os Ajustes dizerem o tamanho de qual delas mudam.
    @Entry var screenKind = ScreenKind.monitor
}

extension View {
    /// Na raiz de tudo o que aparece numa tela.
    func zoomed(_ appModel: AppModel, on screen: ScreenKind) -> some View {
        environment(\.zoom, appModel.display.zoom(on: screen)).environment(\.screenKind, screen)
    }
}
