import XCTest
@testable import OkTally

final class AccountToneTests: XCTestCase {
    /// Os valores do desenho aprovado, conta por conta.
    func testTheColorsAreTheApprovedOnes() {
        let approved: [(AccountKind, Int, [String], [String])] = [
            (.claude, 1, ["F38651", "873F1A"], ["E36C2E", "FBCEBA", "C5581C"]),
            (.codex, 1, ["34BF91", "0D5840"], ["20A47A", "BAE5D1", "007F5D"]),
            (.codex, 2, ["A7EDB9", "4B7456"], ["7CD595", "D0F2D8", "488B5C"]),
            (.cursor, 1, ["C8CF4C", "595D19"], ["AFB525", "E5EAB4", "787C0B"]),
            (.devin, 1, ["52D8E7", "045E67"], ["24BBCA", "BBE9EF", "06818C"]),
            (.antigravity, 1, ["649AF7", "294B87"], ["417DE9", "C3D9FD", "3269CD"]),
            (.supergrok, 1, ["B18CF3", "573B83"], ["9464DE", "DED1FB", "7C4BC3"]),
            (.kiro, 1, ["F796BE", "7C3E59"], ["E671A5", "FDD2E2", "B9497E"]),
            (.grokbot, 1, ["F7CD6C", "765D20"], ["E8B631", "FCE7BB", "98740E"]),
            (.opencode, 1, ["D072CE", "6A3169"], ["BB4ABA", "F1CDEF", "A03A9F"]),
            (.openrouter, 1, ["C1C4CB", "505357"], ["82868E", "D8DBDF", "5F636A"])
        ]
        for (kind, ordinal, dark, light) in approved {
            let color = AccountPalette.color(of: kind, ordinal: ordinal)
            let d = color.tone(dark: true), l = color.tone(dark: false)
            XCTAssertEqual([d.strong, d.deep].map(\.hexString), dark, "\(kind) \(ordinal)")
            XCTAssertEqual([l.strong, l.deep, l.mark].map(\.hexString), light, "\(kind) \(ordinal)")
        }
    }

    func testEveryAccountOfTheSameProviderCanBeToldApart() {
        for kind in AccountKind.allCases {
            for dark in [true, false] {
                let tones = (1...4).map { AccountPalette.color(of: kind, ordinal: $0).tone(dark: dark).strong.oklch }
                for i in tones.indices {
                    for j in tones.indices where j > i {
                        let a = tones[i], b = tones[j]
                        let distance = hypot(a.lightness - b.lightness, hypot(a.chroma * cos(a.hue * .pi / 180) - b.chroma * cos(b.hue * .pi / 180),
                                                                              a.chroma * sin(a.hue * .pi / 180) - b.chroma * sin(b.hue * .pi / 180)))
                        // A prata não tem matiz: as irmãs dela só mudam de claridade.
                        XCTAssertGreaterThan(distance, kind == .openrouter || kind == .copilot ? 0.03 : 0.05, "\(kind) \(i + 1) e \(j + 1), escuro \(dark)")
                    }
                }
            }
        }
    }

    /// Vermelho quer dizer "vai faltar" e nada mais.
    func testNoAccountLooksLikeTheAlarm() {
        let alarm = UsageRGB(hex: 0xF44A5F).oklch
        for kind in AccountKind.allCases {
            for ordinal in 1...3 {
                let c = AccountPalette.color(of: kind, ordinal: ordinal).tone(dark: true).strong.oklch
                let turn = abs((c.hue - alarm.hue + 540).truncatingRemainder(dividingBy: 360) - 180)
                XCTAssertTrue(turn > 8 || c.chroma < 0.1 || c.lightness > 0.74, "\(kind) \(ordinal) cai no vermelho: \(c)")
            }
        }
    }

    func testAPaintSurvivesBeingStored() {
        for paint in [AccountPaint.swatch(.mint), .custom(UsageRGB(hex: 0x12AB9F))] {
            XCTAssertEqual(AccountPaint(stored: paint.stored), paint)
        }
        XCTAssertNil(AccountPaint(stored: "nada disso"))
        XCTAssertNil(AccountPaint(stored: "#12"))
    }

    func testAPaintWinsOverTheProviderColor() {
        XCTAssertEqual(AccountPalette.tone(paint: .swatch(.pink), kind: .claude, ordinal: 1, dark: true),
                       AccountSwatch.pink.color.tone(dark: true))
        XCTAssertEqual(AccountPalette.tone(paint: .custom(UsageRGB(hex: 0x3366CC)), kind: .claude, ordinal: 1, dark: true).strong.hexString, "3366CC")
    }

    func testMixingGoesFromOneColorToTheOther() {
        let a = UsageRGB(hex: 0xF38651), b = UsageRGB(hex: 0x1A1C20)
        XCTAssertEqual(a.mixed(1, with: b).hexString, a.hexString)
        XCTAssertEqual(a.mixed(0, with: b).hexString, b.hexString)
        let half = a.mixed(0.5, with: b).oklch
        XCTAssertEqual(half.lightness, (a.oklch.lightness + b.oklch.lightness) / 2, accuracy: 0.01)
    }
}
