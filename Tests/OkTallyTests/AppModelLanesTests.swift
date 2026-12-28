import XCTest
@testable import OkTally

@MainActor
final class AppModelLanesTests: XCTestCase {
    private struct Silent: UsageProvider {
        let id: String
        var displayName: String { id }
        let authMethod = AuthMethod.apiKey
        let refreshInterval: TimeInterval = 300
        func isAuthenticated() async -> Bool { true }
        func fetchSnapshot() async throws -> ProviderSnapshot { throw URLError(.notConnectedToInternet) }
    }

    private func snapshot(_ id: String, used: Double, at date: Date = Date()) -> ProviderSnapshot {
        ProviderSnapshot(providerId: id, fetchedAt: date, quotas: [
            QuotaWindow(label: "weekly", shape: .rollingWindow(used: used, limit: 100, windowStart: date.addingTimeInterval(-86400), resetAt: date.addingTimeInterval(6 * 86400)), renewalCadence: .weekly)
        ], usageDetail: nil)
    }

    private func model(_ ids: [String], defaults: UserDefaults = .forTest()) throws -> AppModel {
        let storage = try SQLiteStorage(path: ":memory:")
        for (i, id) in ids.enumerated() { try storage.save(snapshot(id, used: Double(10 * (i + 1)))) }
        return AppModel.forTest(providers: ids.map(Silent.init), storage: storage, defaults: defaults)
    }

    func testAccountsComeInTheOrderOfTheOwner() throws {
        let model = try model(["claude", "codex", "devin", "kiro"])
        XCTAssertEqual(model.shownLanes().map(\.id), ["claude", "codex", "devin", "kiro"])
        model.setShown("codex", false)
        model.arrange(["kiro", "claude", "devin"])
        XCTAssertEqual(model.shownLanes().map(\.id), ["kiro", "claude", "devin"])
        XCTAssertEqual(model.lanes().map(\.id), ["kiro", "codex", "claude", "devin"], "a escondida fica no lugar dela")
    }

    func testUndoingAnArrangement() throws {
        let defaults = UserDefaults.forTest()
        let model = try model(["claude", "codex", "devin"], defaults: defaults)
        model.sortAccounts(by: .leastLeft)
        XCTAssertEqual(model.shownLanes().map(\.id), ["devin", "codex", "claude"])
        let before = (model.orderedProviders.map(\.id), model.accountSort)
        model.arrange(["codex", "devin", "claude"])
        model.offerUndo(of: before.0, before.1)
        XCTAssertEqual(model.accountSort, .mine)
        XCTAssertNotNil(model.orderToRestore)
        model.undoOrder()
        XCTAssertEqual(model.accountSort, .leastLeft)
        XCTAssertEqual(model.orderedProviders.map(\.id), before.0)
        XCTAssertNil(model.orderToRestore)
        XCTAssertEqual(PreferencesStore(store: defaults).accountSort, .leastLeft)
    }

    func testDroppingAnAccountBackWhereItWasOffersNothingToUndo() throws {
        let model = try model(["claude", "codex"])
        model.offerUndo(of: model.orderedProviders.map(\.id), model.accountSort)
        XCTAssertNil(model.orderToRestore)
    }

    func testTheWayHereKeepsOnlyWhereItChanged() {
        var all: [ForecastWindowID: [UsageHistoryPoint]] = [:]
        let start = Date(timeIntervalSince1970: 1_798_000_000), id = ForecastWindowID(providerId: "claude", windowLabel: "weekly")
        for (i, used) in [10.0, 10, 10, 10, 12, 12, 12, 20].enumerated() {
            AppModel.append(snapshot("claude", used: used, at: start.addingTimeInterval(Double(i) * 300)), to: &all)
        }
        XCTAssertEqual(all[id]?.map(\.usedPercent), [10, 10, 12, 12, 20])
        XCTAssertEqual(all[id]?[1].date, start.addingTimeInterval(900), "o último ponto parado diz até quando ficou assim")
    }

    private func trail(_ readings: [(hours: Double, used: Double, reset: Double)]) -> [String] {
        var all: [ForecastWindowID: [UsageHistoryPoint]] = [:]
        let start = Date(timeIntervalSince1970: 1_798_000_000)
        for reading in readings {
            let end = start.addingTimeInterval(reading.reset * 3600)
            AppModel.append(ProviderSnapshot(providerId: "claude", fetchedAt: start.addingTimeInterval(reading.hours * 3600), quotas: [
                QuotaWindow(label: "weekly", shape: .rollingWindow(used: reading.used, limit: 100, windowStart: end.addingTimeInterval(-168 * 3600), resetAt: end), renewalCadence: .weekly)
            ], usageDetail: nil), to: &all)
        }
        return all.values.first?.map { "\(Int($0.date.timeIntervalSince(start) / 3600)):\(Int($0.usedPercent.rounded()))" } ?? []
    }

    /// A linha volta ao topo na hora em que renovou, e não aos poucos entre uma leitura e a outra.
    func testARenewalBetweenTwoReadingsIsAStep() {
        XCTAssertEqual(trail([(0, 28, 1), (112, 29, 169), (113, 30, 169)]), ["0:28", "1:28", "1:0", "112:29", "113:30"])
        XCTAssertEqual(trail([(0, 80, 50), (3, 0, 171)]), ["0:80", "3:80", "3:0", "3:0"], "renovou antes da data: não dá para saber quando")
        XCTAssertEqual(trail([(0, 0, 168), (170, 0, 338)]), ["0:0", "170:0"], "de zero a zero não há degrau")
    }

