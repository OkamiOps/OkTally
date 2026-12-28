// Sources/OkTallyQuotas/QuotaReport.swift
import Foundation

/// As cotas de agora para quem não vê o menu: agentes e scripts. O app grava num arquivo e o
/// comando `oktally` lê. Fica num alvo próprio, só com Foundation, para o comando abrir na
/// hora e nunca carregar o app.
///
/// O texto é sempre em inglês, qualquer que seja o idioma do app: quem lê é programa.
public struct QuotaReport: Codable, Equatable, Sendable {
    public struct Window: Codable, Equatable, Sendable {
        public var name: String
        public var leftPercent: Double?
        public var renewsAt: Date?
        /// Só quando, no ritmo atual, ela acaba antes de renovar.
        public var runsOutAt: Date?
        public var isEstimate: Bool

        public init(name: String, leftPercent: Double?, renewsAt: Date?, runsOutAt: Date?, isEstimate: Bool) {
            self.name = name
            self.leftPercent = leftPercent
            self.renewsAt = renewsAt
            self.runsOutAt = runsOutAt
            self.isEstimate = isEstimate
        }
    }

    public struct Account: Codable, Equatable, Sendable {
        public var id: String
        public var name: String
        public var plan: String?
        /// Quanto dá para usar agora: ver `left(of:)`.
        public var leftPercent: Double?
        public var windows: [Window]
        /// Contas de crédito não têm percentual, têm dinheiro.
        public var balance: String?
        public var updatedAt: Date?
        /// Por que não há dados.
        public var problem: String?

        public init(id: String, name: String, plan: String?, windows: [Window], balance: String?,
                    updatedAt: Date?, problem: String?) {
            self.id = id
            self.name = name
            self.plan = plan
            self.windows = windows
            self.balance = balance
            self.updatedAt = updatedAt
            self.problem = problem
            leftPercent = Self.left(of: windows)
        }

        /// A janela mais apertada, porque é ela que para o trabalho. As de um grupo de modelos,
        /// "Gemini (Weekly)", só fecham aquele grupo: contam quando a conta não tem uma geral,
        /// e aí vale o grupo com mais sobra.
        private static func left(of windows: [Window]) -> Double? {
            let groups = Dictionary(grouping: windows.filter { $0.leftPercent != nil }) { window in
                window.name.range(of: " (").map { String(window.name[..<$0.lowerBound]) } ?? ""
            }.mapValues { $0.compactMap(\.leftPercent).min() ?? 0 }
            return groups[""] ?? groups.values.max()
        }
    }

    public var generatedAt: Date
    /// Da que mais tem sobra para a que menos tem; depois as de saldo; por fim as sem dados.
    public var accounts: [Account]

    public init(generatedAt: Date, accounts: [Account]) {
        self.generatedAt = generatedAt
        func group(_ account: Account) -> Int { account.leftPercent != nil ? 0 : account.balance != nil ? 1 : 2 }
        self.accounts = accounts.enumerated().sorted { a, b in
            (group(a.element), -(a.element.leftPercent ?? 0), a.offset) < (group(b.element), -(b.element.leftPercent ?? 0), b.offset)
        }.map(\.element)
    }

    /// O mesmo relatório visto depois: do que já renovou não se sabe mais quanto sobra.
    public func asOf(_ now: Date) -> QuotaReport {
        QuotaReport(generatedAt: generatedAt, accounts: accounts.map { account in
            Account(id: account.id, name: account.name, plan: account.plan, windows: account.windows.map { window in
                guard let renewsAt = window.renewsAt, renewsAt <= now else { return window }
                return Window(name: window.name, leftPercent: nil, renewsAt: renewsAt, runsOutAt: nil, isEstimate: window.isEstimate)
            }, balance: account.balance, updatedAt: account.updatedAt, problem: account.problem)
        })
    }

    // MARK: - O arquivo

