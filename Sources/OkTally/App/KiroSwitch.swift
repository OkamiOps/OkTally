import Combine
import Foundation

/// O Kiro CLI deste Mac entrou em outra conta? O OkTally lê uma cópia da sessão, que continua
/// valendo depois da troca: sem este aviso ele seguiria mostrando a conta anterior, calado.
@MainActor
final class KiroSwitch: ObservableObject {
    struct Login: Equatable {
        let identityKey: String
        let email: String?
    }

    /// A conta em que o Kiro está agora e que o OkTally não acompanha.
    @Published private(set) var other: Login?
    /// "Agora não" vale para esta conta; ela continua em "Adicionar conta".
    @Published private(set) var isAsking = false

    private static let dismissedKey = "kiroSwitch.dismissed"
    private weak var appModel: AppModel?
    private let defaults: UserDefaults
    private let read: @Sendable () async -> OAuthToken?
    private var signedIn: Login?
    private var task: Task<Void, Never>?
    private var observer: AnyCancellable?

    /// `read`: quem está no Kiro, ou `nil` quando não dá para saber.
    init(appModel: AppModel, defaults: UserDefaults, read: @escaping @Sendable () async -> OAuthToken?) {
        self.appModel = appModel
        self.defaults = defaults
        self.read = read
        observer = appModel.$accounts.sink { [weak self] accounts in self?.compare(with: accounts) }
    }

    /// Ao abrir o menu e a tela de adicionar.
    func check() async {
        if let task { return await task.value }
        guard appModel?.accounts.contains(where: { $0.kind == .kiro }) == true else { return }
        let task = Task { [weak self, read] in
            let token = await read()
            guard let self else { return }
            self.task = nil
            // Sem resposta (rede, sessão vencida), vale o que já se sabia.
            guard let token else { return }
            let identity = KiroAccountImport.identity(from: token)
            guard let key = identity.identityKey else { return }
            signedIn = Login(identityKey: key, email: identity.email)
            compare(with: appModel?.accounts ?? [])
        }
        self.task = task
        await task.value
    }

    func dismiss() {
        defaults.set(other?.identityKey, forKey: Self.dismissedKey)
        isAsking = false
    }

    private func compare(with accounts: [AccountInstance]) {
        let tracked = accounts.filter { $0.kind == .kiro }
        // Uma conta cuja identidade ainda não se sabe pode ser esta mesma.
        guard let signedIn, !tracked.isEmpty, !tracked.contains(where: { $0.identityKey == nil || Self.isSame($0, signedIn) }) else {
            other = nil
            isAsking = false
            return
        }
        other = signedIn
        isAsking = defaults.string(forKey: Self.dismissedKey) != signedIn.identityKey
    }

    /// Uma conta antiga pode ter sido guardada pelo email, e não pelo id da pessoa.
    private static func isSame(_ account: AccountInstance, _ login: Login) -> Bool {
        if account.identityKey == login.identityKey { return true }
        guard let key = account.identityKey, let email = login.email?.lowercased(),
              let profile = login.identityKey.components(separatedBy: "|").first else { return false }
        return key == "\(profile)|email:\(email)"
    }
}
