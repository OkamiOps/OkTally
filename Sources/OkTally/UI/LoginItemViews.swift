// Sources/OkTally/UI/LoginItemViews.swift
import SwiftUI

/// A pergunta no topo do menu, feita uma vez só.
struct LoginItemQuestion: View {
    @ObservedObject var loginItem: LoginItemController

    var body: some View {
        if loginItem.isAsking {
            VStack(alignment: .leading, spacing: Theme.Space.sm) {
                Label(L("Abrir o OkTally junto com o Mac?"), systemImage: "power.circle.fill")
                    .font(.system(size: 12, weight: .semibold))
                Text(L("Fechado, ele não guarda seu histórico nem avisa quando uma cota está acabando."))
                    .font(Theme.Font.body)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                HStack(spacing: Theme.Space.sm) {
                    Button(L("Abrir junto")) { loginItem.answer(true) }
                        .buttonStyle(.borderedProminent)
                    Button(L("Agora não")) { loginItem.answer(false) }
                        .buttonStyle(.bordered)
                }
                .controlSize(.small)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.accent.opacity(0.10))
            Divider()
        }
    }
}

struct LoginItemSection: View {
    @ObservedObject var loginItem: LoginItemController

    var body: some View {
        Section(L("Início")) {
            Toggle(isOn: Binding(get: { loginItem.state == .on }, set: loginItem.set)) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(L("Abrir junto com o Mac"))
                    Text(L("Fechado, ele não guarda seu histórico nem avisa quando uma cota está acabando."))
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
            .toggleStyle(.switch)
            if loginItem.state == .needsApproval {
                HStack {
                    Text(L("O macOS está bloqueando. Ligue o OkTally na lista de Itens de Início."))
                        .font(.caption).foregroundStyle(.secondary)
                    Spacer()
                    Button(L("Abrir Ajustes do Sistema"), action: loginItem.openSystemSettings).controlSize(.small)
                }
            }
            if let failure = loginItem.failure {
                Text(LF("O macOS recusou: %@", failure)).font(.caption).foregroundStyle(.secondary)
            }
        }
        .onAppear(perform: loginItem.refresh)
    }
}
