import XCTest
@testable import OkTally

final class ProviderErrorPresentationTests: XCTestCase {
    func test_kimiRefreshRejectionOffersReconnection() {
        XCTAssertEqual(ProviderErrorPresentation.classify(KimiOAuthError.noRefreshToken), .needsReauth)
        XCTAssertEqual(ProviderErrorPresentation.classify(KimiOAuthError.requestFailed(400)), .needsReauth)
        XCTAssertEqual(ProviderErrorPresentation.classify(KimiOAuthError.profileFailed(401)), .needsReauth)
        XCTAssertEqual(ProviderErrorPresentation.classify(KimiOAuthError.requestFailed(503)), .error)
    }
    func test_classify_schedulerNotConfigured_isNotConfigured() {
        XCTAssertEqual(ProviderErrorPresentation.classify(SchedulerError.notConfigured), .notConfigured)
    }

    func test_classify_missingAPIKeyErrors_areNotConfigured() {
        XCTAssertEqual(ProviderErrorPresentation.classify(OpenRouterError.missingAPIKey), .notConfigured)
        XCTAssertEqual(ProviderErrorPresentation.classify(MiniMaxError.missingAPIKey), .notConfigured)
    }

    /// Uma chave recusada não volta sozinha.
    func test_classify_refusedAPIKeys_needTheOwner() {
        for code in [401, 403] {
            XCTAssertEqual(ProviderErrorPresentation.classify(OpenRouterError.badResponse(code)), .needsReauth)
            XCTAssertEqual(ProviderErrorPresentation.classify(MiniMaxError.badResponse(code)), .needsReauth)
        }
        XCTAssertEqual(ProviderErrorPresentation.classify(MiniMaxError.badResponse(500)), .error)
        XCTAssertEqual(ProviderErrorPresentation.classify(MiniMaxError.badResponse(nil)), .error)
    }

    func test_classify_notDetectedErrors_areNotConfigured() {
        XCTAssertEqual(ProviderErrorPresentation.classify(CursorUsageError.notDetected), .notConfigured)
        XCTAssertEqual(ProviderErrorPresentation.classify(OpenCodeError.notDetected), .notConfigured)
    }

    func test_classify_noRefreshToken_isNeedsReauth() {
        XCTAssertEqual(ProviderErrorPresentation.classify(OAuthError.noRefreshToken), .needsReauth)
        XCTAssertEqual(ProviderErrorPresentation.classify(OAuthError.refreshFailed(401)), .needsReauth)
    }

    func test_classify_deviceCodeDeniedOrExpired_isNeedsReauth() {
        XCTAssertEqual(ProviderErrorPresentation.classify(DeviceCodeError.accessDenied), .needsReauth)
        XCTAssertEqual(ProviderErrorPresentation.classify(DeviceCodeError.expired), .needsReauth)
    }

    func test_classify_networkOrUnexpectedErrors_areError() {
        XCTAssertEqual(ProviderErrorPresentation.classify(OpenRouterError.badResponse(500)), .error)
        XCTAssertEqual(ProviderErrorPresentation.classify(OAuthError.tokenExchangeFailed(400)), .error)
        XCTAssertEqual(ProviderErrorPresentation.classify(OAuthError.portInUse(1455)), .error)
        XCTAssertEqual(ProviderErrorPresentation.classify(CursorUsageError.badResponse(500)), .error)
        XCTAssertEqual(ProviderErrorPresentation.classify(CodexUsageError.badResponse(401)), .needsReauth)
        XCTAssertEqual(ProviderErrorPresentation.classify(CodexUsageError.badResponse(500)), .error)
    }

    func test_mimoNotLoggedIn_isNeedsReauth() {
        let kind = ProviderErrorPresentation.classify(MiMoConsoleError.notLoggedIn)

        XCTAssertEqual(kind, .needsReauth)
    }

    func test_mimoSessionRecovering_isQuiet() {
        // Enquanto a cadeia do SSO da Xiaomi se refaz não há nada para o dono fazer: pintar
        // de vermelho a cada tick é exatamente o "desconecta toda hora" que ele reclamava.
        let kind = ProviderErrorPresentation.classify(MiMoConsoleError.sessionRecovering)

        XCTAssertEqual(kind, .dependencyUnavailable)
    }

    /// "O próximo ciclo deve voltar" vale por algumas horas, e não por vinte dias.
    func test_mimoThatStaysDownForADay_asksForALogin() {
        let now = Date(), error = MiMoConsoleError.sessionRecovering
        XCTAssertEqual(ProviderErrorPresentation.classify(error, lastGood: now.addingTimeInterval(-6 * 3600), now: now), .dependencyUnavailable)
        XCTAssertEqual(ProviderErrorPresentation.classify(error, lastGood: now.addingTimeInterval(-25 * 3600), now: now), .needsReauth)
        XCTAssertEqual(ProviderErrorPresentation.classify(error, lastGood: nil, now: now), .dependencyUnavailable, "a primeira leitura pode demorar")
    }

    func test_grokBotCursorDependencyFailure_isQuiet() {
        let kind = ProviderErrorPresentation.classify(GrokBotUsageError.cursorSessionUnavailable)

        XCTAssertEqual(kind, .dependencyUnavailable)
    }
}
