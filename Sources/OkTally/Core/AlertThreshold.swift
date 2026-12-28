// Sources/OkTally/Core/AlertThreshold.swift
import Foundation

enum AlertThreshold: Codable, Equatable, Hashable {
    case percentage(Double)
    case lowBalance(Decimal)
}
