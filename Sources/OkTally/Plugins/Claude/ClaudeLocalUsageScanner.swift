// Sources/OkTally/Plugins/Claude/ClaudeLocalUsageScanner.swift
import Foundation

/// Constrói o `TokenAnalytics` do Claude a partir dos transcritos locais do Claude Code
/// (`~/.claude/projects/**/*.jsonl`) — a mesma fonte que ferramentas como ccusage leem.
/// Cada linha "assistant" carrega `message.usage` com contagens de tokens; somamos
/// input + output + cache (criação e leitura) por dia local e preservamos o breakdown por
/// modelo para custo equivalente de API.
///
/// O corpus pode passar de centenas de MB, então há um cache incremental por arquivo
/// (mtime+size → totais por dia/modelo) persistido em Application Support: só arquivos
/// novos ou alterados são re-parseados. Deduplicação por `message.id`+`requestId` é feita
/// DENTRO de cada arquivo; mensagens repetidas entre arquivos (sessões retomadas com
/// --resume) podem contar duas vezes — limitação aceita e documentada.
final class ClaudeLocalUsageScanner {
    struct ModelTokenBreakdown: Codable, Equatable {
        var inputTokens: Int
        var outputTokens: Int
        var cacheReadTokens: Int
        var cacheWriteTokens: Int
        var cacheWrite1hTokens: Int

        static let zero = ModelTokenBreakdown(inputTokens: 0, outputTokens: 0, cacheReadTokens: 0, cacheWriteTokens: 0, cacheWrite1hTokens: 0)
        var totalTokens: Int { inputTokens + outputTokens + cacheReadTokens + cacheWriteTokens + cacheWrite1hTokens }

        static func += (sum: inout ModelTokenBreakdown, other: ModelTokenBreakdown) {
            sum.inputTokens += other.inputTokens
            sum.outputTokens += other.outputTokens
            sum.cacheReadTokens += other.cacheReadTokens
            sum.cacheWriteTokens += other.cacheWriteTokens
            sum.cacheWrite1hTokens += other.cacheWrite1hTokens
        }

        func detail(modelId: String) -> UsageDetail {
            UsageDetail(modelId: modelId, promptTokens: inputTokens, completionTokens: outputTokens,
                        cacheReadTokens: cacheReadTokens, cacheWriteTokens: cacheWriteTokens,
                        cacheWrite1hTokens: cacheWrite1hTokens)
        }
    }

    /// Tudo o que se gastou num dia, somados os arquivos.
    private struct DayTotal {
        var tokens = 0
        var models: [String: ModelTokenBreakdown] = [:]
    }

    struct ParsedFile: Equatable {
        let days: [String: Int]
        /// day → model → tokens separados por tipo de input.
        let modelDays: [String: [String: ModelTokenBreakdown]]
    }

    struct FileDigest: Codable, Equatable {
        static let currentFormatVersion = 3

        /// Versão sem default propositalmente: caches do formato anterior falham o decode
        /// e são reconstruídos uma única vez com o breakdown por modelo.
        let formatVersion: Int
        let mtime: Double
        let size: Int64
        let days: [String: Int]
        let modelDays: [String: [String: ModelTokenBreakdown]]
    }

    private let projectsDir: String
    private let cachePath: String?
    private var cache: [String: FileDigest] = [:]
    private var cacheLoaded = false

    init(
        projectsDir: String = NSHomeDirectory() + "/.claude/projects",
        cachePath: String? = NSHomeDirectory() + "/Library/Application Support/OkTally/claude-usage-cache.json"
    ) {
        self.projectsDir = projectsDir
        self.cachePath = cachePath
    }

