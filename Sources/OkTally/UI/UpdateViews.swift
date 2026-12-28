// Sources/OkTally/UI/UpdateViews.swift
import SwiftUI

extension UpdateFailure {
    var message: String {
        switch self {
        case .network: return L("Não deu para verificar agora. Confira a conexão e tente de novo.")
        case .server: return L("Não deu para verificar agora: o servidor das atualizações respondeu com erro. Tente mais tarde.")
        case .invalidSignature: return L("A versão baixada não tem a assinatura do OkTally e não foi instalada.")
        case .notWritable: return L("Mova o OkTally para a pasta Aplicativos para ele poder se atualizar.")
        case .other(let detail): return detail
        }
    }
}

// MARK: - Menu

/// O que o topo do menu diz sobre uma atualização. `nil` = nada: procurar, estar em dia e
/// ficar sem internet não são assunto de quem abriu o menu para ver as cotas.
struct UpdateBadge: Equatable {
    let text: String
    let symbol: String
    let help: String
    /// O clique instala. `false` = só informa.
    let isButton: Bool

    init?(_ phase: UpdateController.Phase) {
        switch phase {
        case .idle, .checking, .failed(.network), .failed(.server), .failed(.other):
            return nil
        case .available(let release):
            text = LF("Atualizar para a %@", release.version)
            symbol = "arrow.down.circle.fill"
            help = L("Baixa, confere a assinatura e reinicia o OkTally.")
            isButton = true
        case .downloading(_, let progress):
            text = progress.map { LF("Baixando %d%%", Int($0 * 100)) } ?? L("Baixando…")
            symbol = "arrow.down.circle"
            help = L("A versão nova está sendo baixada.")
            isButton = false
        case .ready(let release):
            text = LF("%@ pronta · reiniciar", release.version)
            symbol = "arrow.clockwise.circle.fill"
            help = L("Clique para reiniciar já. Com a atualização automática ligada, isso acontece sozinho quando você fechar o menu.")
            isButton = true
        case .installing:
            text = L("Reiniciando…")
            symbol = "arrow.clockwise.circle"
            help = ""
            isButton = false
        case .failed(let failure):
            text = failure == .notWritable ? L("Mova para Aplicativos") : L("Atualização recusada")
            symbol = "exclamationmark.triangle.fill"
            help = failure.message
            isButton = false
        }
    }
}
