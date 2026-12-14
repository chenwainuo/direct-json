import DirectJSON
import Foundation
import Testing

@DirectJSON
private struct DirectStrRecord: Equatable, Sendable {
    let a: DirectStr
    let b: DirectStr
    let opt: DirectStr?
    let n: Int64
    let x: Double
}

@DirectJSON
private struct SkipRestProbe: Equatable, Sendable {
    let id: Int64
    let name: String
}

@DirectJSON
private struct NumericEdgeRecord: Equatable, Sendable {
    let i0: Int64
    let i1: Int64
    let i2: Int64
    let i3: Int64
    let iNeg: Int64
    let d0: Double
    let d1: Double
    let d2: Double
    let d15: Double
    let d16: Double
    let dSci: Double
}

@Suite
struct DirectStrAndSkipRestTests {
    @Test
    func directStrInlineAndHeapBoundaries() throws {
        let dec = DirectJSONDecoder()
        let enc = DirectJSONEncoder()

        let lengths = [0, 1, 2, 7, 8, 15, 16, 22, 23, 24, 31, 32, 33, 64, 150]
        for len in lengths {
            let s = String(repeating: "a", count: len)
            let json = #"{"a":"\#(s)","b":"ok","opt":"\#(s)","n":\#(len),"x":4.82}"#
            let decoded = try dec.decode(DirectStrRecord.self, from: json)
            #expect(decoded.a.utf8Count == len)
            #expect(decoded.a.toString() == s)
            #expect(decoded.a.isInline == (len <= 23))
            #expect(decoded.opt == decoded.a)
            #expect(decoded.a == DirectStr(s))
            #expect(Set([decoded.a, DirectStr(s)]).count == 1)

            let reencoded = try enc.encode(decoded)
            let roundtrip = try dec.decode(DirectStrRecord.self, from: reencoded)
            #expect(roundtrip == decoded)
        }
    }

    @Test
    func directStrEscapesUTF8AndNull() throws {
        let dec = DirectJSONDecoder()
        let enc = DirectJSONEncoder()

        let json = #"{"a":"hello\n\"world\"","b":"café 🚀","opt":null,"n":42,"x":18.45}"#
        let decoded = try dec.decode(DirectStrRecord.self, from: json)
        #expect(decoded.a.toString() == "hello\n\"world\"")
        #expect(decoded.a.isInline)
        #expect(decoded.b.toString() == "café 🚀")
        #expect(decoded.b.isInline)
        #expect(decoded.opt == nil)

        let data = try enc.encode(decoded)
        let roundtrip = try dec.decode(DirectStrRecord.self, from: data)
        #expect(roundtrip == decoded)

        let surrogate = #"{"a":"\uD83D\uDE80","b":"long_utf8_🚀_🎉_🔥_✨_🌟_💫","opt":null,"n":0,"x":0.0}"#
        let surDecoded = try dec.decode(DirectStrRecord.self, from: surrogate)
        #expect(surDecoded.a.toString() == "🚀")
        #expect(surDecoded.a.isInline)
        #expect(!surDecoded.b.isInline)
        #expect(surDecoded.b.toString() == "long_utf8_🚀_🎉_🔥_✨_🌟_💫")
    }

    @Test
    func skipRestOfObjectNestedAndEscapedQuotes() throws {
        let decSkip = DirectJSONDecoder(configuration: .init(skipRestOfObject: true))
        let decStrict = DirectJSONDecoder(configuration: .init(skipRestOfObject: false))

        let payload =
            #"{"id":7,"name":"alice","ignored_str":"has } and { and \"}\" and \\\" still inside","nested":{"a":[1,2,{"deep":"\"}\""}],"b":[true,false,null]},"pad":""#
            + String(repeating: "x", count: 200) + #""}"#

        let r1 = try decSkip.decode(SkipRestProbe.self, from: payload)
        let r2 = try decStrict.decode(SkipRestProbe.self, from: payload)
        #expect(r1 == SkipRestProbe(id: 7, name: "alice"))
        #expect(r1 == r2)

        // Array of objects with skipRestOfObject enabled
        let arrPayload = "[\(payload),\(payload)]"
        let arr = try decSkip.decode([SkipRestProbe].self, from: arrPayload)
        #expect(arr.count == 2)
        #expect(arr[0] == r1 && arr[1] == r1)
    }

    @Test
    func skipRestOfObjectErrorCases() {
        let decSkip = DirectJSONDecoder(configuration: .init(skipRestOfObject: true))
        let decShallow = DirectJSONDecoder(configuration: .init(maxDepth: 3, skipRestOfObject: true))

        // Truncated EOF inside skipped remainder
        #expect(throws: DirectJSONError.self) {
            _ = try decSkip.decode(SkipRestProbe.self, from: #"{"id":1,"name":"a","rest":{"x":[1,2"#)
        }
        // Unterminated string inside skipped remainder
        #expect(throws: DirectJSONError.self) {
            _ = try decSkip.decode(SkipRestProbe.self, from: #"{"id":1,"name":"a","rest":"unterminated}"#)
        }
        // Max depth exceeded inside skipped remainder
        #expect(throws: DirectJSONError.self) {
            _ = try decShallow.decode(
                SkipRestProbe.self,
                from: #"{"id":1,"name":"a","rest":{"a":{"b":{"c":1}}}}"#
            )
        }
    }

    @Test
    func compactNumberFastPathAndDoubleRoundTrip() throws {
        let dec = DirectJSONDecoder()
        let enc = DirectJSONEncoder()

        let json =
            #"{"i0":0,"i1":7,"i2":42,"i3":90001,"iNeg":-123456789012,"d0":0.0,"d1":24.5,"d2":123.45,"d15":1.23456789012345,"d16":1.2345678901234567,"dSci":1.5e-6}"#
        let parsed = try dec.decode(NumericEdgeRecord.self, from: json)
        #expect(parsed.i0 == 0)
        #expect(parsed.i1 == 7)
        #expect(parsed.i2 == 42)
        #expect(parsed.i3 == 90001)
        #expect(parsed.iNeg == -123456789012)
        #expect(parsed.d0 == 0.0)
        #expect(parsed.d1 == 24.5)
        #expect(parsed.d2 == 123.45)
        #expect(parsed.d15 == 1.23456789012345)
        #expect(parsed.d16 == 1.2345678901234567)
        #expect(parsed.dSci == 1.5e-6)

        let encoded = try enc.encode(parsed)
        let reparsed = try dec.decode(NumericEdgeRecord.self, from: encoded)
        #expect(reparsed == parsed)

        // Exact shortest-representation roundtrip for 2-decimal, quarter, and general doubles
        let trickyDoubles: [Double] = [
            0.0, -0.0, 0.01, 0.1, 0.25, 0.5, 0.75, 1.25, 4.82, 7.19, 18.45, 19.99,
            98.75, 123.45, 99999999999.99, 1e11, 1e-4, 1e-5, 3.141592653589793,
            -0.01, -4.82, Double.greatestFiniteMagnitude, Double.leastNonzeroMagnitude,
        ]
        for v in trickyDoubles {
            let encBytes = try enc.encode(v)
            let decVal = try dec.decode(Double.self, from: encBytes)
            #expect(decVal.bitPattern == v.bitPattern, "Mismatch for \(v): \(String(decoding: encBytes, as: UTF8.self))")
        }

        // RFC 8259 invalid number rejection on compact fast paths
        for bad in ["01", "01.5", "1.", "1.5e", "-.5"] {
            #expect(throws: DirectJSONError.self) {
                _ = try dec.decode(Double.self, from: bad)
            }
        }
    }
}