    /// Varre o corpus e devolve os baldes diários dos últimos `windowDays`. `nil` quando
    /// o diretório não existe (Claude Code não instalado). Nunca lança. O breakdown por
    /// modelo cobre os últimos 30 dias porque é a janela usada para equivalência de custo.
    ///
    /// O Claude Code apaga conversas antigas. A leitura que percebe a falta de um arquivo
    /// ainda conta os dias dele, tirados do cache, e a seguinte já não: quem os guarda para
    /// sempre é o `TokenHistoryStore`, que recebe cada leitura. Vale o maior dos dois totais,
    /// e não a soma, porque ele também muda arquivos de pasta (ao apagar uma worktree).
    func analytics(windowDays: Int = 365, now: Date = Date()) -> TokenAnalytics? {
        guard FileManager.default.fileExists(atPath: projectsDir) else { return nil }
        loadCacheIfNeeded()

        let files = jsonlFiles()
        guard !files.isEmpty else { return nil }

        let lastReading = Self.totals(of: cache.values)
        var newCache: [String: FileDigest] = [:]
        var cacheChanged = false

        struct FileAttributesSnapshot {
            let path: String
            let mtime: Double
            let size: Int64
        }

        var snapshots: [FileAttributesSnapshot] = []
        snapshots.reserveCapacity(files.count)
        for file in files {
            guard let attributes = try? FileManager.default.attributesOfItem(atPath: file),
                  let mtime = (attributes[.modificationDate] as? Date)?.timeIntervalSinceReferenceDate,
                  let size = (attributes[.size] as? NSNumber)?.int64Value
            else { continue }
            snapshots.append(FileAttributesSnapshot(path: file, mtime: mtime, size: size))
        }

        // Parse é a parte cara e os arquivos são independentes. O scanner antigo lia os
        // 6GB do corpus serialmente; aqui até oito workers bastam para saturar SSD/CPU sem
        // mapear dezenas de transcripts gigantes ao mesmo tempo. Resultados entram no
        // array por índice, então não há estado compartilhado mutável.
        var digests = [FileDigest?](repeating: nil, count: snapshots.count)
        var parseJobs: [(index: Int, snapshot: FileAttributesSnapshot)] = []
        for (index, snapshot) in snapshots.enumerated() {
            if let cached = cache[snapshot.path], cached.formatVersion == FileDigest.currentFormatVersion,
               cached.mtime == snapshot.mtime, cached.size == snapshot.size {
                digests[index] = cached
            } else {
                parseJobs.append((index, snapshot))
            }
        }

        if !parseJobs.isEmpty {
            let parallelism = min(8, max(1, ProcessInfo.processInfo.activeProcessorCount))
            let slots = DispatchSemaphore(value: parallelism)
            let digestLock = NSLock()
            DispatchQueue.concurrentPerform(iterations: parseJobs.count) { jobIndex in
                slots.wait()
                let job = parseJobs[jobIndex]
                let parsed = Self.parseFileDetailed(atPath: job.snapshot.path)
                let digest = FileDigest(
                    formatVersion: FileDigest.currentFormatVersion,
                    mtime: job.snapshot.mtime,
                    size: job.snapshot.size,
                    days: parsed.days,
                    modelDays: parsed.modelDays
                )
                digestLock.lock()
                digests[job.index] = digest
                digestLock.unlock()
                slots.signal()
            }
            cacheChanged = true
        }


        for (index, snapshot) in snapshots.enumerated() {
            guard let digest = digests[index] else { continue }
            newCache[snapshot.path] = digest
        }
        let totals = Self.totals(of: newCache.values).merging(lastReading) { now, before in
            now.tokens >= before.tokens ? now : before
        }

        if cacheChanged || newCache.keys != cache.keys {
            cache = newCache
            saveCache()
        }

        let cutoff = TokenAnalytics.dayKey(now.addingTimeInterval(-Double(windowDays) * 24 * 3600))
        let buckets = totals
            .filter { $0.key >= cutoff }
            .map { day, total in
                DailyTokens(day: day, tokens: total.tokens,
                            models: total.models.map { $1.detail(modelId: $0) }.sorted { $0.modelId < $1.modelId })
            }
        guard !buckets.isEmpty else { return nil }

        let costCutoff = TokenAnalytics.dayKey(now.addingTimeInterval(-30 * 24 * 3600))
        var totalsByModel: [String: ModelTokenBreakdown] = [:]
        for (day, total) in totals where day >= costCutoff {
            for (model, tokens) in total.models { totalsByModel[model, default: .zero] += tokens }
        }
        let details = totalsByModel
            .filter { $0.value.totalTokens > 0 }
            .map { $1.detail(modelId: $0) }
            .sorted { $0.modelId < $1.modelId }

        return TokenAnalytics(usageDetails: details.isEmpty ? nil : details, dailyBuckets: buckets)
    }

