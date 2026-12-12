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
                    nonisolated init(from parser: inout _DirectJSONParser) throws(DirectJSONError) {
                        try parser.expectObjectStart()
                        guard parser.prepareFirstSpeculativeKey(minLength: 18) && parser.curMatches8(0, 0x22, 0x75, 0x73, 0x65, 0x72, 0x5F, 0x63, 0x72) && parser.curMatches8(8, 0x65, 0x61, 0x74, 0x65, 0x64, 0x5F, 0x61, 0x74) && parser.curMatches2(16, 0x22, 0x3A) else {
                            self = try Self(_directJSONUnordered: &parser)
                            return
                        }
                        parser.advanceCur(by: 18)
                        let __dj_t0 = try parser.parseInt()
                        guard parser.consumeCommaIfPresent() else {
                            self = try Self(_directJSONResume: &parser, 1, __dj_t0, nil, nil)
                            return
                        }
                        guard parser.prepareSpeculativeKey(minLength: 18) && parser.curMatches8(0, 0x22, 0x75, 0x73, 0x65, 0x72, 0x5F, 0x75, 0x70) && parser.curMatches8(8, 0x64, 0x61, 0x74, 0x65, 0x64, 0x5F, 0x61, 0x74) && parser.curMatches2(16, 0x22, 0x3A) else {
                            self = try Self(_directJSONResume: &parser, 2, __dj_t0, nil, nil)
                            return
                        }
                        parser.advanceCur(by: 18)
                        let __dj_t1 = try parser.parseInt()
                        guard parser.consumeCommaIfPresent() else {
                            self = try Self(_directJSONResume: &parser, 1, __dj_t0, __dj_t1, nil)
                            return
                        }
                        guard parser.prepareSpeculativeKey(minLength: 18) && parser.curMatches8(0, 0x22, 0x75, 0x73, 0x65, 0x72, 0x5F, 0x64, 0x65) && parser.curMatches8(8, 0x6C, 0x65, 0x74, 0x65, 0x64, 0x5F, 0x61, 0x74) && parser.curMatches2(16, 0x22, 0x3A) else {
                            self = try Self(_directJSONResume: &parser, 2, __dj_t0, __dj_t1, nil)
                            return
                        }
                        parser.advanceCur(by: 18)
                        let __dj_t2 = try parser.parseInt()
                        if parser.consumeObjectEndIfPresent() {
                            self.user_created_at = __dj_t0
                            self.user_updated_at = __dj_t1
                            self.user_deleted_at = __dj_t2
                            return
                        }
                        self = try Self(_directJSONResume: &parser, parser.consumeCommaIfPresent() ? 2 : 1, __dj_t0, __dj_t1, __dj_t2)
                    }

                    @inline(never)
                    private nonisolated init(_directJSONResume parser: inout _DirectJSONParser, _ __dj_state: UInt8, _ __dj_p0: (Int)?, _ __dj_p1: (Int)?, _ __dj_p2: (Int)?) throws(DirectJSONError) {
                        var __dj_v0 = __dj_p0
                        var __dj_v1 = __dj_p1
                        var __dj_v2 = __dj_p2
                        var __dj_enterLoop = true
                        if __dj_state == 1 {
                            __dj_enterLoop = try parser.advanceToNextKeyOrObjectEndCold()
                        } else {
                            try parser.prepareKeyStart()
                        }
                        if __dj_enterLoop {
                            while true {
                                var __dj_field = -1
                                if parser.remainingBytes >= 17 {
                                    switch parser.curByte(at: 6) {
                                    case 0x63: // 'c'
                                        if parser.curMatches8(1, 0x75, 0x73, 0x65, 0x72, 0x5F, 0x63, 0x72, 0x65) && parser.curMatches8(9, 0x61, 0x74, 0x65, 0x64, 0x5F, 0x61, 0x74, 0x22) {
                                            try parser.consumeColonAfterKey(offset: 17)
                                            __dj_field = 0
                                        }
                                    case 0x64: // 'd'
                                        if parser.curMatches8(1, 0x75, 0x73, 0x65, 0x72, 0x5F, 0x64, 0x65, 0x6C) && parser.curMatches8(9, 0x65, 0x74, 0x65, 0x64, 0x5F, 0x61, 0x74, 0x22) {
                                            try parser.consumeColonAfterKey(offset: 17)
                                            __dj_field = 2
                                        }
                                    case 0x75: // 'u'
                                        if parser.curMatches8(1, 0x75, 0x73, 0x65, 0x72, 0x5F, 0x75, 0x70, 0x64) && parser.curMatches8(9, 0x61, 0x74, 0x65, 0x64, 0x5F, 0x61, 0x74, 0x22) {
                                            try parser.consumeColonAfterKey(offset: 17)
                                            __dj_field = 1
                                        }
                                    default:
                                        break
                                    }
                                }
                                if __dj_field < 0 {
                                    let __dj_sr = try parser.skipUnknownFieldsLoop(knownFirstByteMask: 0x20000010000000)
                                    if __dj_sr == 0 {
                                        break
                                    }
                                    if __dj_sr == 1 {
                                        continue
                                    }
                                    let __dj_key = try parser.readFallbackKeyAndColonSlow()
                                    if __dj_key.hasEscape {
                                        switch __dj_key.count {
                                        case 15:
                                            switch __dj_key.byte(at: 5) {
                                            case 0x63: // 'c'
                                                if __dj_key.matches8(0, 0x75, 0x73, 0x65, 0x72, 0x5F, 0x63, 0x72, 0x65) && __dj_key.matches8(7, 0x65, 0x61, 0x74, 0x65, 0x64, 0x5F, 0x61, 0x74) {
                                                    __dj_field = 0
                                                }
                                            case 0x64: // 'd'
                                                if __dj_key.matches8(0, 0x75, 0x73, 0x65, 0x72, 0x5F, 0x64, 0x65, 0x6C) && __dj_key.matches8(7, 0x6C, 0x65, 0x74, 0x65, 0x64, 0x5F, 0x61, 0x74) {
                                                    __dj_field = 2
                                                }
                                            case 0x75: // 'u'
                                                if __dj_key.matches8(0, 0x75, 0x73, 0x65, 0x72, 0x5F, 0x75, 0x70, 0x64) && __dj_key.matches8(7, 0x64, 0x61, 0x74, 0x65, 0x64, 0x5F, 0x61, 0x74) {
                                                    __dj_field = 1
                                                }
                                            default:
                                                break
                                            }
                                        default:
                                            break
                                        }
                                    }
                                }
                                switch __dj_field {
                                case 0:
                                    __dj_v0 = try parser.parseInt()
                                case 1:
                                    __dj_v1 = try parser.parseInt()
                                case 2:
                                    __dj_v2 = try parser.parseInt()
                                default:
                                    try parser.skipValueSlow()
                                }
                                if !(try parser.advanceToNextKeyOrObjectEnd()) {
                                    break
                                }
                            }
                        }
                        guard let __dj_val0 = __dj_v0 else {
                            try _DirectJSONRuntime.failMissingField("user_created_at")
                        }
                        guard let __dj_val1 = __dj_v1 else {
                            try _DirectJSONRuntime.failMissingField("user_updated_at")
                        }
                        guard let __dj_val2 = __dj_v2 else {
                            try _DirectJSONRuntime.failMissingField("user_deleted_at")
                        }
                        self.user_created_at = __dj_val0
                        self.user_updated_at = __dj_val1
                        self.user_deleted_at = __dj_val2
                    }

                    @inline(never)
                    private nonisolated init(_directJSONUnordered parser: inout _DirectJSONParser) throws(DirectJSONError) {
                        var __dj_v0: (Int)? = nil
                        var __dj_v1: (Int)? = nil
                        var __dj_v2: (Int)? = nil
                        if !parser.consumeObjectEndAtCurrent() {
                            try parser.expectQuoteAtCurrent()
                            while true {
                                var __dj_field = -1
                                if parser.remainingBytes >= 17 {
                                    switch parser.curByte(at: 6) {
                                    case 0x63: // 'c'
                                        if parser.curMatches8(1, 0x75, 0x73, 0x65, 0x72, 0x5F, 0x63, 0x72, 0x65) && parser.curMatches8(9, 0x61, 0x74, 0x65, 0x64, 0x5F, 0x61, 0x74, 0x22) {
                                            try parser.consumeColonAfterKey(offset: 17)
                                            __dj_field = 0
                                        }
                                    case 0x64: // 'd'
                                        if parser.curMatches8(1, 0x75, 0x73, 0x65, 0x72, 0x5F, 0x64, 0x65, 0x6C) && parser.curMatches8(9, 0x65, 0x74, 0x65, 0x64, 0x5F, 0x61, 0x74, 0x22) {
                                            try parser.consumeColonAfterKey(offset: 17)
                                            __dj_field = 2
                                        }
                                    case 0x75: // 'u'
                                        if parser.curMatches8(1, 0x75, 0x73, 0x65, 0x72, 0x5F, 0x75, 0x70, 0x64) && parser.curMatches8(9, 0x61, 0x74, 0x65, 0x64, 0x5F, 0x61, 0x74, 0x22) {
                                            try parser.consumeColonAfterKey(offset: 17)
                                            __dj_field = 1
                                        }
                                    default:
                                        break
                                    }
                                }
                                if __dj_field < 0 {
                                    let __dj_sr = try parser.skipUnknownFieldsLoop(knownFirstByteMask: 0x20000010000000)
                                    if __dj_sr == 0 {
                                        break
                                    }
                                    if __dj_sr == 1 {
                                        continue
                                    }
                                    let __dj_key = try parser.readFallbackKeyAndColonSlow()
                                    if __dj_key.hasEscape {
                                        switch __dj_key.count {
                                        case 15:
                                            switch __dj_key.byte(at: 5) {
                                            case 0x63: // 'c'
                                                if __dj_key.matches8(0, 0x75, 0x73, 0x65, 0x72, 0x5F, 0x63, 0x72, 0x65) && __dj_key.matches8(7, 0x65, 0x61, 0x74, 0x65, 0x64, 0x5F, 0x61, 0x74) {
                                                    __dj_field = 0
                                                }
                                            case 0x64: // 'd'
                                                if __dj_key.matches8(0, 0x75, 0x73, 0x65, 0x72, 0x5F, 0x64, 0x65, 0x6C) && __dj_key.matches8(7, 0x6C, 0x65, 0x74, 0x65, 0x64, 0x5F, 0x61, 0x74) {
                                                    __dj_field = 2
                                                }
                                            case 0x75: // 'u'
                                                if __dj_key.matches8(0, 0x75, 0x73, 0x65, 0x72, 0x5F, 0x75, 0x70, 0x64) && __dj_key.matches8(7, 0x64, 0x61, 0x74, 0x65, 0x64, 0x5F, 0x61, 0x74) {
                                                    __dj_field = 1
                                                }
                                            default:
                                                break
                                            }
                                        default:
                                            break
                                        }
                                    }
                                }
                                switch __dj_field {
                                case 0:
                                    __dj_v0 = try parser.parseInt()
                                case 1:
                                    __dj_v1 = try parser.parseInt()
                                case 2:
                                    __dj_v2 = try parser.parseInt()
                                default:
                                    try parser.skipValueSlow()
                                }
                                if !(try parser.advanceToNextKeyOrObjectEnd()) {
                                    break
                                }
                            }
                        }
                        guard let __dj_val0 = __dj_v0 else {
                            try _DirectJSONRuntime.failMissingField("user_created_at")
                        }
                        guard let __dj_val1 = __dj_v1 else {
                            try _DirectJSONRuntime.failMissingField("user_updated_at")
                        }
                        guard let __dj_val2 = __dj_v2 else {
                            try _DirectJSONRuntime.failMissingField("user_deleted_at")
                        }
                        self.user_created_at = __dj_val0
                        self.user_updated_at = __dj_val1
                        self.user_deleted_at = __dj_val2
                    }

                    @inline(__always)
                    nonisolated static var _directJSONStaticSize: Int {
                        var __dj_size = 58
                        __dj_size &+= (Int)._directJSONStaticSize
                        __dj_size &+= (Int)._directJSONStaticSize
                        __dj_size &+= (Int)._directJSONStaticSize
                        return __dj_size
                    }

                    @inline(__always)
                    nonisolated var _directJSONEstimatedSize: Int {
                        var __dj_size = 58
                        __dj_size &+= self.user_created_at._directJSONEstimatedSize
                        __dj_size &+= self.user_updated_at._directJSONEstimatedSize
                        __dj_size &+= self.user_deleted_at._directJSONEstimatedSize
                        return __dj_size
                    }

                    @inline(__always)
                    nonisolated func encode(to writer: inout JSONWriter) throws(DirectJSONError) {
                        writer.ensureCapacity(58)
                        writer.writeStaticBytes("{\\"user_created_at\\":")
                        writer.writeInt(self.user_created_at)
                        writer.writeStaticBytes(",\\"user_updated_at\\":")
                        writer.writeInt(self.user_updated_at)
                        writer.writeStaticBytes(",\\"user_deleted_at\\":")
                        writer.writeInt(self.user_deleted_at)
                        writer.writeByte(0x7D)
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
                    nonisolated static var _directJSONStaticSize: Int {
                        var __dj_size = 9
                        __dj_size &+= (Int)._directJSONStaticSize
                        return __dj_size
                    }

                    @inline(__always)
                    nonisolated var _directJSONEstimatedSize: Int {
                        var __dj_size = 9
                        __dj_size &+= self.code._directJSONEstimatedSize
                        return __dj_size
                    }

                    @inline(__always)
                    nonisolated func encode(to writer: inout JSONWriter) throws(DirectJSONError) {
                        writer.ensureCapacity(9)
                        writer.writeStaticBytes("{\\"code\\":")
                        writer.writeInt(self.code)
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
            public struct ItemView: ~Escapable {
                let itemId: Int
                @JSONKey("item_name", aliases: ["name"])
                let itemName: JSONStringSlice
            }
            """,
            expandedSource: """
                public struct ItemView: ~Escapable {
                    let itemId: Int
                    let itemName: JSONStringSlice

                    @inline(__always)
                    @_lifetime(copy parser)
                    public nonisolated init(from parser: inout _DirectJSONParser) throws(DirectJSONError) {
                        try parser.expectObjectStart()
                        let __dj_p: _DirectJSONPartial
                        let __dj_st: UInt8
                        __dj_fast: do {
                            guard parser.prepareFirstSpeculativeKey(minLength: 10) && parser.curMatches8(0, 0x22, 0x69, 0x74, 0x65, 0x6D, 0x5F, 0x69, 0x64) && parser.curMatches2(8, 0x22, 0x3A) else {
                                __dj_st = 0
                                __dj_p = _DirectJSONPartial(__dj_witness: parser._witness)
                                break __dj_fast
                            }
                            parser.advanceCur(by: 10)
                            let __dj_t0 = try parser.parseInt()
                            guard parser.consumeCommaIfPresent() else {
                                __dj_st = 1
                                var __dj_tmpP = _DirectJSONPartial(__dj_witness: parser._witness)
                                __dj_tmpP.v0 = __dj_t0
                                __dj_p = __dj_tmpP
                                break __dj_fast
                            }
                            guard parser.prepareSpeculativeKey(minLength: 12) && parser.curMatches8(0, 0x22, 0x69, 0x74, 0x65, 0x6D, 0x5F, 0x6E, 0x61) && parser.curMatches4(8, 0x6D, 0x65, 0x22, 0x3A) else {
                                __dj_st = 2
                                var __dj_tmpP = _DirectJSONPartial(__dj_witness: parser._witness)
                                __dj_tmpP.v0 = __dj_t0
                                __dj_p = __dj_tmpP
                                break __dj_fast
                            }
                            parser.advanceCur(by: 12)
                            let __dj_t1 = try parser.parseStringSlice()
                            if parser.consumeObjectEndIfPresent() {
                                self.itemId = __dj_t0
                                self.itemName = __dj_t1
                                return
                            }
                            __dj_st = parser.consumeCommaIfPresent() ? 2 : 1
                            var __dj_tmpP = _DirectJSONPartial(__dj_witness: parser._witness)
                            __dj_tmpP.v0 = __dj_t0
                            __dj_tmpP.v1 = __dj_t1
                            __dj_p = __dj_tmpP
                        }
                        self = try Self(_directJSONResume: &parser, __dj_st, __dj_p)
                    }

                    private struct _DirectJSONPartial: ~Escapable {
                        var v0: (Int)? = nil
                        var v1: (JSONStringSlice)? = nil
                        let _witness: _DirectJSONLifetimeWitness
                        @_lifetime(copy __dj_witness)
                        init(__dj_witness: _DirectJSONLifetimeWitness) {
                            self._witness = __dj_witness
                        }
                    }

                    @inline(never)
                    @_lifetime(copy parser, copy __dj_partial)
                    private nonisolated init(_directJSONResume parser: inout _DirectJSONParser, _ __dj_state: UInt8, _ __dj_partial: consuming _DirectJSONPartial) throws(DirectJSONError) {
                        var __dj_p = __dj_partial
                        var __dj_enterLoop = true
                        if __dj_state == 0 {
                            if parser.consumeObjectEndAtCurrent() {
                                __dj_enterLoop = false
                            } else {
                                try parser.expectQuoteAtCurrent()
                            }
                        } else if __dj_state == 1 {
                            __dj_enterLoop = try parser.advanceToNextKeyOrObjectEndCold()
                        } else {
                            try parser.prepareKeyStart()
                        }
                        if __dj_enterLoop {
                            while true {
                                let __dj_keyOffset = parser.currentOffset
                                var __dj_field = -1
                                if parser.remainingBytes >= 6 {
                                    switch parser.curByte(at: 1) {
                                    case 0x69: // 'i'
                                        if parser.remainingBytes >= 9 {
                                            switch parser.curByte(at: 6) {
                                            case 0x69: // 'i'
                                                if parser.curMatches8(1, 0x69, 0x74, 0x65, 0x6D, 0x5F, 0x69, 0x64, 0x22) {
                                                    try parser.consumeColonAfterKey(offset: 9)
                                                    __dj_field = 0
                                                }
                                            case 0x6E: // 'n'
                                                if parser.remainingBytes >= 11 && parser.curMatches8(1, 0x69, 0x74, 0x65, 0x6D, 0x5F, 0x6E, 0x61, 0x6D) && parser.curMatches2(9, 0x65, 0x22) {
                                                    try parser.consumeColonAfterKey(offset: 11)
                                                    __dj_field = 1
                                                }
                                            default:
                                                break
                                            }
                                        }
                                    case 0x6E: // 'n'
                                        if parser.curMatches4(1, 0x6E, 0x61, 0x6D, 0x65) && parser.curByte(at: 5) == 0x22 {
                                            try parser.consumeColonAfterKey(offset: 6)
                                            __dj_field = 1
                                        }
                                    default:
                                        break
                                    }
                                }
                                if __dj_field < 0 {
                                    let __dj_key = try parser.skipOrReadEscapedKeyAndColon()
                                    if __dj_key.hasEscape {
                                        switch __dj_key.count {
                                        case 4:
                                            if __dj_key.matches4(0, 0x6E, 0x61, 0x6D, 0x65) {
                                                __dj_field = 1
                                            }
                                        case 7:
                                            if __dj_key.matches4(0, 0x69, 0x74, 0x65, 0x6D) && __dj_key.matches4(3, 0x6D, 0x5F, 0x69, 0x64) {
                                                __dj_field = 0
                                            }
                                        case 9:
                                            if __dj_key.matches8(0, 0x69, 0x74, 0x65, 0x6D, 0x5F, 0x6E, 0x61, 0x6D) && __dj_key.byte(at: 8) == 0x65 {
                                                __dj_field = 1
                                            }
                                        default:
                                            break
                                        }
                                    }
                                }
                                switch __dj_field {
                                case 0:
                                    __dj_p.v0 = try parser.parseInt()
                                case 1:
                                    __dj_p.v1 = try parser.parseStringSlice()
                                default:
                                    try _DirectJSONRuntime.failUnknownKey(offset: __dj_keyOffset)
                                }
                                if !(try parser.advanceToNextKeyOrObjectEnd()) {
                                    break
                                }
                            }
                        }
                        guard let __dj_val0 = __dj_p.v0 else {
                            try _DirectJSONRuntime.failMissingField("item_id")
                        }
                        guard let __dj_val1 = __dj_p.v1 else {
                            try _DirectJSONRuntime.failMissingField("item_name")
                        }
                        self.itemId = __dj_val0
                        self.itemName = __dj_val1
                    }
                }

                extension ItemView {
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
                    nonisolated init(from parser: inout _DirectJSONParser) throws(DirectJSONError) {
                        parser.skipWhitespace()
                        let __dj_offset = parser.currentOffset
                        var __dj_key = try parser.readRawKeySlice()
                        if __dj_key.hasEscape {
                            __dj_key = try parser.materializeUnescapedKey(__dj_key)
                        }
                        switch __dj_key.count {
                        case 6:
                            if __dj_key.matches4(0, 0x70, 0x61, 0x75, 0x73) && __dj_key.matches4(2, 0x75, 0x73, 0x65, 0x64) {
                                self = .paused
                                return
                            } else {
                                try _DirectJSONRuntime.failInvalidValue(offset: __dj_offset)
                            }
                        case 10:
                            if __dj_key.matches8(0, 0x61, 0x63, 0x74, 0x69, 0x76, 0x65, 0x5F, 0x6E) && __dj_key.matches2(8, 0x6F, 0x77) {
                                self = .activeNow
                                return
                            } else {
                                try _DirectJSONRuntime.failInvalidValue(offset: __dj_offset)
                            }
                        default:
                            try _DirectJSONRuntime.failInvalidValue(offset: __dj_offset)
                        }
                        try _DirectJSONRuntime.failInvalidValue(offset: __dj_offset)
                    }

                    nonisolated func encode(to writer: inout JSONWriter) throws(DirectJSONError) {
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
                    nonisolated static var _directJSONStaticSize: Int {
                        48
                    }

                    @inline(__always)
                    nonisolated func encode(to writer: inout JSONWriter) throws(DirectJSONError) {
                        writer.ensureCapacity(48)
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
                    nonisolated init(from parser: inout _DirectJSONParser) throws(DirectJSONError) {
                        parser.skipWhitespace()
                        try _DirectJSONRuntime.failInvalidValue(offset: parser.currentOffset)
                    }

                    nonisolated func encode(to writer: inout JSONWriter) throws(DirectJSONError) {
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
                    nonisolated init(from parser: inout _DirectJSONParser) throws(DirectJSONError) {
                        try parser.expectObjectStart()
                        guard parser.prepareFirstSpeculativeKey(minLength: 7) && parser.curMatches4(0, 0x22, 0x63, 0x6F, 0x64) && parser.curMatches4(3, 0x64, 0x65, 0x22, 0x3A) else {
                            self = try Self(_directJSONUnordered: &parser)
                            return
                        }
                        parser.advanceCur(by: 7)
                        let __dj_t0: Int
                        do {
                            var __dj_tmp: (Int)? = nil;
                            try _DirectJSONRuntime.decodeTransform(CodeTransform.self, from: &parser, into: &__dj_tmp);
                            __dj_t0 = __dj_tmp!
                        }
                        if parser.consumeObjectEndIfPresent() {
                            self.code = __dj_t0
                            return
                        }
                        self = try Self(_directJSONResume: &parser, parser.consumeCommaIfPresent() ? 2 : 1, __dj_t0)
                    }

                    @inline(never)
                    private nonisolated init(_directJSONResume parser: inout _DirectJSONParser, _ __dj_state: UInt8, _ __dj_p0: (Int)?) throws(DirectJSONError) {
                        var __dj_v0 = __dj_p0
                        var __dj_enterLoop = true
                        if __dj_state == 1 {
                            __dj_enterLoop = try parser.advanceToNextKeyOrObjectEndCold()
                        } else {
                            try parser.prepareKeyStart()
                        }
                        if __dj_enterLoop {
                            while true {
                                var __dj_field = -1
                                if parser.remainingBytes >= 6 {
                                    if parser.curMatches4(1, 0x63, 0x6F, 0x64, 0x65) && parser.curByte(at: 5) == 0x22 {
                                        try parser.consumeColonAfterKey(offset: 6)
                                        __dj_field = 0
                                    }
                                }
                                if __dj_field < 0 {
                                    let __dj_sr = try parser.skipUnknownFieldsLoop(knownFirstByteMask: 0x810000000)
                                    if __dj_sr == 0 {
                                        break
                                    }
                                    if __dj_sr == 1 {
                                        continue
                                    }
                                    let __dj_key = try parser.readFallbackKeyAndColonSlow()
                                    if __dj_key.hasEscape {
                                        switch __dj_key.count {
                                        case 4:
                                            if __dj_key.matches4(0, 0x63, 0x6F, 0x64, 0x65) {
                                                __dj_field = 0
                                            }
                                        default:
                                            break
                                        }
                                    }
                                }
                                switch __dj_field {
                                case 0:
                                    do {
                                        var __dj_tmp: (Int)? = nil;
                                        try _DirectJSONRuntime.decodeTransform(CodeTransform.self, from: &parser, into: &__dj_tmp);
                                        __dj_v0 = __dj_tmp!
                                    }
                                default:
                                    try parser.skipValueSlow()
                                }
                                if !(try parser.advanceToNextKeyOrObjectEnd()) {
                                    break
                                }
                            }
                        }
                        guard let __dj_val0 = __dj_v0 else {
                            try _DirectJSONRuntime.failMissingField("code")
                        }
                        self.code = __dj_val0
                    }

                    @inline(never)
                    private nonisolated init(_directJSONUnordered parser: inout _DirectJSONParser) throws(DirectJSONError) {
                        var __dj_v0: (Int)? = nil
                        if !parser.consumeObjectEndAtCurrent() {
                            try parser.expectQuoteAtCurrent()
                            while true {
                                var __dj_field = -1
                                if parser.remainingBytes >= 6 {
                                    if parser.curMatches4(1, 0x63, 0x6F, 0x64, 0x65) && parser.curByte(at: 5) == 0x22 {
                                        try parser.consumeColonAfterKey(offset: 6)
                                        __dj_field = 0
                                    }
                                }
                                if __dj_field < 0 {
                                    let __dj_sr = try parser.skipUnknownFieldsLoop(knownFirstByteMask: 0x810000000)
                                    if __dj_sr == 0 {
                                        break
                                    }
                                    if __dj_sr == 1 {
                                        continue
                                    }
                                    let __dj_key = try parser.readFallbackKeyAndColonSlow()
                                    if __dj_key.hasEscape {
                                        switch __dj_key.count {
                                        case 4:
                                            if __dj_key.matches4(0, 0x63, 0x6F, 0x64, 0x65) {
                                                __dj_field = 0
                                            }
                                        default:
                                            break
                                        }
                                    }
                                }
                                switch __dj_field {
                                case 0:
                                    do {
                                        var __dj_tmp: (Int)? = nil;
                                        try _DirectJSONRuntime.decodeTransform(CodeTransform.self, from: &parser, into: &__dj_tmp);
                                        __dj_v0 = __dj_tmp!
                                    }
                                default:
                                    try parser.skipValueSlow()
                                }
                                if !(try parser.advanceToNextKeyOrObjectEnd()) {
                                    break
                                }
                            }
                        }
                        guard let __dj_val0 = __dj_v0 else {
                            try _DirectJSONRuntime.failMissingField("code")
                        }
                        self.code = __dj_val0
                    }

                    @inline(__always)
                    nonisolated static var _directJSONStaticSize: Int {
                        41
                    }

                    @inline(__always)
                    nonisolated func encode(to writer: inout JSONWriter) throws(DirectJSONError) {
                        writer.ensureCapacity(41)
                        writer.writeStaticBytes("{\\"code\\":")
                        try _DirectJSONRuntime.encodeTransform(CodeTransform.self, self.code, to: &writer)
                        writer.writeByte(0x7D)
                    }
                }
                """,
            macroSpecs: macros
        )
    }
}
