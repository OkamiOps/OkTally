import SwiftUI

/// Todas as contas: como cada uma entra, qual cota vale e onde ela aparece.
struct AccountsScreen: View {
    @ObservedObject var appModel: AppModel
    @ObservedObject var router: WindowRouter
    @ObservedObject var center: AccountsCenter
    let moment: Moment

    @Environment(\.zoom) private var zoom
    @State private var orderBefore: ([String], AccountSort)?

    var body: some View {
        let rows = appModel.accountRows(keeping: center.left, now: moment.now), broken = rows.filter(\.needsLogin)
        // Quem acabou de sair continua à vista, mas não é mais uma conta ligada nem um problema.
        let counted = rows.filter { !center.left.contains($0.id) }
        let fine = appModel.accountSort.sorted(rows.filter { !$0.needsLogin })
        let selected = rows.first { $0.id == router.account } ?? broken.first ?? fine.first
        VStack(alignment: .leading, spacing: zoom(12)) {
            HStack(spacing: zoom(8)) {
                ScreenTitle(Self.title(counted.count, broken: counted.count(where: \.needsLogin), quiet: counted.count(where: \.isQuiet)))
                Spacer(minLength: zoom(20))
                UndoButton(appModel: appModel, height: 32, size: 13)
                OkButton(title: L("Adicionar conta"), icon: .plus, solid: true, height: 32, padding: 13) { router.add() }
            }
            .frame(minHeight: zoom(40))
            .padding(.horizontal, zoom(10))
            .animation(.easeOut(duration: 0.2), value: appModel.orderToRestore == nil)
            HStack(alignment: .top, spacing: zoom(22)) {
                GeometryReader { table(broken, fine, router.isAdding ? nil : selected?.id, Columns(width: $0.size.width, zoom)) }
                if router.isAdding || selected == nil {
                    AddAccountPanel(appModel: appModel, router: router, center: center, canClose: selected != nil)
                } else if let selected {
                    AccountPanel(appModel: appModel, router: router, center: center, lane: selected, moment: moment).id(selected.id)
                }
            }
        }
        .padding(.top, zoom(10))
        .padding(.horizontal, zoom(22))
        .padding(.bottom, zoom(22))
    }

    static func title(_ count: Int, broken: Int, quiet: Int = 0) -> String {
        switch (count, broken, quiet) {
        case (0, _, _): return L("Nenhuma conta ligada ainda.")
        case (1, 0, 0): return L("Uma conta, em dia.")
        case (1, 0, _): return L("Uma conta, sem leitura agora.")
        case (1, _, _): return L("Uma conta, e ela precisa de você.")
        case (_, 0, 0): return LF("%d contas, todas em dia.", count)
        case (_, 0, 1): return LF("%d contas, uma sem leitura agora.", count)
        case (_, 0, _): return LF("%d contas, %d sem leitura agora.", count, quiet)
        case (_, 1, _): return LF("%d contas, uma precisa de você.", count)
        default: return LF("%d contas, %d precisam de você.", count, broken)
        }
    }

    /// As larguras da tabela, iguais no cabeçalho e nas linhas.
    fileprivate struct Columns {
        let quota, mark, gap, lead, tail: CGFloat
        let account: CGFloat
        let via: CGFloat

        /// Numa janela estreita sai "Como entra", que o painel ao lado também diz.
        init(width: CGFloat, _ zoom: Zoom) {
            (quota, mark, gap, lead, tail) = (zoom(138), zoom(42), zoom(11), zoom(26), zoom(10))
            let rest = width - quota - 3 * mark - 4 * gap - lead - tail
            via = rest < zoom(330) ? 0 : max(zoom(118), (rest - gap) * 0.42 / 1.42)
            account = max(zoom(120), via == 0 ? rest : rest - gap - via)
        }
    }

