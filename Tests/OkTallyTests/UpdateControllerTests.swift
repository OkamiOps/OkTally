// Tests/OkTallyTests/UpdateControllerTests.swift
import XCTest
@testable import OkTally

/// O motor sem Sparkle: guarda o que o controller pediu e deixa o teste contar o que
/// "aconteceu na rede".
@MainActor
final class FakeUpdateEngine: UpdateEngine {
    var onEvent: ((UpdateEngineEvent) -> Void)?
    var installsAutomatically = false
    private(set) var calls: [String] = []

    func start() { calls.append("start(auto: \(installsAutomatically))") }
    func check() { calls.append("check") }
    func checkInBackground() { calls.append("background") }
    func download() { calls.append("download") }
    func install() { calls.append("install") }
}

@MainActor
final class UpdateControllerTests: XCTestCase {
    /// Um domínio por teste: o ensaio da release roda cada um num processo, ao mesmo tempo, e
    /// com um nome só um apagava as preferências do outro.
    private let defaults = UserDefaults.forTest()
    private var engine: FakeUpdateEngine!
    private var quiet = false
    private var clock = Date(timeIntervalSince1970: 1_798_000_000)
    private let v15 = UpdateRelease(version: "0.15.0", page: URL(string: "https://example.com/v0.15.0"))

    override func setUp() async throws {
        engine = FakeUpdateEngine()
        quiet = false
    }

    private func makeController(version: String = "0.14.0") -> UpdateController {
        UpdateController(engine: engine, defaults: defaults, currentVersion: version, currentBuild: 10,
                         isQuiet: { [unowned self] in quiet }, now: { [unowned self] in clock })
    }

    private var installs: Int { engine.calls.filter { $0 == "install" }.count }

    // MARK: - Sozinho

    func test_firstRun_updatesOnItsOwn() {
        makeController().start()
        XCTAssertEqual(engine.calls.first, "start(auto: true)", "a preferência chega ao motor antes da primeira busca")
    }

    func test_readyUpdate_installsOnlyAfterTwoQuietBeats() {
        let updates = makeController()
        updates.start()
        engine.onEvent?(.ready(v15))
        quiet = true
        updates.heartbeat()
        XCTAssertEqual(installs, 0, "fechar o menu e já abrir as Preferências não pode pegar o app reiniciando")
        updates.heartbeat()
        XCTAssertEqual(installs, 1)
        XCTAssertEqual(updates.phase, .installing(v15))
    }

    func test_openWindow_holdsTheInstall_andRestartsTheCount() {
        let updates = makeController()
        updates.start()
        engine.onEvent?(.ready(v15))
        quiet = true
        updates.heartbeat()
        quiet = false
        updates.heartbeat()
        quiet = true
        updates.heartbeat()
        XCTAssertEqual(installs, 0)
        updates.heartbeat()
        XCTAssertEqual(installs, 1)
    }

    func test_heartbeatWithoutAReadyUpdate_doesNothing() {
        let updates = makeController()
        updates.start()
        quiet = true
        for _ in 0..<3 { updates.heartbeat() }
        XCTAssertEqual(installs, 0)
    }

    func test_installIsAskedOnce() {
        let updates = makeController()
        updates.start()
        engine.onEvent?(.ready(v15))
        quiet = true
        for _ in 0..<5 { updates.heartbeat() }
        XCTAssertEqual(installs, 1)
    }

    // MARK: - Desligado

    func test_choiceIsRemembered_andReachesTheEngineAtOnce() {
        let first = makeController()
        first.start()
        first.automatic = false
        XCTAssertFalse(engine.installsAutomatically)

        engine = FakeUpdateEngine()
        makeController().start()
        XCTAssertEqual(engine.calls.first, "start(auto: false)")
    }

    func test_withAutomaticOff_aReadyUpdateWaitsForTheClick() {
        let updates = makeController()
        updates.automatic = false
        updates.start()
        engine.onEvent?(.ready(v15))
        quiet = true
        for _ in 0..<4 { updates.heartbeat() }
        XCTAssertEqual(installs, 0)
        updates.installNow()
        XCTAssertEqual(installs, 1)
    }

    func test_clickingAFoundUpdate_downloadsAndInstallsWithoutWaitingForQuiet() {
        let updates = makeController()
        updates.automatic = false
        updates.start()
        engine.onEvent?(.found(v15))
        XCTAssertEqual(updates.phase, .available(v15))
        updates.installNow()
        XCTAssertEqual(engine.calls.last, "download")
        engine.onEvent?(.downloading(v15, progress: 0.4))
        XCTAssertEqual(updates.phase, .downloading(v15, progress: 0.4))
        engine.onEvent?(.ready(v15))
        XCTAssertEqual(installs, 1, "quem clicou em atualizar já decidiu")
    }

    func test_turningAutomaticOnWithAnUpdateWaiting_downloadsIt() {
        let updates = makeController()
        updates.automatic = false
        updates.start()
        engine.onEvent?(.found(v15))
        updates.automatic = true
        XCTAssertEqual(engine.calls.last, "download")
        engine.onEvent?(.ready(v15))
        XCTAssertEqual(installs, 0, "ligar o automático não é pedir para reiniciar agora")
    }

    func test_turningAutomaticOff_holdsAReadyUpdate() {
        let updates = makeController()
        updates.start()
        engine.onEvent?(.ready(v15))
        quiet = true
        updates.heartbeat()
        updates.automatic = false
        updates.heartbeat()
        updates.heartbeat()
        XCTAssertEqual(installs, 0)
    }

