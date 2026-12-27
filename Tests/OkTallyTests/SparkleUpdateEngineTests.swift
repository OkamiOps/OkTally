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

    func test_answersThatAreNotFailures() {
        XCTAssertNil(failure(.noUpdateError))
        XCTAssertNil(failure(.installationCanceledError))
        XCTAssertNil(failure(.installationAuthorizeLaterError))
    }

    func test_networkAndFeedProblems_areNetwork() {
        XCTAssertEqual(failure(.downloadError), .network)
        XCTAssertEqual(failure(.appcastError), .network)
        XCTAssertEqual(SparkleUpdateEngine.failure(for: URLError(.notConnectedToInternet)), .network)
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
        let wrapped = NSError(domain: SUSparkleErrorDomain, code: Int(SUError.installationError.rawValue),
                              userInfo: [NSUnderlyingErrorKey: cause])
        XCTAssertEqual(SparkleUpdateEngine.failure(for: wrapped), .invalidSignature)
    }

    /// Um feed adulterado chega como "não consegui ler o feed", com a assinatura por dentro.
    func test_feedWithABadSignature_isNotMistakenForNoNetwork() {
        let cause = NSError(domain: SUSparkleErrorDomain, code: Int(SUError.validationError.rawValue))
        let wrapped = NSError(domain: SUSparkleErrorDomain, code: Int(SUError.appcastParseError.rawValue),
                              userInfo: [NSUnderlyingErrorKey: cause])
        XCTAssertEqual(SparkleUpdateEngine.failure(for: wrapped), .invalidSignature)
        XCTAssertEqual(failure(.appcastParseError), .network)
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
