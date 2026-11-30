//
//  OzDSt1106.swift
//  Muhr
//
//  EImzoKit (github.com/Xaliljon/EImzoKit, MIT, (c) 2026 Xaliljon) dan olingan.
//

/// OzDSt 1106:2009 — the hash E-IMZO puts in its QR codes.
///
/// As E-IMZO uses it, this is GOST R 34.11-94 (RFC 5831) with the "D-A" S-box of RFC 4357,
/// so that standard's test vectors apply.
///
/// A 256-bit value y₄ ‖ y₃ ‖ y₂ ‖ y₁ is kept as four little-endian 64-bit lanes, lane 0
/// being y₁, the first 8 bytes of a message block.
enum OzDSt1106 {
    typealias Block = SIMD4<UInt64>

    static func hash(_ message: [UInt8]) -> [UInt8] {
        var h = Block()
        var sum = Block()
        for start in stride(from: 0, to: message.count, by: 32) {
            let m = block(message[start..<min(start + 32, message.count)])
            sum = add(sum, m)
            h = step(h, m)
        }
        h = step(h, Block(UInt64(message.count) &* 8, 0, 0, 0)) // length in bits
        h = step(h, sum)
        return (0..<32).map { UInt8(truncatingIfNeeded: h[$0 / 8] &>> UInt64(8 * ($0 % 8))) }
    }

    /// C₃ of the standard; C₂ and C₄ are zero.
    private static let c3 = block([
        0x00, 0xFF, 0x00, 0xFF, 0x00, 0xFF, 0x00, 0xFF,
        0xFF, 0x00, 0xFF, 0x00, 0xFF, 0x00, 0xFF, 0x00,
        0x00, 0xFF, 0xFF, 0x00, 0xFF, 0x00, 0x00, 0xFF,
        0xFF, 0x00, 0x00, 0x00, 0xFF, 0xFF, 0x00, 0xFF,
    ])

    /// Step function H' = χ(M, H) on one 256-bit block.
    private static func step(_ h: Block, _ m: Block) -> Block {
        // Keys K₁ = P(H ⊕ M), then U ← A(U) ⊕ Cⱼ, V ← A(A(V)), Kⱼ = P(U ⊕ V) for j = 2…4;
        // encryption sᵢ = E_Kᵢ(hᵢ).
        var u = h
        var v = m
        var s = Block()
        for i in 0..<4 {
            if i > 0 {
                u = a(u) ^ (i == 2 ? c3 : Block())
                v = a(a(v))
            }
            s[i] = GOST28147.encrypt(h[i], key: p(u ^ v))
        }

        // Mixing: H' = ψ⁶¹(H ⊕ ψ(M ⊕ ψ¹²(S))).
        s = psi(s, 12)
        s = psi(s ^ m, 1)
        return psi(s ^ h, 61)
    }

    /// A(y₄ ‖ y₃ ‖ y₂ ‖ y₁) = (y₁ ⊕ y₂) ‖ y₄ ‖ y₃ ‖ y₂.
    private static func a(_ y: Block) -> Block {
        Block(y[1], y[2], y[3], y[0] ^ y[1])
    }

    /// P: byte 8i + k of `w` becomes byte 4k + i of the key, returned as 8 little-endian words.
    private static func p(_ w: Block) -> SIMD8<UInt32> {
        var key = SIMD8<UInt32>()
        for k in 0..<8 {
            let b = w &>> UInt64(8 * k) & 0xFF // byte k of each lane
            key[k] = UInt32(truncatingIfNeeded: b[0] | b[1] &<< 8 | b[2] &<< 16 | b[3] &<< 24)
        }
        return key
    }

    /// ψ(x₁₆ ‖ … ‖ x₁) = (x₁ ⊕ x₂ ⊕ x₃ ⊕ x₄ ⊕ x₁₃ ⊕ x₁₆) ‖ x₁₆ ‖ … ‖ x₂ on 16-bit words,
    /// applied `times` times.
    private static func psi(_ y: Block, _ times: Int) -> Block {
        var y = y
        for _ in 0..<times {
            let x1234 = y[0] ^ y[0] &>> 32
            let x = x1234 ^ x1234 &>> 16 ^ y[3] ^ y[3] &>> 48 // the low 16 bits are the new x₁₆
            y = y &>> 16 | Block(y[1], y[2], y[3], x) &<< 48
        }
        return y
    }

    /// Σ + M mod 2²⁵⁶.
    private static func add(_ a: Block, _ b: Block) -> Block {
        var sum = Block()
        var carry: UInt64 = 0
        for i in 0..<4 {
            let (partial, overflow1) = a[i].addingReportingOverflow(b[i])
            let (total, overflow2) = partial.addingReportingOverflow(carry)
            sum[i] = total
            carry = overflow1 || overflow2 ? 1 : 0
        }
        return sum
    }

    /// Loads up to 32 bytes little-endian; missing bytes are zero, which pads the last block.
    private static func block(_ bytes: some Collection<UInt8>) -> Block {
        var block = Block()
        for (i, byte) in bytes.enumerated() {
            block[i / 8] |= UInt64(byte) &<< UInt64(8 * (i % 8))
        }
        return block
    }
}
