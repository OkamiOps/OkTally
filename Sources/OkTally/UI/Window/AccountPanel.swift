import SwiftUI

/// A conta escolhida: login, apelido, cor, avisos e chave.
struct AccountPanel: View {
    @ObservedObject var appModel: AppModel
    @ObservedObject var router: WindowRouter
    @ObservedObject var center: AccountsCenter
    let lane: AccountLane
    let moment: Moment

    @Environment(\.ok) private var ok
    @Environment(\.zoom) private var zoom
    @State private var nickname = ""
    @State private var isRemoving = false

    private var kind: AccountKind? { lane.kind }
    /// O GrokBot não tem login, apelido nem remoção próprios.
    private var followsCursor: Bool { kind == .grokbot }

    var body: some View {
        SidePanel {
            FillingScroll {
                VStack(alignment: .leading, spacing: zoom(20)) {
                    header
                    if center.needsStep(lane) { SignInSteps(appModel: appModel, center: center, id: lane.id) } else if lane.isQuiet { trouble }
                    if followsCursor {
                        note(L("Segue a conta do Cursor: login, apelido e remoção ficam nela."), action: L("Ver o Cursor")) { router.open(AccountID.owner(of: lane.id)) }
                    } else {
                        name
                    }
                    AccountColors(appModel: appModel, id: lane.id)
                    warnings
                    if let kind { AccountExtras(appModel: appModel, center: center, id: lane.id, kind: kind, showsKey: kind.usesAPIKey && !center.needsStep(lane)) }
                    Spacer(minLength: 0)
                    if !followsCursor { actions }
                }
            }
        }
        .onAppear { nickname = center.account(lane.id)?.nickname ?? "" }
    }

    private var header: some View {
        HStack(spacing: zoom(12)) {
            MarkView(mark: lane.mark, size: 28, color: appModel.tone(lane.id, ok).mark).opacity(lane.needsLogin ? 0.5 : 1)
            VStack(alignment: .leading, spacing: zoom(2)) {
                Text(lane.name).okTitle(19).inOneLine().accessibilityAddTraits(.isHeader)
                Text([lane.plan.map { LF("Plano %@", $0) }, AccountConnection.text(lane.id)].compactMap { $0 }.joined(separator: ", "))
                    .font(OkFont.text(13)).foregroundStyle(ok.ink2).lineLimit(2)
            }
        }
    }

    /// Por que não há leitura, nas palavras do provedor.
    private var trouble: some View {
        VStack(alignment: .leading, spacing: zoom(10)) {
            Text(appModel.errorsByProvider[lane.id] ?? L("A leitura de agora não veio.")).font(OkFont.text(13)).foregroundStyle(ok.ink2)
                .fixedSize(horizontal: false, vertical: true)
            FlowRow(spacing: zoom(8), lineSpacing: zoom(8)) {
                OkButton(title: L("Tentar de novo")) { appModel.readNow(lane.id) }
                if let kind, center.canSignIn(lane.id) { OkButton(title: SignInSteps.action(kind)) { center.signIn(lane.id) } }
            }
        }
    }

    private var name: some View {
        VStack(alignment: .leading, spacing: zoom(7)) {
            PanelTitle(L("Apelido"))
            OkField(placeholder: L("Por exemplo, Trabalho"), text: $nickname)
                .onChange(of: nickname) { appModel.renameAccount(id: lane.id, nickname: nickname) }
        }
    }

    @ViewBuilder
    private var warnings: some View {
        let cuts = appModel.alerts.cuts
        let kinds: [(AlertKind, String)] = lane.isBalanceOnly
            ? [(.balance, LF("Quando o saldo ficar abaixo de %@", MoneyText.short(Decimal(appModel.alerts.lowBalance))))]
            : lane.main == nil ? [] : [(.pace, L("Quando não for chegar até a renovação")), (.low, LF("Quando restar %d%% e %d%%", cuts.first, cuts.last)), (.back, L("Quando a cota voltar"))]
        if !kinds.isEmpty {
            VStack(alignment: .leading, spacing: zoom(4)) {
                PanelTitle(L("Avisos desta conta"))
                ForEach(kinds, id: \.0) { kind, text in
                    HStack(spacing: zoom(14)) {
                        Text(text).font(OkFont.text(13.5)).fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 0)
                        OkSwitch(label: text, isOn: appModel.alerts.allows(kind, lane.id)) { appModel.alerts.toggle(kind, for: lane.id) }
                    }
                    .padding(.vertical, zoom(5))
                    .frame(minHeight: zoom(42))
                    Rule()
                }
            }
        }
    }

    @ViewBuilder
    private var actions: some View {
        if isRemoving {
            VStack(alignment: .leading, spacing: zoom(10)) {
                Text(farewell)
                    .font(OkFont.text(13)).foregroundStyle(ok.ink2).fixedSize(horizontal: false, vertical: true)
                HStack(spacing: zoom(8)) {
                    OkButton(title: L("Remover de vez"), solid: true) {
                        isRemoving = false
                        center.remove(lane.id)
                    }
                    OkButton(title: L("Cancelar")) { isRemoving = false }
                }
            }
        } else {
            FlowRow(spacing: zoom(8), lineSpacing: zoom(8)) {
                if let kind, AccountKind.addableKinds.contains(kind) { OkButton(title: L("Outra conta"), icon: .plus) { router.add(kind) } }
                if center.canSignOut(lane.id) {
                    OkButton(title: L("Sair")) {
                        // Continua aberta, com o botão de entrar de novo.
                        router.open(lane.id)
                        center.signOut(lane.id)
                    }
                }
                if AccountRemoval.canRemove(lane.id) { OkButton(title: L("Remover")) { isRemoving = true } }
            }
        }
    }

    /// O que se perde. O login de outro programa não é nosso para apagar.
    private var farewell: String {
        guard let kind, kind.readsAnApp, AccountID.isLegacy(lane.id) else {
            return L("Remove a conta, o histórico dela e a credencial guardada neste Mac. Não dá para desfazer.")
        }
        return LF("Remove a conta e o histórico dela do OkTally. O seu login no %@ continua como está, e ela volta por Adicionar conta.", kind.shortName)
    }

    private func note(_ text: String, action: String, perform: @escaping () -> Void) -> some View {
        VStack(alignment: .leading, spacing: zoom(10)) {
            Text(text).font(OkFont.text(13)).foregroundStyle(ok.ink2).fixedSize(horizontal: false, vertical: true)
            OkButton(title: action, action: perform)
        }
    }
}

