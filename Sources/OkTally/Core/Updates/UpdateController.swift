// Sources/OkTally/Core/Updates/UpdateController.swift
import Foundation

/// O estado das atualizações: a única coisa que a tela lê, e quem decide a hora de trocar.
///
/// No modo automático (o padrão) a versão nova baixa em segundo plano e o app só reinicia
/// num momento quieto, com nenhuma janela dele aberta. Desligado, ele avisa e espera o
/// clique.
@MainActor
final class UpdateController: ObservableObject {
    enum Phase: Equatable {
        case idle
        case checking
        case available(UpdateRelease)
        case downloading(UpdateRelease?, progress: Double?)
        case ready(UpdateRelease)
        case installing(UpdateRelease)
        case failed(UpdateFailure)
    }

    private enum Keys {
        static let automatic = "updates.automatic"
        /// A versão que rodou por último. Comparada no launch, é ela que revela que houve
        /// uma troca: quem instala é o app antigo, e quem conta é o novo.
        static let lastVersion = "updates.lastVersion"
        static let lastCheck = "updates.lastCheck"
    }

    /// De quanto em quanto tempo uma versão pronta procura um momento quieto.
    private static let beat: Duration = .seconds(10)
    /// Dois batimentos, e não um: fechar o menu e abrir as Preferências em seguida é um
    /// gesto só, e o app não pode reiniciar no meio dele.
    private static let quietBeatsNeeded = 2

    /// De quanto em quanto tempo o app procura versão nova. O relógio do `Task.sleep` conta o
    /// Mac dormindo: ao acordar, a busca atrasada sai na hora.
    static let checkInterval: Duration = .seconds(600)

    @Published private(set) var phase: Phase = .idle
    /// A versão recém-instalada, até alguém ler o aviso.
    @Published private(set) var justUpdatedTo: String?
    /// Quando o feed respondeu pela última vez. Uma busca que falhou não conta, senão a
    /// tela diria "Em dia" sem saber (o Sparkle anota a data das duas).
    @Published private(set) var lastCheck: Date? {
        didSet { defaults.set(lastCheck, forKey: Keys.lastCheck) }
    }

    @Published var automatic: Bool {
        didSet {
            guard automatic != oldValue else { return }
            defaults.set(automatic, forKey: Keys.automatic)
            engine.installsAutomatically = automatic
            quietBeats = 0
            if automatic, case .available = phase { engine.download() }
        }
    }

    let currentVersion: String
    private let engine: UpdateEngine
    private let defaults: UserDefaults
    private let isQuiet: () -> Bool
    private let now: () -> Date
    private var quietBeats = 0
    private var watch: Task<Void, Never>?
    private var search: Task<Void, Never>?
    /// Alguém clicou em "Verificar agora" e está olhando para a resposta.
    private var isAnswering = false
    /// Alguém clicou em atualizar antes do download: instala assim que ficar pronta.
    private var installWhenReady = false

    init(engine: UpdateEngine, defaults: UserDefaults, currentVersion: String, isQuiet: @escaping () -> Bool,
         now: @escaping () -> Date = Date.init) {
        self.engine = engine
        self.defaults = defaults
        self.currentVersion = currentVersion
        self.isQuiet = isQuiet
        self.now = now
        automatic = defaults.object(forKey: Keys.automatic) as? Bool ?? true
        lastCheck = defaults.object(forKey: Keys.lastCheck) as? Date
        engine.onEvent = { [weak self] event in self?.handle(event) }
    }

    func start() {
        let previous = defaults.string(forKey: Keys.lastVersion)
        defaults.set(currentVersion, forKey: Keys.lastVersion)
        if let previous, previous != currentVersion { justUpdatedTo = currentVersion }

        engine.installsAutomatically = automatic
        engine.start()
        search?.cancel()
        search = Task { [weak self] in
            while !Task.isCancelled {
                self?.checkInBackground()
                try? await Task.sleep(for: Self.checkInterval)
            }
        }
    }

    /// A busca que ninguém pediu: não mexe na tela e não atropela o que já está em andamento.
    func checkInBackground() {
        switch phase {
        case .idle, .failed, .available: engine.checkInBackground()
        case .checking, .downloading, .ready, .installing: break
        }
    }

    func checkNow() {
        switch phase {
        case .idle, .failed, .available:
            isAnswering = true
            phase = .checking
            engine.check()
        case .checking, .downloading, .ready, .installing:
            break
        }
    }

    /// O clique em "atualizar": baixa se preciso, troca e reabre, sem esperar nada.
    func installNow() {
        switch phase {
        case .available:
            installWhenReady = true
            engine.download()
        case .ready(let release):
            watch?.cancel()
            phase = .installing(release)
            engine.install()
        case .idle, .checking, .downloading, .installing, .failed:
            break
        }
    }

    /// Um batimento da espera pelo momento quieto.
    func heartbeat() {
        guard automatic, case .ready = phase else { return }
        quietBeats = isQuiet() ? quietBeats + 1 : 0
        if quietBeats >= Self.quietBeatsNeeded { installNow() }
    }

    func dismissNotice() { justUpdatedTo = nil }

    private func waitForQuiet() {
        quietBeats = 0
        watch?.cancel()
        watch = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: Self.beat)
                guard let self, !Task.isCancelled else { return }
                heartbeat()
            }
        }
    }

    private func handle(_ event: UpdateEngineEvent) {
        switch event {
        case .upToDate:
            isAnswering = false
            lastCheck = now()
            phase = .idle
        case .found(let release):
            isAnswering = false
            lastCheck = now()
            phase = .available(release)
        case .downloading(let release, let progress):
            // O Sparkle repete o progresso ao retomar um download já concluído.
            if case .ready = phase { return }
            phase = .downloading(release, progress: progress)
        case .ready(let release):
            isAnswering = false
            lastCheck = now()
            phase = .ready(release)
            if installWhenReady {
                installWhenReady = false
                installNow()
            } else {
                waitForQuiet()
            }
        case .failed(let failure):
            let someoneIsWatching = isAnswering || installWhenReady
            isAnswering = false
            installWhenReady = false
            phase = failure.isPassing && !someoneIsWatching ? .idle : .failed(failure)
        }
    }
}
