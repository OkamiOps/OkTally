import SwiftUI

// A ilha num Mac com recorte: o `DynamicNotchKit` cuida da janela e da curva, e daqui sai o conteúdo.

/// Um lado do recorte. As contas se dividem entre os dois, na ordem.
struct NotchCompactSide: View {
    enum Side { case leading, trailing }

    /// Observa o modelo em vez de receber o valor pronto: o `DynamicNotch` guarda o conteúdo UMA vez,
    /// na criação do painel, e um valor passado por cópia congelaria no número daquele momento.
    @ObservedObject var appModel: AppModel
    let side: Side
    @ObservedObject private var span = NotchBarSpan.shared

    private var ok: OkInk { IslandInk.ok }
    /// Recorte, só a tela do Mac tem.
    private var zoom: Zoom { appModel.display.zoom(on: .mac) }

    var body: some View {
        TimelineView(.periodic(from: .now, by: 30)) { timeline in
            let moment = Moment(now: timeline.date), setup = appModel.display.island, all = appModel.surfaceItems(.island)
            let half = (all.count + 1) / 2, mine = side == .leading ? Array(all.prefix(half)) : Array(all.dropFirst(half))
            HStack(spacing: zoom(14)) {
                if let news = appModel.islandNews {
                    if side == .leading { MarkView(mark: news.mark, size: 17, color: appModel.tone(news.accountId, ok).mark) } else {
                        Text(verbatim: news.left.map { "\($0)" } ?? "!").okNumber(16, 590).foregroundStyle(news.isAlarm ? ok.bad : ok.ink)
                    }
                } else {
                    ForEach(mine) { item in
                        SurfaceItemView(item: item, tone: appModel.tone(item.lane.id, left: item.quota?.course.left, ok), look: setup.look,
                                        // Ao lado da câmera não cabe a hora, a não ser que se peça.
                                        ending: setup.ending == .always ? .always : .never, moment: moment, barWidth: Self.barWidth(all.count))
                    }
                    if all.isEmpty, side == .leading { BrandMark(size: 13).foregroundStyle(ok.ink) }
                }
            }
            .environment(\.colorScheme, .dark)
            .measuringNotchSpan(side == .leading ? \.leading : \.trailing)
            // O lado esquerdo desenha a linha INTEIRA, de ponta a ponta (ver `NotchBarSpan`).
            .overlay(alignment: .bottomLeading) {
                if side == .leading, setup.look == .edge, let first = all.first, let quota = first.quota, span.width > 0 {
                    GaugeBar(reading: GaugeReading(quota.course.at(0)), tone: appModel.tone(first.lane.id, left: quota.course.left, ok),
                             height: NotchBarSpan.thickness, track: IslandInk.track)
                        // A grossura vem do recorte físico, que não muda de tamanho.
                        .environment(\.zoom, Zoom())
                        .frame(width: span.width)
                        // Empurrada para dentro da prateleira, ABAIXO do recorte físico: é lá que
                        // existem pixels de ponta a ponta.
                        .offset(y: NotchBarSpan.reservedBottomInset + span.compactShelf - NotchBarSpan.bottomGap)
                }
            }
        }
        .zoomed(appModel, on: .mac)
    }

    static func barWidth(_ count: Int) -> CGFloat { [64, 64, 52, 34, 34][min(4, max(0, count))] }
}

/// Onde a linha de ponta a ponta começa e termina, em coordenadas da janela.
///
/// O painel fechado chega até nós PARTIDO EM DOIS: o `DynamicNotchKit` desenha os dois lados como views
/// irmãs, com o recorte entre elas, e nenhuma sabe onde a outra acaba. Uma linha contínua precisa
/// exatamente dessa medida, e por isso cada lado publica o próprio retângulo aqui.
@MainActor
final class NotchBarSpan: ObservableObject {
    static let shared = NotchBarSpan()

    /// Traço, não layout: abaixo de 2 pt some na curva do painel, acima de 3 vira outra barra.
    nonisolated static let thickness: CGFloat = 2.5
    /// O respiro que o `DynamicNotchKit` reserva embaixo do conteúdo compacto.
    static let reservedBottomInset: CGFloat = 8
    /// Encostar de fato na borda faria a linha entrar na curva do canto, que a cortaria.
    nonisolated static let bottomGap: CGFloat = 3

    @Published var leading: CGRect = .zero
    @Published var trailing: CGRect = .zero
    /// Quanto o painel desce abaixo do recorte físico NESTA tela e neste modo (`NotchPhysicalCutout.shelf`).
    @Published var compactShelf: CGFloat = 0

    /// Zero enquanto ninguém mediu, e aí nada é desenhado.
    var width: CGFloat { max(0, trailing.maxX - leading.minX) }
}

private extension View {
    func measuringNotchSpan(_ key: ReferenceWritableKeyPath<NotchBarSpan, CGRect>) -> some View {
        onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { rect in NotchBarSpan.shared[keyPath: key] = rect }
    }
}

/// A lista aberta embaixo do recorte.
struct NotchExpandedView: View {
    @ObservedObject var appModel: AppModel
    let onOpen: (String?) -> Void
    let onAdjust: () -> Void
    let onHold: (Bool) -> Void

    var body: some View {
        TimelineView(.periodic(from: .now, by: 30)) { timeline in
            IslandOpen(appModel: appModel, moment: Moment(now: timeline.date), open: { onOpen($0) }, adjust: onAdjust, holding: onHold)
        }
        .zoomed(appModel, on: .mac)
        .inAppLanguage(appModel)
    }
}
