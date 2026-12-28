import SwiftUI

/// Itens em fila que trocam de lugar arrastando. O arrastado segue o mouse e os outros deslizam.
struct Reorderable<Item: Identifiable, Row: View>: View where Item.ID == String {
    /// Na ordem em que aparecem agora.
    let items: [Item]
    let axis: Axis
    /// O tamanho de cada item na direção da fila, já no tamanho escolhido.
    let step: CGFloat
    /// O arrastado passou por cima de alguém: a ordem nova, inteira.
    let move: ([String]) -> Void
    /// Pegou (`true`) ou soltou.
    var hold: (Bool) -> Void = { _ in }
    @ViewBuilder let row: (Item, _ isHeld: Bool) -> Row

    private struct Drag: Equatable {
        let id: String
        let start: Int
        var offset: CGFloat
    }

    @State private var drag: Drag?

    var body: some View {
        // Fora de ordem de propósito: no documento cada item fica sempre no mesmo lugar, e só a
        // posição muda. É isso que faz os outros deslizarem em vez de piscar.
        let places = Dictionary(items.enumerated().map { ($1.id, $0) }, uniquingKeysWith: { a, _ in a })
        ZStack(alignment: .topLeading) {
            ForEach(items.sorted { $0.id < $1.id }) { item in
                let held = drag?.id == item.id, index = places[item.id] ?? 0
                let place = held ? limited(CGFloat(drag!.start) * step + drag!.offset) : CGFloat(index) * step
                row(item, held)
                    .offset(x: axis == .horizontal ? place : 0, y: axis == .vertical ? place : 0)
                    .animation(held ? nil : .spring(response: 0.32, dampingFraction: 0.86), value: place)
                    .zIndex(held ? 1 : 0)
                    .simultaneousGesture(gesture(item.id, index))
                    .accessibilityAction(named: Text(L("Mover para antes"))) { shift(item.id, -1) }
                    .accessibilityAction(named: Text(L("Mover para depois"))) { shift(item.id, 1) }
            }
        }
        .frame(width: axis == .horizontal ? CGFloat(items.count) * step : nil,
               height: axis == .vertical ? CGFloat(items.count) * step : nil, alignment: .topLeading)
    }

    private func limited(_ place: CGFloat) -> CGFloat { min(CGFloat(items.count - 1) * step + 6, max(-6, place)) }

    private func gesture(_ id: String, _ index: Int) -> some Gesture {
        DragGesture(minimumDistance: 5, coordinateSpace: .global)
            .onChanged { value in
                guard items.count > 1 else { return }
                let offset = axis == .horizontal ? value.translation.width : value.translation.height
                if drag == nil { hold(true) }
                let current = drag ?? Drag(id: id, start: index, offset: 0)
                guard current.id == id else { return }
                drag = Drag(id: id, start: current.start, offset: offset)
                let target = min(items.count - 1, max(0, current.start + Int((offset / step).rounded())))
                if let from = items.firstIndex(where: { $0.id == id }), from != target { move(moved(from, to: target)) }
            }
            .onEnded { _ in
                guard drag?.id == id else { return }
                withAnimation(.spring(response: 0.28, dampingFraction: 0.86)) { drag = nil }
                hold(false)
            }
    }

    private func moved(_ from: Int, to target: Int) -> [String] {
        var ids = items.map(\.id)
        ids.insert(ids.remove(at: from), at: target)
        return ids
    }

    private func shift(_ id: String, _ by: Int) {
        guard let from = items.firstIndex(where: { $0.id == id }), items.indices.contains(from + by) else { return }
        hold(true)
        move(moved(from, to: from + by))
        hold(false)
    }
}

/// Arrastar contas em qualquer lista: a ordem é uma só, e dá para desfazer.
@MainActor
struct AccountMover {
    let appModel: AppModel

    func move(_ ids: [String]) { appModel.arrange(ids) }

    /// Guarda a ordem ao pegar, oferece desfazer ao soltar.
    func hold(_ holding: Bool, before: Binding<([String], AccountSort)?>) {
        if holding {
            before.wrappedValue = (appModel.orderedProviders.map(\.id), appModel.accountSort)
        } else if let was = before.wrappedValue {
            appModel.offerUndo(of: was.0, was.1)
            before.wrappedValue = nil
        }
    }
}

/// Em que ordem as contas aparecem: "Minha ordem", "Acaba antes"…
struct SortTabs: View {
    @ObservedObject var appModel: AppModel
    /// "Ordenar", onde nada em volta diz para que elas servem.
    var isNamed = true
    /// Do tamanho dos outros controles de uma tela, e não de um menu.
    var isLarge = false

    @Environment(\.ok) private var ok
    @Environment(\.zoom) private var zoom

    var body: some View {
        if isNamed {
            // Sem lugar para tudo, sai o nome.
            ViewThatFits(in: .horizontal) {
                HStack(spacing: zoom(10)) {
                    Text(L("Ordenar")).font(OkFont.text(isLarge ? 13 : 12)).foregroundStyle(ok.ink2).fixedSize().accessibilityHidden(true)
                    options
                }
                options
            }
        } else {
            options
        }
    }

    private var options: some View {
        OkSegmented(label: L("Ordem das contas"), options: AccountSort.allCases.map { .init($0, $0.title, grip: $0 == .mine) }, selection: appModel.accountSort,
                    height: isLarge ? 26 : 24, padding: isLarge ? 12 : 8, size: isLarge ? 13 : 12, radius: isLarge ? 9 : 8) { appModel.sortAccounts(by: $0) }
    }
}

/// Aparece por alguns segundos depois de uma mudança na ordem.
struct UndoButton: View {
    @ObservedObject var appModel: AppModel
    var height: CGFloat = 26
    var size: CGFloat = 12.5

    var body: some View {
        if appModel.orderToRestore != nil {
            OkButton(title: L("Desfazer"), solid: true, height: height, padding: 11, size: size) { appModel.undoOrder() }
                .transition(.opacity.combined(with: .offset(y: 3)))
        }
    }
}
