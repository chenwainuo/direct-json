import DirectJSONMacros
import SwiftSyntaxMacroExpansion
import SwiftSyntaxMacros
import SwiftSyntaxMacrosGenericTestSupport
import Testing

private func expectMacroExpansion(
    _ originalSource: String,
    expandedSource: String,
    diagnostics: [DiagnosticSpec] = [],
    macroSpecs: [String: MacroSpec],
    sourceLocation: Testing.SourceLocation = #_sourceLocation
) {
    assertMacroExpansion(
        originalSource,
        expandedSource: expandedSource,
        diagnostics: diagnostics,
        macroSpecs: macroSpecs,
        failureHandler: { spec in
            Issue.record(Comment(rawValue: spec.message), sourceLocation: sourceLocation)
        },
        fileID: "",
        filePath: "",
        line: UInt(sourceLocation.line),
        column: UInt(sourceLocation.column)
    )
}

@Suite
struct MacroExpansionTests {
    private let macros: [String: MacroSpec] = [
        "DirectJSON": MacroSpec(type: DirectJSONMacro.self),
        "DirectJSONDecodable": MacroSpec(type: DirectJSONDecodableMacro.self),
        "DirectJSONEncodable": MacroSpec(type: DirectJSONEncodableMacro.self),
        "DirectJSONView": MacroSpec(type: DirectJSONViewMacro.self),
        "JSONKey": MacroSpec(type: JSONKeyMacro.self),
        "JSONIgnored": MacroSpec(type: JSONIgnoredMacro.self),
        "JSONDate": MacroSpec(type: JSONDateMacro.self),
        "JSONData": MacroSpec(type: JSONDataMacro.self),
        "JSONTransform": MacroSpec(type: JSONTransformMacro.self),
    ]

