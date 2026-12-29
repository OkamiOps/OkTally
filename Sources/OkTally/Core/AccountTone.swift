import Foundation

/// A cor de uma conta num tema. Todo gráfico do app usa a mesma leitura.
struct AccountTone: Equatable {
    /// Cor forte: o que vai sobrar quando a cota renovar.
    let strong: UsageRGB
    /// Cor fraca: o que ainda vai ser usado até lá.
    let deep: UsageRGB
    /// O logo e as linhas finas.
    let mark: UsageRGB
}

/// Uma cor de conta, com as três tintas dela em cada tema.
struct AccountColor: Equatable {
    fileprivate let hue: Double
    fileprivate let dark: (strong: (Double, Double), deep: (Double, Double))
    fileprivate let light: (strong: (Double, Double), deep: (Double, Double), mark: (Double, Double))

    static func == (a: AccountColor, b: AccountColor) -> Bool { a.hue == b.hue && a.dark.strong == b.dark.strong }

    func tone(dark isDark: Bool) -> AccountTone {
        func c(_ v: (Double, Double)) -> UsageRGB { UsageRGB(lightness: v.0, chroma: v.1, hue: hue) }
        return isDark
            ? AccountTone(strong: c(dark.strong), deep: c(dark.deep), mark: c(dark.strong))
            : AccountTone(strong: c(light.strong), deep: c(light.deep), mark: c(light.mark))
    }

    /// Outra conta do mesmo provedor: a mesma família de cor, clara ou deslocada o bastante para
    /// não se confundir com as irmãs.
    fileprivate func sibling(_ n: Int) -> AccountColor {
        let steps: [(turn: Double, light: Double, chroma: Double)] = [(-14, 0.14, 0.62), (30, -0.05, 1), (-38, -0.12, 1)]
        let step = steps[(n - 1) % steps.count]
        // O vermelho é do aviso: quem cairia nele gira para o outro lado.
        let turned = (hue + step.turn + 360).truncatingRemainder(dividingBy: 360)
        let isRed = turned < 38 || turned > 358
        func shift(_ v: (Double, Double), _ part: Double, _ range: ClosedRange<Double>) -> (Double, Double) {
            (min(range.upperBound, max(range.lowerBound, v.0 + step.light * part)), v.1 * step.chroma)
        }
        return AccountColor(
            hue: isRed ? hue - step.turn * 1.4 : turned,
            dark: (shift(dark.strong, 1, 0.56...0.90), shift(dark.deep, 0.6, 0.36...0.54)),
            light: (shift(light.strong, 1, 0.48...0.85), light.deep, shift(light.mark, 0.3, 0.42...0.62))
        )
    }
}

/// As cores que se pode dar a uma conta. O vermelho não está aqui: ele só quer dizer que vai faltar.
enum AccountSwatch: String, CaseIterable, Identifiable {
    case orange, amber, yellow, lime, mint, green, cyan, blue, violet, purple, pink, salmon, steel, silver

    var id: String { rawValue }

    var name: String {
        switch self {
        case .orange: return L("Laranja")
        case .amber: return L("Âmbar")
        case .yellow: return L("Amarelo")
        case .lime: return L("Limão")
        case .mint: return L("Verde-claro")
        case .green: return L("Verde")
        case .cyan: return L("Ciano")
        case .blue: return L("Azul")
        case .violet: return L("Violeta")
        case .purple: return L("Roxo")
        case .pink: return L("Rosa")
        case .salmon: return L("Salmão")
        case .steel: return L("Aço")
        case .silver: return L("Prata")
        }
    }

    var color: AccountColor {
        switch self {
        case .orange: return Self.make(45, (0.73, 0.15), (0.455, 0.11), (0.665, 0.165), (0.885, 0.058), (0.59, 0.155))
        case .amber: return Self.make(66, (0.785, 0.135), (0.47, 0.09), (0.745, 0.145), (0.915, 0.06), (0.585, 0.12))
        case .yellow: return Self.make(86, (0.865, 0.125), (0.49, 0.084), (0.80, 0.15), (0.935, 0.062), (0.58, 0.115))
        case .lime: return Self.make(112, (0.825, 0.152), (0.46, 0.088), (0.745, 0.155), (0.92, 0.07), (0.565, 0.122))
        case .mint: return Self.make(152, (0.885, 0.1), (0.52, 0.066), (0.80, 0.125), (0.93, 0.05), (0.58, 0.10))
        case .green: return Self.make(166, (0.72, 0.135), (0.41, 0.08), (0.64, 0.125), (0.885, 0.052), (0.53, 0.11))
        case .cyan: return Self.make(206, (0.815, 0.116), (0.44, 0.076), (0.725, 0.118), (0.905, 0.048), (0.55, 0.095))
        case .blue: return Self.make(261, (0.69, 0.15), (0.42, 0.108), (0.605, 0.175), (0.88, 0.055), (0.54, 0.165))
        case .violet: return Self.make(299, (0.715, 0.15), (0.42, 0.116), (0.61, 0.18), (0.885, 0.058), (0.53, 0.18))
        case .purple: return Self.make(328, (0.69, 0.165), (0.41, 0.112), (0.60, 0.195), (0.89, 0.06), (0.53, 0.18))
        case .pink: return Self.make(354, (0.785, 0.125), (0.45, 0.092), (0.70, 0.155), (0.905, 0.052), (0.57, 0.155))
        case .salmon: return Self.make(28, (0.79, 0.085), (0.46, 0.06), (0.70, 0.11), (0.905, 0.038), (0.585, 0.10))
        case .steel: return Self.make(262, (0.75, 0.035), (0.42, 0.028), (0.63, 0.045), (0.89, 0.018), (0.54, 0.04))
        case .silver: return Self.make(262, (0.82, 0.01), (0.44, 0.008), (0.62, 0.012), (0.89, 0.006), (0.50, 0.012))
        }
    }

