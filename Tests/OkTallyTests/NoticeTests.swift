import XCTest
@testable import OkTally

final class NoticeTests: XCTestCase {
    private let calendar: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "America/Sao_Paulo")!
        return c
    }()
    /// Quarta, 25 de novembro de 2026, 14h20.
    private var now: Date { calendar.date(from: DateComponents(year: 2026, month: 11, day: 25, hour: 14, minute: 20))! }

    private func writer(_ language: AppLanguage = .portuguese) -> NoticeWriter { NoticeWriter(moment: Moment(now: now, language: language, calendar: calendar, is24Hour: true)) }
    private func hours(_ h: Double) -> Date { now.addingTimeInterval(h * 3600) }

    func test_runsOut_saysWhen_whenItRenews_andWhoHasRoom() {
        let far = writer().runsOut("devin", name: "Devin", window: "weekly", endsAt: hours(40), renewsAt: hours(81), spare: ["Codex Pessoal"])
        XCTAssertEqual(far.title, "Devin acaba na sexta de manhã")
        XCTAssertEqual(far.body, "Só renova no sábado às 23h20. Codex Pessoal tem sobra.")
        XCTAssertEqual(far.short, "Devin não chega até sábado")
        XCTAssertTrue(far.isAlarm)

        let near = writer(.english).runsOut("claude", name: "Claude", window: "weekly-opus", endsAt: hours(20), renewsAt: hours(81), spare: ["Codex", "Kiro"])
        XCTAssertEqual(near.title, "Claude (Weekly Opus) runs out tomorrow at 10:20")
        XCTAssertEqual(near.body, "It only renews on Saturday at 23:20. Codex and Kiro have room.")
    }

    func test_low_namesTheKindOfQuota() {
        XCTAssertEqual(writer().low("codex", name: "Codex", window: "5h", left: 12, renewsAt: hours(1.1)).title, "Codex: restam 12% da sessão")
        XCTAssertEqual(writer().low("codex", name: "Codex", window: "5h", left: 12, renewsAt: hours(1.1)).body, "A sessão de 5 h volta às 15h26.")
        XCTAssertEqual(writer().low("codex", name: "Codex", window: "5h", left: 0, renewsAt: hours(12)).title, "Codex: a sessão acabou")
        XCTAssertEqual(writer().low("codex", name: "Codex", window: "5h", left: 0, renewsAt: hours(12)).body, "A sessão de 5 h volta amanhã às 2h20.")
        XCTAssertEqual(writer().low("codex", name: "Codex", window: "weekly", left: 28, renewsAt: hours(41)).body, "Renova na sexta às 7h20.")
        XCTAssertEqual(writer().low("kiro", name: "Kiro", window: "mensal", left: 9, renewsAt: hours(24 * 12)).title, "Kiro: restam 9% do mês")
        XCTAssertEqual(writer(.english).low("claude", name: "Claude", window: "weekly-opus", left: 9, renewsAt: nil).title, "Claude (Weekly Opus): 9% left")
        XCTAssertEqual(writer().low("mimo", name: "MiMo", window: "mensal", left: 9, renewsAt: nil, isEstimated: true).body, "É uma estimativa.")
    }

    func test_goodNews_isNotAnAlarm() {
        let back = writer().back("claude", name: "Claude", window: "5h")
        XCTAssertEqual(back.title, "Claude voltou")
        XCTAssertEqual(back.body, "A sessão de 5 h está cheia de novo.")
        XCTAssertFalse(back.isAlarm)

        let spare = writer(.english).spare("codex", name: "Codex", window: "weekly", percent: 38, renewsAt: hours(12.2))
        XCTAssertEqual(spare.title, "Codex will have 38% to spare")
        XCTAssertEqual(spare.body, "It renews in 12 hours. Use it freely.")
    }

    /// O Antigravity tem uma cota por família de modelos. Ela entra no nome, e não entre parênteses.
    func test_aGroupOfModels_isPartOfTheName() {
        let window = "Claude/GPT (5h)", week = "Claude/GPT (weekly)"
        XCTAssertEqual(writer().low("antigravity", name: "Antigravity", window: window, left: 10, renewsAt: hours(5)).title, "Antigravity Claude/GPT: restam 10% da sessão")
        XCTAssertEqual(writer().low("antigravity", name: "Antigravity", window: window, left: 10, renewsAt: hours(5)).body, "A sessão de 5 h volta às 19h20.")
        XCTAssertEqual(writer(.english).low("antigravity", name: "Antigravity", window: week, left: 0, renewsAt: hours(41)).title, "Antigravity Claude/GPT: this week's quota is used up")
        XCTAssertEqual(writer().back("antigravity", name: "Antigravity", window: window).title, "Antigravity Claude/GPT voltou")
        XCTAssertEqual(writer().back("antigravity", name: "Antigravity", window: window).body, "A sessão de 5 h está cheia de novo.")
        XCTAssertEqual(writer().runsOut("antigravity", name: "Antigravity", window: week, endsAt: hours(20), renewsAt: hours(81), spare: []).title, "Antigravity Claude/GPT acaba amanhã às 10h20")
        XCTAssertEqual(writer().spare("antigravity", name: "Antigravity", window: week, percent: 38, renewsAt: hours(12)).title, "Antigravity Claude/GPT vai sobrar 38%")
        XCTAssertEqual(writer().low("antigravity", name: "Antigravity", window: window, left: 10, renewsAt: nil).short, "Antigravity está no fim", "na ilha cabe pouco")
    }

    func test_signedOut_tellsTheLastGoodNumber() {
        XCTAssertEqual(writer().signedOut("mimo", name: "MiMo", lastGood: hours(-20)).body, "O último número bom é de ontem, 18h20.")
        XCTAssertEqual(writer().signedOut("mimo", name: "MiMo", lastGood: hours(-80)).body, "O último número bom é de 3 dias atrás.")
        XCTAssertEqual(writer(.english).signedOut("mimo", name: "MiMo", lastGood: hours(-80)).body, "The last good number is from 3 days ago.")
        XCTAssertEqual(writer(.english).signedOut("mimo", name: "MiMo", lastGood: hours(-20)).title, "MiMo asks you to sign in again")
    }
}
