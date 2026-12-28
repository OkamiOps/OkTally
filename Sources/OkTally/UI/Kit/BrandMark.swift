import AppKit
import SwiftUI

/// O símbolo da marca. Não é um desenho "inspirado" nele: é o MESMO arquivo que a barra
/// de menu usa (`MenuBarTemplate.png`, template nas três escalas), tingido pelo
/// `foregroundStyle` de quem o coloca na tela.
///
/// ## Por que isto deixou de ser um vetor escrito à mão
///
/// A primeira versão redesenhava a marca em SwiftUI — três cápsulas verticais mais UMA
/// diagonal girada -52° com um gradiente das três cores de acento — para não depender do
/// bundle. O resultado não era a marca: o símbolo do OkTally tem DUAS diagonais paralelas
/// subindo para a direita e cortadas por um vão, e as cápsulas do desenho ainda
/// transbordavam do `.frame` que deveria contê-las. No notch, onde ele aparece quando não
/// há cota nenhuma, o dono leu exatamente o que estava lá: um logo "feio, que parece que
/// foi alterado". Era.
///
/// A tentativa seguinte foi *consertar* o vetor. Também não presta: reproduzir a
/// espessura, a inclinação e o vão do corte à mão dá, na melhor das hipóteses, um
/// parecido — e um parecido é justamente o defeito que o dono apontou. Existe UM desenho
/// da marca neste app, e ele é o arquivo.
///
/// Se o arquivo faltar, aqui não sai nada (só o espaço reservado). Não é omissão: um
/// substituto desenhado na hora é como o bug nasceu, e a garantia de que o arquivo está
/// no bundle é do `BrandAssetsTests`, não de um plano B que ninguém olha.
///
/// `.aspectRatio(.fit)` é o que impede um `.frame` de chamador de achatar o desenho de
/// novo. E `size` é a altura do DESENHO, não a do quadro em que ele é pintado: o canvas
/// do PNG tem margem em volta do glifo (`BrandAssets.symbolHeightRatio`), e ignorá-la
/// fazia `BrandMark(size: 13)` sair com uns 10pt ao lado de um texto de 13pt.
struct BrandMark: View {
    var size: CGFloat = 16

    @Environment(\.zoom) private var zoom

    private var canvas: CGFloat { zoom(size / BrandAssets.symbolHeightRatio) }

    var body: some View {
        Group {
            if let nsImage = BrandAssets.symbol {
                Image(nsImage: nsImage)
                    .renderingMode(.template)
                    .resizable()
                    .interpolation(.high)
                    .aspectRatio(contentMode: .fit)
            } else {
                Color.clear
            }
        }
        .frame(width: canvas, height: canvas)
        .accessibilityHidden(true)
    }
}

/// Assets de marca que moram como arquivo no bundle do target (e não desenhados em
/// SwiftUI, como o `BrandMark`).
enum BrandAssets {
    /// O símbolo template oficial da barra de menu, 18×18pt, com as três resoluções
    /// dentro de UMA `NSImage`.
    ///
    /// As três representações importam: sem elas o `ImageRenderer` teria que reamostrar o
    /// PNG de 18px num Retina de 2× ou 3× e o traço sairia borrado. Cada bitmap entra com
    /// `size` de 18×18 *pontos* — é o tamanho em pontos, não em pixels, que faz o AppKit
    /// escolher a representação certa para a escala corrente.
    /// O mesmo símbolo, com o nome que o resto do app usa. `menuBarSymbol` continua
    /// existindo porque é o nome que a barra de menu sempre teve; `symbol` é o apelido
    /// para quem não é a barra (o `BrandMark`, que agora desenha ESTE arquivo em vez de
    /// uma reinterpretação em SwiftUI).
    static var symbol: NSImage? { menuBarSymbol }

    /// Que fatia da ALTURA do canvas do PNG o glifo realmente ocupa (o resto é margem
    /// transparente).
    ///
    /// Existe para `BrandMark(size:)` poder significar "a marca sai com esta altura", e
    /// não "a marca sai dentro de um quadrado deste tamanho" — a diferença entre as duas
    /// leituras é uns 25%, e é ela que fazia o símbolo parecer encolhido ao lado de um
    /// texto do mesmo corpo. Medida do arquivo, não cravada: se a marca for regerada com
    /// outra margem, o número acompanha sozinho.
    ///
    /// 0,74 é o valor do asset atual; o `1` do fallback só vale se a medição falhar, e aí
    /// o pior que acontece é o símbolo voltar a sair pequeno — nunca esticado.
    static let symbolHeightRatio: CGFloat = {
        guard let symbol,
              let rep = symbol.representations.max(by: { $0.pixelsHigh < $1.pixelsHigh }) as? NSBitmapImageRep,
              rep.pixelsHigh > 0
        else { return 1 }
        var top = rep.pixelsHigh, bottom = -1
        for y in 0..<rep.pixelsHigh {
            for x in 0..<rep.pixelsWide where (rep.colorAt(x: x, y: y)?.alphaComponent ?? 0) > 0.05 {
                top = min(top, y)
                bottom = max(bottom, y)
                break
            }
        }
        guard bottom >= top else { return 1 }
        return CGFloat(bottom - top + 1) / CGFloat(rep.pixelsHigh)
    }()

    static let menuBarSymbol: NSImage? = {
        let pointSize = NSSize(width: 18, height: 18)
        let reps: [NSImageRep] = ["MenuBarTemplate", "MenuBarTemplate@2x", "MenuBarTemplate@3x"]
            .compactMap { name in
                guard let url = AppResources.bundle.url(forResource: name, withExtension: "png"),
                      let data = try? Data(contentsOf: url),
                      let rep = NSBitmapImageRep(data: data)
                else { return nil }
                rep.size = pointSize
                return rep
            }
        guard !reps.isEmpty else { return nil }
        let image = NSImage(size: pointSize)
        reps.forEach(image.addRepresentation)
        image.isTemplate = true
        return image
    }()
}
