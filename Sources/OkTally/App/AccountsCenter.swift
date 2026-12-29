import AppKit
import Combine
import SwiftUI

/// Conta sendo adicionada: ainda não está na lista, só tem o id reservado. Vira conta de verdade
/// quando o login grava a credencial e `AccountEnrollment.finish` aprova.
struct AccountDraft: Equatable {
    let id: String
    let kind: AccountKind
    let generation: UUID
}

/// Um login de outro programa, que dá para trazer para o OkTally.
struct LocalLogin: Equatable, Identifiable, Sendable {
    let kind: AccountKind
    /// "do Kiro CLI".
    let source: String
    /// O que o distingue de uma conta já ligada, quando dá para saber sem perguntar à rede.
    var identity: String?

    var id: String { kind.rawValue }

    /// Só confere se existe. Nenhum segredo é lido do Keychain, e por isso o macOS não pergunta nada.
    @Sendable static func find() -> [LocalLogin] {
        var found: [LocalLogin] = []
        let query: [CFString: Any] = [kSecClass: kSecClassGenericPassword, kSecAttrService: "Claude Code-credentials", kSecReturnAttributes: true]
        if SecItemCopyMatching(query as CFDictionary, nil) == errSecSuccess { found.append(LocalLogin(kind: .claude, source: "Claude Code")) }
        if let session = try? KiroSessionReader().readCLISession() { found.append(LocalLogin(kind: .kiro, source: "Kiro CLI", identity: session.profileArn)) }
        return found
    }
}

/// Entrar, sair, adicionar e remover contas. As telas só mostram o que está aqui.
@MainActor
final class AccountsCenter: ObservableObject {
    struct Services {
        let preferences: PreferencesStore
        let tokens: TokenStoring
        let browser: BrowserOAuthFlow
        let manual: ManualCodeOAuthFlow
        let device: DeviceCodeFlow
        let mimo: MiMoSessionStoring
        /// Traz o login do Claude Code CLI para a conta principal. `false` = não havia nenhum.
        var importClaudeCode: () -> Bool = { false }
        var kiro: KiroSessionImporting = KiroSessionImporter()
        var localLogins: @Sendable () -> [LocalLogin] = LocalLogin.find
        /// O app ou CLI deste provedor já está logado neste Mac?
        var isReadyHere: @Sendable (AccountKind) -> Bool = AccountsCenter.isReadyHere
        var openURL: (URL) -> Void = { NSWorkspace.shared.open($0) }
    }

    struct Message: Equatable {
        let text: String
        var isProblem = false
    }

    let appModel: AppModel
    private let services: Services
    private var observer: AnyCancellable?

    /// Contas com credencial guardada, ou achadas prontas neste Mac.
    @Published private(set) var connected: Set<String> = []
    /// Quem saiu nesta sessão do app: continua à vista em Contas, para poder voltar.
    @Published private(set) var left: Set<String> = []
    /// O que dizer sobre a última ação em cada conta.
    @Published private(set) var messages: [String: Message] = [:]
    /// Contas com algo em andamento: navegador aberto, chave sendo testada.
    @Published private(set) var busy: Set<String> = []
    @Published private(set) var draft: AccountDraft?
    /// A última conta que terminou de entrar, para a tela abri-la. O carimbo distingue dois logins
    /// seguidos na mesma conta.
    struct Finished: Equatable {
        let id: String
        let stamp = UUID()
    }

    @Published private(set) var finished: Finished?
    @Published private(set) var localLogins: [LocalLogin] = []

    // Passo a passo de cada login, por conta.
    @Published private(set) var claudeSessions: [String: ManualCodeSession] = [:]
    @Published var pastedCodes: [String: String] = [:]
    @Published private(set) var deviceCodes: [String: DeviceCodeInfo] = [:]
    @Published private(set) var kimiCodes: [String: KimiDeviceAuthorization] = [:]
    /// Texto dos campos de chave de API.
    @Published var keys: [String: String] = [:]
    @Published private(set) var usesMiniMaxChina: Set<String> = []
    @Published var mimoAllowance = ""
    @Published var mimoUsed = ""

    private var attempts: [String: UUID] = [:]
    private var tasks: [String: Task<Void, Never>] = [:]
    private var verified: [String: ProviderSnapshot] = [:]

    init(appModel: AppModel, services: Services) {
        self.appModel = appModel
        self.services = services
        reload()
        observer = appModel.$accounts.dropFirst().sink { [weak self] _ in Task { @MainActor in self?.reload() } }
    }

