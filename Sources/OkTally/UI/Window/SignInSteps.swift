import SwiftUI

/// Em que ponto o login de uma conta está, e o que fazer agora. Serve à conta nova e à que caiu.
struct SignInSteps: View {
    @ObservedObject var appModel: AppModel
    @ObservedObject var center: AccountsCenter
    let id: String

    @Environment(\.ok) private var ok
    @Environment(\.zoom) private var zoom

    private var kind: AccountKind? { AccountID.kind(of: id) }
    private var message: AccountsCenter.Message? { center.messages[id] }

    var body: some View {
        VStack(alignment: .leading, spacing: zoom(12)) {
            if center.claudeSessions[id] != nil {
                claudeCode
            } else if let code = center.deviceCodes[id] {
                deviceCode(code.userCode, code.verificationURL)
            } else if let code = center.kimiCodes[id] {
                deviceCode(code.userCode, code.verificationURL)
            } else if let kind {
                if kind.usesAPIKey { KeyEntry(center: center, id: id, kind: kind) } else if center.isBusy(id) { waiting } else { start(kind) }
            }
            // Na chave de API, quem mostra a mensagem é o próprio campo.
            if kind?.usesAPIKey != true, let message, message.isProblem || !center.isBusy(id) { text(message.text, isProblem: message.isProblem) }
        }
    }

    // MARK: - Começar

    @ViewBuilder
    private func start(_ kind: AccountKind) -> some View {
        if let how = Self.elsewhere(id) {
            text(how)
            OkButton(title: L("Tentar de novo")) { appModel.readNow(id) }
        } else {
            if kind == .antigravity {
                // Pedido antes de liberar o login do Google fora do Antigravity.
                HStack(alignment: .top, spacing: zoom(9)) {
                    IconView(icon: .bell, size: 15, weight: 1.6).foregroundStyle(ok.bad).padding(.top, 1)
                    text(L("Entrar no Google fora do Antigravity pode violar os termos dele. Use por sua conta."))
                }
            }
            if kind == .kiro { text(L("Entre no Kiro CLI com a conta que você quer acompanhar e traga a sessão dela para cá.")) }
            // Os dois do Claude não cabem lado a lado no painel.
            FlowRow(spacing: zoom(8), lineSpacing: zoom(8)) {
                OkButton(title: Self.action(kind), solid: true, height: 32, padding: 14) { center.signIn(id) }
                if id == AccountKind.claude.rawValue { OkButton(title: L("Usar o login do Claude Code"), height: 32) { center.importClaudeCode() } }
            }
            if kind == .kiro {
                Link(L("Como entrar no Kiro"), destination: URL(string: "https://kiro.dev/docs/getting-started/authentication/")!)
                    .font(OkFont.text(12.5)).underline().foregroundStyle(ok.ink2)
            }
        }
    }

    static func action(_ kind: AccountKind) -> String {
        switch kind {
        case .kiro: return L("Trazer do Kiro CLI")
        case .mimo: return L("Entrar no MiMo")
        case .antigravity: return L("Entrar com o Google")
        default: return L("Entrar no navegador")
        }
    }

    /// Contas que leem outro programa: o login se refaz lá.
    static func elsewhere(_ id: String) -> String? {
        guard AccountID.isLegacy(id) else { return nil }
        switch AccountID.kind(of: id) {
        case .cursor: return L("Esta conta é lida do app Cursor. Entre de novo nele e o número volta sozinho.")
        case .antigravity: return L("Esta conta é lida do Antigravity. Entre de novo nele e o número volta sozinho.")
        case .devin: return L("Esta conta é lida do Devin CLI. Entre de novo nele e o número volta sozinho.")
        case .copilot: return L("Esta conta é lida do gh CLI. Rode “gh auth login” no Terminal e o número volta sozinho.")
        default: return nil
        }
    }

    // MARK: - No meio do caminho

    private var waiting: some View {
        HStack(spacing: zoom(10)) {
            ProgressView().controlSize(.small)
            text(message?.text ?? L("Aguardando o login no navegador…"))
            Spacer(minLength: 0)
            OkButton(title: L("Cancelar"), height: 28) { center.cancel(id) }
        }
    }

