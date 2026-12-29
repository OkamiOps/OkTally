import Foundation

/// As contas como as telas as mostram: uma lista, uma ordem.
extension AppModel {
    /// Todas as contas configuradas, na minha ordem.
    func lanes(now: Date = Date()) -> [AccountLane] {
        let directory = AccountDirectory(accounts: accounts)
        return orderedProviders.compactMap { provider in
            let id = provider.id
            return AccountLane.build(
                id: id,
                name: directory.name(for: id, fallback: AccountLabel.baseName(of: provider)),
                snapshot: snapshotsByProvider[id],
                errorKind: errorKindByProvider[id],
                preferredLabel: directory.primaryWindowLabel(forProviderId: id),
                forecast: { self.forecastsByWindow[ForecastWindowID(providerId: id, windowLabel: $0)] },
                trail: { self.trails[ForecastWindowID(providerId: id, windowLabel: $0)] ?? [] },
                now: now
            )
        }
    }

    /// As que aparecem no menu, na ilha aberta e no Horizonte, na ordem escolhida. Sem quota e sem
    /// saldo não há o que desenhar.
    func shownLanes(now: Date = Date()) -> [AccountLane] {
        accountSort.sorted(lanes(now: now).filter { isShown($0.id) && ($0.main != nil || $0.balance != nil || $0.state == .waiting) })
    }

    /// O nome de uma conta nas telas: "Codex Trabalho".
    func accountName(_ id: String) -> String {
        AccountDirectory(accounts: accounts).name(for: id, fallback: orderedProviders.first { $0.id == id }.map(AccountLabel.baseName(of:)) ?? id)
    }

    func isShown(_ id: String) -> Bool { !popoverHiddenProviders.contains(id) }

    func setShown(_ id: String, _ shown: Bool) {
        if shown { popoverHiddenProviders.remove(id) } else { popoverHiddenProviders.insert(id) }
    }

