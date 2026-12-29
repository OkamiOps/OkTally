import CryptoKit
import Foundation

/// Cupons de crédito da conta Alibaba Cloud internacional, por `DescribeCoupon` (2023-09-30).
/// https://api.alibabacloud.com/document/BssOpenApi/2023-09-30/DescribeCoupon
///
/// A `QueryCashCoupons` (2017-12-14), a mais documentada, devolve `InternalError` em conta com
/// cupom válido (visto em 2026-12-29).
/// A API de faturamento só aceita AccessKey assinado; a chave de modelos (`sk-`) não a alcança.
final class AlibabaCloudUsageProvider: UsageProvider {
    let id: String
    let displayName = "Alibaba Cloud"
    let authMethod: AuthMethod = .apiKey
    let refreshInterval: TimeInterval = 1800
    static let endpoint = URL(string: "https://business.ap-southeast-1.aliyuncs.com/")!
    static let permission = "bss:DescribeCoupon"

    private let apiKeyProvider: () -> String?
    private let session: URLSession

    init(instanceId: String = AccountKind.alibaba.rawValue, apiKeyProvider: @escaping () -> String?, session: URLSession = .shared) {
        id = instanceId
        self.apiKeyProvider = apiKeyProvider
        self.session = session
    }

    func isAuthenticated() async -> Bool { !(apiKeyProvider() ?? "").isEmpty }

    func fetchSnapshot() async throws -> ProviderSnapshot {
        guard let stored = apiKeyProvider(), let key = TwoPartKey(stored: stored).complete else {
            throw ProviderAPIError.missingCredential(displayName)
        }
        let url = Self.signedURL(action: "DescribeCoupon", version: "2023-09-30", parameters: ["CurrentPage": "1", "PageSize": "100"],
                                 key: key, nonce: UUID().uuidString, now: Date())
        let (data, response) = try await session.data(for: URLRequest(url: url, timeoutInterval: 30))
        try Task.checkCancellation()
        guard apiKeyProvider() == stored else { throw CancellationError() }
        return try Self.snapshot(data: data, status: (response as? HTTPURLResponse)?.statusCode, instanceId: id)
    }

    // MARK: - Resposta

    /// Lida à parte: num erro, o resto do corpo não precisa ter a forma de uma resposta.
    private struct Refusal: Decodable {
        let Code: String
        let Message: String?
    }

    private struct Response: Decodable {
        struct Coupon: Decodable {
            let Amount: String?
            let RemainAmount: String?
            let Currency: String?
            let StartTime: String?
            let EndTime: String?
            let Status: String?
        }
        let Data: [Coupon]
    }

