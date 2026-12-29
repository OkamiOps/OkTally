import SwiftUI
import XCTest
@testable import OkTally

/// Fotos das telas com as contas de demonstração, para conferir com o olho:
/// `OKT_SHOTS=/uma/pasta swift test --filter DesignShots`.
///
/// Com `OKT_ZOOM=large` (ou outro `TextSize`), a janela e a foto mudam junto com as letras: sai a mesma
/// imagem do tamanho de sempre, e o que estiver diferente é defeito. Com `OKT_SAME_WINDOW`, a janela não muda.
@MainActor
final class DesignShots: XCTestCase {
    private var folder: URL!
    private let size = ProcessInfo.processInfo.environment["OKT_ZOOM"].flatMap(TextSize.init) ?? .normal
    private let keepsWindow = ProcessInfo.processInfo.environment["OKT_SAME_WINDOW"] != nil

    override func setUp() async throws {
        guard let path = ProcessInfo.processInfo.environment["OKT_SHOTS"] else { throw XCTSkip("só com OKT_SHOTS") }
        folder = URL(filePath: path)
        OkFont.useThinStrokes()
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    }

    /// A preferência vale para o programa de testes inteiro, e não fica para trás.
    override func tearDown() { UserDefaults.standard.removeObject(forKey: "AppleFontSmoothing") }

    /// `isPanel`: menu e ilha têm tamanho próprio, e não o de uma janela.
    private func shoot(_ name: String, _ view: some View, _ size: CGSize, dark: Bool = true, isPanel: Bool = true, click: CGPoint? = nil) throws {
        let zoom = Zoom(factor: isPanel || !keepsWindow ? self.size.factor : 1)
        try Snapshot.png(view, size: CGSize(width: zoom(size.width), height: zoom(size.height)), dark: dark, scale: 2 / zoom.factor, click: click)
            .write(to: folder.appending(path: name + ".png"))
    }

    private func demo(_ accounts: [DemoData.Account]? = nil, tokens: Bool = false, broken: Set<String> = []) async throws -> AppModel {
        let model = try await DemoData.model(accounts, tokens: tokens, broken: broken)
        for screen in ScreenKind.allCases { model.display.setTextSize(size, on: screen) }
        return model
    }

    func testMenu() async throws {
        let model = try await demo()
        model.menuSelection = "devin"
        try shoot("menu", MenuView(appModel: model, fixedNow: DemoData.now), MenuView.size)
        model.menuSelection = "supergrok"
        try shoot("menu-claro", MenuView(appModel: model, fixedNow: DemoData.now), MenuView.size, dark: false)
        model.menuSelection = "codex"
        try shoot("menu-codex", MenuView(appModel: model, fixedNow: DemoData.now), MenuView.size)
        let fallen = try await demo(broken: ["kiro"])
        fallen.menuSelection = "kiro"
        try shoot("menu-login", MenuView(appModel: fallen, fixedNow: DemoData.now), MenuView.size)
        let kiro = try await demo()
        kiro.menuSelection = "kiro"
        for account in kiro.accounts where account.kind == .kiro { kiro.setIdentity(id: account.id, email: nil, identityKey: "perfil|user:ana") }
        kiro.kiroSwitch = KiroSwitch(appModel: kiro, defaults: .forTest()) {
            OAuthToken(accessToken: "", refreshToken: nil, expiresAt: nil, extra: ["profileArn": "perfil", "userId": "bia", "email": "bia@empresa.com"])
        }
        await kiro.kiroSwitch?.check()
        XCTAssertNotNil(kiro.kiroSwitch?.other)
        try shoot("menu-kiro-outra-conta", MenuView(appModel: kiro, fixedNow: DemoData.now), CGSize(width: MenuView.size.width, height: MenuView.size.height + 90))
        let first = try await demo(DemoData.accounts.filter { [.cursor, .grokbot, .antigravity, .devin].contains($0.kind) })
        first.isWelcoming = true
        try shoot("menu-primeira-vez", MenuView(appModel: first, fixedNow: DemoData.now), MenuView.size)
    }

    func testIsland() async throws {
        let model = try await demo(), moment = Moment(now: DemoData.now)
        try shoot("ilha-aberta", IslandOpen(appModel: model, moment: moment, open: { _ in }, adjust: {}, initialHover: "kiro").padding(Zoom(factor: size.factor)(20)).background(Color(hex: 0x0E303C))
            .zoomed(model, on: .monitor), CGSize(width: 724, height: 458))
        func pill(_ picks: [String], _ look: SurfaceSetup.Look = .bars, _ ending: SurfaceSetup.Ending = .whenShort) -> some View {
            IslandPill(appModel: model, setup: SurfaceSetup(picks: picks, look: look, ending: ending), moment: moment)
        }
        let news = IslandNews(accountId: "claude", mark: .claude, text: "Claude voltou", isAlarm: false, reading: GaugeReading(.init(left: 100, keep: 100, miss: 0)), left: 100)
        try shoot("ilha-fechada", VStack(spacing: Zoom(factor: size.factor)(24)) {
            pill(["claude", "codex"])
            pill(["codex#aaaaaa", "cursor", "devin"])
            pill(["claude", "codex"], .numbers)
            pill(["claude", "codex"], .edge, .always)
            pill([SurfaceSetup.worst])
            pill([])
            IslandPill(appModel: model, news: news, moment: moment)
        }.frame(maxWidth: .infinity, maxHeight: .infinity).background(Color(hex: 0x0E303C)).zoomed(model, on: .monitor), CGSize(width: 620, height: 460))
    }

