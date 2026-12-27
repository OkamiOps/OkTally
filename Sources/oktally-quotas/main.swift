// Sources/oktally-quotas/main.swift
//
// O comando `oktally`, dentro do app em Contents/Helpers. Só lê o arquivo que o OkTally
// grava: não abre o app, não acessa a rede e não toca em credencial nenhuma.
import Foundation
import OkTallyQuotas

let usage = """
    usage: oktally [--json]

    Shows how much quota each AI subscription tracked by OkTally has left, when it
    renews, and whether it runs out before that at the current pace.

      --json       the same data as JSON
      --file PATH  read another report instead of the live one
    """

var arguments = Array(CommandLine.arguments.dropFirst())
var file = QuotaReport.fileURL
if let index = arguments.firstIndex(of: "--file"), index + 1 < arguments.count {
    file = URL(filePath: arguments[index + 1])
    arguments.removeSubrange(index...index + 1)
}

func fail(_ message: String, code: Int32) -> Never {
    FileHandle.standardError.write(Data((message + "\n").utf8))
    exit(code)
}

switch arguments {
case ["--help"], ["-h"], ["help"]:
    print(usage)
case [], ["--json"]:
    guard let data = try? Data(contentsOf: file) else {
        fail("No quotas yet. Open OkTally once and try again.", code: 1)
    }
    let now = Date()
    guard let report = try? QuotaReport(data: data).asOf(now), let json = try? report.encoded() else {
        fail("Could not read \(file.path). Update OkTally and try again.", code: 1)
    }
    print(arguments.isEmpty ? report.text(now: now) : String(decoding: json, as: UTF8.self))
default:
    fail(usage, code: 64)
}