    private static func totals(of digests: some Sequence<FileDigest>) -> [String: DayTotal] {
        var totals: [String: DayTotal] = [:]
        for digest in digests {
            for (day, tokens) in digest.days { totals[day, default: DayTotal()].tokens += tokens }
            for (day, models) in digest.modelDays {
                for (model, tokens) in models { totals[day, default: DayTotal()].models[model, default: .zero] += tokens }
            }
        }
        return totals
    }

    // MARK: - Parsing de um arquivo

    /// Totais por dia de um único .jsonl. Mantido para testes e para chamadas antigas;
    /// `parseFileDetailed` é a fonte completa.
    static func parseFile(atPath path: String) -> [String: Int] {
        parseFileDetailed(atPath: path).days
    }

    /// Totais por dia e por modelo de um único .jsonl. Estático e puro (fora o I/O) para
    /// ser testável.
    static func parseFileDetailed(atPath path: String) -> ParsedFile {
        // `.mappedIfSafe` + busca binária evitam a dupla cópia que tornava o cold scan
        // inviável em corpora grandes: antes cada transcript inteiro virava `String` e
        // `split` retia o buffer completo, mesmo quando 99% das linhas não tinham usage.
        // Aqui só as linhas candidatas são materializadas para o parser JSON.
        guard let data = try? Data(contentsOf: URL(fileURLWithPath: path), options: [.mappedIfSafe]) else {
            return ParsedFile(days: [:], modelDays: [:])
        }

        let formats = Formats()
        let usageNeedle = Data("\"usage\"".utf8)
        let assistantNeedle = Data("\"assistant\"".utf8)

        var days: [String: Int] = [:]
        var modelDays: [String: [String: ModelTokenBreakdown]] = [:]
        var seen = Set<String>()
        var preParsedSeen = Set<String>()

        var lineStart = data.startIndex
        while lineStart < data.endIndex {
            let lineEnd = data[lineStart...].firstIndex(of: 0x0a) ?? data.endIndex
            let line = data[lineStart..<lineEnd]
            lineStart = lineEnd < data.endIndex ? data.index(after: lineEnd) : data.endIndex

            // Filtro barato antes do JSON: só linhas de assistant com usage interessam.
            guard line.range(of: usageNeedle) != nil, line.range(of: assistantNeedle) != nil else { continue }

            // Streaming repete a mesma mensagem dezenas de vezes com o mesmo usage. As
            // chaves estruturais podem ser extraídas por bytes com segurança porque aspas
            // dentro do conteúdo textual chegam escapadas (\\"), nunca como a sequência
            // crua \"requestId\":\". Pular essas repetições evita parsear centenas de MB
            // de JSON que seriam descartados pelo `seen` logo depois.
            let preMessageId = stringValue(in: line, key: "id", prefix: "msg_")
            let preRequestId = stringValue(in: line, key: "requestId")
            if !(preMessageId ?? "").isEmpty || !(preRequestId ?? "").isEmpty {
                guard preParsedSeen.insert((preMessageId ?? "") + "#" + (preRequestId ?? "")).inserted else { continue }
            }

            // O JSON vira objetos do Foundation, que sem o pool só são soltos no fim do
            // arquivo: em conversas longas, centenas de MB.
            guard let answer = autoreleasepool(invoking: { answer(in: line, formats) }) else { continue }

            // Streaming grava a mesma mensagem em várias linhas conforme os blocos
            // chegam. O usage observado se repete nessas linhas, então cada combinação
            // id+requestId pode contar uma única vez.
            if let key = answer.key {
                guard seen.insert(key).inserted else { continue }
            }
            guard answer.tokens.totalTokens > 0 else { continue }

            days[answer.day, default: 0] += answer.tokens.totalTokens
            modelDays[answer.day, default: [:]][answer.model, default: .zero] += answer.tokens
        }
        return ParsedFile(days: days, modelDays: modelDays)
    }

    /// Criar um formatador custa mais que ler a linha: um de cada por arquivo.
    private struct Formats {
        let isoWithFraction = ISO8601DateFormatter()
        let iso = ISO8601DateFormatter()
        let day = DateFormatter()

        init() {
            isoWithFraction.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
            day.locale = Locale(identifier: "en_US_POSIX")
            day.dateFormat = "yyyy-MM-dd"
        }
    }

