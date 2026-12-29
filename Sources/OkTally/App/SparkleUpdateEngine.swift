// Sources/OkTally/App/SparkleUpdateEngine.swift
import Foundation
import os
import Sparkle

/// O atualizador de verdade: o Sparkle, atrás do `UpdateEngine`.
///
/// Ele É o `SPUUserDriver`, então nenhuma janela do Sparkle aparece: o que ele mostraria
/// vira `UpdateEngineEvent` e sai no menu e nas Preferências. O feed, a chave pública e as
/// travas de assinatura moram no Info.plist, que é onde o Sparkle os lê.
@MainActor
final class SparkleUpdateEngine: NSObject, UpdateEngine {
    var onEvent: ((UpdateEngineEvent) -> Void)?

    var installsAutomatically: Bool {
        get { updater.automaticallyDownloadsUpdates }
        set { updater.automaticallyDownloadsUpdates = newValue }
    }

    /// Ciclo de retenção deliberado (o updater segura o driver, que é `self`): vive tanto
    /// quanto o app. Desembrulhado à força porque o `init` dele exige `self` pronto.
    private var updater: SPUUpdater!
    private var isRunning = false
    /// O "sim, pode trocar" que o Sparkle está esperando.
    private var acceptInstall: (() -> Void)?
    private var release: UpdateRelease?
    /// Pediram para baixar uma versão que já tinha sido anunciada.
    private var wantsDownload = false
    private var expectedBytes: UInt64 = 0
    private var receivedBytes: UInt64 = 0
    private static let log = Logger(subsystem: "com.oktally.app", category: "updates")

    override init() {
        super.init()
        updater = SPUUpdater(hostBundle: .main, applicationBundle: .main, userDriver: self, delegate: self)
    }

    /// Um build de desenvolvimento não se atualiza: a release publicada passaria por cima
    /// do que acabou de ser compilado.
    static func canUpdate(bundleAt url: URL) -> Bool {
        #if DEBUG
        let isDebug = true
        #else
        let isDebug = false
        #endif
        return canUpdate(bundleAt: url, isDebug: isDebug)
    }

    static func canUpdate(bundleAt url: URL, isDebug: Bool) -> Bool {
        !isDebug && url.pathExtension == "app" && !url.pathComponents.contains(".build")
    }

    func start() {
        guard !isRunning else { return }
        do {
            try updater.start()
            isRunning = true
        } catch {
            report(error)
        }
    }

    func check() {
        guard isRunning else { return start() }
        updater.checkForUpdates()
    }

    /// Na abertura e quando o `ReleaseSignal` avisa. O agendador do Sparkle, uma vez por dia, é só a reserva.
    func checkInBackground() {
        guard isRunning else { return start() }
        updater.checkForUpdatesInBackground()
    }

    func download() {
        wantsDownload = true
        check()
    }

    func install() {
        let accept = acceptInstall
        acceptInstall = nil
        accept?()
    }

    private func becomeReady(_ release: UpdateRelease, accept: @escaping () -> Void) {
        self.release = release
        acceptInstall = accept
        Self.log.notice("versão \(release.version, privacy: .public) baixada e conferida")
        onEvent?(.ready(release))
    }

    private func report(_ error: any Error) {
        guard let failure = Self.failure(for: error) else { return }
        Self.log.error("atualização falhou: \(String(describing: error), privacy: .public)")
        onEvent?(.failed(failure))
    }

    /// `nil` quando não é falha: "não há versão nova" também chega como erro.
    static func failure(for error: any Error) -> UpdateFailure? {
        // De dentro para fora: um feed adulterado chega como "não consegui ler o feed", e uma
        // instalação recusada como "a instalação falhou". O motivo está na causa.
        var chain: [NSError] = [error as NSError]
        while let inner = chain.last?.userInfo[NSUnderlyingErrorKey] as? NSError { chain.append(inner) }

        for error in chain.reversed() {
            // Só a falta de conexão traz a causa do sistema. Um 404 chega com o mesmo código do
            // Sparkle, e sem ela.
            if error.domain == NSURLErrorDomain { return .network }
            guard error.domain == SUSparkleErrorDomain else { continue }
            switch SUError(rawValue: OSStatus(error.code)) {
            case .noUpdateError, .installationCanceledError, .installationAuthorizeLaterError:
                return nil
            case .signatureError, .validationError, .notValidUpdateError:
                return .invalidSignature
            case .runningFromDiskImageError, .runningTranslocated, .installationWriteNoPermissionError,
                 .authenticationFailure:
                return .notWritable
            case .temporaryDirectoryError:
                return .other(error.localizedDescription)
            case .downloadError, .appcastError, .appcastParseError, .resumeAppcastError:
                return .server
            default:
                continue
            }
        }
        return .other(error.localizedDescription)
    }