    // MARK: - O que está guardado

    func reload() {
        var found: Set<String> = []
        for account in appModel.accounts {
            let id = account.id
            switch account.kind {
            case .cursor where AccountID.isLegacy(id): found.insert(id)
            case .antigravity where AccountID.isLegacy(id), .copilot, .devin: if services.isReadyHere(account.kind) { found.insert(id) }
            case .claude, .codex, .supergrok, .cursor, .antigravity, .kiro, .kimi, .higgsfield: if services.tokens.load(providerId: id) != nil { found.insert(id) }
            case .mimo: if services.mimo.isLoggedIn { found.insert(id) }
            case .grokbot: break
            case .openrouter, .minimax, .opencode, .deepseek, .metaAPI, .kimiAPI, .zai, .zaiAPI, .mistral, .mistralAPI, .qwen, .elevenlabs, .alibaba, .compatible:
                let key = services.preferences.apiKey(instanceId: id) ?? ""
                if keys[id] == nil { keys[id] = key }
                if !key.isEmpty { found.insert(id) }
                if account.kind == .minimax { setChina(services.preferences.minimaxRegionRaw(instanceId: id) == "china", id, save: false) }
            }
        }
        connected = found
        mimoAllowance = services.preferences.mimoMonthlyAllowanceCredits.map { PreferencesFieldCommit.credits($0) } ?? ""
        mimoUsed = PreferencesFieldCommit.credits(services.preferences.mimoUsedCredits)
    }

    @Sendable nonisolated private static func isReadyHere(_ kind: AccountKind) -> Bool {
        switch kind {
        case .antigravity: return AntigravityTokenReader().readTokens() != nil
        case .copilot: return CopilotTokenReader().firstToken() != nil
        case .devin: return DevinCredentialReader().readCredentials() != nil
        case .cursor: return CursorSessionSource().hasCredential()
        default: return false
        }
    }