    @Test
    func sharedPrefixRadixTrieAndEncodeExpansion() {
        expectMacroExpansion(
            """
            @DirectJSON
            struct Event {
                let user_created_at: Int
                let user_updated_at: Int
                let user_deleted_at: Int
            }
            """,
            expandedSource: """
                struct Event {
                    let user_created_at: Int
                    let user_updated_at: Int
                    let user_deleted_at: Int
                }

                extension Event {
                    @inline(__always)
                    init(from parser: inout _DirectJSONParser) throws(DirectJSONError) {
                        try parser.expectObjectStart()
                        guard parser.prepareSpeculativeKey(minLength: 18) && parser.curMatches8(0, 0x22, 0x75, 0x73, 0x65, 0x72, 0x5F, 0x63, 0x72) && parser.curMatches8(8, 0x65, 0x61, 0x74, 0x65, 0x64, 0x5F, 0x61, 0x74) && parser.curMatches2(16, 0x22, 0x3A) else {
                            self = try Self(_directJSONResume: &parser, _state: 0)
                            return
                        }
                        parser.advanceCur(by: 18)
                        let _user_created_at = try (Int).init(from: &parser)
                        guard parser.consumeCommaIfPresent() else {
                            self = try Self(_directJSONResume: &parser, _state: 1, _user_created_at: _user_created_at)
                            return
                        }
                        guard parser.prepareSpeculativeKey(minLength: 18) && parser.curMatches8(0, 0x22, 0x75, 0x73, 0x65, 0x72, 0x5F, 0x75, 0x70) && parser.curMatches8(8, 0x64, 0x61, 0x74, 0x65, 0x64, 0x5F, 0x61, 0x74) && parser.curMatches2(16, 0x22, 0x3A) else {
                            self = try Self(_directJSONResume: &parser, _state: 2, _user_created_at: _user_created_at)
                            return
                        }
                        parser.advanceCur(by: 18)
                        let _user_updated_at = try (Int).init(from: &parser)
                        guard parser.consumeCommaIfPresent() else {
                            self = try Self(_directJSONResume: &parser, _state: 1, _user_created_at: _user_created_at, _user_updated_at: _user_updated_at)
                            return
                        }
                        guard parser.prepareSpeculativeKey(minLength: 18) && parser.curMatches8(0, 0x22, 0x75, 0x73, 0x65, 0x72, 0x5F, 0x64, 0x65) && parser.curMatches8(8, 0x6C, 0x65, 0x74, 0x65, 0x64, 0x5F, 0x61, 0x74) && parser.curMatches2(16, 0x22, 0x3A) else {
                            self = try Self(_directJSONResume: &parser, _state: 2, _user_created_at: _user_created_at, _user_updated_at: _user_updated_at)
                            return
                        }
                        parser.advanceCur(by: 18)
                        let _user_deleted_at = try (Int).init(from: &parser)
                        if parser.consumeObjectEndIfPresent() {
                            self.user_created_at = _user_created_at
                            self.user_updated_at = _user_updated_at
                            self.user_deleted_at = _user_deleted_at
                            return
                        }
                        if parser.consumeCommaIfPresent() {
                            self = try Self(_directJSONResume: &parser, _state: 2, _user_created_at: _user_created_at, _user_updated_at: _user_updated_at, _user_deleted_at: _user_deleted_at)
                            return
                        }
                        self = try Self(_directJSONResume: &parser, _state: 1, _user_created_at: _user_created_at, _user_updated_at: _user_updated_at, _user_deleted_at: _user_deleted_at)
                    }

                    @inline(never)
                    private init(_directJSONResume parser: inout _DirectJSONParser, _state: UInt8, _user_created_at: (Int)? = nil, _user_updated_at: (Int)? = nil, _user_deleted_at: (Int)? = nil) throws(DirectJSONError) {
                        var _user_created_at = _user_created_at
                        var _user_updated_at = _user_updated_at
                        var _user_deleted_at = _user_deleted_at
                        var _enterLoop = true
                        if _state == 0 {
                            _enterLoop = !parser.consumeObjectEndIfPresent()
                        } else if _state == 1 {
                            _enterLoop = try parser.expectCommaOrObjectEnd()
                        }
                        if _enterLoop {
                            while true {
                                let _key = try parser.readKeySliceAndColon()
                                switch _key.count {
                                case 15:
                                    switch _key.byte(at: 5) {
                                    case 0x63: // 'c'
                                        if _key.matches8(0, 0x75, 0x73, 0x65, 0x72, 0x5F, 0x63, 0x72, 0x65) && _key.matches8(7, 0x65, 0x61, 0x74, 0x65, 0x64, 0x5F, 0x61, 0x74) {
                                            _user_created_at = try (Int).init(from: &parser)
                                        } else {
                                            try parser.skipValue()
                                        }
                                    case 0x64: // 'd'
                                        if _key.matches8(0, 0x75, 0x73, 0x65, 0x72, 0x5F, 0x64, 0x65, 0x6C) && _key.matches8(7, 0x6C, 0x65, 0x74, 0x65, 0x64, 0x5F, 0x61, 0x74) {
                                            _user_deleted_at = try (Int).init(from: &parser)
                                        } else {
                                            try parser.skipValue()
                                        }
                                    case 0x75: // 'u'
                                        if _key.matches8(0, 0x75, 0x73, 0x65, 0x72, 0x5F, 0x75, 0x70, 0x64) && _key.matches8(7, 0x64, 0x61, 0x74, 0x65, 0x64, 0x5F, 0x61, 0x74) {
                                            _user_updated_at = try (Int).init(from: &parser)
                                        } else {
                                            try parser.skipValue()
                                        }
                                    default:
                                        try parser.skipValue()
                                    }
                                default:
                                    try parser.skipValue()
                                }
                                if parser.consumeObjectEndIfPresent() {
                                    break
                                }
                                try parser.expectComma()
                            }
                        }
                        guard let _user_created_at else {
                            try _DirectJSONRuntime.failMissingField("user_created_at")
                        }
                        self.user_created_at = _user_created_at
                        guard let _user_updated_at else {
                            try _DirectJSONRuntime.failMissingField("user_updated_at")
                        }
                        self.user_updated_at = _user_updated_at
                        guard let _user_deleted_at else {
                            try _DirectJSONRuntime.failMissingField("user_deleted_at")
                        }
                        self.user_deleted_at = _user_deleted_at
                    }

                    @inline(__always)
                    static var _directJSONStaticSize: Int {
                        var _size = 58
                        _size &+= (Int)._directJSONStaticSize
                        _size &+= (Int)._directJSONStaticSize
                        _size &+= (Int)._directJSONStaticSize
                        return _size
                    }

                    @inline(__always)
                    var _directJSONEstimatedSize: Int {
                        var _size = 58
                        _size &+= self.user_created_at._directJSONEstimatedSize
                        _size &+= self.user_updated_at._directJSONEstimatedSize
                        _size &+= self.user_deleted_at._directJSONEstimatedSize
                        return _size
                    }

                    @inline(__always)
                    func encode(to writer: inout JSONWriter) throws(DirectJSONError) {
                        writer.ensureCapacity(Self._directJSONStaticSize)
                        writer.writeStaticBytes("{\\"user_created_at\\":")
                        try _DirectJSONRuntime.encodeValue(self.user_created_at, to: &writer)
                        writer.writeStaticBytes(",\\"user_updated_at\\":")
                        try _DirectJSONRuntime.encodeValue(self.user_updated_at, to: &writer)
                        writer.writeStaticBytes(",\\"user_deleted_at\\":")
                        try _DirectJSONRuntime.encodeValue(self.user_deleted_at, to: &writer)
                        writer.writeByte(0x7D)
                    }

                    @inline(__always)
                    private static func _directJSONCheckEscapable() {
                        _DirectJSONRuntime.assertEscapable((Int).self)
                        _DirectJSONRuntime.assertEscapable((Int).self)
                        _DirectJSONRuntime.assertEscapable((Int).self)
                    }
                }
                """,
            macroSpecs: macros
        )
    }