    private func table(_ broken: [AccountLane], _ fine: [AccountLane], _ selected: String?, _ columns: Columns) -> some View {
        VStack(spacing: 0) {
            TableHead(columns: columns)
            Rule()
            ScrollView(showsIndicators: false) {
                VStack(spacing: 0) {
                    ForEach(broken) { lane in row(lane, columns, isSelected: lane.id == selected, isHeld: false, canMove: false) }
                    Reorderable(items: fine, axis: .vertical, step: zoom(AccountRowView.height), move: { appModel.arrange($0) }) { holding in
                        AccountMover(appModel: appModel).hold(holding, before: $orderBefore)
                    } row: { lane, isHeld in
                        row(lane, columns, isSelected: lane.id == selected, isHeld: isHeld, canMove: fine.count > 1)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
    }

    private func row(_ lane: AccountLane, _ columns: Columns, isSelected: Bool, isHeld: Bool, canMove: Bool) -> some View {
        AccountRowView(appModel: appModel, center: center, lane: lane, moment: moment, columns: columns, isSelected: isSelected, isHeld: isHeld, canMove: canMove,
                       open: { router.open(lane.id) },
                       signIn: {
                           router.open(lane.id)
                           center.signIn(lane.id)
                       })
    }
}

extension AccountLane {
    /// Só volta a funcionar se a pessoa entrar de novo.
    var needsLogin: Bool { if case .signedOut = state { true } else { false } }

    /// Ligada, mas sem leitura agora: nunca leu, ou a última já é velha.
    var isQuiet: Bool {
        switch state {
        case .failed, .stale: return true
        default: return false
        }
    }
}

private struct TableHead: View {
    let columns: AccountsScreen.Columns
    @Environment(\.ok) private var ok
    @Environment(\.zoom) private var zoom

    var body: some View {
        HStack(spacing: columns.gap) {
            Text(L("Conta")).padding(.leading, zoom(33)).frame(width: columns.account, alignment: .leading)
            if columns.via > 0 { Text(L("Como entra")).frame(width: columns.via, alignment: .leading) }
            Text(L("Cota principal")).frame(width: columns.quota, alignment: .leading)
            ForEach([L("Menu"), L("Ilha"), L("Barra")], id: \.self) { Text($0).frame(width: columns.mark) }
        }
        .font(OkFont.text(12.5))
        .foregroundStyle(ok.ink3)
        .padding(.leading, columns.lead)
        .padding(.trailing, columns.tail)
        .padding(.bottom, zoom(7))
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityHidden(true)
    }
}

private struct AccountRowView: View {
    static let height: CGFloat = 49

    @ObservedObject var appModel: AppModel
    @ObservedObject var center: AccountsCenter
    let lane: AccountLane
    let moment: Moment
    let columns: AccountsScreen.Columns
    let isSelected: Bool
    let isHeld: Bool
    let canMove: Bool
    let open: () -> Void
    let signIn: () -> Void

    @Environment(\.ok) private var ok
    @Environment(\.zoom) private var zoom

    var body: some View {
        HStack(spacing: columns.gap) {
            who.frame(width: columns.account, alignment: .leading)
            if columns.via > 0 {
                Text(via).font(OkFont.text(13)).foregroundStyle(lane.needsLogin ? ok.bad : ok.ink2).lineLimit(2).frame(width: columns.via, alignment: .leading)
            }
            quota.frame(width: columns.quota, alignment: .leading)
            if lane.needsLogin || lane.main != nil || lane.balance != nil {
                mark(appModel.isShown(lane.id), on: L("Tirar %@ do menu"), off: L("Pôr %@ no menu")) { appModel.setShown(lane.id, !appModel.isShown(lane.id)) }
                mark(appModel.isOn(.island, lane.id), isFull: appModel.display.island.isFull, on: L("Tirar %@ da ilha"), off: L("Pôr %@ na ilha")) { appModel.toggle(lane.id, on: .island) }
                mark(appModel.isOn(.bar, lane.id), isFull: appModel.display.bar.isFull, on: L("Tirar %@ da barra"), off: L("Pôr %@ na barra")) { appModel.toggle(lane.id, on: .bar) }
            }
        }
        .padding(.leading, columns.lead)
        .padding(.trailing, columns.tail)
        .frame(maxWidth: .infinity, alignment: .leading)
        .frame(height: zoom(Self.height))
        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(isHeld ? ok.raise2 : isSelected ? ok.raise : ok.bg))
        .overlay(alignment: .leading) { if canMove { Grip(height: 14).opacity(isSelected ? 0.95 : 0.4).frame(width: columns.lead) } }
        .contentShape(Rectangle())
        .onTapGesture(perform: open)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(lane.name)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityAction(named: Text(L("Abrir")), open)
    }

    private var who: some View {
        HStack(spacing: zoom(12)) {
            MarkView(mark: lane.mark, size: 21, color: appModel.tone(lane.id, ok).mark).opacity(lane.needsLogin ? 0.4 : 1)
            VStack(alignment: .leading, spacing: 1) {
                Text(lane.name).font(OkFont.text(14, 560)).inOneLine()
                let isProblem = columns.via == 0 && lane.needsLogin
                let detail = isProblem ? via : [lane.plan, center.account(AccountID.owner(of: lane.id))?.email].compactMap { $0 }.joined(separator: ", ")
                if !detail.isEmpty { Text(detail).font(OkFont.text(12.5)).foregroundStyle(isProblem ? ok.bad : ok.ink2).lineLimit(1).truncationMode(isProblem ? .tail : .middle) }
            }
        }
    }

    private var via: String {
        if case .signedOut(let since) = lane.state {
            if lane.kind?.usesAPIKey == true { return center.hasSavedKey(lane.id) ? L("A chave foi recusada") : L("Sem chave") }
            return since.map { LF("O login caiu. Última leitura: %@", moment.past($0)) } ?? L("Sem login")
        }
        let text = AccountConnection.text(lane.id), via = text.prefix(1).uppercased() + text.dropFirst()
        if case .stale(let since) = lane.state { return "\(via), \(LF("lida %@", moment.ago(since)))" }
        return via
    }

    @ViewBuilder
    private var quota: some View {
        if lane.needsLogin {
            OkButton(title: lane.kind?.usesAPIKey == true ? L("Trocar a chave") : L("Entrar de novo"), solid: true, height: 28, padding: 11, action: signIn)
        } else if lane.quotas.count > 1, let main = lane.main {
            MainQuotaPicker(lane: lane, main: main) { appModel.setPrimaryWindow(providerId: lane.id, windowLabel: $0) }
        } else {
            Text(lane.main?.title ?? lane.balance ?? Sentences(moment).status(lane).text)
                .font(OkFont.text(13, lane.main == nil && lane.balance != nil ? 570 : 400))
                .foregroundStyle(lane.main == nil && lane.balance != nil ? ok.ink : ok.ink2)
                .lineLimit(2)
                .padding(.leading, zoom(12))
        }
    }

    private func mark(_ isOn: Bool, isFull: Bool = false, on: String, off: String, toggle: @escaping () -> Void) -> some View {
        let label = String(format: isOn ? on : off, lane.name), blocked = isFull && !isOn
        return Button(action: toggle) {
            CheckMark(isOn: isOn, size: 18).frame(width: zoom(40), height: zoom(40)).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(blocked)
        .opacity(blocked ? 0.4 : 1)
        .help(blocked ? L("Cabem quatro. Tire uma para pôr outra.") : label)
        .accessibilityLabel(label)
        .accessibilityAddTraits(isOn ? .isSelected : [])
        .frame(width: columns.mark)
    }
}

/// Qual cota fala pela conta. Duas viram abas; mais do que isso, um menu.
struct MainQuotaPicker: View {
    let lane: AccountLane
    let main: Quota
    let pick: (String) -> Void

    @Environment(\.ok) private var ok
    @Environment(\.zoom) private var zoom

    var body: some View {
        let quotas = lane.quotas
        if quotas.count == 2 {
            OkSegmented(label: L("Cota principal"), options: quotas.map { .init($0.label, $0.title(among: quotas)) }, selection: main.label, height: 24, padding: 9, size: 12.5, radius: 8, pick: pick)
        } else {
            Menu {
                ForEach(quotas) { quota in
                    Button { pick(quota.label) } label: {
                        if quota.label == main.label { Label(quota.title, systemImage: "checkmark") } else { Text(quota.title) }
                    }
                }
            } label: {
                HStack(spacing: zoom(5)) {
                    Text(main.title).font(OkFont.text(12.5, 550)).inOneLine()
                    IconView(icon: .down, size: 11, weight: 2)
                }
                .padding(.horizontal, zoom(10))
                .frame(height: zoom(26))
                .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(ok.track))
                .contentShape(Rectangle())
            }
            .menuStyle(.button)
            .buttonStyle(.plain)
            .accessibilityLabel(L("Cota principal"))
        }
    }
}
