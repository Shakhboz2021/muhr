//
//  EImzoSignLinkTests.swift
//  Muhr
//

import Foundation
import Testing

@testable import Muhr

// MARK: - OzDSt 1106

struct OzDSt1106Tests {

    /// E-IMZO pkcs.js dagi `test_gosthash()` vektorlari (github.com/qo0p/e-imzo-doc)
    @Test(arguments: [
        ("", "981e5f3ca30c841487830f84fb433e13ac1101569b9c13584ac483234cd656c0"),
        ("a", "e74c52dd282183bf37af0079c9f78055715a103f17e3133ceff1aacf2f403011"),
        ("abc", "b285056dbf18d7392d7677369524dd14747459ed8143997e163b2986f92fd42c"),
        ("message digest", "bc6041dd2aa401ebfa6e9886734174febdb4729aa972d60f549ac39b29721ba0"),
        ("The quick brown fox jumps over the lazy dog", "9004294a361a508c586fe53d1f1b02746765e71b765472786e4770d565830a76"),
        ("This is message, length=32 bytes", "2cefc2f7b7bdc514e18ea57fa74ff357e7fa17d652c75f69cb1be7893ede48eb"),
        ("Suppose the original message has length = 50 bytes", "c3730c5cbccacf915ac292676f21e8bd4ef75331d9405e5f1a61dc3130a65011"),
    ])
    func officialVectors(text: String, expected: String) {
        #expect(hash(text) == expected)
    }

    /// Blok chegaralari — LibreSSL `openssl dgst -md_gost94` qiymatlari
    @Test func blockBoundaries() {
        #expect(hash(String(repeating: "b", count: 63)) == "50ff046ca90446df2b59aa442f6dab440b4521a78631af3a4ecfc0775c1ec806")
        #expect(hash(String(repeating: "b", count: 64)) == "df2872d71571892a0e40848f03f75b91aaed3c9576a7aac9874af101fb66d4aa")
        #expect(hash(String(repeating: "U", count: 128)) == "1c4ac7614691bbf427fa2316216be8f10d92edfd37cd1027514c1008f649c4e8")
    }

    private func hash(_ text: String) -> String {
        Hex.lowercase(OzDSt1106.hash(Array(text.utf8)))
    }
}

// MARK: - EImzoAuthResponse

struct EImzoAuthResponseTests {

    @Test func decodesSiteIdAndChallenge() throws {
        let json = #"{"siteId":"20e2","documentId":"7E744E86","challenge":"abc"}"#
        let response = try JSONDecoder().decode(EImzoAuthResponse.self, from: Data(json.utf8))
        #expect(response.siteId == "20e2")
        #expect(response.documentId == "7E744E86")
        #expect(response.challenge == "abc")
    }

    /// Eski backend formati va E-IMZO API'dagi `challange` yozilishi
    @Test func decodesLegacyKeys() throws {
        let json = #"{"state":"20e2","documentId":"7E744E86","challange":"abc"}"#
        let response = try JSONDecoder().decode(EImzoAuthResponse.self, from: Data(json.utf8))
        #expect(response.siteId == "20e2")
        #expect(response.challenge == "abc")
    }
}

// MARK: - Sign Link

#if canImport(EimzoSDK) && os(iOS)

    struct EImzoSignLinkTests {

        /// E-IMZO test serveridagi sessiya; kutilgan `qc` EImzoKit testlaridan
        @Test func buildsQRCodeLink() throws {
            let link = try EImzoProvider.signLink(
                siteId: "20e2",
                documentId: "7E744E86",
                challenge: "56AAB952AB6D359A859086C64B9FE312"
            )
            let qc = "20e27E744E86f2c2e107d1a1b82f1f473821e339255ebd1eb74408e53393a755d00dc4a50541dadd21fb"
            #expect(link.lowercased() == "eimzo://sign?qc=\(qc)".lowercased())
        }

        @Test func rejectsInvalidSiteId() {
            #expect(throws: MuhrError.self) {
                try EImzoProvider.signLink(siteId: "20g2", documentId: "7E744E86", challenge: "x")
            }
        }
    }

#endif
