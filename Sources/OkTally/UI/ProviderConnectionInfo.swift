import Foundation

enum ProviderConnectionInfo {
    static func placeholder(for kind: AccountKind) -> String {
        kind == .mistral ? L("Chave administrativa da Mistral") : "API Key"
    }

    /// Os dois campos de quem usa `TwoPartKey`.
    static func placeholders(for kind: AccountKind) -> (first: String, second: String) {
        kind == .alibaba ? ("AccessKey ID", "AccessKey Secret") : ("https://api.exemplo.com/v1", "API Key")
    }

    /// O que vale saber de uma conta já ligada.
    static func about(_ id: String) -> String? {
        let isLegacy = AccountID.isLegacy(id)
        switch AccountID.kind(of: id) {
        case .claude where isLegacy: return L("Os tokens são contados nas conversas do Claude Code deste Mac.")
        case .cursor where isLegacy: return L("Lida do app Cursor: com ele logado neste Mac, não há nada a configurar.")
        case .cursor: return L("Sessão própria do OkTally: trocar de conta no Cursor não muda esta. Dura cerca de 60 dias.")
        case .antigravity where isLegacy: return L("Lida do Antigravity: com ele logado neste Mac, não há nada a configurar.")
        case .devin: return L("Lida do Devin CLI: com ele logado neste Mac, não há nada a configurar.")
        case .copilot: return L("Lida do gh CLI: com ele logado neste Mac, não há nada a configurar.")
        case .kimi: return L("Acompanha a assinatura Kimi Code. O saldo da Moonshot é outra conta.")
        case .mimo: return L("A sessão se renova sozinha. Só pede login de novo se a conta Xiaomi sair de verdade.")
        case let kind?: return note(for: kind)
        case nil: return nil
        }
    }

    static func note(for kind: AccountKind) -> String? {
        switch kind {
        case .deepseek: return L("A chave da DeepSeek API acompanha o saldo da conta. A assinatura do chat não é incluída.")
        case .kimiAPI: return L("Use uma chave de platform.kimi.ai (Global). O saldo da API é separado da assinatura Kimi Code.")
        case .zai: return L("Use a chave do GLM Coding Plan da Z.ai Global para acompanhar as cotas de programação e ferramentas.")
        case .zaiAPI: return L("A conexão valida a chave de API da Z.ai Global. O saldo e os gastos por consumo são consultados no portal.")
        case .mistral: return L("Use uma chave Admin API criada no Backoffice. Ela acompanha gastos e limite mensal da organização; não conecta a assinatura pessoal do chat.")
        case .mistralAPI: return L("Use a chave comum da Mistral API. Para acompanhar gastos da organização, adicione Mistral Organização com a chave Admin API.")
        case .metaAPI: return L("Esta chave conecta a Meta Model API. O saldo e o uso total são consultados no portal. O acompanhamento da assinatura Muse Code ainda não está disponível.")
        case .qwen: return L("Use uma chave Global: sk-sp- para Coding Plan ou sk-/sk-ws- para API por consumo. A conexão valida o acesso; as cotas e os gastos exigem o console da Alibaba Cloud.")
        case .alibaba: return L("Acompanha os cupons de crédito da conta Alibaba Cloud internacional. Crie um usuário RAM só com a permissão bss:DescribeCoupons e use o AccessKey dele; a chave do Model Studio (sk-) não lê cupons.")
        case .compatible: return L("Aceita qualquer endereço compatível com a OpenAI ou a Anthropic; o OkTally descobre qual é. Gasto e limite aparecem quando o serviço os informa, como o LiteLLM e o New API; nos outros, só a conexão é validada.")
        case .elevenlabs: return L("Use uma chave de API da ElevenLabs. Se ela for restrita, libere a permissão User → Read, que dá acesso aos créditos do plano.")
        case .higgsfield: return L("O login usa o servidor MCP oficial do Higgsfield e só lê o saldo e o extrato — nenhum crédito é gasto. O total do ciclo e a renovação vêm da última recarga do plano.")
        default: return nil
        }
    }

    static func portal(for kind: AccountKind) -> URL? {
        let url: String
        switch kind {
        case .deepseek: url = "https://platform.deepseek.com/usage"
        case .kimiAPI: url = "https://platform.kimi.ai/console/info"
        case .zai, .zaiAPI: url = "https://z.ai/manage-apikey/apikey-list"
        case .mistral, .mistralAPI: url = "https://console.mistral.ai/"
        case .alibaba: url = "https://ram.console.alibabacloud.com/users"
        case .elevenlabs: url = "https://elevenlabs.io/app/settings/api-keys"
        case .metaAPI: url = "https://dev.meta.ai/"
        case .qwen: url = "https://bailian.console.alibabacloud.com/"
        default: return nil
        }
        return URL(string: url)
    }
}