    func account(_ id: String) -> AccountInstance? { appModel.accounts.first { $0.id == id } }
    func isBusy(_ id: String) -> Bool { busy.contains(id) }
    /// Há um login a meio caminho?
    func isSigningIn(_ id: String) -> Bool { claudeSessions[id] != nil || deviceCodes[id] != nil || kimiCodes[id] != nil || (busy.contains(id) && AccountID.kind(of: id)?.usesAPIKey != true) }
    /// O login desta conta se faz daqui? As que leem outro programa deste Mac se refazem nele, e a
    /// chave tem o seu próprio campo.
    func canSignIn(_ id: String) -> Bool {
        guard let kind = AccountID.kind(of: id), kind != .grokbot, !kind.usesAPIKey else { return false }
        return !(kind.readsAnApp && AccountID.isLegacy(id))
    }
    func canSignOut(_ id: String) -> Bool { connected.contains(id) && canSignIn(id) }
    /// Há um login por fazer, ou a meio caminho?
    func needsStep(_ lane: AccountLane) -> Bool {
        guard lane.kind != .grokbot else { return false }
        return lane.needsLogin || isSigningIn(lane.id) || (canSignIn(lane.id) && !connected.contains(lane.id))
            || (messages[lane.id]?.isProblem == true && lane.kind?.usesAPIKey != true)
    }
    /// O que está no campo é diferente do que está guardado?
    func hasNewKey(_ id: String) -> Bool {
        let typed = (keys[id] ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        if AccountID.kind(of: id)?.usesTwoPartKey == true, TwoPartKey(stored: keys[id] ?? "").complete == nil { return false }
        return !typed.isEmpty && typed != (services.preferences.apiKey(instanceId: id) ?? "")
    }
    /// Uma leitura prova que a chave vale; nem todo provedor deixa.
    func canTestKey(_ id: String) -> Bool {
        AccountID.kind(of: id).map { APIAccountValidation.provider(kind: $0, instanceId: id, key: "") != nil } ?? false
    }
    func hasSavedKey(_ id: String) -> Bool { !(services.preferences.apiKey(instanceId: id) ?? "").isEmpty }

    /// O GrokBot segue a conta do Cursor que o alimenta.
    func isConnected(_ id: String) -> Bool { connected.contains(AccountID.owner(of: id)) }

    private var enrollment: AccountEnrollment { AccountEnrollment(model: appModel) }
    private func say(_ id: String, _ text: String?) { messages[id] = text.map { Message(text: $0) } }
    private func fail(_ id: String, _ text: String) { messages[id] = Message(text: text, isProblem: true) }

    // MARK: - Adicionar

    /// Os tipos que se podem ligar daqui. Os que leem um app deste Mac aparecem sozinhos.
    static let browserKinds: [AccountKind] = [.claude, .codex, .cursor, .supergrok, .kimi, .higgsfield, .antigravity, .mimo]
    /// Leem o login de um programa deste Mac.
    static let appKinds: [AccountKind] = [.cursor, .antigravity, .devin, .copilot]
    /// Entram copiando a sessão de um CLI.
    static let importKinds: [AccountKind] = [.kiro]
    /// Aparecem quando o app ou o CLI deles está logado.
    static let automaticKinds: [AccountKind] = [.devin, .copilot]
    static let keyKinds: [AccountKind] = [.openrouter, .minimax, .deepseek, .kimiAPI, .zai, .zaiAPI, .qwen, .mistralAPI, .mistral, .metaAPI, .elevenlabs, .alibaba, .opencode, .compatible]

    /// Começa a ligar uma conta deste tipo e devolve o id dela. Se já existe uma vazia, é ela. A que
    /// lê o Cursor ou o Antigravity deste Mac não serve: um login feito aqui não chegaria nela.
    func add(_ kind: AccountKind) -> String {
        if let empty = appModel.accounts.first(where: { $0.kind == kind && !connected.contains($0.id) && !(kind.readsAnApp && AccountID.isLegacy($0.id)) }) {
            cancelDraft()
            return empty.id
        }
        // As de uma conta só voltam quando não há nenhuma.
        guard AccountKind.addableKinds.contains(kind) || !appModel.accounts.contains(where: { $0.kind == kind }) else { return kind.rawValue }
        cancelDraft()
        let id = enrollment.beginDraft(kind: kind)
        draft = AccountDraft(id: id, kind: kind, generation: appModel.activeDraftGeneration)
        return id
    }

    func cancelDraft() {
        guard let current = draft else { return }
        enrollment.abandon(draftId: current.id, kind: current.kind)
        draft = nil
        forget(current.id)
    }

    /// De que provedor é a chave colada. `nil` = nenhum, ou mais de um.
    static func kind(ofKey key: String) -> AccountKind? {
        let key = key.trimmingCharacters(in: .whitespacesAndNewlines)
        if key.hasPrefix("sk-or-") { return .openrouter }
        if key.hasPrefix("sk-sp-") || key.hasPrefix("sk-ws-") { return .qwen }
        if key.hasPrefix("LTAI") { return .alibaba }
        if isAddress(key) { return .compatible }
        return nil
    }

    private static func isAddress(_ text: String) -> Bool { text.hasPrefix("https://") || text.hasPrefix("http://") }

    /// O que foi colado vira a parte da credencial que ele parece ser.
    static func credential(pasted text: String, for kind: AccountKind) -> String {
        guard kind.usesTwoPartKey else { return text }
        let isFirst = kind == .compatible ? isAddress(text) : text.hasPrefix("LTAI")
        return TwoPartKey(first: isFirst ? text : "", second: isFirst ? "" : text).stored
    }

    /// Parece uma chave, e não o nome de um provedor.
    static func looksLikeKey(_ text: String) -> Bool {
        let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        return !text.contains(" ") && (text.hasPrefix("sk-") || isAddress(text) || (text.count >= 24 && text.contains(where: \.isNumber)))
    }

    /// Só existe uma: as contas novas deste tipo não fazem sentido.
    func isTaken(_ kind: AccountKind) -> Bool {
        !AccountKind.addableKinds.contains(kind) && appModel.accounts.contains { $0.kind == kind && connected.contains($0.id) }
    }

    /// Logins de outros programas deste Mac que o OkTally ainda não usa.
    func findLocalLogins() {
        let hasClaude = connected.contains(AccountKind.claude.rawValue), profiles = appModel.accounts.filter { $0.kind == .kiro }.compactMap(\.identityKey)
        let find = services.localLogins, isReady = services.isReadyHere
        // Os programas deste Mac entram sozinhos; só falta aqui quem foi removido.
        let removed = Self.appKinds.filter { kind in !appModel.accounts.contains { $0.id == kind.rawValue } }
        Task { [weak self] in
            let found = await Task.detached(priority: .userInitiated) {
                removed.filter(isReady).map { LocalLogin(kind: $0, source: $0 == .devin ? "Devin CLI" : $0 == .copilot ? "gh CLI" : $0.shortName) } + find()
            }.value
            self?.localLogins = found.filter { login in
                switch login.kind {
                case .claude: return !hasClaude
                case .kiro: return !profiles.contains { $0.hasPrefix((login.identity ?? "") + "|") }
                default: return true
                }
            }
            // O perfil é da organização: outra pessoa nele é outra conta, e só o Kiro sabe dizer.
            guard let kiro = found.first(where: { $0.kind == .kiro }), let kiroSwitch = self?.appModel.kiroSwitch else { return }
            await kiroSwitch.check()
            guard let self, kiroSwitch.other != nil, !localLogins.contains(kiro) else { return }
            localLogins.append(kiro)
        }
    }

    /// Liga uma conta que já está logada neste Mac.
    func link(_ login: LocalLogin) -> String {
        if login.kind.readsAnApp {
            let id = login.kind.rawValue
            appModel.commitAccount(AccountInstance(id: id, kind: login.kind))
            reload()
            finished = Finished(id: id)
            appModel.readNow(id)
            return id
        }
        let id = add(login.kind)
        if login.kind == .claude { importClaudeCode() } else { signIn(id) }
        return id
    }

    // MARK: - Entrar

    /// Abre o login do provedor desta conta.
    func signIn(_ id: String) {
        guard let kind = AccountID.kind(of: AccountID.owner(of: id)) else { return }
        let id = AccountID.owner(of: id)
        switch kind {
        case .claude: beginClaude(id)
        case .codex: openBrowser(CodexOAuth.config.forInstance(id), id)
        case .antigravity: openBrowser(AntigravityOAuth.config.forInstance(id), id)
        case .supergrok: signInSuperGrok(id)
        case .cursor: if !AccountID.isLegacy(id) { signInCursor(id) }
        case .kimi: signInKimi(id)
        case .higgsfield: signInHiggsfield(id)
        case .kiro: importKiro(id)
        case .mimo: signInMiMo()
        default: break
        }
    }

    func signOut(_ id: String) {
        cancel(id)
        do {
            if id == AccountKind.mimo.rawValue { services.mimo.isLoggedIn = false } else { try services.tokens.delete(providerId: id) }
            hasLeft(id)
        } catch { fail(id, error.localizedDescription) }
    }

    /// A conta ficou sem credencial. Ler agora faz as outras telas saberem sem esperar a vez dela.
    private func hasLeft(_ id: String) {
        connected.remove(id)
        left.insert(id)
        appModel.readNow(id)
    }

    /// Desiste do que estiver em andamento nesta conta.
    func cancel(_ id: String) {
        tasks.removeValue(forKey: id)?.cancel()
        attempts[id] = nil
        busy.remove(id)
        claudeSessions[id] = nil
        pastedCodes[id] = nil
        deviceCodes[id] = nil
        kimiCodes[id] = nil
        say(id, nil)
    }

    func remove(_ id: String) {
        do {
            try appModel.removeAccount(id: id)
            forget(id)
        } catch { fail(id, error.localizedDescription) }
    }

    private func forget(_ id: String) {
        cancel(id)
        keys[id] = nil
        verified[id] = nil
        usesMiniMaxChina.remove(id)
        connected.remove(id)
        left.remove(id)
    }

    private func openBrowser(_ config: OAuthConfig, _ id: String) {
        say(id, L("Conclua o login no navegador."))
        run(id) { [services] in _ = try await services.browser.login(config: config) }
    }

    /// O servidor MCP do Higgsfield pede que o app se registre antes de cada login.
    private func signInHiggsfield(_ id: String) {
        say(id, L("Conclua o login no navegador."))
        run(id) { [services] in
            try await HiggsfieldOAuth.login(instanceId: id, browserFlow: services.browser, tokenStore: services.tokens)
        }
    }

    private func beginClaude(_ id: String) {
        pastedCodes[id] = ""
        claudeSessions[id] = services.manual.begin(config: ClaudeOAuth.config.forInstance(id))
        say(id, nil)
    }

    func finishClaude(_ id: String) {
        guard let session = claudeSessions[id], let code = pastedCodes[id], !code.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        say(id, L("Validando código…"))
        run(id) { [weak self, services] in
            _ = try await services.manual.complete(pasted: code, session: session)
            self?.claudeSessions[id] = nil
            self?.pastedCodes[id] = nil
        }
    }

    /// O login do Claude Code CLI é um só no Mac: só faz sentido na conta principal.
    func importClaudeCode() {
        let id = AccountKind.claude.rawValue
        if services.importClaudeCode() { complete(id) } else { fail(id, L("Nenhum login do Claude Code encontrado.")) }
    }

    private func signInCursor(_ id: String) {
        let flow = CursorDeepLoginFlow(tokenStore: services.tokens), start = flow.begin()
        flow.open(start)
        say(id, L("Conclua o login no navegador — o OkTally espera por até 20 minutos."))
        run(id) { _ = try await flow.poll(start, instanceId: id) }
    }

    private func signInSuperGrok(_ id: String) {
        say(id, L("Pedindo um código…"))
        let config = SuperGrokOAuth.config.forInstance(id)
        run(id) { [weak self, services] in
            let request = try await services.device.requestDeviceCode(config: config)
            self?.deviceCodes[id] = request.info
            self?.say(id, L("Digite o código no navegador para continuar."))
            services.openURL(request.info.verificationURL)
            _ = try await services.device.poll(request, config: config)
            self?.deviceCodes[id] = nil
        }
    }

    private func signInKimi(_ id: String) {
        say(id, L("Pedindo um código…"))
        run(id) { [weak self, services] in
            let client = KimiOAuthClient(), authorization = try await client.beginDeviceLogin()
            try Task.checkCancellation()
            self?.kimiCodes[id] = authorization
            services.openURL(authorization.verificationURL)
            self?.say(id, L("Conclua o login no navegador."))
            let token = try await client.waitForToken(authorization: authorization)
            try Task.checkCancellation()
            guard let self, enrollment.acceptsCredential(for: id) else { throw CancellationError() }
            if let known = account(id)?.identityKey, known != token.extra["userId"] { throw AccountConnectionError.differentAccount }
            try services.tokens.save(token, providerId: id)
            kimiCodes[id] = nil
        }
    }

    private func importKiro(_ id: String) {
        say(id, L("Verificando a conta Kiro…"))
        run(id) { [weak self, services] in
            let token = try await services.kiro.importSession(source: .cli)
            try Task.checkCancellation()
            guard let self, enrollment.acceptsCredential(for: id) else { throw CancellationError() }
            try KiroAccountImport.validate(token, replacing: account(id))
            try services.tokens.save(token, providerId: id)
        }
    }

    private func signInMiMo() {
        let id = AccountKind.mimo.rawValue
        MiMoWebSession.shared.presentLogin { [weak self] in
            Task { @MainActor in
                self?.services.mimo.isLoggedIn = true
                self?.complete(id)
            }
        }
    }

    /// Um login por vez em cada conta. Terminando bem, a conta entra (ou volta).
    private func run(_ id: String, _ work: @escaping @MainActor () async throws -> Void) {
        tasks[id]?.cancel()
        let attempt = UUID()
        attempts[id] = attempt
        busy.insert(id)
        tasks[id] = Task { [weak self] in
            var failure: Error?
            do { try await work() } catch { failure = error }
            // Cancelar ou recomeçar já limpou esta tentativa: ela não tem mais o que dizer.
            guard let self else { return }
            guard attempts[id] == attempt else {
                // O navegador pode ter terminado depois da desistência: o que ele gravou para um
                // rascunho abandonado sai daqui.
                if failure == nil { _ = enrollment.loginCompleted(id: id) }
                return
            }
            attempts[id] = nil
            tasks[id] = nil
            busy.remove(id)
            deviceCodes[id] = nil
            kimiCodes[id] = nil
            switch failure {
            case nil: complete(id)
            case is CancellationError: say(id, nil)
            case let error?: fail(id, error.localizedDescription)
            }
        }
    }

    // MARK: - Chaves de API

    /// Testa a chave antes de guardar, quando o provedor deixa; senão, só guarda.
    func saveKey(_ id: String) {
        guard !busy.contains(id), enrollment.acceptsCredential(for: id), let kind = AccountID.kind(of: id) else { return }
        // Com uma parte só não há o que testar: o campo que falta continua à vista.
        if kind.usesTwoPartKey, !(keys[id] ?? "").isEmpty {
            guard let whole = TwoPartKey(stored: keys[id] ?? "").complete else { return }
            keys[id] = whole.stored
        }
        let saved = services.preferences.apiKey(instanceId: id) ?? ""
        guard case .commit(let key, _) = PreferencesFieldCommit.secret(raw: keys[id] ?? "", saved: saved) else {
            keys[id] = saved
            return
        }
        guard let provider = APIAccountValidation.provider(kind: kind, instanceId: id, key: key) else { return store(key, id) }
        say(id, L("Testando a chave…"))
        busy.insert(id)
        let attempt = UUID()
        attempts[id] = attempt
        tasks[id] = Task { [weak self] in
            var outcome: Result<ProviderSnapshot, Error>
            do { outcome = .success(try await provider.fetchSnapshot()) } catch { outcome = .failure(error) }
            guard let self, attempts[id] == attempt else { return }
            attempts[id] = nil
            tasks[id] = nil
            busy.remove(id)
            // A chave pode ter sido trocada no campo enquanto a resposta não vinha.
            guard enrollment.acceptsCredential(for: id), keys[id]?.trimmingCharacters(in: .whitespacesAndNewlines) == key else { return say(id, nil) }
            switch outcome {
            case .failure(let error): fail(id, error.localizedDescription)
            case .success(let snapshot):
                let print = AccountDedup.fingerprint(apiKey: key)
                if draft?.id != id, appModel.accounts.contains(where: { $0.id != id && $0.kind == kind && $0.identityKey == print }) {
                    return fail(id, AccountConnectionError.duplicateKey.localizedDescription)
                }
                verified[id] = snapshot
                store(key, id)
                if draft?.id != id { appModel.setIdentity(id: id, email: nil, identityKey: print) }
            }
        }
    }

    private func store(_ key: String, _ id: String) {
        do {
            try services.preferences.setAPIKey(key, instanceId: id)
            keys[id] = key
            complete(id)
        } catch { fail(id, LF("Não deu para guardar a chave: %@", error.localizedDescription)) }
    }

    func removeKey(_ id: String) {
        cancel(id)
        do {
            try services.preferences.setAPIKey(nil, instanceId: id)
            keys[id] = ""
            hasLeft(id)
            say(id, L("Chave removida."))
        } catch { fail(id, LF("Não deu para remover a chave: %@", error.localizedDescription)) }
    }

    func setChina(_ on: Bool, _ id: String, save: Bool = true) {
        if on { usesMiniMaxChina.insert(id) } else { usesMiniMaxChina.remove(id) }
        if save { services.preferences.setMinimaxRegionRaw(on ? "china" : "global", instanceId: id) }
    }

    // MARK: - Terminou

    private func complete(_ id: String) {
        guard enrollment.loginCompleted(id: id) != .orphaned else { return }
        connected.insert(id)
        left.remove(id)
        guard let current = draft, current.id == id else {
            say(id, nil)
            finished = Finished(id: id)
            if let snapshot = verified.removeValue(forKey: id) { appModel.recordValidatedSnapshot(snapshot) } else { appModel.readNow(id) }
            return
        }
        say(id, L("Identificando a conta…"))
        busy.insert(id)
        Task {
            let result = await enrollment.finish(draftId: current.id, kind: current.kind, draftGeneration: current.generation)
            busy.remove(id)
            guard draft?.generation == current.generation else { return }
            switch result {
            case .committed:
                draft = nil
                say(id, nil)
                finished = Finished(id: id)
                if let snapshot = verified.removeValue(forKey: id) { appModel.recordValidatedSnapshot(snapshot) } else { appModel.readNow(id) }
            case .duplicate(let email):
                // O rascunho continua aberto: dá para trocar de conta no navegador e tentar de novo.
                verified[id] = nil
                connected.remove(id)
                keys[id] = ""
                fail(id, email.map { LF("%@ já está no OkTally. Nada foi adicionado.", $0) } ?? L("Esta conta já está no OkTally. Nada foi adicionado."))
            case .cancelled, .failed:
                verified[id] = nil
                connected.remove(id)
                if result == .failed { fail(id, L("Não foi possível adicionar a conta.")) } else { say(id, nil) }
            }
        }
    }

    // MARK: - MiMo à mão

    /// Sem sessão, a franquia e o gasto digitados viram uma estimativa.
    func saveMiMoEstimate() {
        switch PreferencesFieldCommit.allowance(raw: mimoAllowance, saved: services.preferences.mimoMonthlyAllowanceCredits) {
        case .ignored(let restore): mimoAllowance = restore
        case .commit(let value, let display):
            services.preferences.mimoMonthlyAllowanceCredits = value
            mimoAllowance = display
        }
        switch PreferencesFieldCommit.used(raw: mimoUsed, saved: services.preferences.mimoUsedCredits) {
        case .ignored(let restore): mimoUsed = restore
        case .commit(let value, let display):
            services.preferences.mimoUsedCredits = value
            mimoUsed = display
        }
    }
}
