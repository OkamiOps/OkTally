import CryptoKit
import Foundation

/// Cupons de crédito (Cash Coupons) da conta Alibaba Cloud internacional.
/// https://www.alibabacloud.com/help/en/user-center/developer-reference/api-bssopenapi-2017-12-14-querycashcoupons
///
/// A API de faturamento só aceita AccessKey assinado; a chave de modelos (`sk-`) não a alcança.
final class AlibabaCloudUsageProvider: UsageProvider {
    let id: String
    let displayName = "Alibaba Cloud"
    let authMethod: AuthMethod = .apiKey
    let refreshInterval: TimeInterval = 1800
    static let endpoint = URL(string: "https://business.ap-southeast-1.aliyuncs.com/")!
    static let permission = "bss:DescribeCoupons"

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
        let url = Self.signedURL(action: "QueryCashCoupons", version: "2017-12-14", parameters: ["EffectiveOrNot": "true"],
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
        struct Body: Decodable { let CashCoupon: [Coupon]? }
        struct Coupon: Decodable {
            let NominalValue: String?
            let Balance: String?
            let EffectiveTime: String?
            let ExpiryTime: String?
            let Status: String?
        }
        let Success: Bool?
        let Data: Body?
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
        guard let response = try? JSONDecoder().decode(Response.self, from: data), response.Success != false, let body = response.Data else { throw ProviderAPIError.malformedResponse(name) }

        let iso = ISO8601DateFormatter()
        let coupons = (body.CashCoupon ?? []).compactMap { coupon -> (nominal: Decimal, balance: Decimal, expiry: Date?)? in
            guard coupon.Status == "Available",
                  let nominal = decimal(coupon.NominalValue), nominal > 0,
                  let balance = decimal(coupon.Balance), balance >= 0 else { return nil }
            let expiry = coupon.ExpiryTime.flatMap(iso.date(from:))
            if let expiry, expiry <= now { return nil }
            if let start = coupon.EffectiveTime.flatMap(iso.date(from:)), start > now { return nil }
            return (nominal, balance, expiry)
        }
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
                // O site internacional fatura e emite cupons em dólar.
                QuotaWindow(label: "balance", shape: .creditBalance(remaining: balance, currency: "USD"))
            ],
            usageDetail: nil,
            connectionNote: note
        )
    }

    private static func decimal(_ text: String?) -> Decimal? {
        text.flatMap { Decimal(string: $0.replacingOccurrences(of: ",", with: ""), locale: Locale(identifier: "en_US_POSIX")) }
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