    @Test
    func invalidUsageDiagnostics() {
        expectMacroExpansion(
            """
            @DirectJSON
            class NotAStructOrEnum {
                var x: Int = 1
            }
            """,
            expandedSource: """
                class NotAStructOrEnum {
                    var x: Int = 1
                }
                """,
            diagnostics: [
                DiagnosticSpec(message: "@DirectJSON can only be applied to a struct or enum", line: 1, column: 1)
            ],
            macroSpecs: macros
        )

        expectMacroExpansion(
            """
            @DirectJSON
            struct MissingType {
                var x = 1
            }
            """,
            expandedSource: """
                struct MissingType {
                    var x = 1
                }
                """,
            diagnostics: [
                DiagnosticSpec(
                    message: "Stored property 'x' must have an explicit type annotation for @DirectJSON",
                    line: 3,
                    column: 9
                )
            ],
            macroSpecs: macros
        )
    }

    @Test
    func duplicateKeyAndNewAttributeDiagnostics() {
        expectMacroExpansion(
            """
            @DirectJSON
            struct DupKey {
                @JSONKey("dup")
                let a: Int
                @JSONKey("dup")
                let b: String
            }
            """,
            expandedSource: """
                struct DupKey {
                    let a: Int
                    let b: String
                }
                """,
            diagnostics: [
                DiagnosticSpec(
                    message: "Duplicate JSON key 'dup' on 'b' (already used by 'a')",
                    line: 5,
                    column: 5
                )
            ],
            macroSpecs: macros
        )

        expectMacroExpansion(
            """
            @DirectJSON
            struct BadIgnored {
                @JSONIgnored
                let requiredInt: Int
            }
            """,
            expandedSource: """
                struct BadIgnored {
                    let requiredInt: Int
                }
                """,
            diagnostics: [
                DiagnosticSpec(
                    message: "@JSONIgnored property 'requiredInt' must have a default value or be Optional",
                    line: 3,
                    column: 5
                )
            ],
            macroSpecs: macros
        )

        expectMacroExpansion(
            """
            @DirectJSON
            enum BadTuple {
                case pair(Int, Int)
            }
            """,
            expandedSource: """
                enum BadTuple {
                    case pair(Int, Int)
                }
                """,
            diagnostics: [
                DiagnosticSpec(
                    message: "@DirectJSON enum case 'pair' with multiple associated values must label every parameter",
                    line: 3,
                    column: 15
                )
            ],
            macroSpecs: macros
        )

        expectMacroExpansion(
            """
            @DirectJSONEncodable(keys: .snakeCase)
            struct BadTransformArg {
                @JSONTransform(123)
                let code: Int
            }
            """,
            expandedSource: """
                struct BadTransformArg {
                    let code: Int
                }

                extension BadTransformArg {
                    @inline(__always)
                    static var _directJSONStaticSize: Int {
                        var _size = 9
                        _size &+= (Int)._directJSONStaticSize
                        return _size
                    }

                    @inline(__always)
                    var _directJSONEstimatedSize: Int {
                        var _size = 9
                        _size &+= self.code._directJSONEstimatedSize
                        return _size
                    }

                    @inline(__always)
                    func encode(to writer: inout JSONWriter) throws(DirectJSONError) {
                        writer.ensureCapacity(Self._directJSONStaticSize)
                        writer.writeStaticBytes("{\\"code\\":")
                        try _DirectJSONRuntime.encodeValue(self.code, to: &writer)
                        writer.writeByte(0x7D)
                    }
                }
                """,
            diagnostics: [
                DiagnosticSpec(
                    message: "@JSONTransform requires a transformer metatype argument (e.g. @JSONTransform(MyTransform.self))",
                    line: 3,
                    column: 5
                )
            ],
            macroSpecs: macros
        )
    }

