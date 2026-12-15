import CryptoKit
import XCTest
@testable import OkTally

final class CursorDPoPTests: XCTestCase {
    /// Serializa como o CLI (`y.Ps`): base64url do JSON da chave.
    static func serialize(_ key: P256.Signing.PrivateKey, kind: String = "webcrypto-p256") -> String {
        let raw = key.publicKey.rawRepresentation
        let json: [String: Any] = [
            "kind": kind, "v": 1,
            "publicJwk": ["kty": "EC", "crv": "P-256",
                          "x": Base64URL.encode(raw.prefix(32)), "y": Base64URL.encode(raw.suffix(32))],
            "privateKeyD": Base64URL.encode(key.rawRepresentation)
        ]
        return Base64URL.encode(try! JSONSerialization.data(withJSONObject: json))
    }

    func test_parsesTheCLISerializedKey() {
        let key = P256.Signing.PrivateKey()
        let parsed = CursorDPoPKey(serialized: Self.serialize(key))
        XCTAssertEqual(parsed?.privateKey.rawRepresentation, key.rawRepresentation)
    }

    func test_rejectsHardwareKeysAndMismatchedPublicKey() {
        XCTAssertNil(CursorDPoPKey(serialized: Self.serialize(P256.Signing.PrivateKey(), kind: "hardware-p256")))
        XCTAssertNil(CursorDPoPKey(serialized: "garbage"))

        let a = P256.Signing.PrivateKey(), b = P256.Signing.PrivateKey()
        var json = try! JSONSerialization.jsonObject(with: Base64URL.decode(Self.serialize(a))!) as! [String: Any]
        json["privateKeyD"] = Base64URL.encode(b.rawRepresentation)
        XCTAssertNil(CursorDPoPKey(serialized: Base64URL.encode(try! JSONSerialization.data(withJSONObject: json))))
    }

    func test_proofIsAnES256DPoPJWTSignedByTheKey() throws {
        let key = P256.Signing.PrivateKey()
        let dpop = try XCTUnwrap(CursorDPoPKey(serialized: Self.serialize(key)))
        let date = Date(timeIntervalSince1970: 1_800_000_000)

        let proof = try XCTUnwrap(dpop.proof(
            method: "post", url: URL(string: "https://api2.cursor.sh/oauth/token?x=1#f")!, at: date, jti: "j1"
        ))

        let parts = proof.split(separator: ".").map(String.init)
        XCTAssertEqual(parts.count, 3)
        let header = try JSONSerialization.jsonObject(with: XCTUnwrap(Base64URL.decode(parts[0]))) as! [String: Any]
        let payload = try JSONSerialization.jsonObject(with: XCTUnwrap(Base64URL.decode(parts[1]))) as! [String: Any]
        XCTAssertEqual(header["typ"] as? String, "dpop+jwt")
        XCTAssertEqual(header["alg"] as? String, "ES256")
        XCTAssertEqual((header["jwk"] as? [String: Any])?["x"] as? String, dpop.x)
        XCTAssertNil((header["jwk"] as? [String: Any])?["d"])
        XCTAssertEqual(payload["htm"] as? String, "POST")
        XCTAssertEqual(payload["htu"] as? String, "https://api2.cursor.sh/oauth/token")
        XCTAssertEqual(payload["iat"] as? Int, 1_800_000_000)
        XCTAssertEqual(payload["jti"] as? String, "j1")

        let signature = try P256.Signing.ECDSASignature(rawRepresentation: XCTUnwrap(Base64URL.decode(parts[2])))
        XCTAssertTrue(key.publicKey.isValidSignature(signature, for: Data("\(parts[0]).\(parts[1])".utf8)))
    }
}