    private static func release(from item: SUAppcastItem) -> UpdateRelease {
        UpdateRelease(version: item.displayVersionString, page: item.fullReleaseNotesURL ?? item.infoURL)
    }
}

// MARK: - O que acontece em segundo plano

extension SparkleUpdateEngine: SPUUpdaterDelegate {
    func updater(_ updater: SPUUpdater, willDownloadUpdate item: SUAppcastItem, with request: NSMutableURLRequest) {
        onEvent?(.downloading(Self.release(from: item), progress: nil))
    }

    func updater(_ updater: SPUUpdater, willInstallUpdateOnQuit item: SUAppcastItem,
                 immediateInstallationBlock install: @escaping () -> Void) -> Bool {
        becomeReady(Self.release(from: item), accept: install)
        // `true`: a hora de trocar é nossa. Se o app for encerrado antes, o Sparkle troca
        // na saída mesmo assim.
        return true
    }

    func updaterDidNotFindUpdate(_ updater: SPUUpdater, error: any Error) {
        onEvent?(.upToDate)
    }

    func updater(_ updater: SPUUpdater, didAbortWithError error: any Error) {
        report(error)
    }
}

// MARK: - O que alguém pediu com um clique

extension SparkleUpdateEngine: SPUUserDriver {
    /// Não chega a ser chamado: `SUEnableAutomaticChecks` no Info.plist já responde.
    func show(_ request: SPUUpdatePermissionRequest, reply: @escaping (SUUpdatePermissionResponse) -> Void) {
        reply(SUUpdatePermissionResponse(automaticUpdateChecks: true, sendSystemProfile: false))
    }

    func showUserInitiatedUpdateCheck(cancellation: @escaping () -> Void) {}

    func showUpdateFound(with item: SUAppcastItem, state: SPUUserUpdateState,
                         reply: @escaping (SPUUserUpdateChoice) -> Void) {
        let release = Self.release(from: item)
        guard state.stage != .installing else {
            return becomeReady(release) { reply(.install) }
        }
        // Já baixada numa busca de fundo é a que não pôde ser trocada em silêncio: sem
        // permissão de escrita, o Sparkle vai pedir a senha de um administrador. Uma janela
        // dessas só pode abrir como resposta a um clique.
        let needsPassword = state.stage == .downloaded && !state.userInitiated
        guard wantsDownload || (installsAutomatically && !needsPassword) else {
            // Solta a sessão: a próxima busca pode achar uma versão ainda mais nova.
            onEvent?(.found(release))
            return reply(.dismiss)
        }
        wantsDownload = false
        self.release = release
        onEvent?(.downloading(release, progress: nil))
        reply(.install)
    }

    func showDownloadInitiated(cancellation: @escaping () -> Void) {
        expectedBytes = 0
        receivedBytes = 0
    }

    func showDownloadDidReceiveExpectedContentLength(_ expectedContentLength: UInt64) {
        expectedBytes = expectedContentLength
    }

    func showDownloadDidReceiveData(ofLength length: UInt64) {
        receivedBytes += length
        let progress = expectedBytes > 0 ? min(1, Double(receivedBytes) / Double(expectedBytes)) : nil
        onEvent?(.downloading(release, progress: progress))
    }

    func showReady(toInstallAndRelaunch reply: @escaping (SPUUserUpdateChoice) -> Void) {
        guard let release else { return reply(.install) }
        becomeReady(release) { reply(.install) }
    }

    func dismissUpdateInstallation() {
        acceptInstall = nil
        wantsDownload = false
    }

    // Quem conta o resultado é o delegate, que ouve as buscas pedidas e as de fundo.
    func showUpdateNotFoundWithError(_ error: any Error, acknowledgement: @escaping () -> Void) { acknowledgement() }
    func showUpdaterError(_ error: any Error, acknowledgement: @escaping () -> Void) { acknowledgement() }

    func showUpdateReleaseNotes(with downloadData: SPUDownloadData) {}
    func showUpdateReleaseNotesFailedToDownloadWithError(_ error: any Error) {}
    func showDownloadDidStartExtractingUpdate() {}
    func showExtractionReceivedProgress(_ progress: Double) {}
    func showInstallingUpdate(withApplicationTerminated applicationTerminated: Bool,
                              retryTerminatingApplication: @escaping () -> Void) {}
    func showUpdateInstalledAndRelaunched(_ relaunched: Bool, acknowledgement: @escaping () -> Void) { acknowledgement() }
}
