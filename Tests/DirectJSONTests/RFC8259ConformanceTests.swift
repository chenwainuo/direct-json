import Foundation
import Testing
@testable import DirectJSON

@DirectJSON
struct RFCFastPathPair {
    let a: Int
    let b: String
}

@DirectJSON
struct RFCRecursiveSkipHolder {
    let keep: Int
    let drop: Int
}

@DirectJSON
struct RFCTrailingFields {
    let first: Int
    let second: String
    var third: Bool = false
}

@DirectJSON
struct QuotedKeyModel {
    @JSONKey("a\"b")
    let quoted: Int

    @JSONKey("c\\d")
    let slashed: String
}

@DirectJSON
struct WideModel30 {
    let f01: Int
    let f02: Int
    let f03: Int
    let f04: Int
    let f05: Int
    let f06: Int
    let f07: Int
    let f08: Int
    let f09: Int
    let f10: Int
    let f11: Int
    let f12: Int
    let f13: Int
    let f14: Int
    let f15: Int
    let f16: Int
    let f17: Int
    let f18: Int
    let f19: Int
    let f20: Int
    let f21: Int
    let f22: Int
    let f23: Int
    let f24: Int
    let f25: Int
    let f26: Int
    let f27: Int
    let f28: Int
    let f29: Int
    let f30: String
}

@DirectJSONView
struct SliceOnlyHolder: ~Escapable {
    let text: JSONStringSlice
}

@DirectJSON
struct DeepZeroRewindNode: Equatable {
    let children: [DeepZeroRewindNode]
    let trailingOpt: Int?
}

@Suite
struct RFC8259ConformanceTests {
    private let decoder = DirectJSONDecoder()

