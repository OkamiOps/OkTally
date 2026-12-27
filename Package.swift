// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "OkTally",
    defaultLocalization: "pt",
    platforms: [.macOS(.v26)],
    dependencies: [
        .package(url: "https://github.com/groue/GRDB.swift.git", from: "6.29.0"),
        // Segunda exceção à mesma regra: trocar um app em execução por outro, conferindo
        // assinatura antes e sem deixar sobra, é o pedaço que não vale escrever à mão. Só
        // `SparkleUpdateEngine` o importa; quem o põe dentro do .app é o build_app.sh.
        .package(url: "https://github.com/sparkle-project/Sparkle", from: "2.11.1"),
        // Exceção documentada à regra de "nenhuma dependência nova": o painel do notch.
        // Ver .superpowers/notch-hud-report.md.
        //
        // VENDORADO (era o 1.1.0 do GitHub, MIT) por causa de um limite do pacote que não
        // dá para contornar por fora: o painel compacto tem exatamente a altura do notch
        // físico, então a barra contínua do rodapé passava POR TRÁS do recorte — no
        // framebuffer ela era uma só, mas o hardware engolia o miolo e o olho via dois
        // tocos. O patch (marcado com "[OkTally patch]") acrescenta `compactBottomShelf`:
        // uma prateleira de altura configurável abaixo do notch, onde a barra ganha
        // pixels reais de ponta a ponta.
        .package(path: "Vendor/DynamicNotchKit")
    ],
    targets: [
        .executableTarget(
            name: "OkTally",
            dependencies: [
                .product(name: "GRDB", package: "GRDB.swift"),
                .product(name: "DynamicNotchKit", package: "DynamicNotchKit"),
                .product(name: "Sparkle", package: "Sparkle"),
                "OkTallyQuotas"
            ],
            resources: [.process("Resources")]
        ),
        // As cotas para agentes e scripts. O executável não se chama `oktally` aqui porque o
        // disco do Mac não diferencia maiúsculas, e os dois disputariam o mesmo arquivo em
        // .build; quem dá o nome final é o build_app.sh.
        .target(name: "OkTallyQuotas"),
        .executableTarget(name: "oktally-quotas", dependencies: ["OkTallyQuotas"]),
        .testTarget(
            name: "OkTallyTests",
            dependencies: [
                "OkTally",
                "OkTallyQuotas",
                "oktally-quotas",
                .product(name: "GRDB", package: "GRDB.swift")
            ],
            resources: [.copy("Fixtures")]
        )
    ],
    // Tools-version 6.2 (exigido por .v26) muda o modo de linguagem padrão para Swift 6;
    // fixamos em Swift 5 aqui para não misturar a subida de deployment target com uma
    // migração de concorrência estrita, que é fora do escopo desta task.
    swiftLanguageModes: [.v5]
)