    /// As contas da tela Contas: as configuradas, e as que foram criadas aqui e estão sem login.
    /// - Parameter keeping: as que acabaram de sair, que continuam à vista para poder voltar.
    func accountRows(keeping left: Set<String> = [], now: Date = Date()) -> [AccountLane] {
        let known = Dictionary(lanes(now: now).map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        return orderedProviders.compactMap { provider in
            if let lane = known[provider.id] { return lane }
            guard left.contains(provider.id) || (!AccountID.isLegacy(provider.id) && AccountID.kind(of: provider.id) != .grokbot) else { return nil }
            return AccountLane(id: provider.id, name: accountName(provider.id), kind: AccountID.kind(of: provider.id), state: .signedOut(since: nil))
        }
    }

    func isOn(_ surface: Surface, _ id: String) -> Bool { surfaceItems(surface).contains { $0.lane.id == id } }

    /// Põe ou tira uma conta da ilha ou da barra. `false` = não cabe mais ninguém.
    @discardableResult
    func toggle(_ id: String, on surface: Surface) -> Bool {
        var setup = display[surface]
        // Quem está ali por ser o pior sai tirando "quem estiver pior".
        let isWorst = !setup.picks.contains(id) && surfaceItems(surface).contains { $0.pick == SurfaceSetup.worst && $0.lane.id == id }
        let fits = setup.toggle(isWorst ? SurfaceSetup.worst : id)
        if fits { display[surface] = setup }
        return fits
    }

    func surfaceItems(_ surface: Surface, lanes: [AccountLane]? = nil) -> [SurfaceItem] {
        SurfaceItem.resolve(display[surface], lanes: lanes ?? self.lanes(), order: orderedProviders.map(\.id))
    }

    /// A última vez que alguma conta respondeu.
    var lastReading: Date? { snapshotsByProvider.values.map(\.fetchedAt).max() }

    // MARK: - Cor

    /// A cor da conta em números, para quem mistura.
    func accountTone(_ id: String, dark: Bool) -> AccountTone {
        AccountPalette.tone(paint: display.paints[id], kind: AccountID.kind(of: id), ordinal: AccountDirectory(accounts: accounts).ordinal(of: id) ?? 1, dark: dark)
    }

    /// As tintas de uma conta. No modo "quanto resta" elas saem da escala, e o logo continua dizendo
    /// de quem é.
    func tone(_ id: String, left: Double? = nil, _ ok: OkInk) -> ToneInk {
        let own = accountTone(id, dark: ok.isDark)
        guard display.colorsBy == .left, let left else { return ToneInk(own, ok) }
        let scaled = AccountPalette.custom(usageColorScale.color(atPercent: left), dark: ok.isDark)
        return ToneInk(AccountTone(strong: scaled.strong, deep: scaled.deep, mark: own.mark), ok)
    }

    // MARK: - Ordem

    func sortAccounts(by sort: AccountSort) {
        orderToRestore = nil
        accountSort = sort
    }

    /// `visible` são as contas da lista, já na ordem nova.
    func arrange(_ visible: [String]) {
        providerOrder = AccountSort.seat(visible, in: orderedProviders.map(\.id))
        accountSort = .mine
    }

    /// Guarda a ordem de antes para dar para desfazer, por alguns segundos.
    func offerUndo(of order: [String], _ sort: AccountSort) {
        guard order != orderedProviders.map(\.id) || sort != accountSort else { return }
        orderToRestore = (order, sort)
        forgetOrderTask?.cancel()
        forgetOrderTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(8))
            guard !Task.isCancelled else { return }
            self?.orderToRestore = nil
        }
    }

    func undoOrder() {
        guard let before = orderToRestore else { return }
        forgetOrderTask?.cancel()
        orderToRestore = nil
        providerOrder = before.order
        accountSort = before.sort
    }

    // MARK: - O caminho até aqui

    private static let trailHours = 72.0
    /// Até onde procurar a leitura de antes de um buraco.
    nonisolated private static let gapDays = 31.0

    /// Lê do disco uma vez, na abertura; daí em diante cada leitura acrescenta o seu ponto.
    func loadTrails(of ids: [String], from storage: StorageManaging?, now: Date = Date()) {
        guard let storage else { return }
        let since = now.addingTimeInterval(-Self.trailHours * 3600)
        Task { [weak self] in
            let loaded = await Task.detached(priority: .utility) {
                var all: [ForecastWindowID: [UsageHistoryPoint]] = [:]
                for id in ids {
                    // A última de antes: com o app fechado por dias, é dela que a linha vem.
                    let older = try? storage.history(providerId: id, since: now.addingTimeInterval(-Self.gapDays * 86400), every: 3 * 3600)
                    if let before = older?.last(where: { $0.fetchedAt < since }) { Self.append(before, to: &all) }
                    for snapshot in (try? storage.snapshots(providerId: id, since: since)) ?? [] { Self.append(snapshot, to: &all) }
                }
                return all
            }.value
            guard let self else { return }
            // O que chegou enquanto o disco era lido é mais novo do que ele.
            trails = loaded.merging(trails) { old, new in old + new.filter { $0.date > (old.last?.date ?? .distantPast) } }
        }
    }

    func extendTrails(with snapshot: ProviderSnapshot) {
        var all = trails
        Self.append(snapshot, to: &all)
        let since = snapshot.fetchedAt.addingTimeInterval(-Self.trailHours * 3600)
        for window in snapshot.quotas {
            let id = ForecastWindowID(providerId: snapshot.providerId, windowLabel: window.label)
            // Fica uma de antes, para a linha chegar até a borda.
            if let edge = all[id]?.lastIndex(where: { $0.date < since }), edge > 0 { all[id]?.removeFirst(edge) }
        }
        trails = all
    }

    /// Uma cota parada não acrescenta pontos: só anda o último, que diz até quando ela ficou assim.
    nonisolated static func append(_ snapshot: ProviderSnapshot, to all: inout [ForecastWindowID: [UsageHistoryPoint]]) {
        for window in snapshot.quotas {
            guard let used = window.shape.usedPercent, used.isFinite else { continue }
            let id = ForecastWindowID(providerId: snapshot.providerId, windowLabel: window.label)
            let point = UsageHistoryPoint(date: snapshot.fetchedAt, usedPercent: min(max(used, 0), 100), resetAt: window.shape.resetAt)
            var points = all[id] ?? []
            if let last = points.last, last.usedPercent > 0.05 {
                let renewed = last.resetAt.map { $0 > last.date && $0 <= point.date } ?? false
                if renewed || last.usedPercent - point.usedPercent > 5 {
                    // Renovou no meio: um degrau, e não uma subida aos poucos.
                    let at = renewed ? last.resetAt ?? point.date : point.date
                    points += [.init(date: at, usedPercent: last.usedPercent), .init(date: at, usedPercent: 0)]
                }
            }
            if points.count >= 2, abs(points[points.count - 1].usedPercent - used) < 0.05, abs(points[points.count - 2].usedPercent - used) < 0.05 {
                points[points.count - 1] = point
            } else {
                points.append(point)
            }
            all[id] = points
        }
    }
}

extension AccountDirectory {
    /// "Codex Trabalho": o provedor e o que separa esta conta das irmãs.
    func name(for id: String, fallback: String) -> String {
        let base = AccountID.kind(of: id)?.shortName ?? fallback
        return shortLabel(for: id).map { "\(base) \($0)" } ?? base
    }
}

extension AccountKind {
    /// Como se chama o provedor numa frase.
    var shortName: String {
        switch self {
        case .claude: return "Claude"
        case .codex: return "Codex"
        case .kiro: return "Kiro"
        case .kimi: return "Kimi Code"
        case .kimiAPI: return "Moonshot"
        case .zai: return "GLM Coding"
        case .zaiAPI: return "GLM API"
        case .mistral: return L("Mistral Organização")
        case .mistralAPI: return "Mistral"
        case .qwen: return "Qwen"
        case .deepseek: return "DeepSeek"
        case .metaAPI: return "Meta Muse"
        case .supergrok: return "SuperGrok"
        case .cursor: return "Cursor"
        case .grokbot: return "GrokBot"
        case .copilot: return "Copilot"
        case .devin: return "Devin"
        case .antigravity: return "Antigravity"
        case .openrouter: return "OpenRouter"
        case .minimax: return "MiniMax"
        case .opencode: return "OpenCode"
        case .mimo: return "MiMo"
        case .elevenlabs: return "ElevenLabs"
        case .higgsfield: return "Higgsfield"
        case .alibaba: return "Alibaba Cloud"
        case .compatible: return L("API compatível")
        }
    }
}
