// Sources/OkTally/Storage/StorageManaging.swift
import Foundation

protocol StorageManaging {
    func save(_ snapshot: ProviderSnapshot) throws
    func latestSnapshot(providerId: String) throws -> ProviderSnapshot?
    func snapshots(providerId: String, since: Date) throws -> [ProviderSnapshot]
    /// O mesmo, com uma leitura só por trecho de `every` segundos: a última de cada um.
    func history(providerId: String, since: Date, every: TimeInterval) throws -> [ProviderSnapshot]
    /// Thins out what is strictly older than `cutoff`, down to the last snapshot of each
    /// local day (the table grows on every poll forever otherwise).
    func prune(olderThan cutoff: Date) throws
    /// Apaga TODO o histórico de uma conta — usado quando o dono remove a conta.
    func deleteSnapshots(providerId: String) throws
}

extension StorageManaging {
    func history(providerId: String, since: Date, every: TimeInterval) throws -> [ProviderSnapshot] {
        let all = try snapshots(providerId: providerId, since: since)
        func stretch(_ snapshot: ProviderSnapshot) -> Double { (snapshot.fetchedAt.timeIntervalSinceReferenceDate / every).rounded(.down) }
        return all.indices.filter { $0 == all.count - 1 || stretch(all[$0]) != stretch(all[$0 + 1]) }.map { all[$0] }
    }
}
