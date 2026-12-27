// Sources/OkTally/Auth/KeychainAccessUpgrade.swift
import Foundation
import Security

/// O pouco do Keychain que esta troca precisa. Nada aqui abre diálogo.
protocol SecretVault {
    func services() -> [String]
    /// `nil` quando o item não existe ou o macOS exigiria senha para abrir.
    func read(_ service: String) -> Data?
    func add(_ data: Data, service: String) -> Bool
    func remove(_ service: String) -> Bool
}

/// Faz os logins sobreviverem à troca de certificado entre uma versão e outra.
///
/// O macOS guarda, em cada item do Keychain, a assinatura de quem o gravou, e até a 0.13
/// essa assinatura citava UM certificado ("Apple Development: Fulano"). Uma versão assinada
/// com outro certificado do mesmo time (o Developer ID das releases) seria um estranho:
/// uma senha pedida por conta conectada, a cada atualização. `build_app.sh` passou a
/// assinar com um requisito que vale para o time inteiro; aqui os itens antigos são
/// gravados de novo, uma vez, para herdá-lo. Só atualizar o valor não muda o dono.
///
/// Precisa rodar numa versão que ainda consiga ler os itens antigos.
struct KeychainAccessUpgrade {
    static let copySuffix = ".copy"
    private static let doneKey = "keychain.teamAccess"

    let vault: SecretVault
    let defaults: UserDefaults
    /// Como o Keychain reconhece o app em execução (`CodeIdentity.designatedRequirement()`).
    let requirement: String

    func run() {
        guard !defaults.bool(forKey: Self.doneKey) else { return }
        finishInterrupted()
        guard CodeIdentity.opensToWholeTeam(requirement) else { return }
        let services = vault.services().filter { !Self.isCopy($0) }
        let open = services.compactMap { service in vault.read(service).map { (service, $0) } }
        // Nenhum abriu: Keychain trancado, ou versão assinada com outro certificado. Um que
        // não abre no meio de outros que abrem não é deste app, e não vai mudar.
        guard services.isEmpty || !open.isEmpty else { return }
        var settled = true
        for (service, secret) in open { settled = upgrade(service, secret) && settled }
        if settled { defaults.set(true, forKey: Self.doneKey) }
    }

    /// Trocar de dono exige apagar e gravar. A cópia existe para uma queda entre os dois
    /// não custar o login: enquanto ela existir, o próximo launch termina o serviço.
    /// `false` = vale tentar de novo.
    private func upgrade(_ service: String, _ secret: Data) -> Bool {
        let copy = service + Self.copySuffix
        guard vault.add(secret, service: copy) else { return false }
        // Se o macOS não deixa apagar, o item fica como estava e a cópia não tem por que sobrar.
        if vault.remove(service), !vault.add(secret, service: service) { return false }
        return vault.remove(copy)
    }

    /// Uma cópia que sobrou é de uma troca que não terminou: devolve o login se ele sumiu,
    /// e nunca passa por cima de um que exista (pode ser mais novo).
    private func finishInterrupted() {
        for copy in vault.services() where Self.isCopy(copy) {
            let service = String(copy.dropLast(Self.copySuffix.count))
            if !vault.services().contains(service) {
                guard let secret = vault.read(copy), vault.add(secret, service: service) else { continue }
            }
            _ = vault.remove(copy)
        }
    }

    private static func isCopy(_ service: String) -> Bool { service.hasSuffix(copySuffix) }
}

/// Quem o app em execução é para o macOS.
enum CodeIdentity {
    static func designatedRequirement() -> String {
        var code: SecCode?
        var file: SecStaticCode?
        var requirement: SecRequirement?
        var text: CFString?
        guard SecCodeCopySelf([], &code) == errSecSuccess, let code,
              SecCodeCopyStaticCode(code, [], &file) == errSecSuccess, let file,
              SecCodeCopyDesignatedRequirement(file, [], &requirement) == errSecSuccess, let requirement,
              SecRequirementCopyString(requirement, [], &text) == errSecSuccess, let text
        else { return "" }
        return text as String
    }

    /// O requisito que o `build_app.sh` grava: qualquer certificado da Apple deste time, e
    /// não um certificado (`subject.CN`) nem um tipo de certificado (`certificate 1[…]`).
    static func opensToWholeTeam(_ requirement: String) -> Bool {
        requirement.wholeMatch(
            of: #/identifier "[^"]+" and anchor apple generic and certificate leaf\[subject\.OU\] = "?[A-Z0-9]{10}"?/#
        ) != nil
    }
}

/// Lê o Keychain sem deixar o macOS pedir senha: o que exigiria confirmação falha na hora.
///
/// `kSecUseAuthenticationUIFail` não serve para isso: no Keychain de arquivo, que é o que um
/// app fora da sandbox usa, um item de outra assinatura abre a janela do mesmo jeito (medido
/// no macOS 27.3). O que cala é este interruptor, e ele vale para o processo inteiro: só
/// chamar no launch, antes de existir outra leitura em andamento.
enum KeychainDialogs {
    static func suppressed<T>(_ read: () -> T) -> T {
        var allowed: DarwinBoolean = true
        SecKeychainGetUserInteractionAllowed(&allowed)
        SecKeychainSetUserInteractionAllowed(false)
        defer { SecKeychainSetUserInteractionAllowed(allowed.boolValue) }
        return read()
    }
}

/// Os itens do OkTally no Keychain: OAuth (`KeychainTokenStore`) e chaves de API
/// (`KeychainSecretStore`), que dividem o prefixo e a conta.
struct KeychainVault: SecretVault {
    var prefix = "com.oktally.app."

    private func query(_ service: String? = nil) -> [String: Any] {
        var query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrAccount as String: "oktally"
        ]
        if let service { query[kSecAttrService as String] = service }
        return query
    }

    func services() -> [String] {
        var query = query()
        query[kSecMatchLimit as String] = kSecMatchLimitAll
        query[kSecReturnAttributes as String] = true
        var found: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &found) == errSecSuccess,
              let items = found as? [[String: Any]] else { return [] }
        return items.compactMap { $0[kSecAttrService as String] as? String }.filter { $0.hasPrefix(prefix) }
    }

    func read(_ service: String) -> Data? {
        var query = query(service)
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var found: CFTypeRef?
        let status = KeychainDialogs.suppressed { SecItemCopyMatching(query as CFDictionary, &found) }
        return status == errSecSuccess ? found as? Data : nil
    }

    func add(_ data: Data, service: String) -> Bool {
        var item = query(service)
        item[kSecValueData as String] = data
        item[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock
        return SecItemAdd(item as CFDictionary, nil) == errSecSuccess
    }

    func remove(_ service: String) -> Bool {
        SecItemDelete(query(service) as CFDictionary) == errSecSuccess
    }
}