    private var claudeCode: some View {
        let code = Binding(get: { center.pastedCodes[id] ?? "" }, set: { center.pastedCodes[id] = $0 })
        let isEmpty = code.wrappedValue.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        return VStack(alignment: .leading, spacing: zoom(10)) {
            text(L("Autorize no navegador, copie o código e cole aqui."))
            OkField(placeholder: L("Código"), text: code, focusesOnAppear: true)
                .onSubmit { center.finishClaude(id) }
            HStack(spacing: zoom(8)) {
                if center.isBusy(id) { ProgressView().controlSize(.small) }
                OkButton(title: L("Concluir"), solid: true) { center.finishClaude(id) }.disabled(isEmpty || center.isBusy(id))
                OkButton(title: L("Cancelar")) { center.cancel(id) }
            }
        }
    }

    private func deviceCode(_ code: String, _ url: URL) -> some View {
        VStack(alignment: .leading, spacing: zoom(10)) {
            text(L("Confirme este código no navegador:"))
            Text(code).okNumber(30).textSelection(.enabled)
            HStack(spacing: zoom(8)) {
                ProgressView().controlSize(.small)
                Link(L("Abrir de novo"), destination: url).font(OkFont.text(13)).underline().foregroundStyle(ok.ink2)
                Spacer(minLength: 0)
                OkButton(title: L("Cancelar"), height: 28) { center.cancel(id) }
            }
        }
    }

    private func text(_ text: String, isProblem: Bool = false) -> some View {
        Text(text).font(OkFont.text(13)).foregroundStyle(isProblem ? ok.bad : ok.ink2).fixedSize(horizontal: false, vertical: true)
    }
}

/// O campo da chave: testa antes de guardar, quando o provedor deixa.
struct KeyEntry: View {
    @ObservedObject var center: AccountsCenter
    let id: String
    let kind: AccountKind
    var focuses = false

    private func part(_ key: Binding<String>, _ side: WritableKeyPath<TwoPartKey, String>) -> Binding<String> {
        Binding(get: { TwoPartKey(stored: key.wrappedValue)[keyPath: side] }, set: { text in
            var whole = TwoPartKey(stored: key.wrappedValue)
            whole[keyPath: side] = text.replacingOccurrences(of: "\n", with: "")
            key.wrappedValue = whole == TwoPartKey(first: "", second: "") ? "" : whole.stored
        })
    }

    @Environment(\.ok) private var ok
    @Environment(\.zoom) private var zoom

    var body: some View {
        let key = Binding(get: { center.keys[id] ?? "" }, set: { center.keys[id] = $0 }), isBusy = center.isBusy(id), isSaved = center.hasSavedKey(id)
        VStack(alignment: .leading, spacing: zoom(10)) {
            if kind.usesTwoPartKey {
                let hints = ProviderConnectionInfo.placeholders(for: kind)
                OkField(placeholder: hints.first, text: part(key, \.first), focusesOnAppear: focuses)
                    .onSubmit { center.saveKey(id) }
                OkField(placeholder: hints.second, text: part(key, \.second), isSecure: true)
                    .onSubmit { center.saveKey(id) }
            } else {
                OkField(placeholder: ProviderConnectionInfo.placeholder(for: kind), text: key, isSecure: true, focusesOnAppear: focuses)
                    .onSubmit { center.saveKey(id) }
            }
            if kind == .minimax {
                HStack {
                    Text(L("Conta da China (minimaxi.com)")).font(OkFont.text(13)).foregroundStyle(ok.ink2)
                    Spacer()
                    OkSwitch(label: L("Conta da China (minimaxi.com)"), isOn: center.usesMiniMaxChina.contains(id)) { center.setChina(!center.usesMiniMaxChina.contains(id), id) }
                }
            }
            HStack(spacing: zoom(8)) {
                if isBusy {
                    ProgressView().controlSize(.small)
                    Text(center.messages[id]?.text ?? "").font(OkFont.text(13)).foregroundStyle(ok.ink2).lineLimit(2)
                    Spacer(minLength: 0)
                    OkButton(title: L("Cancelar"), height: 28) { center.cancel(id) }
                } else {
                    let isNew = center.hasNewKey(id)
                    if isNew || !isSaved { OkButton(title: center.canTestKey(id) ? L("Testar e guardar") : L("Guardar"), solid: true) { center.saveKey(id) }.disabled(!isNew) }
                    if isSaved { OkButton(title: L("Remover a chave")) { center.removeKey(id) } }
                }
            }
            if !isBusy, let message = center.messages[id] {
                Text(message.text).font(OkFont.text(13)).foregroundStyle(message.isProblem ? ok.bad : ok.ink2).fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}
