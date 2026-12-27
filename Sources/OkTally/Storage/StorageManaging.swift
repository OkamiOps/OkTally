// Sources/OkTally/Storage/StorageManaging.swift
import Foundation

protocol StorageManaging {
    func save(_ snapshot: ProviderSnapshot) throws
    func latestSnapshot(providerId: String) throws -> ProviderSnapshot?
    func snapshots(providerId: String, since: Date) throws -> [ProviderSnapshot]
    /// Thins out what is strictly older than `cutoff`, down to the last snapshot of each
    /// local day (the table grows on every poll forever otherwise).
    func prune(olderThan cutoff: Date) throws
    /// Apaga TODO o histórico de uma conta — usado quando o dono remove a conta.
    func deleteSnapshots(providerId: String) throws
}
