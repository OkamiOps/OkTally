// Sources/OkTally/Core/LoginItemController.swift
import Foundation

enum LoginItemState: Equatable {
    case on
    case off
    /// Desligado em Ajustes do Sistema: só lá dá para religar.
    case needsApproval
}

/// A lista "Abrir no Início de Sessão" do macOS, vista pelo app.
@MainActor
protocol LoginItem: AnyObject {
    var state: LoginItemState { get }
    func turnOn() throws
    func turnOff() throws
    func openSystemSettings()
}

/// Abrir junto com o Mac. Fechado, o OkTally não guarda histórico nem avisa nada, e um Mac
/// que reiniciou de madrugada fica assim até alguém lembrar.
///
/// O macOS é a fonte da verdade, porque dá para mudar por lá. Aqui só fica guardado que a
/// pergunta do menu já foi respondida: entrar no início do Mac de alguém pede um "sim".
@MainActor
final class LoginItemController: ObservableObject {
    @Published private(set) var state: LoginItemState
    @Published private(set) var isAsking = false
    /// Por que o macOS recusou, nas palavras dele.
    @Published private(set) var failure: String?

    private static let answeredKey = "loginItem.answered"
    private let item: LoginItem
    private let defaults: UserDefaults

    init(item: LoginItem, defaults: UserDefaults) {
        self.item = item
        self.defaults = defaults
        state = item.state
        refresh()
    }

    func refresh() {
        state = item.state
        if state != .off { defaults.set(true, forKey: Self.answeredKey) }
        isAsking = !defaults.bool(forKey: Self.answeredKey)
    }

    func answer(_ yes: Bool) {
        defaults.set(true, forKey: Self.answeredKey)
        if yes { set(true) } else { refresh() }
    }

    func set(_ on: Bool) {
        failure = nil
        do {
            if on { try item.turnOn() } else { try item.turnOff() }
        } catch {
            failure = error.localizedDescription
        }
        refresh()
        if on, state == .needsApproval {
            failure = nil
            item.openSystemSettings()
        }
    }

    func openSystemSettings() { item.openSystemSettings() }
}