    @Test
    func viewEnumAndEncodableTransformOptionsExpansion() {
        expectMacroExpansion(
            """
            @DirectJSONView(keys: .snakeCase, unknownKeys: .reject)
            public struct ItemView {
                let itemId: Int
                @JSONKey("item_name", aliases: ["name"])
                let itemName: JSONStringSlice
            }
            """,
            expandedSource: """
                public struct ItemView {
                    let itemId: Int
                    let itemName: JSONStringSlice
                }

                extension ItemView {
                    @inline(__always)
                    public init(from parser: inout _DirectJSONParser) throws(DirectJSONError) {
                        try parser.expectObjectStart()
                        guard parser.prepareSpeculativeKey(minLength: 10) && parser.curMatches8(0, 0x22, 0x69, 0x74, 0x65, 0x6D, 0x5F, 0x69, 0x64) && parser.curMatches2(8, 0x22, 0x3A) else {
                            self = try Self(_directJSONResume: &parser, _state: 0)
                            return
                        }
                        parser.advanceCur(by: 10)
                        let _itemId = try (Int).init(from: &parser)
                        guard parser.consumeCommaIfPresent() else {
                            self = try Self(_directJSONResume: &parser, _state: 1, _itemId: _itemId)
                            return
                        }
                        guard parser.prepareSpeculativeKey(minLength: 12) && parser.curMatches8(0, 0x22, 0x69, 0x74, 0x65, 0x6D, 0x5F, 0x6E, 0x61) && parser.curMatches4(8, 0x6D, 0x65, 0x22, 0x3A) else {
                            self = try Self(_directJSONResume: &parser, _state: 2, _itemId: _itemId)
                            return
                        }
                        parser.advanceCur(by: 12)
                        let _itemName = try (JSONStringSlice).init(from: &parser)
                        if parser.consumeObjectEndIfPresent() {
                            self.itemId = _itemId
                            self.itemName = _itemName
                            return
                        }
                        if parser.consumeCommaIfPresent() {
                            self = try Self(_directJSONResume: &parser, _state: 2, _itemId: _itemId, _itemName: _itemName)
                            return
                        }
                        self = try Self(_directJSONResume: &parser, _state: 1, _itemId: _itemId, _itemName: _itemName)
                    }

                    @inline(never)
                    private init(_directJSONResume parser: inout _DirectJSONParser, _state: UInt8, _itemId: (Int)? = nil, _itemName: (JSONStringSlice)? = nil) throws(DirectJSONError) {
                        var _itemId = _itemId
                        var _itemName = _itemName
                        var _enterLoop = true
                        if _state == 0 {
                            _enterLoop = !parser.consumeObjectEndIfPresent()
                        } else if _state == 1 {
                            _enterLoop = try parser.expectCommaOrObjectEnd()
                        }
                        if _enterLoop {
                            while true {
                                parser.skipWhitespace()
                                let _keyOffset = parser.currentOffset
                                let _key = try parser.readKeySliceAndColon()
                                switch _key.count {
                                case 4:
                                    if _key.matches4(0, 0x6E, 0x61, 0x6D, 0x65) {
                                        _itemName = try (JSONStringSlice).init(from: &parser)
                                    } else {
                                        try _DirectJSONRuntime.failUnknownKey(offset: _keyOffset)
                                    }
                                case 7:
                                    if _key.matches4(0, 0x69, 0x74, 0x65, 0x6D) && _key.matches4(3, 0x6D, 0x5F, 0x69, 0x64) {
                                        _itemId = try (Int).init(from: &parser)
                                    } else {
                                        try _DirectJSONRuntime.failUnknownKey(offset: _keyOffset)
                                    }
                                case 9:
                                    if _key.matches8(0, 0x69, 0x74, 0x65, 0x6D, 0x5F, 0x6E, 0x61, 0x6D) && _key.byte(at: 8) == 0x65 {
                                        _itemName = try (JSONStringSlice).init(from: &parser)
                                    } else {
                                        try _DirectJSONRuntime.failUnknownKey(offset: _keyOffset)
                                    }
                                default:
                                    try _DirectJSONRuntime.failUnknownKey(offset: _keyOffset)
                                }
                                if parser.consumeObjectEndIfPresent() {
                                    break
                                }
                                try parser.expectComma()
                            }
                        }
                        guard let _itemId else {
                            try _DirectJSONRuntime.failMissingField("item_id")
                        }
                        self.itemId = _itemId
                        guard let _itemName else {
                            try _DirectJSONRuntime.failMissingField("item_name")
                        }
                        self.itemName = _itemName
                    }
                }
                """,
            macroSpecs: macros
        )

        expectMacroExpansion(
            """
            @DirectJSON(keys: .snakeCase)
            enum Status {
                case activeNow
                case paused
            }
            """,
            expandedSource: """
                enum Status {
                    case activeNow
                    case paused
                }

                extension Status {
                    init(from parser: inout _DirectJSONParser) throws(DirectJSONError) {
                        let _offset = parser.currentOffset
                        var _key = try parser.readRawKeySlice()
                        if _key.hasEscape {
                            _key = try parser.materializeUnescapedKey(_key)
                        }
                        switch _key.count {
                        case 6:
                            if _key.matches4(0, 0x70, 0x61, 0x75, 0x73) && _key.matches4(2, 0x75, 0x73, 0x65, 0x64) {
                                self = .paused
                                return
                            } else {
                                try _DirectJSONRuntime.failInvalidValue(offset: _offset)
                            }
                        case 10:
                            if _key.matches8(0, 0x61, 0x63, 0x74, 0x69, 0x76, 0x65, 0x5F, 0x6E) && _key.matches2(8, 0x6F, 0x77) {
                                self = .activeNow
                                return
                            } else {
                                try _DirectJSONRuntime.failInvalidValue(offset: _offset)
                            }
                        default:
                            try _DirectJSONRuntime.failInvalidValue(offset: _offset)
                        }
                        try _DirectJSONRuntime.failInvalidValue(offset: _offset)
                    }

                    func encode(to writer: inout JSONWriter) throws(DirectJSONError) {
                        switch self {
                        case .activeNow:
                            writer.writeStaticBytes("\\"active_now\\"")
                        case .paused:
                            writer.writeStaticBytes("\\"paused\\"")
                        }
                    }
                }
                """,
            macroSpecs: macros
        )

        expectMacroExpansion(
            """
            @DirectJSONEncodable(keys: .snakeCase)
            struct TaggedItem {
                @JSONTransform(CodeTransform.self)
                let legacyCode: Int
            }
            """,
            expandedSource: """
                struct TaggedItem {
                    let legacyCode: Int
                }

                extension TaggedItem {
                    @inline(__always)
                    static var _directJSONStaticSize: Int {
                        48
                    }

                    @inline(__always)
                    func encode(to writer: inout JSONWriter) throws(DirectJSONError) {
                        writer.ensureCapacity(Self._directJSONStaticSize)
                        writer.writeStaticBytes("{\\"legacy_code\\":")
                        try _DirectJSONRuntime.encodeTransform(CodeTransform.self, self.legacyCode, to: &writer)
                        writer.writeByte(0x7D)
                    }
                }
                """,
            macroSpecs: macros
        )
    }

