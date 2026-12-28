import SwiftUI

/// As tintas do app em cada tema: grafite com luz, e nenhuma cor chapada.
struct OkInk: Equatable {
    let isDark: Bool
    /// O fundo, também em números, para as misturas.
    let page: UsageRGB
    let deep: Color
    let lift: Color
    let raise: Color
    let raise2: Color
    let tip: Color
    let ink: Color
    /// Sobre `solid`.
    let on: Color
    /// O branco (ou o preto) que puxa o brilho das linhas.
    let bright: UsageRGB
    let ink2: Color
    let ink3: Color
    let track: Color
    let well: Color
    let line: Color
    let grid: Color
    let rail: Color
    let pick: Color
    let pick2: Color
    let off: Color
    let edge: Color
    let solid: Color
    let glow: Double
    let alarm: UsageRGB
    let bad: Color

    var bg: Color { Color(usage: page) }
    var alarmColor: Color { Color(usage: alarm) }

    static let dark: OkInk = {
        let ink = Color(hex: 0xECEDEF), white = Color.white
        return OkInk(isDark: true, page: UsageRGB(hex: 0x1A1C20), deep: Color(hex: 0x15171A), lift: Color(hex: 0x202329),
                     raise: Color(hex: 0x22252A), raise2: Color(hex: 0x2D3137), tip: Color(hex: 0x34383F), ink: ink, on: Color(hex: 0x17191C),
                     bright: UsageRGB(hex: 0xFFFFFF), ink2: ink.opacity(0.68), ink3: ink.opacity(0.53), track: white.opacity(0.075),
                     well: white.opacity(0.055), line: white.opacity(0.09), grid: white.opacity(0.055), rail: white.opacity(0.028),
                     pick: white.opacity(0.15), pick2: ink.opacity(0.2), off: white.opacity(0.17), edge: white.opacity(0.1), solid: ink, glow: 0.15,
                     alarm: UsageRGB(hex: 0xF44A5F), bad: Color(hex: 0xFE7179))
    }()

    static let light: OkInk = {
        let ink = Color(hex: 0x1A1C20)
        return OkInk(isDark: false, page: UsageRGB(hex: 0xFFFFFF), deep: Color(hex: 0xF6F7F8), lift: Color(hex: 0xF6F7F8),
                     raise: Color(hex: 0xF5F6F7), raise2: Color(hex: 0xE9EBED), tip: .white, ink: ink, on: .white,
                     bright: UsageRGB(hex: 0x1A1C20), ink2: ink.opacity(0.7), ink3: ink.opacity(0.63), track: ink.opacity(0.075),
                     well: ink.opacity(0.055), line: ink.opacity(0.1), grid: ink.opacity(0.065), rail: ink.opacity(0.022),
                     pick: .white, pick2: ink.opacity(0.17), off: ink.opacity(0.18), edge: ink.opacity(0.1), solid: Color(hex: 0x24272C), glow: 0.11,
                     alarm: UsageRGB(hex: 0xE42D4D), bad: Color(hex: 0xBF1A3C))
    }()

    static func of(_ scheme: ColorScheme) -> OkInk { scheme == .dark ? .dark : .light }
}

extension EnvironmentValues {
    /// As tintas do tema em que a view está.
    var ok: OkInk { OkInk.of(colorScheme) }
}

/// As cores de uma conta, já prontas para pintar.
struct ToneInk: Equatable {
    let strong: Color
    let deep: Color
    let mark: Color
    /// Os degradês descem um pouco para a cor de baixo: a luz vem de cima.
    let strongLow: Color
    let deepLow: Color
    /// A linha fina no nível de agora.
    let cap: Color
    /// O tracejado.
    let dash: Color

    init(_ tone: AccountTone, _ ok: OkInk) {
        strong = Color(usage: tone.strong)
        deep = Color(usage: tone.deep)
        mark = Color(usage: tone.mark)
        strongLow = Color(usage: tone.strong.mixed(0.62, with: tone.deep))
        deepLow = Color(usage: tone.deep.mixed(0.70, with: ok.page))
        cap = Color(usage: tone.strong.mixed(0.78, with: ok.bright))
        dash = Color(usage: tone.strong.mixed(0.48, with: ok.bright))
    }
}

/// SF Pro, com o peso e a largura exatos do desenho. A fonte do sistema é variável, mas o SwiftUI só
/// oferece meia dúzia de degraus.
///
/// Guarda o tamanho do desenho. O que a pessoa escolheu entra na hora de usar: `.font(OkFont.text(13))`
/// já resolve, e quem desenha num `Canvas` pede com `at(zoom)`.
struct OkFont: Equatable {
    let size: CGFloat
    let weight: CGFloat
    var width: CGFloat = 100

