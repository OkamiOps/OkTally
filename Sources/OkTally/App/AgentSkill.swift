import Foundation

/// Ensina os agentes deste Mac a consultar as cotas. É uma skill numa pasta só dela: nenhum
/// CLAUDE.md ou AGENTS.md é tocado, e desligar apaga a pasta.
@MainActor
final class AgentSkill: ObservableObject {
    struct Agent: Equatable {
        let name: String
        /// Existe esta pasta? Então o agente existe.
        let sign: String
        /// Onde ele procura skills, dentro da pasta da pessoa.
        let skills: String
    }

    static let agents = [
        Agent(name: "Claude Code", sign: ".claude", skills: ".claude/skills"),
        Agent(name: "Codex", sign: ".codex", skills: ".agents/skills")
    ]
    static let folder = "oktally"
    /// Só o arquivo com isto dentro é nosso para reescrever ou apagar.
    static let mark = "<!-- Written by OkTally. Turn it off in OkTally's settings. -->"
    private static let key = "agents.skill"

    @Published private(set) var isOn: Bool
    /// Por que não deu para gravar.
    @Published private(set) var failure: String?

    private let command: URL
    private let home: URL
    private let defaults: UserDefaults

    /// `nil` quando o comando não vem com este app: testes e `swift run`.
    init?(app: URL, home: URL = .homeDirectory, defaults: UserDefaults) {
        command = app.appending(path: "Contents/Helpers/oktally")
        guard FileManager.default.isExecutableFile(atPath: command.path) else { return nil }
        self.home = home
        self.defaults = defaults
        isOn = defaults.bool(forKey: Self.key)
    }

    /// Os agentes instalados neste Mac.
    var found: [Agent] { Self.agents.filter { FileManager.default.fileExists(atPath: home.appending(path: $0.sign).path) } }

    func set(_ on: Bool) {
        isOn = on
        defaults.set(on, forKey: Self.key)
        refresh()
    }

    /// Deixa o disco como a chave diz. Roda também a cada abertura: o app pode ter mudado de pasta, e
    /// um agente pode ter chegado depois.
    func refresh() {
        failure = nil
        for agent in Self.agents {
            let folder = home.appending(path: agent.skills).appending(path: Self.folder), file = folder.appending(path: "SKILL.md")
            let current = try? String(contentsOf: file, encoding: .utf8), isOurs = current?.contains(Self.mark) == true
            do {
                if isOn, found.contains(agent) {
                    // Uma skill com o mesmo nome feita por outra pessoa fica como está.
                    guard isOurs || current == nil else {
                        failure = LF("Já existe outra skill em %@.", folder.path.replacingOccurrences(of: home.path, with: "~"))
                        continue
                    }
                    let text = Self.text(command: command.path)
                    guard current != text else { continue }
                    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
                    try text.write(to: file, atomically: true, encoding: .utf8)
                } else if isOurs {
                    try FileManager.default.removeItem(at: file)
                    // A pasta só vai junto se não sobrou nada dentro dela.
                    if (try? FileManager.default.contentsOfDirectory(atPath: folder.path))?.isEmpty == true { try FileManager.default.removeItem(at: folder) }
                }
            } catch {
                failure = error.localizedDescription
            }
        }
    }

    /// Em inglês, como a resposta do comando: quem lê é o agente.
    static func text(command path: String) -> String {
        let quoted = path.contains(" ") ? "\"\(path)\"" : path
        return """
            ---
            name: oktally
            description: Shows how much quota is left in each of the user's AI subscriptions (Claude, Codex, Cursor, SuperGrok, Kiro and others), when each one renews, and which will run out first. Use it before delegating heavy work, spawning subagents, or choosing a model or provider, and whenever the user asks about usage, limits or quota.
            allowed-tools: Bash(\(quoted)), Bash(\(quoted) *)
            ---
            \(mark)

            # AI subscription quotas

            Run this. It reads a local file, so it is instant and costs nothing:

                \(quoted)

            It prints one line per account, most quota left first, with when it renews and a warning when it runs out before that. Add `--json` for the same data as JSON.

            - Prefer the accounts with the most left. Avoid the ones at 0% and the ones that run out before renewing.
            - If the user named a model, use that one, and tell them if its quota is about to run out.
            - If it says there are no quotas yet, OkTally has not read them. Carry on without it.

            """
    }
}
