// Sources/OkTally/Core/Updates/QuietMoment.swift
import AppKit

/// Dá para reiniciar o OkTally agora sem ninguém perceber?
@MainActor
enum QuietMoment {
    static func isQuiet(windows: [NSWindow]) -> Bool {
        !windows.contains(where: isInUse)
    }

    /// Tudo o que está visível conta, menos o que vive na tela o dia inteiro: o ícone da
    /// barra de menu (`.statusBar`) e o painel do topo, notch ou ilha (`.screenSaver`). O
    /// popover que sai desse painel fica um nível acima de propósito, e por isso conta.
    private static func isInUse(_ window: NSWindow) -> Bool {
        window.isVisible && window.alphaValue > 0
            && window.level != .statusBar && window.level != .screenSaver
    }
}