    /// A conta que ficou sem leituras por dias ainda mostra de onde veio.
    func testTheTrailStartsBeforeALongGap() async throws {
        let storage = try SQLiteStorage(path: ":memory:"), now = Date()
        for (hours, used) in [(-200.0, 3.0), (-120, 10), (-1, 40), (0, 42)] { try storage.save(snapshot("claude", used: used, at: now.addingTimeInterval(hours * 3600))) }
        let model = AppModel.forTest(providers: [Silent(id: "claude")], storage: storage), id = ForecastWindowID(providerId: "claude", windowLabel: "weekly")
        for _ in 0..<100 where model.trails[id] == nil { try await Task.sleep(for: .milliseconds(10)) }
        XCTAssertEqual(model.trails[id]?.first?.usedPercent, 10)
        XCTAssertEqual(model.trails[id]?.last?.usedPercent, 42)
    }

    func testOldChoicesBecomeTheIslandAndTheBar() {
        let defaults = UserDefaults.forTest(), store = PreferencesStore(store: defaults)
        XCTAssertEqual(store.islandSetup.picks, [SurfaceSetup.worst], "quem nunca escolheu")
        store.notchLeadingSlot = .window(providerId: "claude", windowLabel: "weekly")
        store.notchTrailingSlot = .window(providerId: "codex", windowLabel: "5h")
        store.menuBarSlot = .window(providerId: "cursor-grokbot", windowLabel: "weekly")
        XCTAssertEqual(store.islandSetup.picks, ["claude", "codex"])
        XCTAssertEqual(store.islandSetup.shortFor, ["codex"])
        XCTAssertEqual(store.barSetup.picks, ["cursor-grokbot"])
        var chosen = store.islandSetup
        chosen.picks = ["devin"]
        store.islandSetup = chosen
        XCTAssertEqual(store.islandSetup.picks, ["devin"], "a escolha nova vale mais que a antiga")
    }

    /// Quem acabou de sair continua à vista, com o botão de entrar de novo.
    func testAnAccountThatJustLeftStaysInTheTable() async throws {
        let model = try model(["claude", "codex"])
        let gone = FakeUsageProvider(id: "mimo", displayName: "MiMo")
        gone.isAuthenticatedResult = false
        let other = AppModel.forTest(providers: [gone])
        await other.refreshNow()
        for _ in 0..<100 where other.errorKindByProvider["mimo"] == nil { try await Task.sleep(for: .milliseconds(5)) }
        XCTAssertEqual(other.accountRows().map(\.id), [])
        XCTAssertEqual(other.accountRows(keeping: ["mimo"]).map(\.state), [.signedOut(since: nil)])
        XCTAssertEqual(model.accountRows(keeping: ["claude"]).count, 2, "quem está ligado aparece uma vez só")
    }

    // MARK: - O círculo "na ilha"

    func testTheCirclePutsAnAccountOnTheIslandAndTakesItOff() throws {
        let model = try model(["claude", "codex", "devin"])
        model.display.island.picks = ["claude"]
        XCTAssertTrue(model.toggle("codex", on: .island))
        XCTAssertEqual(model.surfaceItems(.island).map(\.lane.id), ["claude", "codex"])
        XCTAssertFalse(model.isOn(.bar, "codex"), "a barra tem a escolha dela")
        XCTAssertTrue(model.toggle("codex", on: .island))
        XCTAssertFalse(model.isOn(.island, "codex"))
    }

    /// Quem está na ilha por ser o pior aparece marcado; desmarcar tira a regra, e não põe a conta.
    func testUncheckingTheWorstOffStopsFollowingIt() throws {
        let model = try model(["claude", "codex", "devin"])
        model.display.island.picks = [SurfaceSetup.worst]
        XCTAssertTrue(model.isOn(.island, "devin"), "o que tem menos é o pior")
        XCTAssertTrue(model.toggle("devin", on: .island))
        XCTAssertEqual(model.display.island.picks, [])
        XCTAssertFalse(model.isOn(.island, "devin"))
    }

    func testAFifthAccountDoesNotFit() throws {
        let model = try model(["claude", "codex", "devin", "kiro", "cursor"])
        model.display.island.picks = ["claude", "codex", "devin", "kiro"]
        XCTAssertFalse(model.toggle("cursor", on: .island))
        XCTAssertEqual(model.display.island.picks, ["claude", "codex", "devin", "kiro"])
    }

    func testRemovingAnAccountLeavesNoTraceOfItsLook() throws {
        let defaults = UserDefaults.forTest()
        let model = AppModel.forTest(defaults: defaults)
        model.display.paints = ["claude": .swatch(.pink), "codex": .swatch(.lime)]
        model.display.island.picks = ["claude", "codex"]
        model.display.forget(["claude"])
        XCTAssertEqual(model.display.paints, ["codex": .swatch(.lime)])
        XCTAssertEqual(PreferencesStore(store: defaults).islandSetup.picks, ["codex"])
    }

    func testColorsFollowTheOwnerOrWhatIsLeft() throws {
        let model = AppModel.forTest()
        XCTAssertEqual(model.tone("claude", left: 50, .dark), ToneInk(AccountSwatch.orange.color.tone(dark: true), .dark))
        model.display.paints["claude"] = .swatch(.cyan)
        XCTAssertEqual(model.tone("claude", left: 50, .dark), ToneInk(AccountSwatch.cyan.color.tone(dark: true), .dark))
        model.display.colorsBy = .left
        XCTAssertNotEqual(model.tone("claude", left: 5, .dark).strong, model.tone("claude", left: 95, .dark).strong)
        XCTAssertEqual(model.tone("claude", left: 5, .dark).mark, model.tone("claude", left: 95, .dark).mark, "o logo continua dizendo de quem é")
    }
}
