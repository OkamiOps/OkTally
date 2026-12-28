// Sources/OkTally/UI/AgentsSection.swift
import AppKit
import SwiftUI

/// O que ensina um agente a consultar as cotas. É só um texto para colar: o app não mexe no
/// CLAUDE.md nem no AGENTS.md de ninguém, que valem para todos os projetos da pessoa.
///
/// Em inglês, como a resposta do comando: quem lê é o agente.
enum AgentInstructions {
    /// Dentro do app, para nunca ficar para trás numa atualização.
    private static func command(in app: URL) -> URL { app.appending(path: "Contents/Helpers/oktally") }

    static func isAvailable(in app: URL) -> Bool {
        FileManager.default.isExecutableFile(atPath: command(in: app).path)
    }

    static func text(app: URL) -> String {
        let path = command(in: app).path
        return """
            ## AI subscription quotas (OkTally)

            `\(path.contains(" ") ? "'\(path)'" : path)` prints how much quota each of my AI subscriptions has left, most left first, and when it renews.

            - Run it before delegating heavy work or choosing a model, unless I named one.
            - Prefer the accounts with the most left. Avoid the ones at 0% and the ones it warns will run out before renewing.
            - If I named a model, use it, and tell me if its quota is about to run out.

            """
    }
}

struct AgentsSection: View {
    let app: URL
    @State private var justCopied = false

    var body: some View {
        Section(L("Agentes de IA")) {
            HStack(spacing: Theme.Space.md) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(L("Mostrar as cotas aos agentes"))
                    Text(L("Um comando diz ao Claude Code, ao Codex e aos outros quanto sobra em cada conta, para eles escolherem sozinhos. Cole a instrução no CLAUDE.md ou no AGENTS.md."))
                        .font(.caption).foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
                Button {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(AgentInstructions.text(app: app), forType: .string)
                    justCopied = true
                } label: {
                    Label(justCopied ? L("Copiada") : L("Copiar instrução"), systemImage: justCopied ? "checkmark" : "doc.on.doc")
                }
                .fixedSize()
            }
        }
        .task(id: justCopied) {
            guard justCopied else { return }
            try? await Task.sleep(for: .seconds(2))
            justCopied = false
        }
    }
}
