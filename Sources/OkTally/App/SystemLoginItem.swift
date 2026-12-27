// Sources/OkTally/App/SystemLoginItem.swift
import Foundation
import ServiceManagement

/// O item de início de verdade (Ajustes do Sistema › Geral › Itens de Início).
@MainActor
final class SystemLoginItem: LoginItem {
    /// O que o antigo `Scripts/install_launch_agent.sh` instalava. Vale como ligado, e sai
    /// quando se liga ou desliga por aqui, para a escolha ser uma só.
    private let oldAgent = URL.homeDirectory.appending(path: "Library/LaunchAgents/com.oktally.app.plist")

    var state: LoginItemState {
        switch SMAppService.mainApp.status {
        case .enabled: return .on
        case .requiresApproval: return .needsApproval
        case .notRegistered, .notFound: return hasOldAgent ? .on : .off
        @unknown default: return .off
        }
    }

    private var hasOldAgent: Bool { FileManager.default.fileExists(atPath: oldAgent.path) }

    func turnOn() throws {
        try SMAppService.mainApp.register()
        try? FileManager.default.removeItem(at: oldAgent)
    }

    func turnOff() throws {
        if hasOldAgent { try FileManager.default.removeItem(at: oldAgent) }
        if SMAppService.mainApp.status == .enabled { try SMAppService.mainApp.unregister() }
    }

    func openSystemSettings() { SMAppService.openSystemSettingsLoginItems() }

    /// O macOS guarda o caminho do app. Registrado de dentro do .dmg, da cópia de quarentena
    /// ou da pasta de build, ele apontaria para algo que não existe no próximo login.
    static func canStay(bundleAt url: URL) -> Bool {
        var volume = statfs()
        let isReadOnly = statfs(url.path, &volume) == 0 && volume.f_flags & UInt32(MNT_RDONLY) != 0
        return url.pathExtension == "app" && !url.pathComponents.contains(".build") && !isReadOnly
    }
}