    @Test(arguments: [
        "",
        "   \t\n\r ",
        "{",
        "}",
        "[",
        "]",
        "{\"a\":1,\"b\":\"x\"",
        "{\"a\":1,\"b\":\"x\"]",
        "[1,2}",
        "{\"a\":1,\"b\":\"x\"}}",
        "[[1,2]]]",
        "{,\"a\":1,\"b\":\"x\"}",
        "{\"a\":1,,\"b\":\"x\"}",
        "[1,,2]",
        "[,1]",
        "{a:1,\"b\":\"x\"}",
        "{'a':1,\"b\":\"x\"}",
        "{\"a\" 1,\"b\":\"x\"}",
        "{\"a\":1 \"b\":\"x\"}",
        "{\"a\":1,\"b\";\"x\"}",
        "{\"a\":truth,\"b\":\"x\"}",
        "{\"a\":nul,\"b\":\"x\"}",
        "{\"a\":fals,\"b\":\"x\"}",
        "{\"a\":NaN,\"b\":\"x\"}",
        "{\"a\":Infinity,\"b\":\"x\"}",
        "{\"a\":-Infinity,\"b\":\"x\"}",
        "{\"a\":1,\"b\":\"x\"} 1",
        "{\"a\":1,\"b\":\"x\"} garbage",
        "{\"a\":1,\"b\":\"x\"} // comment",
        "/* comment */ {\"a\":1,\"b\":\"x\"}",
    ])
    func malformedJSONStructuralMatrix(payload: String) {
        #expect(throws: DirectJSONError.self) {
            _ = try decoder.decode(RFCFastPathPair.self, from: payload)
        }
    }

    @Test
    func trailingCommasRejectedAcrossAllPaths() {
        let intBad = ["[1,]", "[1,2,3,]", "[,]"]
        for raw in intBad {
            #expect(throws: DirectJSONError.self) { _ = try decoder.decode([Int].self, from: raw) }
        }
        let dictBad = ["{\"a\":1,}", "{\"a\":1,\"b\":2,}", "{,}"]
        for raw in dictBad {
            #expect(throws: DirectJSONError.self) { _ = try decoder.decode([String: Int].self, from: raw) }
        }

        // Speculative fast path vs rewind fallback vs trailing fallback & skipped containers
        let pairBad = [
            "{\"a\":1,\"b\":\"ok\",}",
            "{\"b\":\"ok\",\"a\":1,}",
            "{\"skipArray\":[1,2,],\"a\":1,\"b\":\"ok\"}",
            "{\"skipObj\":{\"k\":1,},\"a\":1,\"b\":\"ok\"}",
        ]
        for raw in pairBad {
            #expect(throws: DirectJSONError.self) { _ = try decoder.decode(RFCFastPathPair.self, from: raw) }
        }
        #expect(throws: DirectJSONError.self) {
            _ = try decoder.decode(RFCTrailingFields.self, from: "{\"first\":1,\"second\":\"ok\",\"extra\":123,}")
        }
        #expect(throws: DirectJSONError.self) {
            _ = try decoder.decode(EmptyModel.self, from: "{\"extra\":1,}")
        }

        let trailingStream = "[{\"a\":1,\"b\":\"x\"},{\"a\":2,\"b\":\"y\"},]"
        #expect(throws: (any Error).self) {
            try trailingStream.utf8Span.span.withUnsafeBytes { raw in
                try decoder.forEachElement(of: RFCFastPathPair.self, from: RawSpan(_unsafeBytes: raw)) { _ in }
            }
        }
    }

    @Test
    func typeMismatchesRejected() {
        for raw in ["\"123\"", "true", "null", "[]", "{}"] {
            #expect(throws: DirectJSONError.self) { _ = try decoder.decode(Int.self, from: raw) }
        }
        for raw in ["\"1.5\"", "false", "null"] {
            #expect(throws: DirectJSONError.self) { _ = try decoder.decode(Double.self, from: raw) }
        }
        for raw in ["1", "0", "\"true\"", "null"] {
            #expect(throws: DirectJSONError.self) { _ = try decoder.decode(Bool.self, from: raw) }
        }
        for raw in ["123", "true", "null", "{}", "[]"] {
            #expect(throws: DirectJSONError.self) { _ = try decoder.decode(String.self, from: raw) }
        }
        for raw in ["{}", "null"] {
            #expect(throws: DirectJSONError.self) { _ = try decoder.decode([Int].self, from: raw) }
        }
        for raw in ["[]", "null"] {
            #expect(throws: DirectJSONError.self) { _ = try decoder.decode([String: Int].self, from: raw) }
        }
        for raw in ["[]", "null", "\"obj\""] {
            #expect(throws: DirectJSONError.self) { _ = try decoder.decode(RFCFastPathPair.self, from: raw) }
        }
        for raw in ["{\"text\":123}", "{\"text\":null}", "{\"text\":[]}"] {
            #expect(throws: DirectJSONError.self) {
                try decoder.withDecoded(SliceOnlyHolder.self, from: raw) { _ in }
            }
        }
    }

    @Test
    func topLevelPrimitives() throws {
        #expect(try decoder.decode(Int.self, from: "42") == 42)
        #expect(try decoder.decode(Int.self, from: " \n\t-17\r ") == -17)
        #expect(try decoder.decode(Double.self, from: "3.25") == 3.25)
        #expect(try decoder.decode(Bool.self, from: "true") == true)
        #expect(try decoder.decode(Bool.self, from: "false") == false)
        #expect(try decoder.decode(String.self, from: "\"hello \\u4e2d\\u6587\"") == "hello 中文")
        #expect(try decoder.decode(Int?.self, from: "null") == nil)
        #expect(try decoder.decode(Int?.self, from: "99") == 99)
    }

    @Test
    func nearEOFTruncatedObject() {
        let validBytes = Array("{\"a\":1234,\"b\":\"xyz\"}".utf8)
        for prefixLen in 0..<validBytes.count {
            #expect(throws: DirectJSONError.self) {
                _ = try decoder.decode(RFCFastPathPair.self, from: Data(validBytes.prefix(prefixLen)))
            }
        }
    }

    @Test(arguments: ["\"", "\"a", "\"\\", "\"\\u", "\"\\u12", "-", "-0.", "1e", "1e+", "t", "tr", "tru", "f", "fa", "fal", "fals", "n", "nu", "nul"])
    func nearEOFTruncatedPrimitives(fragment: String) {
        let data = Data(fragment.utf8)
        #expect(throws: DirectJSONError.self) { _ = try decoder.decode([Int].self, from: data) }
        #expect(throws: DirectJSONError.self) { _ = try decoder.decode(String.self, from: data) }
    }

    @Test
    func skipContainerDeepNestingExceeds64BitBitsetStack() throws {
        var open = ""
        var close = ""
        for i in 0..<120 {
            if i % 2 == 0 {
                open += "{\"k\":"
                close = "}" + close
            } else {
                open += "["
                close = "]" + close
            }
        }
        let parsed = try decoder.decode(RFCFastPathPair.self, from: "{\"unknown\":\(open)42\(close),\"a\":7,\"b\":\"ok\"}")
        #expect(parsed.a == 7)
        #expect(parsed.b == "ok")
    }

    @Test
    func maxDepthBoundary() throws {
        let shallowDecoder = DirectJSONDecoder(maxDepth: 4)
        #expect(try shallowDecoder.decode([[[[Int]]]].self, from: "[[[[1]]]]") == [[[[1]]]])
        #expect(throws: DirectJSONError.maxDepthExceeded(limit: 4)) {
            _ = try shallowDecoder.decode([[[[[Int]]]]].self, from: "[[[[[1]]]]]")
        }
        #expect(throws: DirectJSONError.maxDepthExceeded(limit: 4)) {
            _ = try shallowDecoder.decode(RFCFastPathPair.self, from: "{\"unknown\":[[[[1]]]],\"a\":1,\"b\":\"ok\"}")
        }
    }

    @Test
    func wideModel30FieldsOutOfOrderAndUnknownFields() throws {
        var entries: [String] = []
        for i in stride(from: 29, through: 1, by: -1) {
            let key = String(format: "f%02d", i)
            entries.append("\"\(key)\":\(i * 10)")
            if i % 7 == 0 {
                entries.append("\"ignored_\(i)\":[true,null,{\"x\":\(i)}]")
            }
        }
        entries.insert("\"f30\":\"done\"", at: 5)
        let m = try decoder.decode(WideModel30.self, from: "{\(entries.joined(separator: ","))}")
        #expect(m.f01 == 10)
        #expect(m.f15 == 150)
        #expect(m.f24 == 240)
        #expect(m.f25 == 250)
        #expect(m.f30 == "done")
    }

    @Test
    func quotedAndBackslashJSONKeys() throws {
        let decoded = try decoder.decode(QuotedKeyModel.self, from: "{\"a\\\"b\":99,\"c\\\\d\":\"escaped\"}")
        #expect(decoded.quoted == 99)
        #expect(decoded.slashed == "escaped")
    }

    @Test
    func forEachElementEmptyErrorAndZeroCopy() throws {
        var count = 0
        try decoder.forEachElement(of: RFCFastPathPair.self, from: Data(" [ ] ".utf8)) { _ in
            count += 1
        }
        #expect(count == 0)

        struct UserStop: Error, Equatable {}
        var seen: [Int] = []
        #expect(throws: UserStop.self) {
            try decoder.forEachElement(
                of: SliceItem.self,
                from: Data("[{\"id\":1,\"name\":\"a\"},{\"id\":2,\"name\":\"b\\nc\"},{\"id\":3,\"name\":\"d\"}]".utf8)
            ) { item in
                seen.append(item.id)
                if item.id == 2 {
                    let hasEsc = item.name.hasEscape
                    #expect(hasEsc)
                    let text = try item.name.toString()
                    #expect(text == "b\nc")
                    throw UserStop()
                }
            }
        }
        #expect(seen == [1, 2])
    }

    @Test
    func withDecodedAndMissingFieldErrorCarriesFieldName() throws {
        let val = try Data("{\"a\":5,\"b\":\"hi\"}".utf8).withUnsafeBytes { raw in
            try decoder.withDecoded(RFCFastPathPair.self, from: RawSpan(_unsafeBytes: raw)) { pair in
                pair.a * 10
            }
        }
        #expect(val == 50)

        let err = #expect(throws: DirectJSONError.self) {
            _ = try decoder.decode(QuotedKeyModel.self, from: "{\"c\\\\d\":\"ok\"}")
        }
        if case let .missingRequiredField(field) = err {
            #expect(field.description == "a\"b")
        } else {
            Issue.record("Expected missingRequiredField, got \(String(describing: err))")
        }
    }

    @Test
    func zeroRewindNestedRecursionAndExactPrescan() throws {
        // 35 levels deep where trailing optional field is omitted at every level (previously 2^35 work).
        var json = #"{"children":[]}"#
        for _ in 0..<35 {
            json = #"{"children":[\#(json)]}"#
        }
        var node = try decoder.decode(DeepZeroRewindNode.self, from: json)
        var depth = 0
        while let child = node.children.first {
            #expect(node.trailingOpt == nil)
            depth += 1
            node = child
        }
        #expect(depth == 35)

        // exactPrescan retains exact capacity when trailing optional field is omitted.
        let prescanDec = DirectJSONDecoder(configuration: .init(arrayAllocationStrategy: .exactPrescan))
        let arrJSON = #"{"children":[{"children":[],"trailingOpt":1},{"children":[],"trailingOpt":2},{"children":[],"trailingOpt":3}]}"#
        let parsed = try prescanDec.decode(DeepZeroRewindNode.self, from: arrJSON)
        #expect(parsed.children.capacity == Array<DeepZeroRewindNode>(capacity: 3) { _ in }.capacity)
    }
}