    /// Uma resposta do modelo.
    private struct Answer {
        /// `nil` quando a linha não traz id nenhum: não dá para saber se é repetida.
        let key: String?
        let day: String
        let model: String
        let tokens: ModelTokenBreakdown
    }

    private static func answer(in line: Data, _ formats: Formats) -> Answer? {
        guard let object = try? JSONSerialization.jsonObject(with: line) as? [String: Any],
              object["type"] as? String == "assistant",
              let message = object["message"] as? [String: Any],
              let usage = message["usage"] as? [String: Any],
              let timestampRaw = object["timestamp"] as? String,
              let timestamp = formats.isoWithFraction.date(from: timestampRaw) ?? formats.iso.date(from: timestampRaw)
        else { return nil }

        // `cache_creation_input_tokens` é o total; o objeto `cache_creation` separa
        // TTL de 5min e 1h. Quando ele falta em versões antigas, tratamos tudo como
        // 5min — fallback conservador, porque é o preço menor e não inventa TTL longo.
        let cacheCreation = usage["cache_creation"] as? [String: Any]
        var cacheWrite5m = intValue(cacheCreation?["ephemeral_5m_input_tokens"])
        var cacheWrite1h = intValue(cacheCreation?["ephemeral_1h_input_tokens"])
        if cacheWrite5m + cacheWrite1h == 0 {
            cacheWrite5m = intValue(usage["cache_creation_input_tokens"])
            cacheWrite1h = 0
        }

        let messageId = message["id"] as? String ?? ""
        let requestId = object["requestId"] as? String ?? ""
        return Answer(
            key: messageId.isEmpty && requestId.isEmpty ? nil : "\(messageId)#\(requestId)",
            day: formats.day.string(from: timestamp),
            model: message["model"] as? String ?? "unknown",
            tokens: ModelTokenBreakdown(
                inputTokens: intValue(usage["input_tokens"]),
                outputTokens: intValue(usage["output_tokens"]),
                cacheReadTokens: intValue(usage["cache_read_input_tokens"]),
                cacheWriteTokens: cacheWrite5m,
                cacheWrite1hTokens: cacheWrite1h
            )
        )
    }

    /// Extrai um valor string simples de uma linha JSON sem materializar o objeto
    /// inteiro. Usado apenas para deduplicação barata; os números de uso continuam sendo
    /// lidos pelo parser JSON real, então um formato inesperado degrada para o caminho
    /// completo em vez de virar token inventado.
    private static func stringValue(in data: Data, key: String, prefix: String? = nil) -> String? {
        let needle = Data(("\"" + key + "\":\"").utf8)
        guard let range = data.range(of: needle) else { return nil }
        var end = range.upperBound
        var escaped = false
        while end < data.endIndex {
            let byte = data[end]
            if byte == 0x22 && !escaped { break } // "
            if byte == 0x5c { // \
                escaped.toggle()
            } else {
                escaped = false
            }
            end = data.index(after: end)
        }
        guard end < data.endIndex else { return nil }
        guard let value = String(data: data[range.upperBound..<end], encoding: .utf8) else { return nil }
        if let prefix, !value.hasPrefix(prefix) { return nil }
        return value
    }

    private static func intValue(_ value: Any?) -> Int {
        (value as? Int) ?? (value as? Double).map(Int.init) ?? 0
    }

    // MARK: - Arquivos e cache

    private func jsonlFiles() -> [String] {
        guard let enumerator = FileManager.default.enumerator(atPath: projectsDir) else { return [] }
        var files: [String] = []
        while let relative = enumerator.nextObject() as? String {
            guard relative.hasSuffix(".jsonl") else { continue }
            files.append(projectsDir + "/" + relative)
        }
        return files.sorted()
    }

    private func loadCacheIfNeeded() {
        guard !cacheLoaded else { return }
        cacheLoaded = true
        guard let cachePath,
              let data = FileManager.default.contents(atPath: cachePath),
              let decoded = try? JSONDecoder().decode([String: FileDigest].self, from: data)
        else { return }
        cache = decoded
    }

    private func saveCache() {
        guard let cachePath, let data = try? JSONEncoder().encode(cache) else { return }
        try? data.write(to: URL(fileURLWithPath: cachePath), options: .atomic)
    }
}
