import Foundation
import Testing
@testable import DirectJSON

private struct ThrowingCustomEncodable: DirectJSONEncodable {
    let prefixBytes: Int

    func encode(to writer: inout JSONWriter) throws(DirectJSONError) {
        writer.writeByte(0x5B)
        if prefixBytes > 0 {
            writer.writeString(String(repeating: "a", count: prefixBytes))
        }
        try _DirectJSONRuntime.failInvalidValue(offset: 0)
    }
}

private enum MidThrowTransform: JSONValueTransform {
    typealias Value = Int

    static func decode(from reader: inout JSONReader) throws(DirectJSONError) -> Int {
        throw reader.invalidValueError()
    }

    static func encode(_ value: Int, to writer: inout JSONWriter) throws(DirectJSONError) {
        if value < 0 {
            try _DirectJSONRuntime.failInvalidValue(offset: value)
        }
        writer.writeInt(value)
    }
}

@DirectJSON
private struct EncoderErrorTransformHost: Equatable {
    let label: String
    @JSONTransform(MidThrowTransform.self)
    let checkedValue: Int
}

@DirectJSON
private struct EmptyEncodableStruct: Equatable {}

@Suite
struct EncoderEdgeAndErrorTests {
    private let encoder = DirectJSONEncoder()
    private let decoder = DirectJSONDecoder()

    @Test(arguments: [Double.nan, .signalingNaN, .infinity, -.infinity])
    func nonConformingDoublesRejectedAcrossAllOutputs(d: Double) {
        var reusable: [UInt8] = [1, 2, 3]
        #expect(throws: DirectJSONError.nonConformingFloat) { _ = try encoder.encode(d) }
        #expect(throws: DirectJSONError.nonConformingFloat) { _ = try encoder.encodeToBytes(d) }
        #expect(throws: DirectJSONError.nonConformingFloat) { _ = try encoder.encodeToString(d) }
        #expect(throws: DirectJSONError.nonConformingFloat) { try encoder.encode(d, into: &reusable) }
        #expect(throws: DirectJSONError.nonConformingFloat) { _ = try encoder.withEncodedSpan(d) { _ in } }
        #expect(throws: DirectJSONError.nonConformingFloat) { _ = try encoder.withEncodedBytes(d) { _ in } }
    }

    @Test(arguments: [Float.nan, .infinity, -.infinity])
    func nonConformingFloatsAndDecimalRejected(f: Float) {
        #expect(throws: DirectJSONError.nonConformingFloat) { _ = try encoder.encode(f) }
        #expect(throws: DirectJSONError.nonConformingFloat) { _ = try encoder.withEncodedSpan(f) { _ in } }
        #expect(throws: DirectJSONError.nonConformingFloat) { _ = try encoder.encode(Decimal.nan) }
    }

