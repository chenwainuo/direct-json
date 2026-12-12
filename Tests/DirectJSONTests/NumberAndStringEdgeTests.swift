import Foundation
import Testing
@testable import DirectJSON

@DirectJSON
struct IntBoundariesModel {
    let i8: Int8
    let i16: Int16
    let i32: Int32
    let i64: Int64
    let u8: UInt8
    let u16: UInt16
    let u32: UInt32
    let u64: UInt64
}

@DirectJSONView
struct StringEdgeModel: ~Escapable {
    let owned: String
    let slice: JSONStringSlice
}

@Suite
struct NumberAndStringEdgeTests {
    private let decoder = DirectJSONDecoder()

    // MARK: - Control Characters 0x00...0x1F across SIMD16 boundaries

    @Test
    func unescapedControlCharactersRejected() {
        for byte: UInt8 in 0x00...0x1F {
            for prefixLen in [0, 15, 16, 32] {
                let prefix = [UInt8](repeating: 0x61, count: prefixLen)
                let suffix = [UInt8](repeating: 0x62, count: 4)
                let bytes = [UInt8(ascii: "\"")] + prefix + [byte] + suffix + [UInt8(ascii: "\"")]
                let data = Data(bytes)

                #expect(throws: DirectJSONError.self) { _ = try decoder.decode(String.self, from: data) }

                let objBytes = Array("{\"owned\":\"ok\",\"slice\":".utf8) + bytes + [UInt8(ascii: "}")]
                #expect(throws: DirectJSONError.self) {
                    try decoder.withDecoded(StringEdgeModel.self, from: Data(objBytes)) { _ in }
                }

                let keyObjBytes = [UInt8(ascii: "{")] + bytes + Array(":1}".utf8)
                #expect(throws: DirectJSONError.self) {
                    _ = try decoder.decode([String: Int].self, from: Data(keyObjBytes))
                }
            }
        }
    }

    // MARK: - Escapes, Surrogates & SIMD16 Chunk Offsets

    @Test(arguments: [0, 1, 14, 15, 16, 17, 31, 32, 33])
    func escapesAndSurrogatesAtSIMDOffsets(offset: Int) throws {
        let pad = String(repeating: "x", count: offset)
        let json = "{\"owned\":\"\(pad)\\n\\t\\\"\\\\\\/\\b\\f\\r\\uD83D\\uDE00tail\",\"slice\":\"\(pad)\\u0041tail\"}"
        try decoder.withDecoded(StringEdgeModel.self, from: json) { decoded in
            #expect(decoded.owned == "\(pad)\n\t\"\\/\u{08}\u{0C}\r\u{1F600}tail")
            let hasEsc = decoded.slice.hasEscape
            #expect(hasEsc)
            let sliceStr = try decoded.slice.toString()
            #expect(sliceStr == "\(pad)Atail")
        }
    }

    @Test(arguments: [
        "\"\\a\"",
        "\"\\x41\"",
        "\"\\u\"",
        "\"\\u123\"",
        "\"\\u123G\"",
        "\"\\uD800\"",
        "\"\\uDBFF\"",
        "\"\\uDC00\"",
        "\"\\uDFFF\"",
        "\"\\uD800abc\"",
        "\"\\uD800\\n\"",
        "\"\\uD800\\u0041\"",
        "\"\\uD800\\uD800\"",
        "\"\\uDC00\\uD800\"",
        "\"trailing\\\"",
    ])
    func invalidEscapesAndBrokenSurrogatesRejected(s: String) {
        #expect(throws: DirectJSONError.self) { _ = try decoder.decode(String.self, from: s) }
        #expect(throws: DirectJSONError.self) {
            try decoder.withDecoded(StringEdgeModel.self, from: "{\"owned\":\"ok\",\"slice\":\(s)}") { _ in }
        }
        #expect(throws: DirectJSONError.self) { _ = try decoder.decode([String: Int].self, from: "{\(s):1}") }
    }

    // MARK: - Invalid UTF-8 Across SIMD16 Boundaries

    @Test(arguments: [
        [0x80],
        [0xBF],
        [0xC0, 0xAF],
        [0xC1, 0xBF],
        [0xE0, 0x80, 0xAF],
        [0xED, 0xA0, 0x80],
        [0xED, 0xBF, 0xBF],
        [0xF0, 0x80, 0x80, 0xAF],
        [0xF4, 0x90, 0x80, 0x80],
        [0xF5, 0x80, 0x80, 0x80],
        [0xFE],
        [0xFF],
        [0xC2],
        [0xE2, 0x82],
        [0xF0, 0x9F, 0x98],
    ] as [[UInt8]])
    func invalidUTF8SequencesAcrossSIMDOffsets(bad: [UInt8]) {
        for prefixLen in [0, 15, 16, 31, 32] {
            let prefix = [UInt8](repeating: 0x61, count: prefixLen)
            let strBytes = [UInt8(ascii: "\"")] + prefix + bad + [UInt8(ascii: "\"")]
            #expect(throws: DirectJSONError.self) { _ = try decoder.decode(String.self, from: Data(strBytes)) }

            let escStrBytes = [UInt8(ascii: "\"")] + Array("\\n".utf8) + prefix + bad + [UInt8(ascii: "\"")]
            #expect(throws: DirectJSONError.self) { _ = try decoder.decode(String.self, from: Data(escStrBytes)) }

            let objBytes = Array("{\"owned\":\"ok\",\"slice\":".utf8) + strBytes + [UInt8(ascii: "}")]
            #expect(throws: (any Error).self) {
                try Data(objBytes).withUnsafeBytes { raw in
                    try decoder.withDecoded(StringEdgeModel.self, from: RawSpan(_unsafeBytes: raw)) { model in
                        _ = try model.slice.toString()
                    }
                }
            }
        }

        // Invalid UTF-8 appearing *before* a backslash escape in the same 16-byte SIMD chunk
        let padding = Array(repeating: UInt8(ascii: "z"), count: 24)
        let badBeforeEscapeStr = [UInt8(ascii: "\""), 0x61, 0xFF, 0x5C, 0x6E] + padding + [UInt8(ascii: "\"")]
        #expect(throws: DirectJSONError.self) { _ = try decoder.decode(String.self, from: Data(badBeforeEscapeStr)) }
        #expect(throws: (any Error).self) {
            try decoder.withDecoded(JSONStringSlice.self, from: Data(badBeforeEscapeStr)) { _ in }
        }
        let badBeforeEscapeUnknownObj = Array("{\"unknown\":".utf8) + badBeforeEscapeStr + Array(",\"owned\":\"ok\",\"slice\":\"x\"}".utf8)
        #expect(throws: (any Error).self) {
            try decoder.withDecoded(StringEdgeModel.self, from: Data(badBeforeEscapeUnknownObj)) { _ in }
        }
        let badBeforeEscapeKeyObj = [UInt8(ascii: "{")] + badBeforeEscapeStr + Array(":1}".utf8)
        #expect(throws: DirectJSONError.self) { _ = try decoder.decode([String: Int].self, from: Data(badBeforeEscapeKeyObj)) }
    }

    // MARK: - Integer Boundaries & Digit Length Edges

    @Test
    func integerMinMaxAndOverflow() throws {
        let valid = """
        {
            "i8": -128,
            "i16": -32768,
            "i32": -2147483648,
            "i64": -9223372036854775808,
            "u8": 255,
            "u16": 65535,
            "u32": 4294967295,
            "u64": 18446744073709551615
        }
        """
        let m = try decoder.decode(IntBoundariesModel.self, from: valid)
        #expect(m.i8 == Int8.min)
        #expect(m.i16 == Int16.min)
        #expect(m.i32 == Int32.min)
        #expect(m.i64 == Int64.min)
        #expect(m.u8 == UInt8.max)
        #expect(m.u16 == UInt16.max)
        #expect(m.u32 == UInt32.max)
        #expect(m.u64 == UInt64.max)

        let maxSigned = """
        {
            "i8": 127,
            "i16": 32767,
            "i32": 2147483647,
            "i64": 9223372036854775807,
            "u8": 0,
            "u16": 0,
            "u32": 0,
            "u64": 0
        }
        """
        let m2 = try decoder.decode(IntBoundariesModel.self, from: maxSigned)
        #expect(m2.i8 == Int8.max)
        #expect(m2.i64 == Int64.max)

        #expect(throws: DirectJSONError.self) { _ = try decoder.decode(Int8.self, from: "128") }
        #expect(throws: DirectJSONError.self) { _ = try decoder.decode(Int8.self, from: "-129") }
        #expect(throws: DirectJSONError.self) { _ = try decoder.decode(Int16.self, from: "32768") }
        #expect(throws: DirectJSONError.self) { _ = try decoder.decode(Int16.self, from: "-32769") }
        #expect(throws: DirectJSONError.self) { _ = try decoder.decode(Int32.self, from: "2147483648") }
        #expect(throws: DirectJSONError.self) { _ = try decoder.decode(Int32.self, from: "-2147483649") }
        #expect(throws: DirectJSONError.self) { _ = try decoder.decode(Int64.self, from: "9223372036854775808") }
        #expect(throws: DirectJSONError.self) { _ = try decoder.decode(Int64.self, from: "-9223372036854775809") }
        #expect(throws: DirectJSONError.self) { _ = try decoder.decode(Int64.self, from: "99999999999999999999") }
        #expect(throws: DirectJSONError.self) { _ = try decoder.decode(UInt8.self, from: "256") }
        #expect(throws: DirectJSONError.self) { _ = try decoder.decode(UInt16.self, from: "65536") }
        #expect(throws: DirectJSONError.self) { _ = try decoder.decode(UInt32.self, from: "4294967296") }
        #expect(throws: DirectJSONError.self) { _ = try decoder.decode(UInt64.self, from: "18446744073709551616") }
        #expect(throws: DirectJSONError.self) { _ = try decoder.decode(UInt.self, from: "-1") }
        #expect(throws: DirectJSONError.self) { _ = try decoder.decode(UInt64.self, from: "-0") }
        #expect(throws: DirectJSONError.self) { _ = try decoder.decode(Int64.self, from: "1.0") }
        #expect(throws: DirectJSONError.self) { _ = try decoder.decode(Int64.self, from: "1e2") }
        #expect(throws: DirectJSONError.self) { _ = try decoder.decode(UInt64.self, from: "1.0") }
    }

    @Test(arguments: [
        ("0", 0 as Int64),
        ("-0", 0),
        ("12345678", 12_345_678),
        ("123456789", 123_456_789),
        ("1234567890123456", 1_234_567_890_123_456),
        ("-12345678901234567", -12_345_678_901_234_567),
        ("123456789012345678", 123_456_789_012_345_678),
        ("9223372036854775807", Int64.max),
        ("-9223372036854775808", Int64.min),
        ("9007199254740993", 9_007_199_254_740_993),
    ])
    func integerDigitLengthsAndSWARBoundaries(raw: String, expected: Int64) throws {
        #expect(try decoder.decode(Int64.self, from: raw) == expected)
    }

    @Test(arguments: ["01", "-01", "+1", "+0", ".5", "-.5", "1.", "1e", "1e+", "1e-", "--1", "-"])
    func invalidIntGrammarRejected(raw: String) {
        #expect(throws: DirectJSONError.self) { _ = try decoder.decode(Int64.self, from: raw) }
    }

    // MARK: - Floating Point Precision, Exponentials & Edge Cases

    @Test
    func floatingPointEdgesAndFoundationParity() throws {
        #expect(try decoder.decode(Double.self, from: "0") == 0.0)
        #expect(try decoder.decode(Double.self, from: "-0").bitPattern == (-0.0).bitPattern)
        #expect(try decoder.decode(Double.self, from: "-0.0").bitPattern == (-0.0).bitPattern)
        #expect(try decoder.decode(Double.self, from: "1e22") == 1e22)
        #expect(try decoder.decode(Double.self, from: "1e-22") == 1e-22)
        #expect(try decoder.decode(Double.self, from: "1e23") == 1e23)
        #expect(try decoder.decode(Double.self, from: "1e-23") == 1e-23)
        #expect(try decoder.decode(Double.self, from: "9007199254740993") == Double(9_007_199_254_740_993 as Int64))
        #expect(try decoder.decode(Double.self, from: "2.2250738585072014e-308") == Double.leastNormalMagnitude)
        #expect(try decoder.decode(Double.self, from: "5e-324") == Double.leastNonzeroMagnitude)
        #expect(try decoder.decode(Double.self, from: "1.7976931348623157e308") == Double.greatestFiniteMagnitude)
        #expect(try decoder.decode(Double.self, from: "2.01e-1234") == 0.0)
        #expect(try decoder.decode(Float.self, from: "3.1415927") == 3.1415927 as Float)

        #expect(throws: DirectJSONError.self) { _ = try decoder.decode(Double.self, from: "1e+999999") }
        #expect(throws: DirectJSONError.self) { _ = try decoder.decode(Double.self, from: "1e309") }

        // Direct Float parsing avoids Double->Float double-rounding & handles Eisel-Lemire + overflow
        #expect(try decoder.decode(Float.self, from: "16777217.000000001").bitPattern == Float(16777218.0).bitPattern)
        #expect(try decoder.decode(Float.self, from: "7.038531e-26").bitPattern == Float("7.038531e-26")!.bitPattern)
        #expect(try decoder.decode(Float.self, from: "-0.0").bitPattern == (-0.0 as Float).bitPattern)
        #expect(try decoder.decode(Float.self, from: "1.40129846e-45").bitPattern == Float.leastNonzeroMagnitude.bitPattern)
        #expect(try decoder.decode(Float.self, from: "3.4028235e38").bitPattern == Float.greatestFiniteMagnitude.bitPattern)
    }

    @Test(arguments: ["01.5", "-01.5", "+1.5", ".5", "-.5", "1.", "1.e2", "1e", "1e+", "1e-", "1e+-2", "NaN", "inf", "Infinity"])
    func invalidDoubleGrammarRejected(bad: String) {
        #expect(throws: DirectJSONError.self) { _ = try decoder.decode(Double.self, from: bad) }
    }
}