    @Test
    func additionalMacroOptionsAndDiagnostics() {
        expectMacroExpansion(
            """
            @DirectJSON(keys: .invalidCase)
            struct BadKeyStrategy {
                let x: Int
            }
            """,
            expandedSource: """
                struct BadKeyStrategy {
                    let x: Int
                }
                """,
            diagnostics: [
                DiagnosticSpec(message: "Unknown DirectJSONKeyStrategy '.invalidCase'", line: 1, column: 13)
            ],
            macroSpecs: macros
        )

        expectMacroExpansion(
            """
            @DirectJSON(unknownKeys: .bogus)
            struct BadUnknownKeys {
                let x: Int
            }
            """,
            expandedSource: """
                struct BadUnknownKeys {
                    let x: Int
                }
                """,
            diagnostics: [
                DiagnosticSpec(message: "Unknown DirectJSONUnknownKeysStrategy '.bogus'", line: 1, column: 13)
            ],
            macroSpecs: macros
        )

        expectMacroExpansion(
            """
            @DirectJSON
            enum IgnoredEnumCase {
                @JSONIgnored
                case hidden
                case shown
            }
            """,
            expandedSource: """
                enum IgnoredEnumCase {
                    case hidden
                    case shown
                }
                """,
            diagnostics: [
                DiagnosticSpec(message: "@JSONIgnored cannot be applied to enum cases", line: 3, column: 5)
            ],
            macroSpecs: macros
        )

        expectMacroExpansion(
            """
            @DirectJSON
            enum MultiCaseWithKey {
                @JSONKey("x")
                case a, b
            }
            """,
            expandedSource: """
                enum MultiCaseWithKey {
                    case a, b
                }
                """,
            diagnostics: [
                DiagnosticSpec(
                    message: "@JSONKey cannot be applied to an enum case declaration with multiple elements",
                    line: 3,
                    column: 5
                )
            ],
            macroSpecs: macros
        )

        expectMacroExpansion(
            """
            @DirectJSON
            struct ConflictStrategies {
                @JSONDate(.iso8601)
                @JSONData(.base64)
                let weird: String
            }
            """,
            expandedSource: """
                struct ConflictStrategies {
                    let weird: String
                }
                """,
            diagnostics: [
                DiagnosticSpec(
                    message: "Cannot combine @JSONDate, @JSONData, and @JSONTransform on the same property",
                    line: 3,
                    column: 5
                )
            ],
            macroSpecs: macros
        )

        expectMacroExpansion(
            """
            @DirectJSONEncodable
            struct UntypedEncodable {
                var x = 1
            }
            """,
            expandedSource: """
                struct UntypedEncodable {
                    var x = 1
                }
                """,
            diagnostics: [
                DiagnosticSpec(
                    message: "Stored property 'x' must have an explicit type annotation for @DirectJSON",
                    line: 3,
                    column: 9
                )
            ],
            macroSpecs: macros
        )

        expectMacroExpansion(
            """
            @DirectJSON
            enum EmptyEnum {}
            """,
            expandedSource: """
                enum EmptyEnum {}

                extension EmptyEnum {
                    init(from parser: inout _DirectJSONParser) throws(DirectJSONError) {
                        try _DirectJSONRuntime.failInvalidValue(offset: parser.currentOffset)
                    }

                    func encode(to writer: inout JSONWriter) throws(DirectJSONError) {
                    }
                }
                """,
            macroSpecs: macros
        )
    }

