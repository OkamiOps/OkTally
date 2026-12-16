import AppKit
import SwiftUI
import XCTest
@testable import OkTally

/// O `Chart` precisa passar pelo ciclo de layout do AppKit: `ImageRenderer` não dá a
/// mesma garantia para marcas e eixos do Swift Charts. Estes renders não abrem nem
/// ativam uma janela; a `NSWindow` existe apenas para hospedar a árvore offscreen antes
/// do `cacheDisplay(in:to:)`.
@MainActor
final class ForecastStaticRenderTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    func test_forecastChartRendersInBothSchemesAtNormalAndNarrowWidths() throws {
        let cases: [(name: String, scheme: ColorScheme, size: CGSize)] = [
            ("dark-normal", .dark, CGSize(width: 680, height: 280)),
            ("dark-narrow", .dark, CGSize(width: 320, height: 280)),
            ("light-normal", .light, CGSize(width: 680, height: 280)),
            ("light-narrow", .light, CGSize(width: 320, height: 280))
        ]

        for renderCase in cases {
            let bitmap = try render(scheme: renderCase.scheme, size: renderCase.size, name: renderCase.name)
            assertChartIsVisibleAndUnclipped(bitmap, named: renderCase.name)
        }
    }

    func test_forecastBarsRenderAtPopoverWidthInBothSchemes() throws {
        for scheme in [ColorScheme.dark, .light] {
            let name = scheme == .dark ? "dark" : "light"
            let view = ForecastBarsView(
                providerId: forecast.id.providerId,
                providerName: "Claude Code",
                forecast: forecast,
                now: now
            )
            let bitmap = try renderView(
                view,
                scheme: scheme,
                size: CGSize(width: 360, height: 190),
                artifactName: "OkTally-ForecastBars-\(name).png"
            )
            assertViewIsVisibleAndUnclipped(bitmap, named: "bars-\(name)")
        }
    }

    func test_forecastDetailRendersInBothSchemesAtNormalAndNarrowWidths() throws {
        let cases: [(name: String, scheme: ColorScheme, size: CGSize)] = [
            ("dark-normal", .dark, CGSize(width: 680, height: 520)),
            ("dark-narrow", .dark, CGSize(width: 320, height: 620)),
            ("light-normal", .light, CGSize(width: 680, height: 520)),
            ("light-narrow", .light, CGSize(width: 320, height: 620))
        ]

        for renderCase in cases {
            let view = ForecastDetailView(
                providerId: forecast.id.providerId,
                forecasts: [forecast, saferForecast],
                now: now
            )
            let bitmap = try renderView(
                view,
                scheme: renderCase.scheme,
                size: renderCase.size,
                artifactName: "OkTally-ForecastDetail-\(renderCase.name).png"
            )
            assertViewIsVisibleAndUnclipped(bitmap, named: "detail-\(renderCase.name)")
        }
    }

    func test_inlinePacesRenderMultipleModelsAtPopoverWidth() throws {
        for scheme in [ColorScheme.dark, .light] {
            let name = scheme == .dark ? "dark" : "light"
            let view = VStack(alignment: .leading, spacing: 8) {
                ForecastInlinePaceView(
                    providerId: forecast.id.providerId,
                    forecast: forecast,
                    now: now
                )
                ForecastInlinePaceView(
                    providerId: saferForecast.id.providerId,
                    forecast: saferForecast,
                    now: now
                )
                ForecastInlinePaceView(
                    providerId: collectingForecast.id.providerId,
                    forecast: collectingForecast,
                    now: now
                )
            }
            let bitmap = try renderView(
                view,
                scheme: scheme,
                size: CGSize(width: 370, height: 300),
                artifactName: "OkTally-ForecastInline-\(name).png"
            )
            assertViewIsVisibleAndUnclipped(bitmap, named: "inline-\(name)")
        }
    }

    func test_popoverRendersOneExpandedAndEveryOtherRenewablePaceInline() async throws {
        let model = try await multiForecastPopoverModel()
        XCTAssertEqual(model.forecastsByWindow.count, 4)
        XCTAssertNotNil(model.selectedForecast)

        let bitmap = try renderView(
            PopoverContentView(appModel: model).frame(width: 410),
            scheme: .dark,
            size: CGSize(width: 434, height: 1_240),
            artifactName: "OkTally-ForecastPopover-multiple.png"
        )
        assertViewIsVisibleAndUnclipped(bitmap, named: "popover-multiple")
    }

    func test_codexDetailRendersGeneralWeeklyAsHeroWhenSparkIsTighter() async throws {
        let model = try await multiForecastPopoverModel()
        let provider = try XCTUnwrap(model.orderedProviders.first { $0.id == "codex" })
        let snapshot = try XCTUnwrap(model.snapshotsByProvider["codex"])
        XCTAssertEqual(
            PopoverLayout.primaryWindow(providerId: "codex", quotas: snapshot.quotas)?.label,
            "semanal"
        )

        let bitmap = try renderView(
            ProviderDetailScreen(appModel: model, provider: provider, snapshot: snapshot),
            scheme: .dark,
            // O detalhe real é rolável e agora inclui analytics explícito + estatísticas
            // derivadas de quota com heatmap; o bitmap precisa cobrir a página inteira.
            size: CGSize(width: 760, height: 1_200),
            artifactName: "OkTally-CodexWeeklyPriority-dark.png"
        )
        assertViewIsVisibleAndUnclipped(bitmap, named: "codex-weekly-priority")
    }

    private var forecast: UsageForecast {
        let hour: TimeInterval = 3_600
        return UsageForecast(
            id: ForecastWindowID(providerId: "claude", windowLabel: "weekly"),
            cadence: .weekly,
            currentUsedPercent: 56,
            samples: [
                UsageHistoryPoint(date: now.addingTimeInterval(-24 * hour), usedPercent: 28),
                UsageHistoryPoint(date: now.addingTimeInterval(-18 * hour), usedPercent: 35),
                UsageHistoryPoint(date: now.addingTimeInterval(-12 * hour), usedPercent: 41),
                UsageHistoryPoint(date: now.addingTimeInterval(-6 * hour), usedPercent: 49),
                UsageHistoryPoint(date: now, usedPercent: 56)
            ],
            ratePerDay: 28,
            safeRatePerDay: 14,
            exhaustionAt: now.addingTimeInterval(16 * hour),
            resetAt: now.addingTimeInterval(24 * hour),
            gap: 8 * hour,
            state: .slowDown
        )
    }

    private var saferForecast: UsageForecast {
        UsageForecast(
            id: ForecastWindowID(providerId: "claude", windowLabel: "weekly-opus"),
            cadence: .weekly,
            currentUsedPercent: 24,
            samples: forecast.samples,
            ratePerDay: 8,
            safeRatePerDay: 20,
            exhaustionAt: now.addingTimeInterval(72 * 3_600),
            resetAt: now.addingTimeInterval(48 * 3_600),
            gap: -24 * 3_600,
            state: .canAccelerate
        )
    }

    private var collectingForecast: UsageForecast {
        UsageForecast(
            id: ForecastWindowID(providerId: "cursor-grokbot", windowLabel: "weekly"),
            cadence: .weekly,
            currentUsedPercent: 25,
            samples: Array(forecast.samples.prefix(4)),
            ratePerDay: nil,
            safeRatePerDay: 12,
            exhaustionAt: nil,
            resetAt: now.addingTimeInterval(36 * 3_600),
            gap: nil,
            state: .collecting(observedHours: 2, sampleCount: 4)
        )
    }

    private func multiForecastPopoverModel() async throws -> AppModel {
        let fixtureNow = Date()
        let resetAt = fixtureNow.addingTimeInterval(4 * 24 * 3_600)
        let registry = PluginRegistry()
        let providers: [(id: String, name: String, labels: [String])] = [
            ("claude", "Claude Code", ["weekly", "weekly-opus"]),
            ("codex", "Codex", ["semanal", "GPT-5.3-Codex-Spark (5h)"])
        ]
        for provider in providers {
            registry.register(FakeUsageProvider(id: provider.id, displayName: provider.name))
        }

        let storage = FakeStorage()
        for provider in providers {
            for sample in 0..<6 {
                let fetchedAt = fixtureNow.addingTimeInterval(Double(sample - 5) * 3_600)
                let quotas = provider.labels.enumerated().map { index, label in
                    QuotaWindow(
                        label: label,
                        shape: .periodicCounter(
                            used: Double(10 + index * 8 + sample * (index + 2)),
                            limit: 100,
                            resetAt: resetAt
                        ),
                        renewalCadence: .weekly
                    )
                }
                try storage.save(ProviderSnapshot(
                    providerId: provider.id,
                    fetchedAt: fetchedAt,
                    quotas: quotas,
                    usageDetail: nil
                ))
            }
        }

        let defaults = UserDefaults(suiteName: "ForecastStaticRenderTests.Popover")!
        defaults.removePersistentDomain(forName: "ForecastStaticRenderTests.Popover")
        let scheduler = Scheduler(
            registry: registry,
            storage: storage,
            alertEngine: AlertEngine(),
            alertDispatcher: AlertDispatcher(sender: FakeNotificationSender())
        )
        let model = AppModel(
            registry: registry,
            scheduler: scheduler,
            storage: storage,
            defaults: defaults
        )
        for provider in providers {
            await model.recomputeForecasts(providerId: provider.id, now: fixtureNow)
        }
        return model
    }

    private func render(scheme: ColorScheme, size: CGSize, name: String) throws -> NSBitmapImageRep {
        let view = ZStack {
            Rectangle().fill(Theme.pageBackground)
            ForecastChartView(
                forecast: forecast,
                providerColor: ProviderPalette.color(for: forecast.id.providerId),
                now: now
            )
            .padding(Theme.Space.md)
        }

        return try renderView(
            view,
            scheme: scheme,
            size: size,
            artifactName: "OkTally-ForecastChart-\(name).png"
        )
    }

    private func renderView<V: View>(
        _ content: V,
        scheme: ColorScheme,
        size: CGSize,
        artifactName: String
    ) throws -> NSBitmapImageRep {
        let view = ZStack {
            Rectangle().fill(Theme.pageBackground)
            content.padding(Theme.Space.md)
        }
        .frame(width: size.width, height: size.height)
        .environment(\.colorScheme, scheme)

        let host = NSHostingView(rootView: AnyView(view))
        let window = NSWindow(
            contentRect: NSRect(origin: .zero, size: size),
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        window.appearance = NSAppearance(named: scheme == .dark ? .darkAqua : .aqua)
        window.pinStaticRenderColorSpace()
        window.contentView = host
        host.frame = window.contentView?.bounds ?? NSRect(origin: .zero, size: size)
        window.layoutIfNeeded()
        host.layoutSubtreeIfNeeded()
        window.display()

        // Dá ao Swift Charts um giro do run loop para concluir a árvore de marcas antes
        // de congelar o bitmap. A janela continua fora da tela o tempo todo.
        RunLoop.current.run(until: Date().addingTimeInterval(0.05))

        let bitmap = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: host.bounds), "sem bitmap para \(artifactName)")
        host.cacheDisplay(in: host.bounds, to: bitmap)

        let png = try XCTUnwrap(bitmap.representation(using: .png, properties: [:]), "falha ao codificar \(artifactName)")
        let artifactURL = FileManager.default.temporaryDirectory
            .appendingPathComponent(artifactName)
        try png.write(to: artifactURL, options: .atomic)
        print("forecast render: \(artifactURL.path)")

        return bitmap
    }

    private func assertViewIsVisibleAndUnclipped(_ bitmap: NSBitmapImageRep, named name: String) {
        XCTAssertGreaterThan(bitmap.pixelsWide, 0, "\(name): bitmap sem largura")
        XCTAssertGreaterThan(bitmap.pixelsHigh, 0, "\(name): bitmap sem altura")
        guard let background = bitmap.colorAt(x: 0, y: 0)?.usingColorSpace(.sRGB) else {
            return XCTFail("\(name): não foi possível ler o fundo")
        }

        var inkCount = 0
        var bounds: NSRect?
        for y in 0..<bitmap.pixelsHigh {
            for x in 0..<bitmap.pixelsWide {
                guard let pixel = bitmap.colorAt(x: x, y: y)?.usingColorSpace(.sRGB) else { continue }
                let differs = max(
                    abs(pixel.redComponent - background.redComponent),
                    abs(pixel.greenComponent - background.greenComponent),
                    abs(pixel.blueComponent - background.blueComponent)
                ) > 0.04
                guard differs else { continue }
                inkCount += 1
                let point = NSRect(x: x, y: y, width: 1, height: 1)
                bounds = bounds.map { $0.union(point) } ?? point
            }
        }

        XCTAssertGreaterThan(inkCount, 500, "\(name): conteúdo insuficiente")
        guard let bounds else { return }
        XCTAssertGreaterThan(bounds.minX, 1, "\(name): conteúdo cortado à esquerda")
        XCTAssertGreaterThan(bounds.minY, 1, "\(name): conteúdo cortado na base")
        XCTAssertLessThan(bounds.maxX, CGFloat(bitmap.pixelsWide - 1), "\(name): conteúdo cortado à direita")
        XCTAssertLessThan(bounds.maxY, CGFloat(bitmap.pixelsHigh - 1), "\(name): conteúdo cortado no topo")
    }

    private func assertChartIsVisibleAndUnclipped(_ bitmap: NSBitmapImageRep, named name: String) {
        XCTAssertGreaterThan(bitmap.pixelsWide, 0, "\(name): bitmap sem largura")
        XCTAssertGreaterThan(bitmap.pixelsHigh, 0, "\(name): bitmap sem altura")

        guard let background = bitmap.colorAt(x: 0, y: 0)?.usingColorSpace(.sRGB) else {
            return XCTFail("\(name): não foi possível ler o fundo")
        }

        var inkCount = 0
        var bounds: NSRect?
        for y in 0..<bitmap.pixelsHigh {
            for x in 0..<bitmap.pixelsWide {
                guard let pixel = bitmap.colorAt(x: x, y: y)?.usingColorSpace(.sRGB) else { continue }
                let differsFromBackground = max(
                    abs(pixel.redComponent - background.redComponent),
                    abs(pixel.greenComponent - background.greenComponent),
                    abs(pixel.blueComponent - background.blueComponent)
                ) > 0.05
                guard differsFromBackground else { continue }

                inkCount += 1
                let point = NSRect(x: x, y: y, width: 1, height: 1)
                bounds = bounds.map { $0.union(point) } ?? point
            }
        }

        XCTAssertGreaterThan(inkCount, 300, "\(name): o gráfico não desenhou pixels suficientes")
        guard let bounds else { return }

        XCTAssertGreaterThan(bounds.width, CGFloat(bitmap.pixelsWide) * 0.35, "\(name): gráfico estreito demais")
        XCTAssertGreaterThan(bounds.height, CGFloat(bitmap.pixelsHigh) * 0.25, "\(name): gráfico baixo demais")
        XCTAssertGreaterThan(bounds.minX, 1, "\(name): conteúdo cortado à esquerda")
        XCTAssertGreaterThan(bounds.minY, 1, "\(name): conteúdo cortado na base")
        XCTAssertLessThan(bounds.maxX, CGFloat(bitmap.pixelsWide - 1), "\(name): conteúdo cortado à direita")
        XCTAssertLessThan(bounds.maxY, CGFloat(bitmap.pixelsHigh - 1), "\(name): conteúdo cortado no topo")

        let history = NSColor(Theme.accent).usingColorSpace(.sRGB) ?? .cyan
        let projection = NSColor(QuotaPresentation.color(remaining: currentRemainingFraction))
            .usingColorSpace(.sRGB) ?? .yellow
        let safePace = NSColor(ProviderPalette.color(for: forecast.id.providerId))
            .usingColorSpace(.sRGB) ?? .orange
        let expectedSeries = [
            (name: "histórico em ciano", color: history),
            (name: "projeção semântica", color: projection),
            (name: "ritmo seguro do provider", color: safePace)
        ]

        for (index, series) in expectedSeries.enumerated() {
            let hasDistinctColor = expectedSeries[..<index].allSatisfy {
                colorDistance(series.color, $0.color) >= 0.18
            }
            guard hasDistinctColor else { continue }
            XCTAssertGreaterThan(
                pixelCount(in: bitmap, near: series.color),
                8,
                "\(name): \(series.name) ausente"
            )
        }
    }

    private var currentRemainingFraction: Double {
        max(0, min(1, (100 - forecast.currentUsedPercent) / 100))
    }

    private func pixelCount(in bitmap: NSBitmapImageRep, near target: NSColor) -> Int {
        var count = 0
        for y in 0..<bitmap.pixelsHigh {
            for x in 0..<bitmap.pixelsWide {
                guard let pixel = bitmap.colorAt(x: x, y: y)?.usingColorSpace(.sRGB) else { continue }
                let distance = colorDistance(pixel, target)
                if distance < 0.18 { count += 1 }
            }
        }
        return count
    }

    private func colorDistance(_ lhs: NSColor, _ rhs: NSColor) -> CGFloat {
        max(
            abs(lhs.redComponent - rhs.redComponent),
            abs(lhs.greenComponent - rhs.greenComponent),
            abs(lhs.blueComponent - rhs.blueComponent)
        )
    }
}