    static func snapshot(data: Data, status: Int?, instanceId: String, now: Date = Date()) throws -> ProviderSnapshot {
        let name = "Alibaba Cloud"
        if let refusal = try? JSONDecoder().decode(Refusal.self, from: data), refusal.Code != "Success" {
            let code = refusal.Code
            // A política de rede do AccessKey. O motivo vem no código ou só na mensagem:
            // https://www.alibabacloud.com/help/en/ram/user-guide/accesskey-network-access-restriction-policy
            if ["AccessPolicyDenied", "denied due to access policy"].contains(where: "\(code) \(refusal.Message ?? "")".contains) {
                throw ProviderAPIError.blockedNetwork(name)
            }
            if code.hasPrefix("InvalidAccessKeyId") || code.hasPrefix("SignatureDoesNotMatch") || code.hasPrefix("IncompleteSignature") {
                throw ProviderAPIError.rejectedCredential(name)
            }
            if code.hasPrefix("NotAuthorized") || code.hasPrefix("NoPermission") || code.hasPrefix("Forbidden") {
                throw ProviderAPIError.missingPermission(name, permission)
            }
            throw ProviderAPIError.refused(name, code)
        }
        guard status == 200 else { throw ProviderAPIError.response(name, status) }
        guard let response = try? JSONDecoder().decode(Response.self, from: data) else { throw ProviderAPIError.malformedResponse(name) }

        let valid = response.Data.compactMap { coupon -> (nominal: Decimal, balance: Decimal, currency: String, expiry: Date?)? in
            guard coupon.Status?.uppercased() == "AVAILABLE",
                  let nominal = decimal(coupon.Amount), nominal > 0,
                  let balance = decimal(coupon.RemainAmount), balance >= 0 else { return nil }
            let expiry = date(coupon.EndTime)
            if let expiry, expiry <= now { return nil }
            if let start = date(coupon.StartTime), start > now { return nil }
            return (nominal, balance, coupon.Currency ?? "USD", expiry)
        }
        // Moedas diferentes não se somam: vale a do primeiro cupom com saldo.
        let currency = (valid.first { $0.balance > 0 } ?? valid.first)?.currency ?? "USD"
        let coupons = valid.filter { $0.currency == currency }
        // Um cupom já gasto só fala pela conta quando não sobrou nenhum outro.
        let open = coupons.filter { $0.balance > 0 }, counted = open.isEmpty ? coupons : open
        guard !counted.isEmpty else {
            return ProviderSnapshot(providerId: instanceId, fetchedAt: now, quotas: [], usageDetail: nil,
                                    connectionNote: L("Conexão validada. Não há cupom de crédito válido nesta conta."))
        }
        let nominal = counted.reduce(Decimal(0)) { $0 + $1.nominal }, balance = counted.reduce(Decimal(0)) { $0 + $1.balance }
        let expiry = counted.compactMap(\.expiry).min()
        let note = expiry.map { date -> String in
            let day = date.formatted(date: .numeric, time: .omitted)
            return counted.count == 1 ? LF("O cupom vence em %@.", day) : LF("O primeiro cupom vence em %@.", day)
        }
        return ProviderSnapshot(
            providerId: instanceId, fetchedAt: now,
            quotas: [
                QuotaWindow(label: "credits", shape: .allotment(used: double(max(nominal - balance, 0)), limit: double(nominal), expiresAt: expiry)),
                QuotaWindow(label: "balance", shape: .creditBalance(remaining: balance, currency: currency))
            ],
            usageDetail: nil,
            connectionNote: note
        )
    }

    private static func decimal(_ text: String?) -> Decimal? {
        text.flatMap { Decimal(string: $0.replacingOccurrences(of: ",", with: ""), locale: Locale(identifier: "en_US_POSIX")) }
    }

    /// A Alibaba manda sem os segundos ("2027-01-06T08:00Z"), que o ISO8601DateFormatter exige.
    private static func date(_ text: String?) -> Date? {
        guard let text = text?.trimmingCharacters(in: .whitespacesAndNewlines) else { return nil }
        let iso = ISO8601DateFormatter()
        return iso.date(from: text) ?? iso.date(from: text.replacingOccurrences(of: "Z", with: ":00Z"))
    }

    private static func double(_ value: Decimal) -> Double { (value as NSDecimalNumber).doubleValue }

    // MARK: - Assinatura RPC (HMAC-SHA1)

    /// https://www.alibabacloud.com/help/en/sdk/product-overview/rpc-mechanism
    static func signedURL(action: String, version: String, parameters: [String: String], format: String = "JSON",
                          key: TwoPartKey, nonce: String, now: Date, endpoint: URL = endpoint) -> URL {
        var all = parameters
        all["Action"] = action
        all["Version"] = version
        all["Format"] = format
        all["AccessKeyId"] = key.first
        all["SignatureMethod"] = "HMAC-SHA1"
        all["SignatureVersion"] = "1.0"
        all["SignatureNonce"] = nonce
        all["Timestamp"] = ISO8601DateFormatter().string(from: now)
        let query = all.sorted { $0.key < $1.key }.map { "\(encode($0.key))=\(encode($0.value))" }.joined(separator: "&")
        let mac = HMAC<Insecure.SHA1>.authenticationCode(for: Data("GET&%2F&\(encode(query))".utf8), using: SymmetricKey(data: Data((key.second + "&").utf8)))
        return URL(string: "\(endpoint.absoluteString)?\(query)&Signature=\(encode(Data(mac).base64EncodedString()))")!
    }

    /// RFC 3986: só letras e números ASCII e `-_.~` passam sem escape.
    private static func encode(_ text: String) -> String {
        text.addingPercentEncoding(withAllowedCharacters: CharacterSet(charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_.~")) ?? text
    }
}
