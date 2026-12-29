// Sources/OkTally/App/ProviderErrorPresentation.swift
import Foundation

/// How a provider card should visually present a fetch failure. Collapsing every failure
/// into the same red text reads as "the app is broken" on first launch, when all 8
/// providers are legitimately just unconfigured. Distinguishing these lets the UI reserve
/// red for things that actually need attention.
enum ProviderErrorPresentation: Equatable {
    /// The owner hasn't set anything up yet for this provider (no API key entered, no
    /// OAuth login performed, no local install detected). Expected, common, not alarming.
    case notConfigured
    /// The provider WAS working but the stored credentials no longer are (refresh token
    /// missing/rejected, device-code flow denied/expired). Needs the owner to log in
    /// again, but isn't a crash or a network problem.
    case needsReauth
    /// A zero-config provider depends on another local app/session. There is nothing to
    /// configure or reconnect inside OkTally, so keep the last snapshot visible and do
    /// not offer a misleading Settings action.
    case dependencyUnavailable
    /// Something unexpected happened (bad HTTP status, malformed response, timeout, …).
    case error

    /// Depois disto, uma sessão que "deve voltar sozinha" não vai voltar.
    private static let recoveryLimit: TimeInterval = 24 * 3600

    /// Classifies a fetch failure using the error's concrete type — every provider
    /// already throws a typed, `LocalizedError`-conforming error, so we don't need to
    /// pattern-match message strings.
    /// - Parameter lastGood: quando a conta foi lida pela última vez.
    static func classify(_ error: Error, lastGood: Date? = nil, now: Date = Date()) -> ProviderErrorPresentation {
        if let error = error as? ProviderAPIError {
            switch error {
            case .missingCredential: return .notConfigured
            case .rejectedCredential, .missingPermission: return .needsReauth
            case .blockedNetwork, .response, .refused, .malformedResponse: return .error
            }
        }
        if let error = error as? KimiOAuthError {
            switch error {
            case .noRefreshToken, .expired, .accessDenied: return .needsReauth
            case .requestFailed(let status), .profileFailed(let status):
                return [400, 401, 403].contains(status ?? 0) ? .needsReauth : .error
            case .invalidResponse: return .error
            }
        }
        if let error = error as? SchedulerError {
            switch error {
            case .notConfigured: return .notConfigured
            }
        }
        if let error = error as? CodexUsageError {
            if case .badResponse(let code) = error, code == 401 || code == 403 {
                return .needsReauth
            }
            return .error
        }
        if let error = error as? OAuthError {
            switch error {
            case .noRefreshToken, .refreshFailed:
                return .needsReauth
            case .tokenExchangeFailed, .loginTimeout, .portInUse:
                return .error
            }
        }
        if let error = error as? DeviceCodeError {
            switch error {
            case .accessDenied, .expired:
                return .needsReauth
            case .requestFailed, .invalidResponse:
                return .error
            }
        }
        if let error = error as? OpenRouterError {
            switch error {
            case .missingAPIKey: return .notConfigured
            case .badResponse(let status): return refusesKey(status) ? .needsReauth : .error
            }
        }
        if let error = error as? MiniMaxError {
            switch error {
            case .missingAPIKey: return .notConfigured
            case .badResponse(let status): return refusesKey(status) ? .needsReauth : .error
            }
        }
        if error is GrokBotUsageError { return .dependencyUnavailable }
        if let error = error as? CursorUsageError, error == .notDetected { return .notConfigured }
        // Sessão do IDE vencida: o remédio é abrir o Cursor, não reconectar no OkTally —
        // e o último snapshot bom continua na tela enquanto isso.
        if let error = error as? CursorUsageError, error == .sessionExpired { return .dependencyUnavailable }
        if let error = error as? DevinError {
            switch error {
            case .notDetected: return .notConfigured
            case .tokenRejected: return .needsReauth
            case .badResponse: return .error
            }
        }
        // Nada a reconectar no OkTally: entrar no Kiro basta, e a conta volta sozinha.
        if error is KiroUsageError { return .dependencyUnavailable }
        if let error = error as? OpenCodeError, error == .notDetected { return .notConfigured }
        if let error = error as? CopilotError {
            switch error {
            case .notDetected: return .notConfigured
            case .tokenRejected: return .needsReauth
            case .badResponse: return .error
            }
        }
        if let error = error as? MiMoConsoleError {
            switch error {
            // A sessão web do MiMo morreu de verdade: o único remédio é o dono reabrir a
            // janela de login, então isto merece o botão de reconectar.
            case .notLoggedIn: return .needsReauth
            // Tick perdido enquanto a cadeia do SSO da Xiaomi se refaz. Não há ação nenhuma
            // para oferecer, e o último snapshot continua valendo — pintar de vermelho a cada
            // ciclo é justamente o "desconecta toda hora" que queremos parar de encenar. Mas
            // depois de um dia ela não volta mais, e o app reiniciar zera a conta de tentativas.
            case .sessionRecovering: return lastGood.map { now.timeIntervalSince($0) > recoveryLimit } == true ? .needsReauth : .dependencyUnavailable
            case .noData: return .error
            }
        }
        if let error = error as? AntigravityError {
            switch error {
            case .notDetected: return .notConfigured
            case .tokenRejected: return .needsReauth
            case .badResponse: return .error
            }
        }
        return .error
    }

    /// Uma chave recusada não volta sozinha.
    private static func refusesKey(_ status: Int?) -> Bool { status == 401 || status == 403 }
}