struct PanelTitle: View {
    let text: String

    init(_ text: String) { self.text = text }

    var body: some View { Text(text).font(OkFont.text(13, 560)).accessibilityAddTraits(.isHeader) }
}

/// As cores prontas, e o seletor do Mac para qualquer outra.
private struct AccountColors: View {
    @ObservedObject var appModel: AppModel
    let id: String

    @Environment(\.ok) private var ok
    @Environment(\.zoom) private var zoom

    var body: some View {
        let paint = appModel.display.paints[id]
        VStack(alignment: .leading, spacing: zoom(11)) {
            HStack {
                PanelTitle(L("Cor"))
                Spacer()
                if paint != nil { link(L("Voltar à original")) { appModel.display.paints[id] = nil } }
                link(L("Outra…")) { ColorPick.shared.open(appModel.accountTone(id, dark: true).strong) { appModel.display.paints[id] = .custom($0) } }
            }
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 0), count: 7), alignment: .leading, spacing: zoom(13)) {
                ForEach(AccountSwatch.allCases) { swatch in
                    let isOn = swatch == current(paint)
                    Button { appModel.display.paints[id] = .swatch(swatch) } label: {
                        Circle().fill(Color(usage: swatch.color.tone(dark: ok.isDark).strong)).frame(width: zoom(22), height: zoom(22))
                            .overlay { if isOn { Circle().strokeBorder(ok.ink, lineWidth: 1.5).padding(zoom(-4)) } }
                            .frame(maxWidth: .infinity)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .help(swatch.name)
                    .accessibilityLabel(swatch.name)
                    .accessibilityAddTraits(isOn ? .isSelected : [])
                }
            }
            .padding(.horizontal, zoom(-6))
        }
    }

    /// Sem escolha, a cor pronta que é igual à de nascença, se houver.
    private func current(_ paint: AccountPaint?) -> AccountSwatch? {
        switch paint {
        case .swatch(let swatch): return swatch
        case .custom: return nil
        case nil:
            guard let kind = AccountID.kind(of: id) else { return nil }
            let own = AccountPalette.color(of: kind, ordinal: AccountDirectory(accounts: appModel.accounts).ordinal(of: id) ?? 1)
            return AccountSwatch.allCases.first { $0.color == own }
        }
    }

    private func link(_ title: String, action: @escaping () -> Void) -> some View {
        Button(title, action: action).buttonStyle(.plain).font(OkFont.text(12.5)).underline().foregroundStyle(ok.ink2)
    }
}

/// O que só existe em alguns provedores: a chave, a região, a estimativa e onde ver o resto.
private struct AccountExtras: View {
    @ObservedObject var appModel: AppModel
    @ObservedObject var center: AccountsCenter
    let id: String
    let kind: AccountKind
    let showsKey: Bool

    @Environment(\.ok) private var ok
    @Environment(\.zoom) private var zoom

    var body: some View {
        if showsKey {
            VStack(alignment: .leading, spacing: zoom(7)) {
                PanelTitle(L("Chave de API"))
                KeyEntry(center: center, id: id, kind: kind)
            }
        }
        if kind == .mimo, !center.isConnected(id) { mimoEstimate }
        let notes = [appModel.snapshotsByProvider[id]?.connectionNote, ProviderConnectionInfo.about(id)].compactMap { $0 }
        if !notes.isEmpty || ProviderConnectionInfo.portal(for: kind) != nil {
            VStack(alignment: .leading, spacing: zoom(6)) {
                ForEach(notes, id: \.self) { Text($0).fixedSize(horizontal: false, vertical: true) }
                if let url = ProviderConnectionInfo.portal(for: kind) {
                    Link(L("Abrir o portal do provedor"), destination: url).underline().foregroundStyle(ok.ink2)
                }
            }
            .font(OkFont.text(12.5))
            .foregroundStyle(ok.ink3)
        }
    }

    /// Sem sessão, a franquia e o gasto digitados viram uma estimativa.
    private var mimoEstimate: some View {
        VStack(alignment: .leading, spacing: zoom(7)) {
            PanelTitle(L("Estimativa à mão, sem login"))
            HStack(spacing: zoom(8)) {
                OkField(placeholder: L("Franquia"), text: $center.mimoAllowance, onCommit: center.saveMiMoEstimate)
                OkField(placeholder: L("Já usados"), text: $center.mimoUsed, onCommit: center.saveMiMoEstimate)
            }
        }
    }
}
