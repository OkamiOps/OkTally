import SwiftUI

/// Adicionar uma conta: colar uma chave, escolher pelo nome ou usar um login que já existe neste Mac.
struct AddAccountPanel: View {
    @ObservedObject var appModel: AppModel
    @ObservedObject var router: WindowRouter
    @ObservedObject var center: AccountsCenter
    var canClose = true

    @Environment(\.ok) private var ok
    @Environment(\.zoom) private var zoom
    @State private var query = ""
    /// A conta sendo ligada.
    @State private var chosen: String?

    var body: some View {
        SidePanel {
            FillingScroll {
                VStack(alignment: .leading, spacing: zoom(20)) {
                    if let chosen, let kind = AccountID.kind(of: chosen) { connecting(chosen, kind) } else { choosing }
                }
            }
        }
        .onAppear {
            center.findLocalLogins()
            if let kind = router.addingKind { choose(kind) }
            router.addingKind = nil
        }
        .onChange(of: router.addingKind) { _, kind in
            guard let kind else { return }
            choose(kind)
            router.addingKind = nil
        }
        .onChange(of: center.finished) { _, finished in
            guard let id = finished?.id, id == chosen else { return }
            chosen = nil
            query = ""
            router.open(id)
        }
    }

    private func close() {
        center.cancelDraft()
        chosen = nil
        router.isAdding = false
    }

    // MARK: - Escolher

    @ViewBuilder
    private var choosing: some View {
        HStack {
            Text(L("Adicionar conta")).okTitle(19).accessibilityAddTraits(.isHeader)
            Spacer()
            if canClose { OkIconButton(icon: .close, label: L("Fechar"), iconSize: 14, action: close) }
        }
        VStack(alignment: .leading, spacing: zoom(7)) {
            PanelTitle(L("Cole uma chave ou digite um nome"))
            OkField(placeholder: "sk-or-v1-…", text: $query, focusesOnAppear: true)
        }
        if AccountsCenter.looksLikeKey(query) {
            if let kind = AccountsCenter.kind(ofKey: query) { recognized(kind) } else { ambiguous }
        } else {
            let found = center.localLogins.filter { matches($0.kind) }
            if !found.isEmpty {
                VStack(alignment: .leading, spacing: zoom(4)) {
                    PanelTitle(L("Já logadas neste Mac"))
                    ForEach(found) { login in
                        HStack(spacing: zoom(11)) {
                            MarkView(mark: ProviderMark(kind: login.kind), size: 21, color: mark(login.kind))
                            VStack(alignment: .leading, spacing: 1) {
                                Text(login.kind.shortName).font(OkFont.text(13.5, 560))
                                Text(LF("Login do %@", login.source)).font(OkFont.text(12.5)).foregroundStyle(ok.ink2)
                            }
                            Spacer()
                            OkButton(title: L("Ligar"), solid: true, height: 28) { chosen = center.link(login) }
                        }
                        .frame(minHeight: zoom(48))
                        Rule()
                    }
                }
            }
            group(L("Entrar pelo navegador"), AccountsCenter.browserKinds)
            group(L("Com chave de API"), AccountsCenter.keyKinds)
            group(L("Trazer de um CLI"), AccountsCenter.importKinds.filter { kind in !found.contains { $0.kind == kind } })
            automatic(besides: found.map(\.kind))
        }
    }

    private func matches(_ kind: AccountKind) -> Bool {
        let text = query.trimmingCharacters(in: .whitespacesAndNewlines)
        return text.isEmpty || [kind.shortName, kind.rawValue].contains { $0.localizedCaseInsensitiveContains(text) }
    }

    private func mark(_ kind: AccountKind) -> Color { Color(usage: AccountPalette.color(of: kind).tone(dark: ok.isDark).mark) }

    @ViewBuilder
    private func group(_ title: String, _ kinds: [AccountKind]) -> some View {
        let shown = kinds.filter { matches($0) && !center.isTaken($0) }
        if !shown.isEmpty {
            VStack(alignment: .leading, spacing: zoom(9)) {
                PanelTitle(title)
                chips(shown, choose)
            }
        }
    }

    private func chips(_ kinds: [AccountKind], _ pick: @escaping (AccountKind) -> Void) -> some View {
        FlowRow(spacing: zoom(7), lineSpacing: zoom(7)) {
            ForEach(kinds, id: \.self) { kind in KindChip(kind: kind, color: mark(kind)) { pick(kind) } }
        }
    }

    /// Estes não se ligam daqui; aparecem quando o programa deles está logado.
    @ViewBuilder
    private func automatic(besides found: [AccountKind]) -> some View {
        let kinds = AccountsCenter.automaticKinds.filter { kind in !query.isEmpty && matches(kind) && !center.connected.contains(kind.rawValue) && !found.contains(kind) }
        ForEach(kinds, id: \.self) { kind in
            Text(kind == .copilot ? L("O Copilot aparece sozinho quando o gh CLI está logado neste Mac.") : L("O Devin aparece sozinho quando o Devin CLI está logado neste Mac."))
                .font(OkFont.text(13)).foregroundStyle(ok.ink2).fixedSize(horizontal: false, vertical: true)
        }
    }

    // MARK: - Chave colada

