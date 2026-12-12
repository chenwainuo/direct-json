import Foundation
import Testing
@testable import DirectJSON

// MARK: - Custom DirectJSONCustomCodable Models

struct PointArray: DirectJSONCustomCodable, Equatable {
    let x: Int
    let y: Int

    init(x: Int, y: Int) {
        self.x = x
        self.y = y
    }

    init(from reader: inout JSONReader) throws(DirectJSONError) {
        var coords: [Int] = []
        try reader.readArray { elem throws(DirectJSONError) in
            coords.append(try elem.readInt())
        }
        guard coords.count == 2 else {
            throw reader.invalidValueError()
        }
        self.x = coords[0]
        self.y = coords[1]
    }

    func encode(to writer: inout JSONWriter) throws(DirectJSONError) {
        try writer.writeArray { arr throws(DirectJSONError) in
            try arr.write(x)
            try arr.write(y)
        }
    }
}

struct DynamicPairBag: DirectJSONCustomCodable, Equatable {
    var entries: [String: Int]

    init(entries: [String: Int]) {
        self.entries = entries
    }

    init(from reader: inout JSONReader) throws(DirectJSONError) {
        var result: [String: Int] = [:]
        try reader.readObject { key, value throws(DirectJSONError) in
            switch value.peekValueKind() {
            case .number:
                result[key] = try value.readInt()
            case .string:
                let str = try value.readString()
                guard let parsed = Int(str) else {
                    throw value.invalidValueError()
                }
                result[key] = parsed
            case .null:
                _ = value.readNull()
            default:
                try value.skipValue()
            }
        }
        self.entries = result
    }

    func encode(to writer: inout JSONWriter) throws(DirectJSONError) {
        try writer.writeObject { obj throws(DirectJSONError) in
            for key in entries.keys.sorted() {
                try obj.writeField(key, entries[key]!)
            }
        }
    }
}

// MARK: - Field Transform Models (@JSONTransform)

struct StringIntTransform: JSONValueTransform {
    static func decode(from reader: inout JSONReader) throws(DirectJSONError) -> Int {
        switch reader.peekValueKind() {
        case .number:
            return try reader.readInt()
        case .string:
            let str = try reader.readString()
            guard let parsed = Int(str) else {
                throw reader.invalidValueError()
            }
            return parsed
        default:
            throw reader.invalidValueError()
        }
    }

    static func encode(_ value: Int, to writer: inout JSONWriter) throws(DirectJSONError) {
        writer.writeString(String(value))
    }
}

struct CentsMoney: Equatable {
    let cents: Int64
}

struct MoneyTransform: JSONValueTransform {
    static func decode(from reader: inout JSONReader) throws(DirectJSONError) -> CentsMoney {
        let dollars = try reader.readDouble()
        return CentsMoney(cents: Int64((dollars * 100.0).rounded()))
    }

    static func encode(_ value: CentsMoney, to writer: inout JSONWriter) throws(DirectJSONError) {
        try writer.writeDouble(Double(value.cents) / 100.0)
    }
}

struct EmptyStringToNilTransform: JSONValueTransform {
    static func decode(from reader: inout JSONReader) throws(DirectJSONError) -> String? {
        if reader.readNull() {
            return nil
        }
        let s = try reader.readString()
        return s.isEmpty ? nil : s
    }

    static func encode(_ value: String?, to writer: inout JSONWriter) throws(DirectJSONError) {
        if let value {
            writer.writeString(value)
        } else {
            writer.writeNull()
        }
    }
}

@DirectJSON
struct TransformedOrder: Equatable {
    let id: Int
    @JSONTransform(StringIntTransform.self)
    let legacyCode: Int
    @JSONTransform(MoneyTransform.self)
    let total: CentsMoney
    @JSONTransform(MoneyTransform.self)
    let tip: CentsMoney?
    @JSONTransform(EmptyStringToNilTransform.self)
    let remark: String?
}

struct DecodeOnlyTransform: JSONDecodingTransform {
    static func decode(from reader: inout JSONReader) throws(DirectJSONError) -> [String] {
        try reader.readString().split(separator: ",").map(String.init)
    }
}

struct EncodeOnlyTransform: JSONEncodingTransform {
    static func encode(_ value: [String], to writer: inout JSONWriter) throws(DirectJSONError) {
        writer.writeString(value.joined(separator: ","))
    }
}

@DirectJSONDecodable
struct SplitTagInput: Equatable {
    @JSONTransform(DecodeOnlyTransform.self)
    let tags: [String]
}

@DirectJSONEncodable(keys: .snakeCase)
struct SplitTagOutput: Equatable {
    let itemCount: Int
    @JSONTransform(EncodeOnlyTransform.self)
    let joinedTags: [String]
}

