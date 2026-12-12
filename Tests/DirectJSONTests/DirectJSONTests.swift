import DirectJSON
import Foundation
import Testing

@DirectJSON
public struct PublicModel: Equatable, Decodable {
    public let id: Int
    public var title: String
}

@DirectJSON
struct EmptyModel: Equatable, Decodable {}

@DirectJSON
struct PrimitivesModel: Equatable, Decodable {
    let flag: Bool
    let i: Int
    let i8: Int8
    let i16: Int16
    let i32: Int32
    let i64: Int64
    let u: UInt
    let u8: UInt8
    let u16: UInt16
    let u32: UInt32
    let u64: UInt64
    let d: Double
    let f: Float
    let s: String
}

@DirectJSON
struct DefaultsAndIgnoredModel: Equatable {
    static let kind = "static"
    let version: Int = 2
    let required: String
    var count: Int = 42
    var note: String? = "initial"
    var tag: String?

    var summary: String {
        "\(required):\(count)"
    }
}

@DirectJSON
struct SharedPrefixModel: Equatable, Decodable {
    let user_created_at: Int
    let user_updated_at: Int
    let user_deleted_at: Int
    let user_profile_id: Int
    let user_profile_nm: String
}

@DirectJSON
struct CustomKeyModel: Equatable, Decodable {
    @JSONKey("user_id")
    let userId: Int

    @JSONKey("用户名")
    let userName: String

    @JSONKey("user.first name")
    let firstName: String

    @JSONKey("")
    let emptyKeyValue: Int
}

@DirectJSON
struct NestedAddress: Equatable, Decodable {
    let city: String
    let zip: Int?
}

@DirectJSON
struct ComplexUser: Equatable, Decodable {
    let id: Int64
    let name: String
    let score: Double
    let active: Bool
    let address: NestedAddress
    let tags: [String]
    let metadata: [String: Int]
    var role: String = "member"
    @JSONKey("bio_text")
    var bio: String? = "none"
}

@DirectJSON
struct MsgModel: Equatable {
    let text: String
}

@DirectJSON
struct FloatsModel: Equatable {
    let zero: Double
    let negZero: Double
    let sci: Double
    let large: Double
    let longPrec: Double
}

@DirectJSONView
struct SliceItem: ~Escapable, BitwiseCopyable {
    let id: Int
    let name: JSONStringSlice
    let note: JSONStringSlice?
}

@Suite
struct DirectJSONTests {
    private let decoder = DirectJSONDecoder()

    @Test
    func allPrimitives() throws {
        let json = """
        {
            "flag": true,
            "i": -123456,
            "i8": -128,
            "i16": 32767,
            "i32": -2147483648,
            "i64": -9223372036854775808,
            "u": 123456,
            "u8": 255,
            "u16": 65535,
            "u32": 4294967295,
            "u64": 18446744073709551615,
            "d": 3.141592653589793,
            "f": 1.5,
            "s": "hello world"
        }
        """
        let decoded = try decoder.decode(PrimitivesModel.self, from: json)
        #expect(decoded.flag == true)
        #expect(decoded.i == -123456)
        #expect(decoded.i8 == Int8.min)
        #expect(decoded.i16 == Int16.max)
        #expect(decoded.i32 == Int32.min)
        #expect(decoded.i64 == Int64.min)
        #expect(decoded.u == 123456)
        #expect(decoded.u8 == UInt8.max)
        #expect(decoded.u16 == UInt16.max)
        #expect(decoded.u32 == UInt32.max)
        #expect(decoded.u64 == UInt64.max)
        #expect(decoded.d == 3.141592653589793)
        #expect(decoded.f == 1.5)
        #expect(decoded.s == "hello world")
    }

