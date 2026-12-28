import Foundation

/// Os avisos que o app sabe dar.
enum AlertKind: String, CaseIterable, Codable {
    /// Não vai chegar até a renovação.
    case pace
    /// Passou de um dos dois cortes.
    case low
    /// Voltou a estar cheia.
    case back
    /// Vai renovar com muita sobra.
    case spare
    case balance
    case signedOut

    /// Os que se podem calar numa conta só.
    static let perAccount: [AlertKind] = [.pace, .low, .back]
}

/// Quais avisos dar, e quando. Quem envia lê daqui na hora de enviar.
@MainActor
final class AlertSettings: ObservableObject {
    private let preferences: PreferencesStore

    @Published private(set) var isOn: Set<AlertKind> { didSet { preferences.alertKinds = isOn } }
    @Published private(set) var muted: Set<String> { didSet { preferences.mutedAlerts = muted } }
    /// Quanto resta em cada corte: o primeiro aviso e o último.
    @Published private(set) var cuts: (first: Int, last: Int) { didSet { preferences.alertPercentThresholds = Self.thresholds(cuts) } }
    @Published var lowBalance: Double { didSet { preferences.alertLowBalanceThreshold = lowBalance } }

    init(preferences: PreferencesStore) {
        self.preferences = preferences
        isOn = preferences.alertKinds
        muted = preferences.mutedAlerts
        cuts = Self.cuts(preferences.alertPercentThresholds)
        lowBalance = preferences.alertLowBalanceThreshold
    }

    func toggle(_ kind: AlertKind) { isOn.formSymmetricDifference([kind]) }

    func isMuted(_ kind: AlertKind, _ id: String) -> Bool { muted.contains(Self.key(kind, id)) }
    func toggleMute(_ kind: AlertKind, _ id: String) { muted.formSymmetricDifference([Self.key(kind, id)]) }
    /// Liga ou desliga um aviso numa conta só. Se ele estava desligado para todas, ligar aqui o liga
    /// de novo no app: não existe aviso ligado só para uma.
    func toggle(_ kind: AlertKind, for id: String) {
        let was = allows(kind, id)
        if !was, !isOn.contains(kind) { toggle(kind) }
        if was != isMuted(kind, id) { toggleMute(kind, id) }
    }
    /// Vale para esta conta?
    func allows(_ kind: AlertKind, _ id: String) -> Bool { isOn.contains(kind) && !isMuted(kind, id) }
    func forget(_ ids: Set<String>) { muted = muted.filter { key in !ids.contains { key.hasPrefix($0 + "\u{1}") } } }

    /// Os dois cortes nunca se cruzam.
    func setFirstCut(_ left: Int) { cuts.first = min(95, max(cuts.last + 3, left)) }
    func setLastCut(_ left: Int) { cuts.last = max(1, min(cuts.first - 3, left)) }

    nonisolated static func key(_ kind: AlertKind, _ id: String) -> String { id + "\u{1}" + kind.rawValue }

    /// Em fração usada, como o `AlertEngine` compara. Acabar de vez sempre avisa.
    nonisolated static func thresholds(_ cuts: (first: Int, last: Int)) -> [Double] {
        [1 - Double(cuts.first) / 100, 1 - Double(cuts.last) / 100, 1]
    }

    /// Antes dava para marcar quantos degraus se quisesse; ficam os dois mais perto do padrão.
    nonisolated static func cuts(_ thresholds: [Double]) -> (first: Int, last: Int) {
        let left = thresholds.filter { $0 > 0 && $0 < 1 }.map { Int(((1 - $0) * 100).rounded()) }.sorted(by: >)
        guard let widest = left.first else { return (30, 10) }
        guard left.count > 1 else { return widest > 6 ? (widest, max(1, min(10, widest / 2))) : (30, widest) }
        let first = left.min { abs($0 - 30) < abs($1 - 30) } ?? widest
        let last = left.filter { $0 < first }.min { abs($0 - 10) < abs($1 - 10) }
        return last.map { (first, $0) } ?? (left[left.count - 2], first)
    }
}
