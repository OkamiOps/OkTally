import AppKit
import SwiftUI

/// O item da barra de menu: as contas escolhidas, com o logo e o número de cada uma.
///
/// O `MenuBarExtra` desenha texto como máscara, de uma cor só. A cor do logo só sobrevive numa
/// `NSImage` que não é template, e o preço disso é dizer a tinta certa para cada barra: o macOS deixa
/// de adaptar sozinho.
struct MenuBarItem: View {
    let items: [SurfaceItem]
    let setup: SurfaceSetup
    let moment: Moment
    let onDarkBar: Bool
    let tone: (SurfaceItem) -> ToneInk

    var body: some View {
        HStack(spacing: 12) {
            ForEach(items) { item in
                SurfaceItemView(item: item, tone: tone(item), look: setup.look, ending: setup.ending, moment: moment,
                                barWidth: 34, markSize: 16, size: 14.5, gap: 6, plainInk: Self.ink(onDarkBar: onDarkBar))
            }
        }
        .padding(.horizontal, 1)
        .frame(height: 20)
        .fixedSize()
    }

    /// Quase branco, e não branco puro, que num traço fino floresce e engorda.
    static func ink(onDarkBar: Bool) -> Color { Color(white: onDarkBar ? 0.96 : 0.14) }

    @MainActor
    static func image(for appModel: AppModel, onDarkBar: Bool, now: Date = Date()) -> NSImage {
        let items = appModel.surfaceItems(.bar), moment = Moment(now: now)
        guard !items.isEmpty else { return symbol }
        let ink: OkInk = onDarkBar ? .dark : .light
        let renderer = ImageRenderer(content: MenuBarItem(items: items, setup: appModel.display.bar, moment: moment, onDarkBar: onDarkBar,
                                                          tone: { appModel.tone($0.lane.id, left: $0.quota?.course.left, ink) }))
        renderer.scale = NSScreen.screens.map(\.backingScaleFactor).max() ?? 2
        guard let image = renderer.nsImage else { return symbol }
        image.isTemplate = false
        // Sem isto o VoiceOver diz só "imagem".
        image.accessibilityDescription = items.map { Sentences(moment).about($0.lane) }.joined(separator: " ")
        return image
    }

    /// Sem conta para mostrar, a marca.
    private static var symbol: NSImage {
        let image = BrandAssets.symbol ?? NSImage()
        image.accessibilityDescription = "OkTally"
        return image
    }
}

/// O rótulo como view, e não uma imagem solta: é o que o faz acompanhar o modelo e o tema da barra.
struct MenuBarLabel: View {
    @ObservedObject var appModel: AppModel
    @Environment(\.colorScheme) private var colorScheme

    var body: some View { Image(nsImage: MenuBarItem.image(for: appModel, onDarkBar: colorScheme == .dark)) }
}
