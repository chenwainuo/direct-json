import Foundation
import Testing
@testable import DirectJSON

@DirectJSON
struct SparseTargetRecord: Equatable {
    let id: Int
    let keep: String
}

@DirectJSON
struct DisjointArraysBox: Equatable {
    let a: [Int]
    let b: [Int]
}

@Suite
struct FastFloatAndSIMDSkipTests {
    private let decoder = DirectJSONDecoder()
    private let encoder = DirectJSONEncoder()

    private struct SplitMix64 {
        private var state: UInt64
        init(seed: UInt64) { self.state = seed }
        mutating func next() -> UInt64 {
            state &+= 0x9E37_79B9_7F4A_7C15
            var z = state
            z = (z ^ (z &>> 30)) &* 0xBF58_476D_1CE4_E5B9
            z = (z ^ (z &>> 27)) &* 0x94D0_49BB_1331_11EB
            return z ^ (z &>> 31)
        }
    }

    // MARK: - Eisel-Lemire Exact Bit-Pattern Verification

    @Test
    func eiselLemireExactBitPatternParity() throws {
        let edgeStrings = [
            "0", "-0", "0.0", "-0.0",
            "0.1", "0.2", "0.3", "0.1234567890123456789",
            "1.7976931348623157e308",
            "2.2250738585072014e-308",
            "2.2250738585072009e-308",
            "5e-324", "-5e-324",
            "4.9406564584124654e-324",
            "1e22", "1e23", "1e-22", "1e-23",
            "9007199254740992.5", "9007199254740993.5",
            "9007199254740994.5", "9007199254740995.5",
            "1234567890123456789",
            "1234567890123456789e-15",
            "9999999999999999999e10",
            "-1234567890123456789e-300",
            "72057594037927936.0",
            "3.141592653589793238",
            "2.718281828459045235",
        ]

        for s in edgeStrings {
            let expected = Double(s)!
            let actual = try decoder.decode(Double.self, from: s)
            #expect(actual.bitPattern == expected.bitPattern)
        }

        var rng = SplitMix64(seed: 0xDEAD_BEEF_CAFE_BABE)
        for _ in 0..<5_000 {
            let mant = (rng.next() % 9_999_999_999_999_999_999) + 1
            let exp = Int(Int64(bitPattern: rng.next() % 610) - 310)
            let neg = (rng.next() & 1) != 0
            let s = "\(neg ? "-" : "")\(mant)e\(exp)"
            let expected = Double(s)!
            if !expected.isFinite { continue }
            #expect(try decoder.decode(Double.self, from: s).bitPattern == expected.bitPattern)
        }

        for _ in 0..<5_000 {
            let intPart = rng.next() % 1_000_000_000
            let fracPart = rng.next() % 1_000_000_000
            let neg = (rng.next() & 1) != 0
            let s = "\(neg ? "-" : "")\(intPart)." + String(format: "%09llu", fracPart)
            let expected = Double(s)!
            #expect(try decoder.decode(Double.self, from: s).bitPattern == expected.bitPattern)
        }
    }

    // MARK: - Ryu Exact Round-Trip Formatting