    @Test
    func duplicateAssociatedEnumParameterAndTransformEscapabilityExpansion() {
        expectMacroExpansion(
            """
            @DirectJSON(keys: .snakeCase)
            enum DupParam {
                case pair(userId: Int, user_id: Int)
            }
            """,
            expandedSource: """
                enum DupParam {
                    case pair(userId: Int, user_id: Int)
                }
                """,
            diagnostics: [
                DiagnosticSpec(
                    message: "Duplicate JSON key 'user_id' on parameter 'user_id' of case 'pair' (already used by 'userId')",
                    line: 3,
                    column: 28
                )
            ],
            macroSpecs: macros
        )

        expectMacroExpansion(
            """
            @DirectJSON
            struct TransformHost {
                @JSONTransform(CodeTransform.self)
                let code: Int
            }
            """,
            expandedSource: """
                struct TransformHost {
                    let code: Int
                }

                extension TransformHost {
                    @inline(__always)
                    init(from parser: inout _DirectJSONParser) throws(DirectJSONError) {
                        try parser.expectObjectStart()
                        guard parser.prepareSpeculativeKey(minLength: 7) && parser.curMatches4(0, 0x22, 0x63, 0x6F, 0x64) && parser.curMatches4(3, 0x64, 0x65, 0x22, 0x3A) else {
                            self = try Self(_directJSONResume: &parser, _state: 0)
                            return
                        }
                        parser.advanceCur(by: 7)
                        let _code: Int
                        do {
                            var _tmp: (Int)? = nil;
                            try _DirectJSONRuntime.decodeTransform(CodeTransform.self, from: &parser, into: &_tmp);
                            _code = _tmp!
                        }
                        if parser.consumeObjectEndIfPresent() {
                            self.code = _code
                            return
                        }
                        if parser.consumeCommaIfPresent() {
                            self = try Self(_directJSONResume: &parser, _state: 2, _code: _code)
                            return
                        }
                        self = try Self(_directJSONResume: &parser, _state: 1, _code: _code)
                    }

                    @inline(never)
                    private init(_directJSONResume parser: inout _DirectJSONParser, _state: UInt8, _code: (Int)? = nil) throws(DirectJSONError) {
                        var _code = _code
                        var _enterLoop = true
                        if _state == 0 {
                            _enterLoop = !parser.consumeObjectEndIfPresent()
                        } else if _state == 1 {
                            _enterLoop = try parser.expectCommaOrObjectEnd()
                        }
                        if _enterLoop {
                            while true {
                                let _key = try parser.readKeySliceAndColon()
                                switch _key.count {
                                case 4:
                                    if _key.matches4(0, 0x63, 0x6F, 0x64, 0x65) {
                                        do {
                                            var _tmp: (Int)? = nil;
                                            try _DirectJSONRuntime.decodeTransform(CodeTransform.self, from: &parser, into: &_tmp);
                                            _code = _tmp!
                                        }
                                    } else {
                                        try parser.skipValue()
                                    }
                                default:
                                    try parser.skipValue()
                                }
                                if parser.consumeObjectEndIfPresent() {
                                    break
                                }
                                try parser.expectComma()
                            }
                        }
                        guard let _code else {
                            try _DirectJSONRuntime.failMissingField("code")
                        }
                        self.code = _code
                    }

                    @inline(__always)
                    static var _directJSONStaticSize: Int {
                        41
                    }

                    @inline(__always)
                    func encode(to writer: inout JSONWriter) throws(DirectJSONError) {
                        writer.ensureCapacity(Self._directJSONStaticSize)
                        writer.writeStaticBytes("{\\"code\\":")
                        try _DirectJSONRuntime.encodeTransform(CodeTransform.self, self.code, to: &writer)
                        writer.writeByte(0x7D)
                    }

                    @inline(__always)
                    private static func _directJSONCheckEscapable() {
                        let _esc_code = _DirectJSONRuntime.assertTransformEscapable((Int).self)
                        _esc_code.verify()
                    }
                }
                """,
            macroSpecs: macros
        )
    }
}
