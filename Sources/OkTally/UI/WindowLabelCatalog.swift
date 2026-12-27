// Sources/OkTally/UI/WindowLabelCatalog.swift
import Foundation

/// Maps the raw window labels providers emit ("5h", "weekly", "balance", …) to friendly
/// Portuguese display names. DISPLAY-ONLY: raw labels are the persistence key for menu
/// bar pins (`AppModel.MenuBarPin.stored`) and the lookup key for alert thresholds, so
/// they must never be rewritten at the data layer — translate at the last moment, in the
/// view. (Pattern borrowed from Quotio's `displayName` switch over ~80 raw quota keys.)
enum WindowLabelCatalog {
    private static let table: [String: String] = [
        "5h": "Sessão 5h",
        "weekly": "Semanal",
        "daily": "Diário",
        "weekly-opus": "Opus semanal",
        "semanal": "Semanal",
        "uso": "Uso",
        "balance": "Saldo",
        "percent": "Ciclo",
        "mensal": "Mensal",
        "monthly": "Mensal",
        "plano": "Plano",
        "chat": "Chat",
        "completions": "Autocomplete",
        "premium": "Premium",
        "monthly spend": "Gasto mensal",
        "monthly tools": "Ferramentas mensais",
        "7d": "Semanal",
        "Monthly total": "Total mensal",
        "Monthly code": "Programação mensal",
        "Booster balance": "Saldo extra",
        "Monthly booster spend": "Gasto mensal extra",
    ]

    static func displayLabel(_ raw: String, in language: AppLanguage = .current) -> String {
        if let mapped = table[raw] { return language.text(mapped) }
        if raw.hasPrefix("coding quota ") {
            return String(format: language.text("Cota de programação %@"), String(raw.dropFirst("coding quota ".count)))
        }
        // Codex emits dynamic labels like "GPT-5.3-Codex-Spark (weekly)" — keep the model
        // name, translate only the parenthesized window kind.
        if raw.hasSuffix(")"), let open = raw.lastIndex(of: "("), open > raw.startIndex {
            let inner = String(raw[raw.index(after: open)..<raw.index(before: raw.endIndex)])
            if let mapped = table[inner] {
                return "\(raw[..<open])(\(language.text(mapped)))"
            }
        }
        return raw
    }
}

/// Texto de uma cota escolhível (pickers de slot, previsão, lista de pinos): o rótulo da
/// conta e a janela. Com duas contas do mesmo provedor, é o rótulo que diz qual é qual.
enum QuotaSlotLabel {
    static func text(providerName: String, windowLabel: String) -> String {
        "\(providerName) · \(WindowLabelCatalog.displayLabel(windowLabel))"
    }
}
