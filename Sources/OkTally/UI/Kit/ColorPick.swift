import AppKit
import SwiftUI

/// O seletor de cores do Mac. É um painel só no sistema inteiro, então serve a uma cor por vez.
@MainActor
final class ColorPick: NSObject {
    static let shared = ColorPick()
    private var change: ((UsageRGB) -> Void)?

    func open(_ color: UsageRGB, change: @escaping (UsageRGB) -> Void) {
        let panel = NSColorPanel.shared
        // Trocar a cor com o alvo antigo ainda ligado pintaria a conta de antes.
        panel.setTarget(nil)
        panel.setAction(nil)
        panel.showsAlpha = false
        panel.isContinuous = true
        panel.color = NSColor(srgbRed: color.red, green: color.green, blue: color.blue, alpha: 1)
        self.change = change
        panel.setTarget(self)
        panel.setAction(#selector(changed))
        panel.orderFront(nil)
    }

    @objc private func changed(_ panel: NSColorPanel) { change?(Color(nsColor: panel.color).usageRGB) }
}

/// Uma cor que se troca clicando nela.
struct ColorDot: View {
    let color: Color
    let label: String
    var size: CGFloat = 18
    let pick: () -> Void

    @Environment(\.ok) private var ok
    @Environment(\.zoom) private var zoom
    @State private var isHovering = false

    var body: some View {
        Button(action: pick) {
            HStack(spacing: zoom(7)) {
                Circle().fill(color).frame(width: zoom(size), height: zoom(size))
                Text(label).font(OkFont.text(13)).foregroundStyle(isHovering ? ok.ink : ok.ink2).lineLimit(1)
            }
            .fixedSize()
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { isHovering = $0 }
        .accessibilityLabel(LF("Mudar a cor: %@", label))
    }
}
