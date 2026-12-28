import Foundation

/// O que aparece num lugar pequeno e sempre à vista: a ilha ou a barra de menu.
struct SurfaceSetup: Equatable, Codable {
    enum Look: String, Codable { case bars, numbers, edge }
    /// Quando escrever a hora ao lado do número.
    enum Ending: String, Codable { case whenShort, always, never }

    /// No lugar de uma conta: quem estiver pior agora.
    static let worst = "auto"
    static let limit = 4

    /// Contas, ou `worst`. A ordem em que aparecem é a das contas, e não esta.
    var picks: [String]
    /// Contas em que aqui vale a cota curta.
    var shortFor: Set<String> = []
    var look: Look
    var ending: Ending = .whenShort

    static let island = SurfaceSetup(picks: [worst], look: .bars)
    static let bar = SurfaceSetup(picks: [worst], look: .numbers)

    var isFull: Bool { picks.count >= Self.limit }

    /// `false` = já está cheio.
    mutating func toggle(_ id: String) -> Bool {
        if let index = picks.firstIndex(of: id) {
            picks.remove(at: index)
            shortFor.remove(id)
            return true
        }
        guard !isFull else { return false }
        picks.append(id)
        return true
    }

    /// As contas na ordem do app, e quem estiver pior por último.
    func ordered(by order: [String]) -> [String] {
        let place = Dictionary(order.enumerated().map { ($1, $0) }, uniquingKeysWith: { a, _ in a })
        return picks.enumerated().sorted { a, b in
            let x = place[a.element] ?? (a.element == Self.worst ? .max : .max - 1), y = place[b.element] ?? (b.element == Self.worst ? .max : .max - 1)
            return x == y ? a.offset < b.offset : x < y
        }.map(\.element)
    }
}

/// Uma conta num lugar pequeno.
struct SurfaceItem: Equatable, Identifiable {
    /// O que foi escolhido: a conta, ou `SurfaceSetup.worst`.
    let pick: String
    let lane: AccountLane
    let quota: Quota?

    var id: String { pick }
    var isShort: Bool { quota?.span.isShort == true && lane.quotas.count > 1 }
    var runsOut: Bool { lane.isReliable && quota?.course.endsAt != nil }

    /// Resolve as escolhas. "Quem estiver pior" nunca repete uma conta que já está ali.
    static func resolve(_ setup: SurfaceSetup, lanes: [AccountLane], order: [String]) -> [SurfaceItem] {
        let picks = setup.ordered(by: order)
        var used = Set(picks)
        return picks.compactMap { pick in
            if pick == SurfaceSetup.worst {
                guard let lane = worst(of: lanes.filter { !used.contains($0.id) }) else { return nil }
                used.insert(lane.id)
                return SurfaceItem(pick: pick, lane: lane, quota: lane.main)
            }
            guard let lane = lanes.first(where: { $0.id == pick }) else { return nil }
            return SurfaceItem(pick: pick, lane: lane, quota: setup.shortFor.contains(pick) ? lane.short ?? lane.main : lane.main)
        }
    }

    /// Quem fica mais tempo sem cota; se ninguém fica, quem tem menos sobra.
    static func worst(of lanes: [AccountLane]) -> AccountLane? {
        lanes.filter { $0.isReliable && $0.main != nil }.enumerated().min { a, b in
            let x = a.element.main!.course, y = b.element.main!.course
            if x.gap != y.gap { return x.gap > y.gap }
            if x.spare != y.spare { return x.spare < y.spare }
            return a.offset < b.offset
        }?.element
    }
}
