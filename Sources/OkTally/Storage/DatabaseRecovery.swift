// Sources/OkTally/Storage/DatabaseRecovery.swift
import Foundation
import GRDB
import os

extension Configuration {
    /// Espera a vez em vez de falhar na hora: outro OkTally aberto por um instante (durante
    /// uma atualização, por exemplo) segura o banco por milissegundos.
    static var patient: Configuration {
        var configuration = Configuration()
        configuration.busyMode = .timeout(5)
        return configuration
    }
}

/// Abre um banco do app sem nunca apagar histórico.
enum DatabaseRecovery {
    private static let log = Logger(subsystem: "com.oktally.app", category: "storage")

    /// Um arquivo estragado vai para o lado (`.damaged`, guardando só o último) e outro
    /// começa no lugar. Qualquer outra falha (travado, sem espaço, sem permissão) devolve
    /// `nil` sem encostar nele: o arquivo está bom, quem não pôde abrir foi este momento.
    static func open<Store>(_ path: String, _ make: (String) throws -> Store) -> Store? {
        do {
            return try make(path)
        } catch let error as DatabaseError where [.SQLITE_NOTADB, .SQLITE_CORRUPT].contains(error.resultCode) {
            log.error("\(path, privacy: .public) está estragado e foi posto de lado: \(error.localizedDescription, privacy: .public)")
            let files = FileManager.default
            for suffix in ["", "-wal", "-shm", "-journal"] where files.fileExists(atPath: path + suffix) {
                try? files.removeItem(atPath: path + ".damaged" + suffix)
                try? files.moveItem(atPath: path + suffix, toPath: path + ".damaged" + suffix)
            }
            return try? make(path)
        } catch {
            log.error("\(path, privacy: .public) não abriu: \(error.localizedDescription, privacy: .public)")
            return nil
        }
    }
}