    @Test
    func outOfRangeAndNonFiniteDatesRejected() {
        for badDate in [
            Date(timeIntervalSince1970: -70_000_000_000),
            Date(timeIntervalSince1970: 300_000_000_000),
            Date(timeIntervalSince1970: 1e20),
            Date(timeIntervalSince1970: -1e20),
        ] {
            #expect(throws: DirectJSONError.invalidValue(offset: 0)) { _ = try encoder.encode(badDate) }
        }
        #expect(throws: DirectJSONError.nonConformingFloat) {
            _ = try encoder.encode(Date(timeIntervalSince1970: .nan))
        }
    }

    @Test(arguments: [10, 1020, 4096])
    func midEncodeThrowsAcrossStackAndHeapSpillPaths(size: Int) {
        let bad = ThrowingCustomEncodable(prefixBytes: size)
        var reuse: [UInt8] = []
        #expect(throws: DirectJSONError.invalidValue(offset: 0)) { _ = try encoder.encode(bad) }
        #expect(throws: DirectJSONError.invalidValue(offset: 0)) { _ = try encoder.encodeToBytes(bad) }
        #expect(throws: DirectJSONError.invalidValue(offset: 0)) { try encoder.encode(bad, into: &reuse) }
        #expect(throws: DirectJSONError.invalidValue(offset: 0)) { _ = try encoder.withEncodedSpan(bad) { _ in } }
    }

    @Test
    func writerContainerAndTransformErrorPropagation() {
        for padLen in [8, 2048] {
            let badHost = EncoderErrorTransformHost(label: String(repeating: "z", count: padLen), checkedValue: -5)
            #expect(throws: DirectJSONError.invalidValue(offset: -5)) { _ = try encoder.encode(badHost) }
        }

        var writer = JSONWriter()
        #expect(throws: DirectJSONError.invalidValue(offset: 99)) {
            try writer.writeObject { obj throws(DirectJSONError) in
                try obj.writeField("good", 1)
                try obj.writeField("bad") { _ throws(DirectJSONError) in
                    throw .invalidValue(offset: 99)
                }
            }
        }
        #expect(throws: DirectJSONError.nonConformingFloat) {
            try writer.writeArray { arr throws(DirectJSONError) in
                try arr.write(Double.infinity)
            }
        }

        enum CallerErr: Error, Equatable { case abort }
        let bigArr = Array(repeating: 42, count: 500)
        #expect(throws: CallerErr.abort) {
            try encoder.withEncodedSpan("small") { _ in throw CallerErr.abort }
        }
        #expect(throws: CallerErr.abort) {
            try encoder.withEncodedSpan(bigArr) { _ in throw CallerErr.abort }
        }
    }

    @Test
    func exactControlCharEscapingAndFoundationParity() throws {
        var allControls = ""
        for b in UInt8(0)...UInt8(0x1F) {
            allControls.append(Character(UnicodeScalar(b)))
        }
        allControls += "\"\\/_中文🚀_" + String(repeating: "K", count: 32)

        let data = try encoder.encode(allControls)
        let text = String(decoding: data, as: UTF8.self)
        #expect(text.contains(#"\u0000"#))
        #expect(text.contains(#"\b"#))
        #expect(text.contains(#"\t"#))
        #expect(text.contains(#"\n"#))
        #expect(text.contains(#"\f"#))
        #expect(text.contains(#"\r"#))
        #expect(text.contains(#"\u001f"#))

        #expect(try decoder.decode(String.self, from: data) == allControls)
        #expect(try JSONDecoder().decode(String.self, from: data) == allControls)

        #expect(try encoder.encodeToString("") == #""""#)
        #expect(try encoder.encodeToString([Int]()) == "[]")
        #expect(try encoder.encodeToString([String: Int]()) == "{}")
        #expect(try encoder.encodeToString(EmptyEncodableStruct()) == "{}")
        #expect(try encoder.encodeToString(Data()) == #""""#)
        #expect(try encoder.encodeToString(-0.0) == "-0.0")
        #expect(try encoder.encodeToString(Int64.min) == "-9223372036854775808")
        #expect(try encoder.encodeToString(Int64.max) == "9223372036854775807")
        #expect(try encoder.encodeToString(UInt64.max) == "18446744073709551615")

        let specialDict = ["": 0, "a\"b\\c\n\u{0000}": 99]
        let dictData = try encoder.encode(specialDict)
        #expect(try decoder.decode([String: Int].self, from: dictData) == specialDict)
        #expect(try JSONDecoder().decode([String: Int].self, from: dictData) == specialDict)
    }

    @Test
    func largeEncodeToBytesReusableBufferAndSpillPaths() throws {
        // 1. Direct OutputSpan write (> 1024 B) without heap spill.
        let medium = (0..<120).map { "item-value-\($0)-abcdefghijkl" }
        let bytes = try encoder.encodeToBytes(medium)
        let data = try encoder.encode(medium)
        #expect(bytes == Array(data))
        #expect(try decoder.decode([String].self, from: bytes) == medium)

        // 2. Escape-induced spill beyond estimated capacity (> 1024 B string full of control chars).
        // Each "\u0001" expands 1 UTF-8 byte -> 6 JSON bytes, spilling past the +12.5% initial reserve.
        let controlHeavy = String(repeating: "\u{0001}", count: 1500)
        let spilledBytes = try encoder.encodeToBytes(controlHeavy)
        #expect(spilledBytes == Array(try encoder.encode(controlHeavy)))
        #expect(try decoder.decode(String.self, from: spilledBytes) == controlHeavy)

        // 3. Reusable buffer across same-size, larger, spilled, and smaller large payloads.
        var reusable: [UInt8] = []
        try encoder.encode(medium, into: &reusable)
        #expect(reusable == bytes)

        try encoder.encode(medium, into: &reusable)
        #expect(reusable == bytes)

        try encoder.encode(controlHeavy, into: &reusable)
        #expect(reusable == spilledBytes)

        let smallerLarge = (0..<60).map { "smaller-\($0)-0123456789abcdef" }
        try encoder.encode(smallerLarge, into: &reusable)
        #expect(reusable == Array(try encoder.encode(smallerLarge)))

        // 4. Error while encoding into warm buffer clears buffer cleanly instead of leaving partial bytes.
        let badLarge = medium + ["ok", String(repeating: "z", count: 10)]
        _ = badLarge
        let throwingPayload: [Double] = Array(repeating: 1.5, count: 250) + [.nan]
        #expect(throws: DirectJSONError.self) {
            _ = try encoder.encodeToBytes(throwingPayload)
        }
        #expect(throws: DirectJSONError.self) {
            try encoder.encode(throwingPayload, into: &reusable)
        }
        #expect(reusable.isEmpty)
    }
}
