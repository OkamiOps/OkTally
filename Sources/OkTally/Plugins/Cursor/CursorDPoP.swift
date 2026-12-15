// Sources/OkTally/Plugins/Cursor/CursorDPoP.swift
import CryptoKit
import Foundation

/// Chave DPoP de uma sessão do Cursor CLI convertida (`session_rt_…`), no formato que o
/// próprio CLI grava (bundle 2026.12.10, `auth/dist/dpop.js`): base64url de um JSON
/// `{"kind":"webcrypto-p256","v":1,"publicJwk":{kty,crv,x,y},"privateKeyD":"…"}`.
/// Chaves `hardware-p256` ficam num cofre do CLI que o OkTally não alcança: `nil`.
struct CursorDPoPKey {
    let privateKey: P256.Signing.PrivateKey
    let x: String
    let y: String

    init?(serialized: String) {
        let json = Base64URL.decode(serialized).flatMap { try? JSONSerialization.jsonObject(with: $0) }
            ?? (try? JSONSerialization.jsonObject(with: Data(serialized.utf8)))
        guard let object = json as? [String: Any],
              object["kind"] as? String == "webcrypto-p256",
              (object["v"] as? Int) == 1,
              let jwk = object["publicJwk"] as? [String: Any],
              jwk["kty"] as? String == "EC", jwk["crv"] as? String == "P-256",
              let x = jwk["x"] as? String, let y = jwk["y"] as? String,
              let d = (object["privateKeyD"] as? String).flatMap(Base64URL.decode), d.count == 32,
              let key = try? P256.Signing.PrivateKey(rawRepresentation: d)
        else { return nil }
        // A pública declarada tem que ser a da privada: senão o servidor recusaria tudo.
        let raw = key.publicKey.rawRepresentation
        guard Base64URL.encode(raw.prefix(32)) == x, Base64URL.encode(raw.suffix(32)) == y else { return nil }
        self.privateKey = key
        self.x = x
        self.y = y
    }

    /// Prova DPoP (RFC 9449) igual à do CLI: cabeçalho `typ=dpop+jwt`, `alg=ES256`, `jwk`
    /// pública; corpo `jti`, `htm`, `htu` (sem query/fragmento), `iat`; assinatura P1363.
    func proof(method: String, url: URL, at date: Date, jti: String = UUID().uuidString) -> String? {
        var components = URLComponents(url: url, resolvingAgainstBaseURL: false)
        components?.query = nil
        components?.fragment = nil
        guard let htu = components?.url?.absoluteString else { return nil }
        let header: [String: Any] = [
            "typ": "dpop+jwt", "alg": "ES256",
            "jwk": ["kty": "EC", "crv": "P-256", "x": x, "y": y]
        ]
        let payload: [String: Any] = [
            "jti": jti, "htm": method.uppercased(), "htu": htu, "iat": Int(date.timeIntervalSince1970)
        ]
        guard let headerData = try? JSONSerialization.data(withJSONObject: header, options: [.sortedKeys]),
              let payloadData = try? JSONSerialization.data(withJSONObject: payload, options: [.sortedKeys]),
              case let signingInput = "\(Base64URL.encode(headerData)).\(Base64URL.encode(payloadData))",
              let signature = try? privateKey.signature(for: Data(signingInput.utf8))
        else { return nil }
        return "\(signingInput).\(Base64URL.encode(signature.rawRepresentation))"
    }
}

enum Base64URL {
    static func encode<D: DataProtocol>(_ data: D) -> String {
        Data(data).base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }

    static func decode(_ string: String) -> Data? {
        var base64 = string.replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
        while base64.count % 4 != 0 { base64 += "=" }
        return Data(base64Encoded: base64)
    }
}