    // MARK: - Verificar agora

    func test_checkNow_showsProgressAndThenTheDate() {
        let updates = makeController()
        updates.start()
        updates.checkNow()
        XCTAssertEqual(updates.phase, .checking)
        XCTAssertNil(updates.lastCheck, "perguntar não é ter resposta")
        engine.onEvent?(.upToDate)
        XCTAssertEqual(updates.phase, .idle)
        XCTAssertEqual(updates.lastCheck, clock)
    }

    /// "Em dia" na tela sai daqui: uma busca que falhou não pode renovar a data.
    func test_failedCheck_keepsTheDateOfTheLastAnswer_evenAfterARelaunch() {
        let answered = clock
        let updates = makeController()
        updates.start()
        engine.onEvent?(.upToDate)
        clock.addTimeInterval(7200)
        engine.onEvent?(.failed(.network))
        XCTAssertEqual(updates.lastCheck, answered)

        let relaunched = makeController()
        relaunched.start()
        XCTAssertEqual(relaunched.lastCheck, answered)
    }

    func test_checkNow_keepsAnUpdateThatIsAlreadyReady() {
        let updates = makeController()
        updates.start()
        engine.onEvent?(.ready(v15))
        updates.checkNow()
        XCTAssertEqual(updates.phase, .ready(v15))
        XCTAssertFalse(engine.calls.contains("check"))
    }

    func test_lateDownloadProgress_doesNotHideAReadyUpdate() {
        let updates = makeController()
        updates.start()
        engine.onEvent?(.ready(v15))
        engine.onEvent?(.downloading(v15, progress: 1))
        XCTAssertEqual(updates.phase, .ready(v15))
    }

    // MARK: - A busca de fundo

    func test_start_looksOnce_andThenOnlyWhenTheServerSaysThereIsANewerBuild() {
        let updates = makeController()
        updates.start()
        XCTAssertEqual(engine.calls, ["start(auto: true)", "background"])
        updates.released(build: 9)
        updates.released(build: 10)
        XCTAssertEqual(engine.calls.count, 2, "ao conectar, o servidor repete a versão que já está aqui")
        updates.released(build: 11)
        XCTAssertEqual(engine.calls.last, "background")
        XCTAssertEqual(engine.calls.count, 3)
    }

    func test_lostConnection_isRetriedLessAndLessOften() {
        XCTAssertEqual([1, 2, 3, 7, 8, 500].map(ReleaseSignal.wait), [30, 60, 120, 1920, 3600, 3600].map { .seconds($0) })
    }

    func test_backgroundCheck_neverInterruptsWhatIsUnderWay() {
        let updates = makeController()
        updates.checkInBackground()
        XCTAssertEqual(engine.calls, ["background"])
        XCTAssertEqual(updates.phase, .idle, "ninguém pediu, a tela não muda")
        updates.checkNow()
        updates.checkInBackground()
        engine.onEvent?(.downloading(v15, progress: 0.4))
        updates.checkInBackground()
        engine.onEvent?(.ready(v15))
        updates.checkInBackground()
        XCTAssertEqual(engine.calls, ["background", "check"])
    }

    // MARK: - Falhas

    /// Sem internet, ou com o servidor fora do ar: os dois passam sozinhos.
    private let passing: [UpdateFailure] = [.network, .server]

    func test_whatPassesByItself_staysSilentInTheBackground() {
        for failure in passing {
            let updates = makeController()
            updates.start()
            engine.onEvent?(.failed(failure))
            XCTAssertEqual(updates.phase, .idle, "\(failure)")
        }
    }

    func test_whatPassesByItself_saysSoAfterCheckNow() {
        for failure in passing {
            let updates = makeController()
            updates.start()
            updates.checkNow()
            engine.onEvent?(.failed(failure))
            XCTAssertEqual(updates.phase, .failed(failure))
            engine.onEvent?(.failed(failure))
            XCTAssertEqual(updates.phase, .idle, "a próxima falha é de fundo e não repete o aviso")
        }
    }

    func test_badSignatureAndReadOnlyPlace_alwaysShow() {
        for failure in [UpdateFailure.invalidSignature, .notWritable] {
            let updates = makeController()
            updates.start()
            engine.onEvent?(.failed(failure))
            XCTAssertEqual(updates.phase, .failed(failure))
        }
    }

    func test_failedClick_doesNotInstallTheNextOneByItself() {
        let updates = makeController()
        updates.automatic = false
        updates.start()
        engine.onEvent?(.found(v15))
        updates.installNow()
        engine.onEvent?(.failed(.network))
        engine.onEvent?(.ready(v15))
        XCTAssertEqual(installs, 0)
    }

    // MARK: - Depois de atualizar

    func test_afterAnUpdate_saysTheNewVersionOnce() {
        makeController(version: "0.14.0").start()
        let after = makeController(version: "0.15.0")
        after.start()
        XCTAssertEqual(after.justUpdatedTo, "0.15.0")

        let again = makeController(version: "0.15.0")
        again.start()
        XCTAssertNil(again.justUpdatedTo)
    }

    func test_firstInstall_announcesNothing() {
        let updates = makeController()
        updates.start()
        XCTAssertNil(updates.justUpdatedTo)
    }

    func test_noticeGoesAwayWhenRead() {
        makeController(version: "0.14.0").start()
        let after = makeController(version: "0.15.0")
        after.start()
        after.dismissNotice()
        XCTAssertNil(after.justUpdatedTo)
    }
}