    @Test
    func ryuExactRoundTripFormatting() throws {
        let shortestCases: [(Double, String)] = [
            (0.0, "0.0"),
            (-0.0, "-0.0"),
            (1e-4, "0.0001"),
            (0.0001, "0.0001"),
            (0.1, "0.1"),
            (0.25, "0.25"),
            (0.5, "0.5"),
            (1.25, "1.25"),
            (19.99, "19.99"),
            (98.75, "98.75"),
            (100.0, "100.0"),
            (-123456.789, "-123456.789"),
            (99999999999.9999, "99999999999.9999"),
        ]
        for (val, expectedStr) in shortestCases {
            #expect(try encoder.encodeToString(val) == expectedStr)
        }

        var specials: [Double] = [
            0.0, -0.0, 1.0, -1.0, 0.1, 0.2, 0.3, 19.99, 0.0001, 0.00001,
            1e-4, 0.25, 0.5, 1.25, 98.75, 100.0, -123456.789,
            99999999999.9999, 9.999999999999998, 19.99.nextUp, 19.99.nextDown, 1e11,
            1e15, 1e16, 1e22, 1e23, 1e-22, 1e-23,
            .pi, Double.leastNormalMagnitude, -Double.leastNormalMagnitude,
            Double.leastNonzeroMagnitude, -Double.leastNonzeroMagnitude,
            Double.greatestFiniteMagnitude, -Double.greatestFiniteMagnitude,
            Double(bitPattern: 0x000F_FFFF_FFFF_FFFF),
            Double(bitPattern: 0x0010_0000_0000_0000),
            Double(9_007_199_254_740_993 as Int64),
        ]

        var rng = SplitMix64(seed: 0x1234_5678_9ABC_DEF0)
        for _ in 0..<10_000 {
            let d = Double(bitPattern: rng.next())
            if d.isFinite {
                specials.append(d)
            }
        }

        for d in specials {
            let json = try encoder.encodeToString(d)
            #expect(try decoder.decode(Double.self, from: json).bitPattern == d.bitPattern)
            #expect(Double(json)?.bitPattern == d.bitPattern)
        }

        #expect(try encoder.encodeToString(Float(0.1)) == "0.1")
        #expect(try encoder.encodeToString(Float(19.99)) == "19.99")
        #expect(try encoder.encodeToString(Float(-0.0)) == "-0.0")
        #expect(try encoder.encodeToString(Float(0.0)) == "0.0")

        var floatSpecials: [Float] = [
            0.0, -0.0, 1.0, -1.0, 0.1, 0.2, 0.3, 19.99,
            .pi, .leastNormalMagnitude, -.leastNormalMagnitude,
            .leastNonzeroMagnitude, -.leastNonzeroMagnitude,
            .greatestFiniteMagnitude, -.greatestFiniteMagnitude,
        ]
        for _ in 0..<2_000 {
            let f = Float(bitPattern: UInt32(truncatingIfNeeded: rng.next()))
            if f.isFinite {
                floatSpecials.append(f)
            }
        }
        for f in floatSpecials {
            let json = try encoder.encodeToString(f)
            #expect(try decoder.decode(Float.self, from: json).bitPattern == f.bitPattern)
            #expect(Float(json)?.bitPattern == f.bitPattern)
        }
    }

    // MARK: - SIMD Bitmask skipContainerSIMD & atPath

