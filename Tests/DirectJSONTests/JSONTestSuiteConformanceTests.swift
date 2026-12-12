import Foundation
import Testing
@testable import DirectJSON

@DirectJSON
private struct KeyOnlyCheckModel: Equatable {
    let ok: Int
}

@DirectJSON
private struct OptionalKeyCheckModel: Equatable {
    let ok: Int?
}

@DirectJSON
private struct PassNestedAllTypes: Equatable {
    let integer: Int
    let real: Double
    let emptyArray: [Int]
    let compactArray: [Int]
    let nestedStrings: [[String]]
    let unicode: String
    let escaped: String
    let truth: Bool
    let lie: Bool
    let nothing: Int?
}

@Suite
struct JSONTestSuiteConformanceTests {
    private let decoder = DirectJSONDecoder()

    static let jsonOrgFailCases: [(String, Data)] = [
        ("fail2_unclosed_array", Data(#"["Unclosed array""#.utf8)),
        ("fail3_unquoted_key", Data(#"{unquoted_key: "keys must be quoted"}"#.utf8)),
        ("fail4_extra_comma_array", Data(#"["extra comma",]"#.utf8)),
        ("fail5_double_comma", Data(#"["double extra comma",,]"#.utf8)),
        ("fail6_leading_comma", Data(#"[   , "<-- missing value"]"#.utf8)),
        ("fail7_comma_after_close", Data(#"["Comma after the close"],"#.utf8)),
        ("fail8_extra_close", Data(#"["Extra close"]]"#.utf8)),
        ("fail9_extra_comma_object", Data(#"{"Extra comma": true,}"#.utf8)),
        ("fail10_extra_value_after_close", Data(#"{"Extra value after close": true} "misplaced quoted value""#.utf8)),
        ("fail11_illegal_expression", Data(#"{"Illegal expression": 1 + 2}"#.utf8)),
        ("fail12_illegal_invocation", Data(#"{"Illegal invocation": alert()}"#.utf8)),
        ("fail13_leading_zero", Data(#"{"Numbers cannot have leading zeroes": 013}"#.utf8)),
        ("fail14_hex_number", Data(#"{"Numbers cannot be hex": 0x14}"#.utf8)),
        ("fail15_illegal_hex_escape_x", Data(#"["Illegal backslash escape: \x15"]"#.utf8)),
        ("fail16_naked_backslash", Data(#"[\naked]"#.utf8)),
        ("fail17_illegal_octal_escape", Data(#"["Illegal backslash escape: \017"]"#.utf8)),
        ("fail18_missing_comma", Data(#"["no" "seperator"]"#.utf8)),
        ("fail19_missing_colon", Data(#"{"Missing colon" null}"#.utf8)),
        ("fail21_comma_instead_of_colon", Data(#"{"Comma instead of colon", null}"#.utf8)),
        ("fail22_colon_instead_of_comma", Data(#"["Colon instead of comma": false]"#.utf8)),
        ("fail23_bad_keyword", Data(#"["Bad value", truth]"#.utf8)),
        ("fail24_single_quote", Data(#"['single quote']"#.utf8)),
        ("fail25_raw_tab", Data([0x5B, 0x22, 0x09, 0x74, 0x61, 0x62, 0x22, 0x5D])),
        ("fail26_escaped_space", Data(#"["tab\   character\   in\  string\  "]"#.utf8)),
        ("fail27_raw_newline", Data([0x5B, 0x22, 0x6C, 0x69, 0x6E, 0x65, 0x0A, 0x22, 0x5D])),
        ("fail28_escaped_newline", Data([0x5B, 0x22, 0x5C, 0x0A, 0x22, 0x5D])),
        ("fail29_0e", Data(#"[0e]"#.utf8)),
        ("fail30_0e_plus", Data(#"[0e+]"#.utf8)),
        ("fail31_0e_plus_minus", Data(#"[0e+-1]"#.utf8)),
        ("fail32_unclosed_object_after_comma", Data(#"{"Comma instead of closing brace": true,"#.utf8)),
        ("fail33_mismatch_bracket", Data(#"["mismatch"}"#.utf8)),
        ("fail34_invalid_utf8_in_array", Data([0x5B, 0x22, 0x61, 0x70, 0x70, 0x6C, 0x65, 0xB9, 0xD9, 0xCD, 0xF8, 0x22, 0x5D])),
        ("fail35_unclosed_string_value", Data(#"{"end of string" : "hello"#.utf8)),
        ("fail36_minus_no_digits", Data(#"{"minus but no digits": -}"#.utf8)),
        ("fail37_malformed_number_alpha", Data(#"{"malformed number": -31ABCq42}"#.utf8)),
        ("fail38_trailing_dot", Data(#"{"malformed number":3.}"#.utf8)),
        ("fail39_short_unicode_escape", Data(#"{"early escape end": "42\u3", "foo": "bar"}"#.utf8)),
        ("fail40_bad_hex_unicode", Data(#"{"invalid hex": "This is a test: \uAB9Q That was a test"}"#.utf8)),
        ("fail41_eof_after_colon_quote", Data(#"{"eof":""#.utf8)),
    ]

    // MARK: - JSON.org / JSONTestSuite fail2...fail41 Matrix

    @Test(arguments: jsonOrgFailCases)
    func all40JSONOrgFailFixtures(name: String, data: Data) {
        let decoders = [
            DirectJSONDecoder(configuration: .init(arrayAllocationStrategy: .adaptive)),
            DirectJSONDecoder(configuration: .init(arrayAllocationStrategy: .exactPrescan)),
        ]
        for dec in decoders {
            #expect(throws: DirectJSONError.self, "Expected \(name) failure") {
                _ = try dec.decode(JSONValue.self, from: data)
            }
        }
    }

    // MARK: - Invalid Numbers, Float Overflow & Integer Precision

    @Test(arguments: [
        "0.", "1e ", "-2.01e- ", "+", "+2.0q", "2s",
        "NaN", "nan", "Infinity", "inf", "-Infinity",
        "-", "0x42", "1.e2", ".5", "-.5", "+1",
        "01", "-01", "1e", "1e+", "1e-", "1.2.3",
    ])
    func invalidNumberGrammarRejected(raw: String) {
        #expect(throws: DirectJSONError.self) { _ = try decoder.decode(Double.self, from: raw) }
        #expect(throws: DirectJSONError.self) { _ = try decoder.decode(Float.self, from: raw) }
    }

    @Test(arguments: ["1.0", "0.0", "-0.0", "1e2", "1.5"])
    func floatLiteralsRejectedForIntegers(floatLiteral: String) {
        #expect(throws: DirectJSONError.self) { _ = try decoder.decode(Int.self, from: floatLiteral) }
        #expect(throws: DirectJSONError.self) { _ = try decoder.decode(Int64.self, from: floatLiteral) }
        #expect(throws: DirectJSONError.self) { _ = try decoder.decode(UInt64.self, from: floatLiteral) }
    }

    @Test(arguments: ["tru_", "fals_", "nul_", "123abc", "true false", "\"ok\" 1", "", "   \t\r\n  "])
    func topLevelGarbageAndWhitespaceRejected(bad: String) {
        #expect(throws: DirectJSONError.self) { _ = try decoder.decode(JSONValue.self, from: bad) }
    }

    @Test
    func floatOverflowUnderflowIntegerPrecisionAndBOM() throws {
        for raw in ["1e400", "-1e400"] {
            let err = #expect(throws: DirectJSONError.self) { _ = try decoder.decode(Double.self, from: raw) }
            if case .numberOverflow = err {} else {
                Issue.record("Expected Double numberOverflow for \(raw)")
            }
        }
        for raw in ["1e300", "-1e300"] {
            let err = #expect(throws: DirectJSONError.self) { _ = try decoder.decode(Float.self, from: raw) }
            if case .numberOverflow = err {} else {
                Issue.record("Expected Float numberOverflow for \(raw)")
            }
        }

        #expect(try decoder.decode(Double.self, from: "2.01e-1234").bitPattern == (0.0).bitPattern)
        #expect(try decoder.decode(Double.self, from: "-2.01e-1234").bitPattern == (-0.0).bitPattern)

        #expect(try decoder.decode(Int64.self, from: "9007199254740993") == 9_007_199_254_740_993)
        #expect(try decoder.decode(Int64.self, from: "9223372036854775807") == Int64.max)
        #expect(try decoder.decode(Int64.self, from: "-9223372036854775808") == Int64.min)
        #expect(try decoder.decode(UInt64.self, from: "18446744073709551615") == UInt64.max)
        #expect(try decoder.decode(UInt64.self, from: "18446744073709551614") == UInt64.max - 1)

        let bomPrefixed = Data([0xEF, 0xBB, 0xBF] + Array(#"{"ok":1}"#.utf8))
        #expect(throws: DirectJSONError.self) { _ = try decoder.decode(KeyOnlyCheckModel.self, from: bomPrefixed) }
    }

    // MARK: - Escapes, Invalid UTF-8 in Values / Keys / Skips & NUL Byte

    @Test(arguments: [#""\uD834""#, #""\uD834hello""#, #""hello\uD834""#, #""\uD834\u1221""#, #""\uD8""#, #""\uD834x\uDD1E""#])
    func badUnicodeEscapesRejected(raw: String) {
        #expect(throws: DirectJSONError.self) { _ = try decoder.decode(String.self, from: raw) }
    }

    @Test
    func stringsEscapesUTF8KeysAndNullBytes() throws {
        // Invalid UTF-8 byte after valid JSON escape (ISO-Latin-1 'ü' = 0xFC)
        let latin1Escaped = Data([0x22, 0x43, 0x69, 0x74, 0x79, 0x3A, 0x5C, 0x6E, 0x5A, 0xFC, 0x72, 0x69, 0x63, 0x68, 0x22])
        #expect(throws: DirectJSONError.invalidUTF8(offset: 1)) {
            _ = try decoder.decode(String.self, from: latin1Escaped)
        }
        #expect(throws: DirectJSONError.self) {
            try decoder.withDecoded(JSONStringSlice.self, from: latin1Escaped) { _ in }
        }

        // Invalid UTF-8 inside object keys (Dictionary and unknown-key skipping in @DirectJSON struct)
        let badKey = Data([123, 34, 107, 101, 121, 255, 34, 58, 34, 118, 97, 108, 117, 101, 34, 125])
        let badUnknownKey = Data([0x7B, 0x22, 0x6B, 0xFF, 0x22, 0x3A, 0x31, 0x2C, 0x22, 0x6F, 0x6B, 0x22, 0x3A, 0x32, 0x7D])
        let longBadUnknownKey = Data(Array("{\"long_unknown_prefix_0123456789".utf8) + [0xFF] + Array("\":1,\"ok\":2}".utf8))
        for payload in [badKey, badUnknownKey, longBadUnknownKey] {
            #expect(throws: DirectJSONError.self) { _ = try decoder.decode([String: JSONValue].self, from: payload) }
            #expect(throws: DirectJSONError.self) { _ = try decoder.decode(OptionalKeyCheckModel.self, from: payload) }
        }

        // Invalid UTF-8 inside skipped string values
        let skipShortBad = Data([0x7B, 0x22, 0x78, 0x22, 0x3A, 0x22, 0x61, 0x5C, 0x6E, 0xFF, 0x22, 0x2C, 0x22, 0x6F, 0x6B, 0x22, 0x3A, 0x31, 0x7D])
        let skipLongBad = Data(Array("{\"x\":\"0123456789abcdef_".utf8) + [0xFE, 0x80] + Array("\",\"ok\":1}".utf8))
        for payload in [skipShortBad, skipLongBad] {
            #expect(throws: DirectJSONError.self) { _ = try decoder.decode(KeyOnlyCheckModel.self, from: payload) }
        }

        // Embedded NUL byte ('\u0000') round-trips
        let withNul = "abc\u{0000}def"
        let encoder = DirectJSONEncoder()
        #expect(try decoder.decode([String].self, from: try encoder.encode([withNul])) == [withNul])
        #expect(try decoder.decode([String: String].self, from: try encoder.encode([withNul: withNul])) == [withNul: withNul])

        // All 32 control characters (0x00...0x1F)
        let escapeTokens = [
            "\\u0000", "\\u0001", "\\u0002", "\\u0003", "\\u0004",
            "\\u0005", "\\u0006", "\\u0007", "\\b", "\\t",
            "\\n", "\\u000b", "\\f", "\\r", "\\u000e",
            "\\u000f", "\\u0010", "\\u0011", "\\u0012", "\\u0013",
            "\\u0014", "\\u0015", "\\u0016", "\\u0017", "\\u0018",
            "\\u0019", "\\u001a", "\\u001b", "\\u001c", "\\u001d",
            "\\u001e", "\\u001f",
        ]
        for (byteVal, token) in zip(UInt8(0)...UInt8(0x1F), escapeTokens) {
            #expect(try decoder.decode(String.self, from: "\"\(token)\"") == String(UnicodeScalar(byteVal)))
            #expect(throws: DirectJSONError.self) { _ = try decoder.decode(String.self, from: Data([0x22, byteVal, 0x22])) }
        }

        #expect(try decoder.decode(String.self, from: #""https:\/\/example.com\/a""#) == "https://example.com/a")
        #expect(try decoder.decode(String.self, from: #""https://example.com/a""#) == "https://example.com/a")
        #expect(throws: DirectJSONError.self) { _ = try decoder.decode([String].self, from: #"["\h\e\l\l\o"]"#) }

        let canonicalKeys = try decoder.decode([String: Bool].self, from: #"{"caf\u00e9":true,"cafe\u0301":false}"#)
        #expect(canonicalKeys.count == 1)
        #expect(canonicalKeys["café"] == false)
    }

    // MARK: - Deep Pass Structure & Strict RFC Whitespace

    @Test
    func deepPassStructuresAndRFCWhitespace() throws {
        let model = PassNestedAllTypes(
            integer: -42,
            real: 1234.5678,
            emptyArray: [],
            compactArray: [1, 2, 3, 4, 5],
            nestedStrings: [["alpha", "beta"], [], ["gamma\t\n\"\\"]],
            unicode: "日本語🚀",
            escaped: "line1\nline2",
            truth: true,
            lie: false,
            nothing: nil
        )
        let ws = " \t\r\n"
        let json = """
        \(ws){\(ws)
        "integer"\(ws):\(ws)-42\(ws),\(ws)
        "real":1234.5678,
        "emptyArray":[\(ws)],
        "compactArray":[1\(ws),\(ws)2,3,4,5],
        "nestedStrings":[["alpha","beta"],[],["gamma\\t\\n\\"\\\\"]],
        "unicode":"日本語🚀",
        "escaped":"line1\\nline2",
        "truth":true,
        "lie":false,
        "nothing":\(ws)null\(ws)
        }\(ws)
        """
        #expect(try decoder.decode(PassNestedAllTypes.self, from: json) == model)

        for badWS: UInt8 in [0x0B, 0x0C, 0xA0] {
            let badData = Data([badWS, 0x7B, 0x22, 0x6F, 0x6B, 0x22, 0x3A, 0x31, 0x7D])
            #expect(throws: DirectJSONError.self) { _ = try decoder.decode(KeyOnlyCheckModel.self, from: badData) }
        }
    }
}
