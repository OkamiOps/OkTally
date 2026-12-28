// Tests/OkTallyTests/SparkleUpdateEngineTests.swift
import Sparkle
import XCTest
@testable import OkTally

/// O Sparkle conta tudo como erro, inclusive "não há versão nova". Uma categoria trocada
/// aqui vira aviso à toa num avião, ou silêncio quando a assinatura não bate.
@MainActor
final class SparkleUpdateEngineTests: XCTestCase {
    private func failure(_ code: SUError) -> UpdateFailure? {
        SparkleUpdateEngine.failure(for: NSError(domain: SUSparkleErrorDomain, code: Int(code.rawValue)))
    }

    private func wrap(_ code: SUError, _ cause: NSError) -> NSError {
        NSError(domain: SUSparkleErrorDomain, code: Int(code.rawValue), userInfo: [NSUnderlyingErrorKey: cause])
    }

    func test_answersThatAreNotFailures() {
        XCTAssertNil(failure(.noUpdateError))
        XCTAssertNil(failure(.installationCanceledError))
        XCTAssertNil(failure(.installationAuthorizeLaterError))
    }

    /// Como chega de verdade: a causa vem do sistema, embrulhada duas vezes pelo Sparkle.
    func test_noConnection_isNetwork() {
        XCTAssertEqual(SparkleUpdateEngine.failure(for: URLError(.notConnectedToInternet)), .network)
        let wrapped = wrap(.downloadError, wrap(.downloadError, URLError(.timedOut) as NSError))
        XCTAssertEqual(SparkleUpdateEngine.failure(for: wrapped), .network)
    }

    /// Um 404 ou um 500 não traz causa do sistema. Lido como falta de internet, a tela mandava
    /// conferir uma conexão que estava boa.
    func test_serverThatAnswersWithAnError_isNotMistakenForNoConnection() {
        let notFound = NSError(domain: SUSparkleErrorDomain, code: Int(SUError.downloadError.rawValue),
                               userInfo: [NSLocalizedDescriptionKey: "A network error occurred while downloading. not found (404)"])
        XCTAssertEqual(SparkleUpdateEngine.failure(for: wrap(.downloadError, notFound)), .server)
        XCTAssertEqual(failure(.appcastError), .server)
    }

    func test_anythingAboutTheSignature_isInvalidSignature() {
        XCTAssertEqual(failure(.signatureError), .invalidSignature)
        XCTAssertEqual(failure(.validationError), .invalidSignature)
    }

    func test_placesWhereTheAppCannotReplaceItself_areNotWritable() {
        XCTAssertEqual(failure(.runningFromDiskImageError), .notWritable)
        XCTAssertEqual(failure(.runningTranslocated), .notWritable)
        XCTAssertEqual(failure(.installationWriteNoPermissionError), .notWritable)
    }

    /// O Sparkle embrulha: a instalação falha "por fora" e a causa vem dentro.
    func test_theCauseInsideAnInstallationError_wins() {
        let cause = NSError(domain: SUSparkleErrorDomain, code: Int(SUError.signatureError.rawValue))
        XCTAssertEqual(SparkleUpdateEngine.failure(for: wrap(.installationError, cause)), .invalidSignature)
    }

    /// Um feed adulterado chega como "não consegui ler o feed", com a assinatura por dentro.
    func test_feedWithABadSignature_isNotMistakenForABrokenFeed() {
        let cause = NSError(domain: SUSparkleErrorDomain, code: Int(SUError.validationError.rawValue))
        XCTAssertEqual(SparkleUpdateEngine.failure(for: wrap(.appcastParseError, cause)), .invalidSignature)
        XCTAssertEqual(failure(.appcastParseError), .server)
    }

    /// Falta de espaço também chega como "o download falhou", e o servidor não tem culpa.
    func test_problemOnThisDisk_saysWhatItIs() {
        let disk = NSError(domain: SUSparkleErrorDomain, code: Int(SUError.temporaryDirectoryError.rawValue),
                           userInfo: [NSLocalizedDescriptionKey: "Can't make a temporary directory"])
        XCTAssertEqual(SparkleUpdateEngine.failure(for: wrap(.downloadError, disk)), .other("Can't make a temporary directory"))
    }

    func test_unknownProblem_keepsSparklesOwnWords() {
        let error = NSError(domain: SUSparkleErrorDomain, code: Int(SUError.relaunchError.rawValue),
                            userInfo: [NSLocalizedDescriptionKey: "relaunch failed"])
        XCTAssertEqual(SparkleUpdateEngine.failure(for: error), .other("relaunch failed"))
    }

    // MARK: - Quem se atualiza

    func test_onlyAnInstalledReleaseReplacesItself() {
        let expected: [(String, Bool, Bool)] = [
            ("/Applications/OkTally.app", false, true),
            ("/Users/ana/Applications/OkTally.app", false, true),
            // Aberto de dentro do .dmg: procura, e a falha diz para mover o app.
            ("/Volumes/OkTally 0.14.0/OkTally.app", false, true),
            ("/Applications/OkTally.app", true, false),
            ("/Users/ana/Git/OkTally/.build/OkTally.app", false, false),
            ("/Users/ana/Git/OkTally/.build/release", false, false)
        ]
        for (path, isDebug, updates) in expected {
            XCTAssertEqual(SparkleUpdateEngine.canUpdate(bundleAt: URL(filePath: path), isDebug: isDebug), updates, path)
        }
    }
}