@DirectJSON
struct OuterNestedRecord: Equatable {
    @DirectJSON(keys: .snakeCase)
    struct InnerDetail: Equatable {
        let itemCode: String
        let unitCount: Int
    }

    @DirectJSON
    enum InnerStatus: Equatable {
        case draft
        case ready(code: Int)
    }

    let title: String
    let primary: InnerDetail
    let optionalDetail: InnerDetail?
    let items: [InnerDetail]
    let status: InnerStatus
}

// MARK: - Rich Round-Trip Container

@DirectJSON(keys: .snakeCase)
struct FullRoundTripRecord: Equatable {
    @JSONKey("record_id")
    let id: Int
    @JSONKey("a\"b")
    let quotedKey: String
    let active: Bool
    let score: Double
    let ratio: Float
    let tags: Set<String>
    let metadata: [String: Int]
    let createdAt: Date
    @JSONDate(.secondsSince1970)
    let modifiedAt: Date?
    @JSONDate(.millisecondsSince1970)
    let eventTime: Date
    let blob: Data
    @JSONData(.base64)
    let optBlob: Data?
    let traceId: UUID
    let homepage: URL
    let price: Decimal
    let state: WorkflowState
    let rawEnum: IntCodeEnum
    let action: ActionPayload
    let nestedPoint: PointArray
    let rawJson: RawJSON
    let bridged: JSONCodable<LegacyCodableSubmodel>
    @JSONIgnored
    var localCache: String = "untouched"
}

@Suite
struct CustomCodingAndEncodingTests {
    private let encoder = DirectJSONEncoder()
    private let decoder = DirectJSONDecoder()

    @Test
    func customReaderWriterCodable() throws {
        let p = PointArray(x: -12, y: 34)
        let encoded = try encoder.encodeToString(p)
        #expect(encoded == "[-12,34]")
        #expect(try decoder.decode(PointArray.self, from: encoded) == p)

        let err = #expect(throws: DirectJSONError.self) {
            _ = try decoder.decode(PointArray.self, from: "[10]")
        }
        if case .invalidValue = err {} else {
            Issue.record("Expected invalidValue, got \(String(describing: err))")
        }

        let bagInput = #"{"alpha":10,"beta":"25","skipped":{"x":1},"cleared":null}"#
        let bag = try decoder.decode(DynamicPairBag.self, from: bagInput)
        #expect(bag == DynamicPairBag(entries: ["alpha": 10, "beta": 25]))
        #expect(try encoder.encodeToString(bag) == #"{"alpha":10,"beta":25}"#)