    fileprivate static func make(_ hue: Double, _ strong: (Double, Double), _ deep: (Double, Double),
                                 _ lightStrong: (Double, Double), _ lightDeep: (Double, Double), _ lightMark: (Double, Double)) -> AccountColor {
        AccountColor(hue: hue, dark: (strong, deep), light: (lightStrong, lightDeep, lightMark))
    }
}

/// A cor escolhida para uma conta: uma das prontas, ou uma qualquer do seletor do Mac.
enum AccountPaint: Equatable {
    case swatch(AccountSwatch)
    case custom(UsageRGB)

    var stored: String {
        switch self {
        case .swatch(let swatch): return swatch.rawValue
        case .custom(let color): return "#" + color.hexString
        }
    }

    init?(stored: String) {
        if let swatch = AccountSwatch(rawValue: stored) {
            self = .swatch(swatch)
        } else if stored.hasPrefix("#"), let color = UsageRGB(hexString: stored) {
            self = .custom(color)
        } else {
            return nil
        }
    }
}

enum AccountPalette {
    private static let darkPage = UsageRGB(hex: 0x1A1C20)
    private static let lightPage = UsageRGB(hex: 0xFFFFFF)

    static func color(of kind: AccountKind) -> AccountColor {
        switch kind {
        case .claude: return AccountSwatch.orange.color
        case .codex: return AccountSwatch.green.color
        case .cursor: return AccountSwatch.lime.color
        case .devin: return AccountSwatch.cyan.color
        case .antigravity: return AccountSwatch.blue.color
        case .supergrok: return AccountSwatch.violet.color
        case .kiro: return AccountSwatch.pink.color
        case .grokbot: return AccountSwatch.yellow.color
        case .opencode: return AccountSwatch.purple.color
        case .copilot: return AccountSwatch.steel.color
        case .minimax: return AccountSwatch.salmon.color
        case .mimo: return AccountSwatch.amber.color
        case .openrouter: return AccountSwatch.silver.color
        case .kimi, .kimiAPI: return AccountSwatch.make(253, (0.81, 0.095), (0.45, 0.075), (0.68, 0.13), (0.90, 0.04), (0.54, 0.12))
        case .deepseek: return AccountSwatch.make(279, (0.70, 0.15), (0.41, 0.115), (0.59, 0.18), (0.88, 0.055), (0.52, 0.18))
        case .zai, .zaiAPI: return AccountSwatch.make(187, (0.82, 0.105), (0.44, 0.07), (0.70, 0.115), (0.91, 0.045), (0.54, 0.09))
        case .mistral, .mistralAPI: return AccountSwatch.make(71, (0.86, 0.11), (0.48, 0.08), (0.78, 0.14), (0.93, 0.055), (0.58, 0.115))
        case .qwen: return AccountSwatch.make(303, (0.81, 0.11), (0.45, 0.09), (0.67, 0.15), (0.90, 0.05), (0.54, 0.16))
        case .elevenlabs: return AccountSwatch.make(80, (0.84, 0.05), (0.47, 0.035), (0.68, 0.065), (0.91, 0.025), (0.56, 0.06))
        case .higgsfield: return AccountSwatch.make(122, (0.88, 0.17), (0.49, 0.10), (0.77, 0.17), (0.93, 0.075), (0.57, 0.13))
        case .alibaba: return AccountSwatch.make(48, (0.80, 0.14), (0.46, 0.10), (0.70, 0.17), (0.91, 0.055), (0.56, 0.14))
        case .compatible: return AccountSwatch.make(210, (0.80, 0.075), (0.44, 0.055), (0.68, 0.10), (0.90, 0.03), (0.54, 0.09))
        case .metaAPI: return AccountSwatch.make(256, (0.71, 0.115), (0.42, 0.09), (0.62, 0.15), (0.89, 0.045), (0.53, 0.14))
        }
    }

    /// `ordinal` é a posição entre as contas do mesmo provedor, a partir de 1.
    static func color(of kind: AccountKind, ordinal: Int) -> AccountColor {
        guard ordinal > 1 else { return color(of: kind) }
        if kind == .codex, ordinal == 2 { return AccountSwatch.mint.color }
        return color(of: kind).sibling(ordinal - 1)
    }

    static func tone(paint: AccountPaint?, kind: AccountKind?, ordinal: Int, dark: Bool) -> AccountTone {
        switch paint {
        case .swatch(let swatch): return swatch.color.tone(dark: dark)
        case .custom(let color): return custom(color, dark: dark)
        case nil: return (kind.map { color(of: $0, ordinal: ordinal) } ?? AccountSwatch.silver.color).tone(dark: dark)
        }
    }

    /// As três tintas de uma cor avulsa: a escolhida e a escala por quanto resta passam por aqui.
    static func custom(_ color: UsageRGB, dark: Bool) -> AccountTone {
        AccountTone(strong: color, deep: color.mixed(0.44, with: dark ? darkPage : lightPage),
                    mark: dark ? color : color.darkened(againstBackground: lightPage, minRatio: 3))
    }
}