    public static var fileURL: URL {
        URL.homeDirectory.appending(path: "Library/Application Support/OkTally/quotas.json")
    }

    public init(data: Data) throws {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        self = try decoder.decode(Self.self, from: data)
    }

    public func encoded() throws -> Data {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        return try encoder.encode(self)
    }

    // MARK: - O texto

    /// O app grava a cada leitura, e a conta mais lenta é lida de 10 em 10 minutos.
    private static let freshFor: TimeInterval = 20 * 60

    public func text(now: Date) -> String {
        let age = now.timeIntervalSince(generatedAt)
        let header = age > Self.freshFor
            ? "OkTally looks closed: these numbers are \(Self.span(age)) old. Most left first."
            : "AI subscription quotas from OkTally, updated \(Self.span(age)) ago. Most left first."

        let rows = accounts.map { account in (left: Self.headline(account), account: account) }
        let leftWidth = max(6, rows.map(\.left.count).max() ?? 0)
        let nameWidth = rows.map(\.account.name.count).max() ?? 0
        let indent = String(repeating: " ", count: leftWidth + 2 + nameWidth + 2)

        let lines = rows.map { left, account -> String in
            var details = [account.problem.map { "no data: \($0)" }
                ?? account.windows.map { Self.describe($0, now: now) }.joined(separator: " | ")]
            details += account.windows.compactMap { window in
                window.runsOutAt.map {
                    "warning: \(window.name) runs out in about \(Self.about($0.timeIntervalSince(now))) at the current pace, before it renews"
                }
            }
            if account.problem == nil, let updatedAt = account.updatedAt, generatedAt.timeIntervalSince(updatedAt) > Self.freshFor {
                details.append("last read \(Self.about(now.timeIntervalSince(updatedAt))) ago")
            }
            let start = String(repeating: " ", count: leftWidth - left.count) + left + "  "
                + account.name + String(repeating: " ", count: nameWidth - account.name.count + 2)
            return (start + details.joined(separator: "\n" + indent)).trimmingCharacters(in: .newlines)
                .replacing(#/ +$/#, with: "")
        }
        return ([header, ""] + lines).joined(separator: "\n")
    }

    private static func headline(_ account: Account) -> String {
        account.leftPercent.map(percent) ?? account.balance ?? "-"
    }

    private static func describe(_ window: Window, now: Date) -> String {
        var text = window.name
        if let left = window.leftPercent { text += " " + (window.isEstimate ? "~" : "") + percent(left) }
        guard let renewsAt = window.renewsAt else { return text }
        return text + (renewsAt > now ? ", renews in \(span(renewsAt.timeIntervalSince(now)))" : " renewed since the last reading")
    }

    private static func percent(_ value: Double) -> String { "\(Int(value.rounded()))%" }

    /// "5d 1h", "2h 12m", "12s".
    private static func span(_ seconds: TimeInterval) -> String {
        let step: Double = seconds >= 86400 ? 3600 : seconds >= 3600 ? 60 : 1
        let total = Int(max(0, seconds / step).rounded() * step)
        let parts = total >= 86400 ? [(total / 86400, "d"), (total / 3600 % 24, "h")]
            : total >= 3600 ? [(total / 3600, "h"), (total / 60 % 60, "m")]
            : total >= 60 ? [(total / 60, "m")] : [(total, "s")]
        return parts.enumerated().filter { $0.offset == 0 || $0.element.0 > 0 }
            .map { "\($0.element.0)\($0.element.1)" }.joined(separator: " ")
    }

    /// Uma unidade só, para o que já é estimativa: "14h", "3d".
    private static func about(_ seconds: TimeInterval) -> String {
        if seconds >= 48 * 3600 { return "\(Int((seconds / 86400).rounded()))d" }
        if seconds >= 3600 { return "\(Int((seconds / 3600).rounded()))h" }
        return "\(max(1, Int((seconds / 60).rounded())))m"
    }
}