    @Test
    func simdFastSkipTrickyStringsAndDeepNesting() throws {
        let fastDecoder = DirectJSONDecoder(configuration: .init(maxDepth: 512, fastSkipUnknownValues: true))

        for padLen in [0, 13, 14, 15, 16, 17, 30, 31, 32] {
            let pad = String(repeating: "a", count: padLen)
            let json = #"""
            {
                "skip": {
                    "tricky1": "\#(pad)\"}}}][[[\\\"",
                    "tricky2": "\#(pad)\\",
                    "tricky3": ["{}[]", {"nested": [1, 2, {"deep": "abc\\"}]}],
                    "tail": true
                },
                "id": 77,
                "keep": "ok"
            }
            """#
            #expect(try fastDecoder.decode(SparseTargetRecord.self, from: json) == SparseTargetRecord(id: 77, keep: "ok"))
        }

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
        let deep = #"{"skip":\#(open)123\#(close),"id":9,"keep":"deep-ok"}"#
        #expect(try fastDecoder.decode(SparseTargetRecord.self, from: deep) == SparseTargetRecord(id: 9, keep: "deep-ok"))

        let shallow = DirectJSONDecoder(configuration: .init(maxDepth: 4, fastSkipUnknownValues: true))
        #expect(throws: DirectJSONError.maxDepthExceeded(limit: 4)) {
            _ = try shallow.decode(SparseTargetRecord.self, from: #"{"skip":[[[[1]]]],"id":1,"keep":"a"}"#)
        }
        #expect(throws: DirectJSONError.unexpectedEOF) {
            _ = try fastDecoder.decode(SparseTargetRecord.self, from: #"{"skip":{"a":[1,2"#)
        }
    }

    @Test
    func atPathLazyExtraction() throws {
        let json = Data(#"""
        {
            "meta": {"ignored": [1, 2, {"a": "b"}]},
            "orders": [
                {"id": 100, "items": [{"sku": "A1"}]},
                {"id": 200, "items": [{"sku": "B2"}, {"sku": "B3"}]}
            ],
            "footer": true
        }
        """#.utf8)

        let fastDecoder = DirectJSONDecoder(configuration: .init(fastSkipUnknownValues: true))
        for dec in [decoder, fastDecoder] {
            #expect(try dec.decode(String.self, at: ["orders", 1, "items", 1, "sku"], from: json) == "B3")
            #expect(try dec.decode(String.self, at: ["orders", 1, "nope"], from: json) == nil)
            #expect(try dec.decode(String.self, at: ["orders", 5, "items"], from: json) == nil)
            #expect(try dec.decode(String.self, at: ["orders", -1], from: json) == nil)

            let rawCount = try dec.withValue(at: ["orders", 0, "items"], from: json) { slice in
                try slice.decode([JSONValue].self).count
            }
            #expect(rawCount == 1)
        }
    }

    @Test
    func arrayAllocationStrategiesParityAndMemory() throws {
        let decAdaptive = DirectJSONDecoder(configuration: .init(arrayAllocationStrategy: .adaptive))
        let decPrescan = DirectJSONDecoder(configuration: .init(arrayAllocationStrategy: .exactPrescan))
        let decoders = [decAdaptive, decPrescan]

        for dec in decoders {
            #expect(try dec.decode([Int].self, from: "[]") == [])
            #expect(try dec.decode([Int].self, from: "[42]") == [42])
        }
        let singleExpectedCap = Array<Int>(capacity: 1) { _ in }.capacity
        #expect(try decAdaptive.decode([Int].self, from: "[42]").capacity <= singleExpectedCap)
        #expect(try decPrescan.decode([Int].self, from: "[42]").capacity == singleExpectedCap)

        let trickyPayload = #"["a,b]c","d\\\"e,f","[1,2,3]","{x:1,y:2}","0123456789abcdef\",ghi]","tail"]"#
        let expectedTricky = ["a,b]c", #"d\"e,f"#, "[1,2,3]", "{x:1,y:2}", #"0123456789abcdef",ghi]"#, "tail"]
        for dec in decoders {
            #expect(try dec.decode([String].self, from: trickyPayload) == expectedTricky)
        }
        #expect(
            try decPrescan.decode([String].self, from: trickyPayload).capacity
                == Array<String>(unsafeUninitializedCapacity: expectedTricky.count) { _, c in c = 0 }.capacity
        )

        let denseInts = (0..<20_000).map { $0 }
        let denseJSON = try encoder.encode(denseInts)
        for dec in decoders {
            #expect(try dec.decode([Int].self, from: denseJSON) == denseInts)
        }
        #expect(
            try decPrescan.decode([Int].self, from: denseJSON).capacity
                == Array<Int>(unsafeUninitializedCapacity: 20_000) { _, c in c = 0 }.capacity
        )

        let nested2D = #"[[1,2],[3,4,5],[6]]"#
        for dec in decoders {
            #expect(try dec.decode([[Int]].self, from: nested2D) == [[1, 2], [3, 4, 5], [6]])
        }
        let deepNested = String(repeating: "[", count: 40) + "7" + String(repeating: "]", count: 40)
        let baseline = try decAdaptive.decode(JSONValue.self, from: deepNested)
        #expect(try decPrescan.decode(JSONValue.self, from: deepNested) == baseline)

        let disjoint = #"{"a":[1,2,3],"b":[4,5,6,7]}"#
        for dec in decoders {
            #expect(try dec.decode(DisjointArraysBox.self, from: disjoint) == DisjointArraysBox(a: [1, 2, 3], b: [4, 5, 6, 7]))
        }
        let boxPrescan = try decPrescan.decode(DisjointArraysBox.self, from: disjoint)
        #expect(boxPrescan.a.capacity == Array<Int>(capacity: 3) { _ in }.capacity)
        #expect(boxPrescan.b.capacity == Array<Int>(capacity: 4) { _ in }.capacity)

        let bigStr = String(repeating: "x", count: 100_000)
        let skewedJSON = Data(#"["a","\#(bigStr)"]"#.utf8)
        for dec in decoders {
            #expect(try dec.decode([String].self, from: skewedJSON) == ["a", bigStr])
        }
        #expect(try decPrescan.decode([String].self, from: skewedJSON).capacity == 2)

        let objectArray = (0..<500).map { SparseTargetRecord(id: $0, keep: "x\($0)") }
        let objectArrayJSON = try encoder.encode(objectArray)
        for dec in decoders {
            #expect(try dec.decode([SparseTargetRecord].self, from: objectArrayJSON) == objectArray)
        }
        let expectedObjectCapacity = Array<SparseTargetRecord>(capacity: objectArray.count) { _ in }.capacity
        #expect(try decPrescan.decode([SparseTargetRecord].self, from: objectArrayJSON).capacity == expectedObjectCapacity)

        for bad in ["[1, 2,]", "[1, 2", "[1 2]", "[1, 2}"] {
            for dec in decoders {
                #expect(throws: DirectJSONError.self) { _ = try dec.decode([Int].self, from: bad) }
            }
        }
    }

    @Test
    func simd64PrescanAndFastSkipBackslashBoundaries() throws {
        let decPrescan = DirectJSONDecoder(configuration: .init(arrayAllocationStrategy: .exactPrescan))
        let decFastSkip = DirectJSONDecoder(configuration: .init(fastSkipUnknownValues: true))

        // Exercise backslash runs crossing 64-byte SIMD boundaries (lengths 1, 2, 62, 63, 64, 65).
        let slashRun1 = String(repeating: "\\", count: 63) + "\""
        let slashRun2 = String(repeating: "\\", count: 64)
        let tricky64: [String] = (0..<40).map { i in
            switch i % 4 {
            case 0: return String(repeating: "a", count: 61) + slashRun1 + ",tail]"
            case 1: return String(repeating: "b", count: 62) + slashRun2 + "[1,2]"
            case 2: return "short,\(i),}"
            default: return String(repeating: "\\", count: 65) + "end"
            }
        }
        let encodedStrings = try encoder.encode(tricky64)
        let decodedPrescan = try decPrescan.decode([String].self, from: encodedStrings)
        #expect(decodedPrescan == tricky64)
        #expect(decodedPrescan.capacity == Array<String>(capacity: tricky64.count) { _ in }.capacity)

        // Nested 120-object array with deep inner strings/objects skipping across 64-byte blocks.
        let deepItems = (0..<120).map { i in
            """
            {"extra":{"padding":"\(String(repeating: "p", count: 70))\\"\(i)","arr":[1,2,{"k":true}]},"id":\(i),"keep":"val-\(i)"}
            """
        }.joined(separator: ",")
        let sparsePayload = Data("[\(deepItems)]".utf8)
        let parsedDefault = try decoder.decode([SparseTargetRecord].self, from: sparsePayload)
        let parsedFastSkip = try decFastSkip.decode([SparseTargetRecord].self, from: sparsePayload)
        let parsedPrescan = try decPrescan.decode([SparseTargetRecord].self, from: sparsePayload)
        #expect(parsedFastSkip == parsedDefault)
        #expect(parsedPrescan == parsedDefault)
        #expect(parsedDefault.count == 120)
        #expect(parsedPrescan.capacity == Array<SparseTargetRecord>(capacity: 120) { _ in }.capacity)
    }

    @Test
    func stringInterningPrettyAndOutOfOrderParity() throws {
        let decIntern = DirectJSONDecoder(configuration: .init(stringInterning: true))

        // Repeated >= 16-byte strings mixed with distinct strings sharing boundary bytes and equal length.
        let repeatedA = "arn:aws:iam::123456789012:role/production-api-service"
        let repeatedB = "arn:aws:iam::987654321098:role/staging-worker-node"
        let collMid1 = "prefix-1234567890-ALPHA-tail-suffix"
        let collMid2 = "prefix-1234567890-BRAVO-tail-suffix"
        var inputs: [String] = []
        for i in 0..<200 {
            switch i % 4 {
            case 0: inputs.append(repeatedA)
            case 1: inputs.append(repeatedB)
            case 2: inputs.append(collMid1)
            default: inputs.append(collMid2)
            }
        }
        let encoded = try encoder.encode(inputs)
        #expect(try decIntern.decode([String].self, from: encoded) == inputs)
        #expect(try decoder.decode([String].self, from: encoded) == inputs)

        // Pretty-printed + Foundation-style "key" : value + out-of-order fields.
        let prettyOutOfOrder = Data("""
        [
          {
            "keep" : "first-row",
            "ignored_block" : [1, 2, {"nested" : true}],
            "id" : 101
          },
          {
            "keep" : "escaped\\u0020key-value",
            "id" : 202
          }
        ]
        """.utf8)
        let expectedPretty = [
            SparseTargetRecord(id: 101, keep: "first-row"),
            SparseTargetRecord(id: 202, keep: "escaped key-value"),
        ]
        #expect(try decoder.decode([SparseTargetRecord].self, from: prettyOutOfOrder) == expectedPretty)
        #expect(try decIntern.decode([SparseTargetRecord].self, from: prettyOutOfOrder) == expectedPretty)
    }
}