    private func recognized(_ kind: AccountKind) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(kind == .compatible ? L("Isso é o endereço de uma API.") : LF("Essa chave é do %@.", kind.shortName)).okTitle(16)
            Text(kind.usesTwoPartKey ? L("Falta a outra parte da credencial. Vou testar antes de guardar.") : L("Vou testar antes de guardar. Ela fica só no Keychain deste Mac.")).font(OkFont.text(13)).foregroundStyle(ok.ink2)
                .fixedSize(horizontal: false, vertical: true).padding(.top, zoom(5))
            OkButton(title: kind.usesTwoPartKey ? L("Continuar") : L("Testar e ligar"), solid: true) { connectKey(kind) }.padding(.top, zoom(13))
        }
        .padding(.horizontal, zoom(16))
        .padding(.vertical, zoom(15))
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 11, style: .continuous).fill(ok.raise2))
        .overlay(RoundedRectangle(cornerRadius: 11, style: .continuous).strokeBorder(ok.edge, lineWidth: 1))
    }

    private var ambiguous: some View {
        VStack(alignment: .leading, spacing: zoom(9)) {
            Text(L("Mais de um serviço usa chave assim. Qual é o seu?")).font(OkFont.text(13.5, 560)).fixedSize(horizontal: false, vertical: true)
            chips(AccountsCenter.keyKinds.filter { !center.isTaken($0) }, connectKey)
        }
    }

    private func connectKey(_ kind: AccountKind) {
        let id = center.add(kind)
        center.keys[id] = AccountsCenter.credential(pasted: query.trimmingCharacters(in: .whitespacesAndNewlines), for: kind)
        // A chave já está no campo dela, que é escondido.
        query = ""
        chosen = id
        center.saveKey(id)
    }

    // MARK: - Ligar

    private func choose(_ kind: AccountKind) {
        let isFirst = !appModel.accounts.contains { $0.kind == kind && center.connected.contains($0.id) }
        let id = center.add(kind)
        chosen = id
        // Sem nada para ler antes, o clique no nome já abre o navegador. O MiMo já tem janela própria.
        // Já se sabe que o Kiro está em outra conta: não há nada a perguntar.
        if kind == .kiro, appModel.kiroSwitch?.other != nil { center.signIn(id) }
        if isFirst, AccountsCenter.browserKinds.contains(kind), kind != .antigravity { center.signIn(id) }
    }

    @ViewBuilder
    private func connecting(_ id: String, _ kind: AccountKind) -> some View {
        HStack(spacing: zoom(10)) {
            OkIconButton(icon: .left, label: L("Voltar"), iconSize: 15) {
                center.cancel(id)
                center.cancelDraft()
                chosen = nil
            }
            .padding(.leading, zoom(-8))
            MarkView(mark: ProviderMark(kind: kind), size: 22, color: mark(kind))
            Text(kind.shortName).okTitle(19).accessibilityAddTraits(.isHeader)
            Spacer(minLength: 0)
            if canClose { OkIconButton(icon: .close, label: L("Fechar"), iconSize: 14, action: close) }
        }
        SignInSteps(appModel: appModel, center: center, id: id)
        let notes = notes(kind)
        if !notes.isEmpty {
            VStack(alignment: .leading, spacing: zoom(8)) {
                ForEach(notes, id: \.self) { Text($0).fixedSize(horizontal: false, vertical: true) }
                if let url = ProviderConnectionInfo.portal(for: kind) {
                    Link(L("Abrir o portal do provedor"), destination: url).underline().foregroundStyle(ok.ink2)
                }
            }
            .font(OkFont.text(12.5))
            .foregroundStyle(ok.ink3)
        }
    }

    private func notes(_ kind: AccountKind) -> [String] {
        let isAnother = appModel.accounts.contains { $0.kind == kind && center.connected.contains($0.id) }
        var notes: [String] = []
        if isAnother, !kind.usesAPIKey, kind != .kiro {
            notes.append(L("Entre com a outra conta. Se o navegador já estiver na conta atual, troque nele (ou use uma janela anônima) antes de autorizar."))
        }
        if kind == .codex { notes.append(L("O login do Codex usa a porta 1455: feche o Codex CLI se ele estiver entrando ao mesmo tempo.")) }
        if kind == .cursor { notes.append(L("Sessão própria do OkTally: trocar de conta no Cursor não muda esta.")) }
        if let note = ProviderConnectionInfo.note(for: kind) { notes.append(note) }
        if kind.usesAPIKey { notes.append(L("A chave fica só no Keychain deste Mac.")) }
        if isAnother { notes.append(L("Se for a mesma conta, nada é adicionado.")) }
        return notes
    }
}

private struct KindChip: View {
    let kind: AccountKind
    let color: Color
    let action: () -> Void

    @Environment(\.ok) private var ok
    @Environment(\.zoom) private var zoom
    @State private var isHovering = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: zoom(7)) {
                MarkView(mark: ProviderMark(kind: kind), size: 15, color: color)
                Text(kind.shortName).font(OkFont.text(13, 540)).lineLimit(1)
            }
            .fixedSize()
            .padding(.leading, zoom(9))
            .padding(.trailing, zoom(11))
            .frame(height: zoom(30))
            .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(isHovering ? ok.raise2 : ok.track))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { isHovering = $0 }
    }
}