    private func shootWindow(_ name: String, _ tab: WindowTab, _ size: CGSize = CGSize(width: 1440, height: 986), dark: Bool = true, broken: Set<String> = [], click: CGPoint? = nil,
                             _ prepare: (AppModel, WindowRouter) async throws -> Void = { _, _ in }) async throws {
        let model = try await demo(tokens: true, broken: broken), router = WindowRouter()
        router.tab = tab
        try await prepare(model, router)
        var services = AccountsCenter.Services.forTest(readyHere: [.devin, .copilot])
        services.localLogins = { [LocalLogin(kind: .kiro, source: "Kiro CLI", identity: "x")] }
        let center = AccountsCenter(appModel: model, services: services)
        center.findLocalLogins()
        try await Task.sleep(for: .milliseconds(60))
        try shoot(name, WindowView(appModel: model, router: router, center: center, fixedNow: DemoData.now), size, dark: dark, isPanel: false, click: click)
    }

    func testHorizon() async throws {
        try await shootWindow("horizonte", .horizon) { $1.account = "claude" }
        try await shootWindow("horizonte-claro", .horizon, dark: false) { $1.account = "codex#aaaaaa" }
        try await shootWindow("horizonte-pequena", .horizon, CGSize(width: 980, height: 620)) { $1.account = "supergrok" }
    }

    func testUsage() async throws {
        try await shootWindow("consumo", .usage)
        try await shootWindow("consumo-claro", .usage, dark: false)
        try await shootWindow("consumo-pequena", .usage, CGSize(width: 980, height: 1200))
    }

    func testAccounts() async throws {
        try await shootWindow("contas", .accounts, CGSize(width: 1440, height: 900)) { $1.account = "codex#aaaaaa" }
        try await shootWindow("contas-adicionar", .accounts, CGSize(width: 1440, height: 950)) { $1.isAdding = true }
        try await shootWindow("contas-alibaba", .accounts, CGSize(width: 1240, height: 840)) { $1.add(.alibaba) }
        try await shootWindow("contas-api", .accounts, CGSize(width: 1240, height: 840)) { $1.add(.compatible) }
        try await shootWindow("contas-claro", .accounts, CGSize(width: 980, height: 620), dark: false, broken: ["devin"]) { $1.account = "claude" }
        try await shootWindow("contas-caiu", .accounts, CGSize(width: 1240, height: 840), broken: ["kiro"])
    }

    func testSurfaces() async throws {
        try await shootWindow("superficies", .surfaces, CGSize(width: 1440, height: 930)) { model, _ in model.display.islandPlace = 0.5 }
        // A outra metade desta tela, com um clique em "Barra de menu". A barra de título não muda de tamanho.
        try await shootWindow("superficies-barra", .surfaces, CGSize(width: 1440, height: 930), click: CGPoint(x: 130 * size.factor, y: 54 + 221 * size.factor)) { model, _ in
            model.display.bar.picks = ["cursor", "antigravity"]
        }
        try await shootWindow("superficies-claro", .surfaces, CGSize(width: 980, height: 700), dark: false) { model, _ in
            model.display.island = SurfaceSetup(picks: ["codex", "codex#aaaaaa", "devin", SurfaceSetup.worst], shortFor: ["codex#aaaaaa"], look: .edge, ending: .always)
            model.display.islandPlace = 0.345
        }
    }

    func testSettings() async throws {
        try await shootWindow("ajustes", .settings, CGSize(width: 1440, height: 940)) { model, _ in try Self.addSystemRows(to: model) }
        try await shootWindow("ajustes-claro", .settings, CGSize(width: 1240, height: 1000), dark: false) { model, _ in
            model.display.colorsBy = .left
            model.alerts.toggle(.spare)
            model.alerts.setFirstCut(45)
        }
    }

    /// As linhas que só existem no app de verdade: abrir com o Mac, agentes e atualização.
    private static func addSystemRows(to model: AppModel) throws {
        final class Item: LoginItem {
            var state = LoginItemState.on
            func turnOn() throws {}
            func turnOff() throws {}
            func openSystemSettings() {}
        }
        final class Engine: UpdateEngine {
            var onEvent: ((UpdateEngineEvent) -> Void)?
            var installsAutomatically = true
            func start() { onEvent?(.upToDate) }
            func check() {}
            func checkInBackground() {}
            func download() {}
            func install() {}
        }
        model.loginItem = LoginItemController(item: Item(), defaults: .forTest())
        model.updates = UpdateController(engine: Engine(), defaults: .forTest(), currentVersion: "0.14.0", isQuiet: { false })
        model.updates?.start()
        let app = FileManager.default.temporaryDirectory.appending(path: "\(UUID().uuidString)/OkTally.app"), helper = app.appending(path: "Contents/Helpers/oktally")
        let home = app.deletingLastPathComponent().appending(path: "home")
        for folder in [helper.deletingLastPathComponent(), home.appending(path: ".claude"), home.appending(path: ".codex")] { try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true) }
        try Data().write(to: helper)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: helper.path)
        model.agentSkill = AgentSkill(app: app, home: home, defaults: .forTest())
        model.agentSkill?.set(true)
    }
}
