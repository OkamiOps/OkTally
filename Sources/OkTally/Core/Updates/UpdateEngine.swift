// Sources/OkTally/Core/Updates/UpdateEngine.swift
import Foundation

/// Uma versão nova que o motor encontrou no feed.
struct UpdateRelease: Equatable {
    /// `CFBundleShortVersionString` da versão ("0.15.0").
    let version: String
    /// Página da release, com as notas completas.
    let page: URL?
}

/// O que pode dar errado, só nas categorias que mudam o que a tela faz. O motor traduz os
/// códigos do Sparkle para cá.
enum UpdateFailure: Equatable {
    /// Sem rede ou feed fora do ar. Numa busca de fundo não vira aviso nenhum.
    case network
    /// O arquivo baixado não tem a assinatura certa: nunca é instalado.
    case invalidSignature
    /// O app está num lugar onde não se escreve (dentro do .dmg, ou em quarentena).
    case notWritable
    case other(String)
}

enum UpdateEngineEvent: Equatable {
    case upToDate
    /// Achou e não baixou: a atualização automática está desligada.
    case found(UpdateRelease)
    /// `progress` é `nil` quando não se sabe o tamanho.
    case downloading(UpdateRelease?, progress: Double?)
    /// Baixada, conferida e pronta para trocar.
    case ready(UpdateRelease)
    case failed(UpdateFailure)
}

/// O atualizador visto pelo `UpdateController`. É um protocolo para o Sparkle ficar num
/// arquivo só (`SparkleUpdateEngine`) e o comportamento ter teste sem rede.
@MainActor
protocol UpdateEngine: AnyObject {
    var onEvent: ((UpdateEngineEvent) -> Void)? { get set }
    /// Baixar sozinho o que encontrar.
    var installsAutomatically: Bool { get set }
    func start()
    func check()
    /// Baixa a versão anunciada em `.found`.
    func download()
    /// Troca o app pela versão anunciada em `.ready` e o reabre.
    func install()
}