        struct FloatBox: DirectJSONCustomDecodable {
            let value: Float
            init(from reader: inout JSONReader) throws(DirectJSONError) {
                self.value = try reader.readFloat()
            }
        }
        #expect(throws: DirectJSONError.numberOverflow(offset: 0)) {
            _ = try decoder.decode(FloatBox.self, from: "1e100")
        }
    }

    @Test
    func jsonTransformBidirectionalAndOptionalLift() throws {
        let json = #"{"id":9,"legacyCode":"404","total":19.99,"tip":null,"remark":""}"#
        let decoded = try decoder.decode(TransformedOrder.self, from: json)
        #expect(
            decoded == TransformedOrder(
                id: 9,
                legacyCode: 404,
                total: CentsMoney(cents: 1999),
                tip: nil,
                remark: nil
            )
        )

        let reEncoded = try encoder.encodeToString(decoded)
        #expect(reEncoded == #"{"id":9,"legacyCode":"404","total":19.99,"tip":null,"remark":null}"#)
        #expect(try decoder.decode(TransformedOrder.self, from: reEncoded) == decoded)

        let jsonWithTip = #"{"id":10,"legacyCode":7,"total":5.25,"tip":1.5,"remark":"vip"}"#
        let decodedTip = try decoder.decode(TransformedOrder.self, from: jsonWithTip)
        #expect(decodedTip.tip == CentsMoney(cents: 150))
        #expect(decodedTip.remark == "vip")
        #expect(try decoder.decode(TransformedOrder.self, from: try encoder.encode(decodedTip)) == decodedTip)
    }

    @Test
    func oneWayDecodableAndEncodableMacros() throws {
        let splitIn = try decoder.decode(SplitTagInput.self, from: #"{"tags":"swift,macro,simd"}"#)
        #expect(splitIn.tags == ["swift", "macro", "simd"])

        let splitOut = SplitTagOutput(itemCount: 3, joinedTags: ["swift", "macro", "simd"])
        #expect(try encoder.encodeToString(splitOut) == #"{"item_count":3,"joined_tags":"swift,macro,simd"}"#)
    }

    @Test
    func fullRoundTripEncodingAndDecoding() throws {
        let original = FullRoundTripRecord(
            id: 42,
            quotedKey: "hello\n\"world\"\\slash\t😀_" + String(repeating: "x", count: 32),
            active: true,
            score: 98.75,
            ratio: 0.25,
            tags: ["fast", "zero-copy"],
            metadata: ["k": 123],
            createdAt: Date(timeIntervalSince1970: 1_709_210_096.25),
            modifiedAt: nil,
            eventTime: Date(timeIntervalSince1970: 1_700_000_000.5),
            blob: Data([0x00, 0xFF, 0x10, 0x20, 0x7F]),
            optBlob: nil,
            traceId: UUID(uuidString: "550e8400-e29b-41d4-a716-446655440000")!,
            homepage: URL(string: "https://swift.org/fast/")!,
            price: Decimal(string: "12345.6789", locale: Locale(identifier: "en_US_POSIX"))!,
            state: .completed,
            rawEnum: .fortyTwo,
            action: .moveCursor(targetX: 11, targetY: 22),
            nestedPoint: PointArray(x: 3, y: 4),
            rawJson: try RawJSON(data: Data(#"{"a":1}"#.utf8)),
            bridged: JSONCodable(wrappedValue: LegacyCodableSubmodel(kind: "v1", priority: 5)),
            localCache: "should_not_appear"
        )

        let encodedData = try encoder.encode(original)
        let encodedText = String(decoding: encodedData, as: UTF8.self)
        #expect(!encodedText.contains("local_cache"))
        #expect(!encodedText.contains("localCache"))
        #expect(!encodedText.contains("should_not_appear"))

        let decoded = try decoder.decode(FullRoundTripRecord.self, from: encodedData)
        #expect(decoded.id == original.id)
        #expect(decoded.quotedKey == original.quotedKey)
        #expect(decoded.active == original.active)
        #expect(decoded.score == original.score)
        #expect(decoded.ratio == original.ratio)
        #expect(decoded.tags == original.tags)
        #expect(decoded.metadata == original.metadata)
        #expect(abs(decoded.createdAt.timeIntervalSince1970 - original.createdAt.timeIntervalSince1970) <= 0.001)
        #expect(decoded.modifiedAt == nil)
        #expect(abs(decoded.eventTime.timeIntervalSince1970 - original.eventTime.timeIntervalSince1970) <= 0.001)
        #expect(decoded.blob == original.blob)
        #expect(decoded.optBlob == nil)
        #expect(decoded.traceId == original.traceId)
        #expect(decoded.homepage == original.homepage)
        #expect(decoded.price == original.price)
        #expect(decoded.state == original.state)
        #expect(decoded.rawEnum == original.rawEnum)
        #expect(decoded.action == original.action)
        #expect(decoded.nestedPoint == original.nestedPoint)
        #expect(decoded.rawJson == original.rawJson)
        #expect(decoded.bridged == original.bridged)
        #expect(decoded.localCache == "untouched")
    }

    @Test
    func encoderOutputsSIMDStringsSlicesAndErrors() throws {
        let special = "prefix_0123456789_\u{01}\u{08}\u{0C}\n\r\t\"\\/" + String(repeating: "z", count: 33) + "\u{1F}end"
        let encodedBytes = try encoder.encodeToBytes(special)
        #expect(try JSONDecoder().decode(String.self, from: Data(encodedBytes)) == special)

        let byteLen = try encoder.withEncodedBytes(["a", "b", "c"]) { $0.count }
        #expect(byteLen == 13)

        let sliceInput = #"{"label":"alpha\"1","payload":{"a":7,"b":"zc"}}"#
        let viewEncoded = try decoder.withDecoded(RawSliceEnvelope.self, from: sliceInput) { env in
            try encoder.withEncodedBytes(env.label) { labelBuf in
                (String(decoding: labelBuf, as: UTF8.self), try encoder.encodeToString(env.payload))
            }
        }
        #expect(viewEncoded.0 == #""alpha\"1""#)
        #expect(viewEncoded.1 == #"{"a":7,"b":"zc"}"#)

        let jv: JSONValue = .object(["n": .int(5), "arr": .array([.bool(true), .null, .string("hi")])])
        #expect(try decoder.decode(JSONValue.self, from: try encoder.encode(jv)) == jv)

        #expect(throws: DirectJSONError.nonConformingFloat) { _ = try encoder.encode(Double.nan) }
        #expect(throws: DirectJSONError.nonConformingFloat) { _ = try encoder.encode(Double.infinity) }
        #expect(throws: DirectJSONError.nonConformingFloat) { _ = try encoder.encode(-Float.infinity) }
        #expect(MemoryLayout<DirectJSONError>.stride <= 16)
    }

    @Test
    func lexicallyNestedDirectJSONStructAndEnum() throws {
        let record = OuterNestedRecord(
            title: "Parent",
            primary: OuterNestedRecord.InnerDetail(itemCode: "A-1", unitCount: 3),
            optionalDetail: nil,
            items: [
                OuterNestedRecord.InnerDetail(itemCode: "B-2", unitCount: 10),
                OuterNestedRecord.InnerDetail(itemCode: "C-3", unitCount: 25),
            ],
            status: .ready(code: 200)
        )
        let data = try encoder.encode(record)
        #expect(try decoder.decode(OuterNestedRecord.self, from: data) == record)
    }

    @Test
    func encoderSpanReusableBufferStackBoundaryAndEscapes() throws {
        let small = OuterNestedRecord.InnerDetail(itemCode: "SKU-42", unitCount: 7)
        let bytesFromToBytes = try encoder.encodeToBytes(small)
        let spanMatches = try encoder.withEncodedSpan(small) { span -> Bool in
            span.withUnsafeBytes { $0.elementsEqual(bytesFromToBytes) }
        }
        #expect(spanMatches)

        var reusableBuffer: [UInt8] = []
        for i in 0..<5 {
            let item = OuterNestedRecord.InnerDetail(itemCode: "K-\(i)", unitCount: i)
            try encoder.encode(item, into: &reusableBuffer)
            #expect(try decoder.decode(OuterNestedRecord.InnerDetail.self, from: reusableBuffer.span.bytes) == item)
        }

        let largeArray = (0..<120).map { OuterNestedRecord.InnerDetail(itemCode: "BIG-\($0)", unitCount: $0) }
        try encoder.encode(largeArray, into: &reusableBuffer)
        let peakCapacity = reusableBuffer.capacity
        #expect(peakCapacity > 1024)
        #expect(try decoder.decode([OuterNestedRecord.InnerDetail].self, from: reusableBuffer) == largeArray)

        try encoder.encode(small, into: &reusableBuffer)
        #expect(try decoder.decode(OuterNestedRecord.InnerDetail.self, from: reusableBuffer) == small)
        #expect(reusableBuffer.capacity == peakCapacity)

        for rawLen in [500, 1020, 1021, 1022, 1023, 1024, 1025, 4096, 100_000] {
            let text = String(repeating: "a", count: rawLen)
            let data = try encoder.encode(text)
            let bytes = try encoder.encodeToBytes(text)
            #expect(Array(data) == bytes)
            #expect(try decoder.decode(String.self, from: data) == text)
        }

        for len in 0...64 {
            let ascii = String(repeating: "x", count: len)
            #expect(try decoder.decode(String.self, from: try encoder.encode(ascii)) == ascii)

            let escapedPrefix = String(repeating: "y", count: len) + "\\\"\\n\t\0\u{1F}中文😀"
            let encEscaped = try encoder.encodeToString(escapedPrefix)
            #expect(try decoder.decode(String.self, from: encEscaped) == escapedPrefix)
        }

        let longEscaped = String(repeating: "abc\"\\def\n", count: 60)
        let encLong = try encoder.encodeToString(longEscaped)
        #expect(try decoder.decode(String.self, from: encLong) == longEscaped)

        // Short strings 0...32 bytes with specials at every offset exercise SWAR 8B/4B/scalar tails.
        for len in 0...32 {
            for pos in 0..<max(1, len) {
                var bytes = [UInt8](repeating: UInt8(ascii: "a"), count: len)
                if len > 0 {
                    bytes[pos] = (pos % 3 == 0) ? 0x22 : ((pos % 3 == 1) ? 0x5C : 0x0A)
                }
                let s = String(decoding: bytes, as: UTF8.self)
                let encoded = try encoder.encodeToBytes(s)
                #expect(try decoder.decode(String.self, from: encoded) == s)
            }
        }

        // Pre-reserved capacity in encode(_:into:) keeps caller buffer without reallocating.
        var preReserved: [UInt8] = []
        preReserved.reserveCapacity(100_000)
        let initialCap = preReserved.capacity
        let largeItems = (0..<200).map { "item-\($0)-0123456789abcdef" }
        try encoder.encode(largeItems, into: &preReserved)
        #expect(preReserved.capacity == initialCap)
        #expect(try decoder.decode([String].self, from: preReserved) == largeItems)

        // Transitioning warm buffer from small (<1024B) back to large (>1024B) preserves capacity.
        try encoder.encode("tiny", into: &preReserved)
        #expect(preReserved.capacity == initialCap)
        try encoder.encode(largeItems, into: &preReserved)
        #expect(preReserved.capacity == initialCap)
    }
}
