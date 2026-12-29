import Foundation

enum ProviderAPIError: Error, LocalizedError {
    case missingCredential(String)
    case rejectedCredential(String)
    /// Credencial válida, mas sem a permissão (nome dela no portal) que a leitura exige.
    case missingPermission(String, String)
    /// Credencial válida, mas o provedor só a aceita de outros endereços de rede.
    case blockedNetwork(String)
    case response(String, Int?)
    /// O provedor deu o motivo por um código dele: vale mais que o número do HTTP.
    case refused(String, String)
    case malformedResponse(String)

    var errorDescription: String? {
        switch self {
        case .missingCredential(let name): return LF("Ponha a chave de %@ em Contas.", name)
        case .rejectedCredential(let name): return LF("%@ recusou a credencial — conecte a conta novamente.", name)
        case .missingPermission(let name, let permission):
            return LF("A chave de %@ não tem a permissão %@ — libere no portal do provedor.", name, permission)
        case .response(let name, let code):
            return LF("%@ respondeu com erro (código %@).", name, code.map(String.init) ?? L("desconhecido"))
        case .blockedNetwork(let name):
            return LF("%@ bloqueou esta rede: a Network ACL da chave não libera o seu IP. Desative-a ou libere o IP no portal.", name)
        case .refused(let name, let reason): return LF("%@ recusou a leitura: %@.", name, reason)
        case .malformedResponse(let name): return LF("%@ não retornou dados de uso válidos.", name)
        }
    }
}