    @Test
    func defaultsNullAndIgnoredMembers() throws {
        let omitted = try decoder.decode(
            DefaultsAndIgnoredModel.self,
            from: #"{"required":"ok","version":999}"#
        )
        #expect(omitted.version == 2)
        #expect(omitted.required == "ok")
        #expect(omitted.count == 42)
        #expect(omitted.note == "initial")
        #expect(omitted.tag == nil)
        #expect(omitted.summary == "ok:42")

        let overriddenWithNull = try decoder.decode(
            DefaultsAndIgnoredModel.self,
            from: #"{"required":"ok","count":7,"note":null,"tag":"vip"}"#
        )
        #expect(overriddenWithNull.count == 7)
        #expect(overriddenWithNull.note == nil)
        #expect(overriddenWithNull.tag == "vip")
    }

    @Test
    func sharedPrefixTrieAndUnknownKeys() throws {
        let json = """
        {
            "user_unknown_at": 111,
            "xxxx_created_at": {"nested": [1, 2, true, false, null, "str\\n"]},
            "user_profile_nm": "alice",
            "user_deleted_at": 300,
            "user_created_at": 100,
            "user_profile_id": 42,
            "user_updated_at": 200
        }
        """
        let decoded = try decoder.decode(SharedPrefixModel.self, from: json)
        #expect(
            decoded == SharedPrefixModel(
                user_created_at: 100,
                user_updated_at: 200,
                user_deleted_at: 300,
                user_profile_id: 42,
                user_profile_nm: "alice"
            )
        )
    }

    @Test
    func customKeysAndEscapedKeys() throws {
        let json = """
        {
            "user_id": 9,
            "\\u7528\\u6237\\u540d": "张三",
            "user.first name": "San",
            "": 77
        }
        """
        let decoded = try decoder.decode(CustomKeyModel.self, from: json)
        #expect(
            decoded == CustomKeyModel(userId: 9, userName: "张三", firstName: "San", emptyKeyValue: 77)
        )
    }

    @Test
    func escapedStringsAndUnicode() throws {
        let json = #"{"text":"line1\nline2\t\"quote\"\\slash\/b\b\f\r\u0041\uD83D\uDE00中文"}"#
        let decoded = try decoder.decode(MsgModel.self, from: json)
        #expect(decoded.text == "line1\nline2\t\"quote\"\\slash/b\u{08}\u{0C}\rA😀中文")
    }

    @Test
    func duplicateKeysLastWinsAndUnknownTypes() throws {
        let json = """
        {
            "unknown_num": -12.34e+5,
            "unknown_arr": [{"a": [1, 2]}, null, true, false],
            "id": 1,
            "title": "first",
            "title": "second"
        }
        """
        let decoded = try decoder.decode(PublicModel.self, from: Data(json.utf8))
        #expect(decoded == PublicModel(id: 1, title: "second"))
    }

    @Test
    func emptyStruct() throws {
        #expect(try decoder.decode(EmptyModel.self, from: "{}") == EmptyModel())
        #expect(
            try decoder.decode(EmptyModel.self, from: #"{"extra":[1,2,{"k":"v"}]}"#) == EmptyModel()
        )
    }

    @Test
    func floatingPointEdgeCases() throws {
        let json = """
        {
            "zero": 0,
            "negZero": -0.0,
            "sci": 1.5e-10,
            "large": 1e100,
            "longPrec": 3.1415926535897932384626433
        }
        """
        let decoded = try decoder.decode(FloatsModel.self, from: json)
        #expect(decoded.zero == 0.0)
        #expect(decoded.negZero.sign == .minus && decoded.negZero == 0.0)
        #expect(decoded.sci == 1.5e-10)
        #expect(decoded.large == 1e100)
        #expect(decoded.longPrec == 3.1415926535897932384626433)
    }

    @Test
    func parityWithFoundationJSONDecoder() throws {
        let json = """
        {
            "id": 9876543210,
            "name": "DirectJSON 🚀",
            "score": 99.95,
            "active": true,
            "address": {"city": "Shenzhen", "zip": 518000},
            "tags": ["swift", "macro", "utf8"],
            "metadata": {"a": 1, "b": 2},
            "role": "admin",
            "bio_text": null,
            "ignored_nested": {"x": [1, 2, 3]}
        }
        """
        let data = Data(json.utf8)
        let fast = try decoder.decode(ComplexUser.self, from: data)
        let foundation = try JSONDecoder().decode(ComplexUser.self, from: data)
        #expect(fast == foundation)
    }

    @Test
    func errorCases() {
        #expect(throws: DirectJSONError.missingRequiredField("title")) {
            _ = try decoder.decode(PublicModel.self, from: #"{"id":1}"#)
        }

        let leadingZeroErr = #expect(throws: DirectJSONError.self) {
            _ = try decoder.decode(PublicModel.self, from: #"{"id":01,"title":"a"}"#)
        }
        if case .invalidNumber = leadingZeroErr {} else {
            Issue.record("Expected invalidNumber, got \(String(describing: leadingZeroErr))")
        }

        let trailingDotErr = #expect(throws: DirectJSONError.self) {
            _ = try decoder.decode(PublicModel.self, from: #"{"id":1.,"title":"a"}"#)
        }
        if case .invalidNumber = trailingDotErr {} else {
            Issue.record("Expected invalidNumber, got \(String(describing: trailingDotErr))")
        }

        let overflowErr = #expect(throws: DirectJSONError.self) {
            _ = try decoder.decode(PrimitivesModel.self, from: #"{"i8":200}"#)
        }
        if case .numberOverflow = overflowErr {} else {
            Issue.record("Expected numberOverflow, got \(String(describing: overflowErr))")
        }

        let trailingErr = #expect(throws: DirectJSONError.self) {
            _ = try decoder.decode(PublicModel.self, from: #"{"id":1,"title":"a"} extra"#)
        }
        if case .trailingGarbage = trailingErr {} else {
            Issue.record("Expected trailingGarbage, got \(String(describing: trailingErr))")
        }

        #expect(throws: DirectJSONError.unexpectedEOF) {
            _ = try decoder.decode(PublicModel.self, from: #"{"id":1,"title":"a""#)
        }

        let escErr = #expect(throws: DirectJSONError.self) {
            _ = try decoder.decode(PublicModel.self, from: #"{"id":1,"title":"\uD800"}"#)
        }
        if case .invalidEscape = escErr {} else {
            Issue.record("Expected invalidEscape, got \(String(describing: escErr))")
        }

        let strErr = #expect(throws: DirectJSONError.self) {
            _ = try decoder.decode(PublicModel.self, from: "{\"id\":1,\"title\":\"a\nb\"}")
        }
        if case .invalidString = strErr {} else {
            Issue.record("Expected invalidString, got \(String(describing: strErr))")
        }

        let shallowDecoder = DirectJSONDecoder(maxDepth: 3)
        #expect(throws: DirectJSONError.maxDepthExceeded(limit: 3)) {
            _ = try shallowDecoder.decode([[[[Int]]]].self, from: "[[[[1]]]]")
        }
    }

    @Test
    func rawSpanAndSpeculativeFallbacks() throws {
        let bytes = Array(#"{"id":42,"title":"raw-span"}"#.utf8)
        let fromSpan = try decoder.decode(PublicModel.self, from: bytes.span.bytes)
        #expect(fromSpan == PublicModel(id: 42, title: "raw-span"))

        // Partial speculative hit: first field matches, second has space before colon, extra field follows.
        let spaced = #"{"id":7,"title" :"spaced","extra":{"a":[1,2,3]}}"#
        #expect(try decoder.decode(PublicModel.self, from: spaced) == PublicModel(id: 7, title: "spaced"))

        // Speculative fallback to out-of-order after first field matches.
        let partialReordered = #"{"user_created_at":1,"user_updated_at":2,"user_profile_nm":"ok","user_profile_id":9,"user_deleted_at":3}"#
        #expect(
            try decoder.decode(SharedPrefixModel.self, from: partialReordered)
                == SharedPrefixModel(user_created_at: 1, user_updated_at: 2, user_deleted_at: 3, user_profile_id: 9, user_profile_nm: "ok")
        )

        // Missing comma and trailing comma syntax errors in speculative fast path.
        #expect(throws: DirectJSONError.self) {
            _ = try decoder.decode(PublicModel.self, from: #"{"id":1 "title":"a"}"#)
        }
        #expect(throws: DirectJSONError.self) {
            _ = try decoder.decode(PublicModel.self, from: #"{"id":1,"title":"a",}"#)
        }
    }

    @Test
    func simd16StringsAndSWARIntegers() throws {
        // Long ASCII string (> 32 bytes) followed by non-ASCII outside the closing quote
        let longASCII = String(repeating: "a", count: 45)
        let boundaryJSON = "{\"text\":\"\(longASCII)\",\"ignored\":\"世界世界世界世界\"}"
        let decodedASCII = try decoder.decode(MsgModel.self, from: boundaryJSON)
        #expect(decodedASCII.text == longASCII)

        // Long UTF-8 + escaped string (> 32 bytes)
        let longUTF8 = "prefix_0123456789_0123456789_中文测试🚀_end"
        let utf8JSON = "{\"text\":\"\(longUTF8)\\n!\"}"
        let decodedUTF8 = try decoder.decode(MsgModel.self, from: utf8JSON)
        #expect(decodedUTF8.text == longUTF8 + "\n!")

        // Invalid UTF-8 inside string must throw invalidUTF8
        let invalidUTF8Bytes: [UInt8] = Array("{\"text\":\"".utf8) + [0xFF, 0xFE] + Array("\"}".utf8)
        let utf8Err = #expect(throws: DirectJSONError.self) {
            _ = try decoder.decode(MsgModel.self, from: invalidUTF8Bytes.span.bytes)
        }
        if case .invalidUTF8 = utf8Err {} else {
            Issue.record("Expected invalidUTF8, got \(String(describing: utf8Err))")
        }

        // SWAR 8-digit integer batching edge cases
        let intJSON = "[12345678, 123456789012345678, -9223372036854775808, 9223372036854775807]"
        let ints = try decoder.decode([Int64].self, from: intJSON)
        #expect(ints == [12_345_678, 123_456_789_012_345_678, Int64.min, Int64.max])

        let leadingErr = #expect(throws: DirectJSONError.self) {
            _ = try decoder.decode([Int64].self, from: "[01234567]")
        }
        if case .invalidNumber = leadingErr {} else {
            Issue.record("Expected invalidNumber, got \(String(describing: leadingErr))")
        }
    }

    @Test
    func compactErrorLayout() {
        #expect(MemoryLayout<DirectJSONError>.stride <= 16)
        #expect(DirectJSONFieldName("title").description == "title")
    }

    @Test
    func zeroCopyStringSliceAndWithDecoded() throws {
        let json = """
        [
            {"id": 1, "name": "alpha_0123456789_omega", "note": null},
            {"id": 2, "name": "中文🚀_escaped\\nline\\"ok\\"\\uD83D\\uDE00", "note": "fast"}
        ]
        """
        let bytes = Array(json.utf8)
        let summary: (Int, String, String, Bool, Bool, String?) = try decoder.withDecoded(
            JSONViewArray<SliceItem>.self,
            from: bytes.span.bytes
        ) { items in
            let itemCount = items.count
            let item0 = items[0]
            let item1 = items[1]
            let n0Esc = item0.name.hasEscape
            let n0Eq = item0.name.equals("alpha_0123456789_omega")
            let n1Esc = item1.name.hasEscape
            let note1Eq = item1.note?.equals("fast") == true
            #expect(itemCount == 2)
            #expect(!n0Esc)
            #expect(n0Eq)
            #expect(n1Esc)
            #expect(note1Eq)
            return try (
                item0.id + item1.id,
                item0.name.toString(),
                item1.name.toString(),
                n0Esc,
                n1Esc,
                item1.note?.toString()
            )
        }
        #expect(summary.0 == 3)
        #expect(summary.1 == "alpha_0123456789_omega")
        #expect(summary.2 == "中文🚀_escaped\nline\"ok\"😀")
        #expect(!summary.3)
        #expect(summary.4)
        #expect(summary.5 == "fast")
    }

    @Test
    func nonRecursiveSkipValue() throws {
        let deepUnknown = """
        {
            "skipped_empty_obj": {},
            "skipped_empty_arr": [],
            "skipped_deep": {"a": [{"b": [[1, true, false, null, "str\\n\\u0041", {"c": {"d": [10, 20]}}]]}]},
            "id": 99,
            "title": "survived"
        }
        """
        #expect(try decoder.decode(PublicModel.self, from: deepUnknown) == PublicModel(id: 99, title: "survived"))

        // Trailing comma inside skipped nested array must still throw
        #expect(throws: DirectJSONError.self) {
            _ = try decoder.decode(PublicModel.self, from: #"{"bad":[1,2,],"id":1,"title":"a"}"#)
        }

        // Max depth inside skipped container must still throw (5 levels > maxDepth 4)
        let shallow = DirectJSONDecoder(maxDepth: 4)
        #expect(throws: DirectJSONError.maxDepthExceeded(limit: 4)) {
            _ = try shallow.decode(PublicModel.self, from: #"{"deep":{"a":{"b":{"c":{"d":1}}}},"id":1,"title":"a"}"#)
        }
    }

    @Test
    func streamingForEachElementAndArrayOverflowSafety() throws {
        // Empty array
        let emptyBytes = Array("[]".utf8)
        var emptyCount = 0
        try decoder.forEachElement(of: SliceItem.self, from: emptyBytes.span.bytes) { _ in
            emptyCount += 1
        }
        #expect(emptyCount == 0)

        // Streaming zero-copy SliceItem iteration
        let json = """
        [
            {"id": 10, "name": "item_0123456789_first", "note": "n1"},
            {"id": 20, "name": "item_0123456789_second", "note": null},
            {"id": 30, "name": "item_escaped\\n_0123456789", "note": "n3"}
        ]
        """
        let bytes = Array(json.utf8)
        var sum = 0
        var names: [String] = []
        try decoder.forEachElement(of: SliceItem.self, from: bytes.span.bytes) { item in
            sum += item.id
            names.append(try item.name.toString())
        }
        #expect(sum == 60)
        #expect(names == [
            "item_0123456789_first",
            "item_0123456789_second",
            "item_escaped\n_0123456789",
        ])

        // Error mid-array must clean up partial OutputSpan cleanly
        let badArray = #"[{"id":1,"title":"a"},{"id":2,"title":"b"},{"id":3,"title":123}]"#
        #expect(throws: DirectJSONError.self) {
            _ = try decoder.decode([PublicModel].self, from: badArray)
        }

        // Nested array exceeding hint=8
        let nested20 = "[" + Array(repeating: #"{"id":1,"title":"x"}"#, count: 20).joined(separator: ",") + "]"
        let dictDecoded = try decoder.decode([String: [PublicModel]].self, from: "{\"items\":\(nested20)}")
        #expect(dictDecoded["items"]?.count == 20)

        // Exercise slow paths (0, negative, >15 digits, exponents, near-EOF short strings)
        let slowNums = try decoder.decode([Double].self, from: "[0, -0.0, 0.5, 1.5e-10, 1234567890123456.25]")
        #expect(slowNums[0] == 0.0)
        #expect(slowNums[1].sign == .minus)
        #expect(slowNums[2] == 0.5)
        #expect(slowNums[3] == 1.5e-10)
        #expect(slowNums[4] == 1234567890123456.25)

        let slowStrs = try decoder.decode([String].self, from: #"["a","hello\nworld","中文"]"#)
        #expect(slowStrs == ["a", "hello\nworld", "中文"])
    }
}
