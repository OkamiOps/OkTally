// Tests/OkTallyTests/StaticRenderWindow.swift
import AppKit

extension NSWindow {
    /// Perfil de cor fixo para toda janela que hospeda um render estático.
    ///
    /// Sem isto a janela herda o perfil da tela em que o teste roda, e os testes que
    /// leem a cor dos pixels passam a depender do monitor: com o Mac no dock (monitores
    /// externos, Generic RGB) passavam; com o notebook fora do dock (tela Retina,
    /// Display P3) 12 deles falhavam — o cartão de hover `#1B1D20` voltava `#24272B`,
    /// fora da tolerância de 0,02, e barras e séries voltavam "ausentes".
    ///
    /// Generic RGB e não sRGB porque é o perfil em que `cacheDisplay(in:to:)` devolve a
    /// cor pedida intacta. Medido com um retângulo puro (cor pedida → cor lida em sRGB):
    ///
    ///     janela        #1B1D20    #00A3FF    #FF2D55
    ///     Generic RGB   #1B1D20    #00A3FF    #FF2D55
    ///     Device RGB    #1B1D20    #00A3FF    #FF2D55
    ///     sRGB          #24272B    #00B4FF    #FF4868
    ///     Display P3    #24272B    #57B2FA    #F15D6D
    ///
    /// Device RGB também é fiel, mas não é um perfil calibrado: os PNGs do README sairiam
    /// sem perfil de verdade embutido.
    static let staticRenderColorSpace: NSColorSpace = .genericRGB

    /// Chamar antes de pôr o `NSHostingView` na janela, junto com a aparência.
    func pinStaticRenderColorSpace() {
        colorSpace = Self.staticRenderColorSpace
    }

    /// Um clique de verdade, num ponto da janela.
    func click(at point: CGPoint) {
        for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
            guard let event = NSEvent.mouseEvent(with: type, location: point, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                                                 windowNumber: windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1) else { continue }
            sendEvent(event)
        }
    }
}