    private static let weightAxis = NSNumber(value: 0x7767_6874)
    private static let widthAxis = NSNumber(value: 0x7764_7468)
    /// Engrossa o traço sem mudar a largura.
    private static let gradeAxis = NSNumber(value: 0x4752_4144)
    private static let cache = NSCache<NSString, NSFont>()

    static func nsFont(_ size: CGFloat, weight: CGFloat, width: CGFloat = 100) -> NSFont {
        let key = "\(size) \(weight) \(width)" as NSString
        if let known = cache.object(forKey: key) { return known }
        var axes = [weightAxis: weight]
        if width != 100 { axes[widthAxis] = width } else if weight >= 500 { axes[gradeAxis] = 700 }
        let base = NSFont.systemFont(ofSize: size)
        let font = NSFont(descriptor: base.fontDescriptor.addingAttributes([.variation: axes]), size: size) ?? base
        cache.setObject(font, forKey: key)
        return font
    }

    /// Quanto um texto ocupa numa linha.
    static func width(of text: String, _ size: CGFloat, _ zoom: Zoom = Zoom()) -> CGFloat {
        ceil((text as NSString).size(withAttributes: [.font: nsFont(size * zoom.factor, weight: 400)]).width)
    }

    static func text(_ size: CGFloat, _ weight: CGFloat = 400) -> OkFont { OkFont(size: size, weight: weight) }

    /// Números: um pouco estreitos, para o tamanho grande caber.
    static func number(_ size: CGFloat, _ weight: CGFloat = 560) -> OkFont { OkFont(size: size, weight: weight, width: 84) }

    static func title(_ size: CGFloat) -> OkFont { OkFont(size: size, weight: 600, width: size >= 28 ? 90 : 94) }

    func at(_ zoom: Zoom) -> Font { Font(Self.nsFont(size * zoom.factor, weight: weight, width: width) as CTFont).monospacedDigit() }

    /// O macOS engrossa as letras claras em fundo escuro, e o desenho conta com o traço como ele é.
    /// Vale só para este app, e precisa vir antes da primeira letra.
    static func useThinStrokes() { UserDefaults.standard.set(0, forKey: "AppleFontSmoothing") }
}

/// `tracking` em pontos do desenho; `nil` = o da própria fonte.
private struct Lettering: ViewModifier {
    let font: OkFont
    var tracking: CGFloat?

    @Environment(\.zoom) private var zoom

    func body(content: Content) -> some View {
        if let tracking { content.font(font.at(zoom)).tracking(tracking * zoom.factor) } else { content.font(font.at(zoom)) }
    }
}

/// Nas letras menores a fonte do sistema abre o espaço entre elas, e um nome que cabia por pouco
/// sairia cortado. Aí ele encolhe um tico antes.
private struct OneLine: ViewModifier {
    @Environment(\.zoom) private var zoom

    func body(content: Content) -> some View {
        content.lineLimit(1).truncationMode(.middle).minimumScaleFactor(zoom.factor < 1 ? 0.92 : 1)
    }
}

extension View {
    func font(_ font: OkFont) -> some View { modifier(Lettering(font: font)) }

    /// Um nome: comprido demais, perde o miolo, que é onde faz menos falta.
    func inOneLine() -> some View { modifier(OneLine()) }

    /// Um título: quanto maior, mais juntas as letras.
    func okTitle(_ size: CGFloat) -> some View {
        modifier(Lettering(font: .title(size), tracking: size * (size >= 28 ? -0.018 : size >= 21 ? -0.0145 : -0.008)))
    }

    func okNumber(_ size: CGFloat, _ weight: CGFloat = 560) -> some View { modifier(Lettering(font: .number(size, weight), tracking: size * -0.012)) }
}

extension Color {
    /// Cor fixa a partir de um hex `0xRRGGBB`.
    init(hex: UInt32) { self.init(usage: UsageRGB(hex: hex)) }

    init(usage: UsageRGB) { self.init(.sRGB, red: usage.red, green: usage.green, blue: usage.blue, opacity: 1) }

    /// De volta em números, para guardar o que saiu do seletor do Mac, que abre em Display P3.
    var usageRGB: UsageRGB {
        guard let c = NSColor(self).usingColorSpace(.sRGB) else { return UsageRGB(red: 0.5, green: 0.5, blue: 0.5) }
        return UsageRGB(red: c.redComponent, green: c.greenComponent, blue: c.blueComponent)
    }
}
