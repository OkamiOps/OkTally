import SwiftUI

/// O símbolo da marca em vetor, enorme e cortado: o fundo das prévias.
struct Wallpaper: View {
    private static let shape = [
        "M66.5 171.500A100 100 0 0 1 266.500 171.500V429.800L87 305.500Q66.500 291 66.500 264Z",
        "M410.500 171.500A100 100 0 0 1 610.500 171.500V352.800L410.500 214.300Z",
        "M754.500 171.500A100 100 0 0 1 954.500 171.500V596L761 457.500Q754.500 453 754.500 446Z",
        "M66.500 332L573 687.500Q595 708 577.500 728L477.500 822.500L87 549.500Q66.500 535 66.500 512Z",
        "M523.500 327.300L871.500 574Q890 597 878.500 623L806.300 737.800L437 479.500Q405 456 420.500 430Z",
        "M66.500 574.500L248 706.500Q266.500 720 266.500 742V986.500A100 100 0 0 1 66.500 986.500Z",
        "M410.500 811.200L610.500 956V986.500A100 100 0 0 1 410.500 986.500Z",
        "M754.500 743.200L935 871.500Q954.500 886 954.500 914V986.500A100 100 0 0 1 754.500 986.500Z"
    ]
    /// As três dobras, da esquerda para a direita.
    private static let folds = [
        "M410 248.300L523.500 327.300L423.500 426Q407 443 418 459Q410 446 410 433Z",
        "M577 691Q606.500 716 606.500 745V897Q606 909 591 903.500L477.500 822.800L577.500 728Q592 711 577 691Z",
        "M871.500 574L942 624.500Q954.500 633 954.500 645V820Q954 836 938 831L806.300 737.800L878.500 623Q889 600 871.500 574Z"
    ]
    private static let paths = shape.compactMap(SVGPath.parse), foldPaths = folds.compactMap(SVGPath.parse)

    /// O pedaço do símbolo que se vê, em coordenadas dele (888 × 1015, a partir de 66, 71).
    var window: CGRect

    var body: some View {
        Canvas { context, size in
            // Cobre a área inteira, cortando o que sobra.
            let scale = max(size.width / window.width, size.height / window.height)
            let move = CGAffineTransform(translationX: size.width / 2, y: size.height / 2).scaledBy(x: scale, y: scale).translatedBy(x: -window.midX, y: -window.midY)
            for path in Self.paths { context.fill(Path(path).applying(move), with: .color(Color(hex: 0x0F3E4C))) }
            for (index, path) in Self.foldPaths.enumerated() { context.fill(Path(path).applying(move), with: .color(Color(hex: index == 1 ? 0x081D25 : 0x175364))) }
        }
        .opacity(0.5)
        .background(LinearGradient(colors: [Color(hex: 0x0E303C), Color(hex: 0x081A21)], startPoint: .topLeading, endPoint: .bottomTrailing))
        .accessibilityHidden(true)
    }
}
