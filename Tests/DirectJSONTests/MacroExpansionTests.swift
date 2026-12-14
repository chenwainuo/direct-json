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
                        var __dj_ptr = parser._djCur
                        let __dj_end = parser._djEnd
                        if !_DirectJSONParser._djSkipObjStart(&__dj_ptr, end: __dj_end, minLen: 18) {
                            try parser._djEnterObjectAndSkipWS()
                            self = try Self(_directJSONUnordered: &parser)
                            return
                        }
                        if !(_djMatches8(__dj_ptr, 1, 0x75, 0x73, 0x65, 0x72, 0x5F, 0x63, 0x72, 0x65) && _djMatches8(__dj_ptr, 9, 0x61, 0x74, 0x65, 0x64, 0x5F, 0x61, 0x74, 0x22) && __dj_ptr[17] == 0x3A) {
                            try parser._djCommitLeafMiss(__dj_ptr)
                            self = try Self(_directJSONUnordered: &parser)
                            return
                        }
                        try parser._djCheckLeafDepth()
                        __dj_ptr = __dj_ptr.advanced(by: 18)
                        _DirectJSONParser._djSkipOptSpace(&__dj_ptr, end: __dj_end)
                        let __dj_t0 = try parser._djParseInt(&__dj_ptr, end: __dj_end)
                        if !_DirectJSONParser._djSkipCommaQuote(&__dj_ptr, end: __dj_end, minLen: 18) {
                            try parser._djCommitLeafMiss(__dj_ptr)
                            let __dj_ck1: UInt8 = parser.consumeCommaIfPresent() ? 2 : 1
                            self = try Self(_directJSONResume: &parser, __dj_ck1, __dj_t0, nil, nil)
                            return
                        }
                        if !(_djMatches8(__dj_ptr, 1, 0x75, 0x73, 0x65, 0x72, 0x5F, 0x75, 0x70, 0x64) && _djMatches8(__dj_ptr, 9, 0x61, 0x74, 0x65, 0x64, 0x5F, 0x61, 0x74, 0x22) && __dj_ptr[17] == 0x3A) {
                            try parser._djCommitLeafMiss(__dj_ptr)
                            self = try Self(_directJSONResume: &parser, 2, __dj_t0, nil, nil)
                            return
                        }
                        __dj_ptr = __dj_ptr.advanced(by: 18)
                        _DirectJSONParser._djSkipOptSpace(&__dj_ptr, end: __dj_end)
                        let __dj_t1 = try parser._djParseInt(&__dj_ptr, end: __dj_end)
                        if !_DirectJSONParser._djSkipCommaQuote(&__dj_ptr, end: __dj_end, minLen: 18) {
                            try parser._djCommitLeafMiss(__dj_ptr)
                            let __dj_ck2: UInt8 = parser.consumeCommaIfPresent() ? 2 : 1
                            self = try Self(_directJSONResume: &parser, __dj_ck2, __dj_t0, __dj_t1, nil)
                            return
                        }
                        if !(_djMatches8(__dj_ptr, 1, 0x75, 0x73, 0x65, 0x72, 0x5F, 0x64, 0x65, 0x6C) && _djMatches8(__dj_ptr, 9, 0x65, 0x74, 0x65, 0x64, 0x5F, 0x61, 0x74, 0x22) && __dj_ptr[17] == 0x3A) {
                            try parser._djCommitLeafMiss(__dj_ptr)
                            self = try Self(_directJSONResume: &parser, 2, __dj_t0, __dj_t1, nil)
                            return
                        }
                        __dj_ptr = __dj_ptr.advanced(by: 18)
                        _DirectJSONParser._djSkipOptSpace(&__dj_ptr, end: __dj_end)
                        let __dj_t2 = try parser._djParseInt(&__dj_ptr, end: __dj_end)
                        if _DirectJSONParser._djTryCloseObject(&__dj_ptr, end: __dj_end) {
                            parser._djCur = __dj_ptr
                            self.user_created_at = __dj_t0
                            self.user_updated_at = __dj_t1
                            self.user_deleted_at = __dj_t2
                            return
                        }
                        try parser._djCommitLeafMiss(__dj_ptr)
                        let __dj_endSt = try parser.finishObjectOrSkipUnknowns(knownFirstByteMask: 0x20000010000000)
                        if __dj_endSt == 0 {
                            self.user_created_at = __dj_t0
                            self.user_updated_at = __dj_t1
                            self.user_deleted_at = __dj_t2
                            return
                        }
                        self = try Self(_directJSONResume: &parser, __dj_endSt, __dj_t0, __dj_t1, __dj_t2)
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
                            var __dj_ptr = parser._djCur
                            let __dj_end = parser._djEnd
                            __dj_loop: while true {
                                if __dj_ptr.distance(to: __dj_end) >= 17 {
                                    switch __dj_ptr[6] {
                                    case 0x63: // 'c'
                                        if _djMatches8(__dj_ptr, 1, 0x75, 0x73, 0x65, 0x72, 0x5F, 0x63, 0x72, 0x65) && _djMatches8(__dj_ptr, 9, 0x61, 0x74, 0x65, 0x64, 0x5F, 0x61, 0x74, 0x22) {
                                            try parser._djConsumeColon(&__dj_ptr, end: __dj_end, offset: 17)
                                            __dj_v0 = try parser._djParseInt(&__dj_ptr, end: __dj_end)
                                            if !(try parser._djAdvanceNextKeyOrEnd(&__dj_ptr, end: __dj_end)) {
                                                break __dj_loop
                                            }
                                            continue __dj_loop
                                        }
                                    case 0x64: // 'd'
                                        if _djMatches8(__dj_ptr, 1, 0x75, 0x73, 0x65, 0x72, 0x5F, 0x64, 0x65, 0x6C) && _djMatches8(__dj_ptr, 9, 0x65, 0x74, 0x65, 0x64, 0x5F, 0x61, 0x74, 0x22) {
                                            try parser._djConsumeColon(&__dj_ptr, end: __dj_end, offset: 17)
                                            __dj_v2 = try parser._djParseInt(&__dj_ptr, end: __dj_end)
                                            if !(try parser._djAdvanceNextKeyOrEnd(&__dj_ptr, end: __dj_end)) {
                                                break __dj_loop
                                            }
                                            continue __dj_loop
                                        }
                                    case 0x75: // 'u'
                                        if _djMatches8(__dj_ptr, 1, 0x75, 0x73, 0x65, 0x72, 0x5F, 0x75, 0x70, 0x64) && _djMatches8(__dj_ptr, 9, 0x61, 0x74, 0x65, 0x64, 0x5F, 0x61, 0x74, 0x22) {
                                            try parser._djConsumeColon(&__dj_ptr, end: __dj_end, offset: 17)
                                            __dj_v1 = try parser._djParseInt(&__dj_ptr, end: __dj_end)
                                            if !(try parser._djAdvanceNextKeyOrEnd(&__dj_ptr, end: __dj_end)) {
                                                break __dj_loop
                                            }
                                            continue __dj_loop
                                        }
                                    default:
                                        break
                                    }
                                }
                                parser._djCur = __dj_ptr
                                let __dj_sr = try parser.skipUnknownFieldsLoop(knownFirstByteMask: 0x20000010000000)
                                __dj_ptr = parser._djCur
                                if __dj_sr == 0 {
                                    break __dj_loop
                                }
                                if __dj_sr == 1 {
                                    continue __dj_loop
                                }
                                let __dj_key = try parser.readFallbackKeyAndColonSlow()
                                if __dj_key.hasEscape {
                                    __dj_esc: do {
                                        switch __dj_key.count {
                                        case 15:
                                            switch __dj_key.byte(at: 5) {
                                            case 0x63: // 'c'
                                                if __dj_key.matches8(0, 0x75, 0x73, 0x65, 0x72, 0x5F, 0x63, 0x72, 0x65) && __dj_key.matches8(7, 0x65, 0x61, 0x74, 0x65, 0x64, 0x5F, 0x61, 0x74) {
                                                    __dj_v0 = try parser.parseInt()
                                                    break __dj_esc
                                                }
                                            case 0x64: // 'd'
                                                if __dj_key.matches8(0, 0x75, 0x73, 0x65, 0x72, 0x5F, 0x64, 0x65, 0x6C) && __dj_key.matches8(7, 0x6C, 0x65, 0x74, 0x65, 0x64, 0x5F, 0x61, 0x74) {
                                                    __dj_v2 = try parser.parseInt()
                                                    break __dj_esc
                                                }
                                            case 0x75: // 'u'
                                                if __dj_key.matches8(0, 0x75, 0x73, 0x65, 0x72, 0x5F, 0x75, 0x70, 0x64) && __dj_key.matches8(7, 0x64, 0x61, 0x74, 0x65, 0x64, 0x5F, 0x61, 0x74) {
                                                    __dj_v1 = try parser.parseInt()
                                                    break __dj_esc
                                                }
                                            default:
                                                break
                                            }
                                        default:
                                            break
                                        }
                                        try parser.skipValueSlow()
                                    }
                                } else {
                                    try parser.skipValueSlow()
                                }
                                let __dj_more = try parser.advanceToNextKeyOrObjectEnd()
                                __dj_ptr = parser._djCur
                                if !__dj_more {
                                    break __dj_loop
                                }
                            }
                            parser._djCur = __dj_ptr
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
                            var __dj_ptr = parser._djCur
                            let __dj_end = parser._djEnd
                            __dj_loop: while true {
                                if __dj_ptr.distance(to: __dj_end) >= 17 {
                                    switch __dj_ptr[6] {
                                    case 0x63: // 'c'
                                        if _djMatches8(__dj_ptr, 1, 0x75, 0x73, 0x65, 0x72, 0x5F, 0x63, 0x72, 0x65) && _djMatches8(__dj_ptr, 9, 0x61, 0x74, 0x65, 0x64, 0x5F, 0x61, 0x74, 0x22) {
                                            try parser._djConsumeColon(&__dj_ptr, end: __dj_end, offset: 17)
                                            __dj_v0 = try parser._djParseInt(&__dj_ptr, end: __dj_end)
                                            if !(try parser._djAdvanceNextKeyOrEnd(&__dj_ptr, end: __dj_end)) {
                                                break __dj_loop
                                            }
                                            continue __dj_loop
                                        }
                                    case 0x64: // 'd'
                                        if _djMatches8(__dj_ptr, 1, 0x75, 0x73, 0x65, 0x72, 0x5F, 0x64, 0x65, 0x6C) && _djMatches8(__dj_ptr, 9, 0x65, 0x74, 0x65, 0x64, 0x5F, 0x61, 0x74, 0x22) {
                                            try parser._djConsumeColon(&__dj_ptr, end: __dj_end, offset: 17)
                                            __dj_v2 = try parser._djParseInt(&__dj_ptr, end: __dj_end)
                                            if !(try parser._djAdvanceNextKeyOrEnd(&__dj_ptr, end: __dj_end)) {
                                                break __dj_loop
                                            }
                                            continue __dj_loop
                                        }
                                    case 0x75: // 'u'
                                        if _djMatches8(__dj_ptr, 1, 0x75, 0x73, 0x65, 0x72, 0x5F, 0x75, 0x70, 0x64) && _djMatches8(__dj_ptr, 9, 0x61, 0x74, 0x65, 0x64, 0x5F, 0x61, 0x74, 0x22) {
                                            try parser._djConsumeColon(&__dj_ptr, end: __dj_end, offset: 17)
                                            __dj_v1 = try parser._djParseInt(&__dj_ptr, end: __dj_end)
                                            if !(try parser._djAdvanceNextKeyOrEnd(&__dj_ptr, end: __dj_end)) {
                                                break __dj_loop
                                            }
                                            continue __dj_loop
                                        }
                                    default:
                                        break
                                    }
                                }
                                parser._djCur = __dj_ptr
                                let __dj_sr = try parser.skipUnknownFieldsLoop(knownFirstByteMask: 0x20000010000000)
                                __dj_ptr = parser._djCur
                                if __dj_sr == 0 {
                                    break __dj_loop
                                }
                                if __dj_sr == 1 {
                                    continue __dj_loop
                                }
                                let __dj_key = try parser.readFallbackKeyAndColonSlow()
                                if __dj_key.hasEscape {
                                    __dj_esc: do {
                                        switch __dj_key.count {
                                        case 15:
                                            switch __dj_key.byte(at: 5) {
                                            case 0x63: // 'c'
                                                if __dj_key.matches8(0, 0x75, 0x73, 0x65, 0x72, 0x5F, 0x63, 0x72, 0x65) && __dj_key.matches8(7, 0x65, 0x61, 0x74, 0x65, 0x64, 0x5F, 0x61, 0x74) {
                                                    __dj_v0 = try parser.parseInt()
                                                    break __dj_esc
                                                }
                                            case 0x64: // 'd'
                                                if __dj_key.matches8(0, 0x75, 0x73, 0x65, 0x72, 0x5F, 0x64, 0x65, 0x6C) && __dj_key.matches8(7, 0x6C, 0x65, 0x74, 0x65, 0x64, 0x5F, 0x61, 0x74) {
                                                    __dj_v2 = try parser.parseInt()
                                                    break __dj_esc
                                                }
                                            case 0x75: // 'u'
                                                if __dj_key.matches8(0, 0x75, 0x73, 0x65, 0x72, 0x5F, 0x75, 0x70, 0x64) && __dj_key.matches8(7, 0x64, 0x61, 0x74, 0x65, 0x64, 0x5F, 0x61, 0x74) {
                                                    __dj_v1 = try parser.parseInt()
                                                    break __dj_esc
                                                }
                                            default:
                                                break
                                            }
                                        default:
                                            break
                                        }
                                        try parser.skipValueSlow()
                                    }
                                } else {
                                    try parser.skipValueSlow()
                                }
                                let __dj_more = try parser.advanceToNextKeyOrObjectEnd()
                                __dj_ptr = parser._djCur
                                if !__dj_more {
                                    break __dj_loop
                                }
                            }
                            parser._djCur = __dj_ptr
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
                        let __dj_cap = 121
                        var __dj_dst = writer._djBeginUnchecked(__dj_cap)
                        JSONWriter._djStore8(__dj_dst, 0, 0x635F72657375227B)
                        JSONWriter._djStore8(__dj_dst, 8, 0x615F646574616572)
                        JSONWriter._djStore8(__dj_dst, 11, 0x3A2274615F646574)
                        __dj_dst = __dj_dst.advanced(by: 19)
                        __dj_dst = _djWriteInt64Unchecked(Int64(self.user_created_at), to: __dj_dst)
                        JSONWriter._djStore8(__dj_dst, 0, 0x755F72657375222C)
                        JSONWriter._djStore8(__dj_dst, 8, 0x615F646574616470)
                        JSONWriter._djStore8(__dj_dst, 11, 0x3A2274615F646574)
                        __dj_dst = __dj_dst.advanced(by: 19)
                        __dj_dst = _djWriteInt64Unchecked(Int64(self.user_updated_at), to: __dj_dst)
                        JSONWriter._djStore8(__dj_dst, 0, 0x645F72657375222C)
                        JSONWriter._djStore8(__dj_dst, 8, 0x615F646574656C65)
                        JSONWriter._djStore8(__dj_dst, 11, 0x3A2274615F646574)
                        __dj_dst = __dj_dst.advanced(by: 19)
                        __dj_dst = _djWriteInt64Unchecked(Int64(self.user_deleted_at), to: __dj_dst)
                        __dj_dst[0] = 0x7D
                        writer._djCommitUnchecked(__dj_dst.advanced(by: 1))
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
                        let __dj_cap = 30
                        var __dj_dst = writer._djBeginUnchecked(__dj_cap)
                        JSONWriter._djStore8(__dj_dst, 0, 0x3A2265646F63227B)
                        __dj_dst = __dj_dst.advanced(by: 8)
                        __dj_dst = _djWriteInt64Unchecked(Int64(self.code), to: __dj_dst)
                        __dj_dst[0] = 0x7D
                        writer._djCommitUnchecked(__dj_dst.advanced(by: 1))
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
                        var __dj_p: _DirectJSONPartial
                        let __dj_st: UInt8
                        __dj_fast: do {
                            var __dj_ptr = parser._djCur
                            let __dj_end = parser._djEnd
                            if !_DirectJSONParser._djSkipObjStart(&__dj_ptr, end: __dj_end, minLen: 10) {
                                try parser._djEnterObjectAndSkipWS()
                                self = try Self(_directJSONUnordered: &parser)
                                return
                            }
                            if !(_djMatches8(__dj_ptr, 1, 0x69, 0x74, 0x65, 0x6D, 0x5F, 0x69, 0x64, 0x22) && __dj_ptr[9] == 0x3A) {
                                try parser._djCommitLeafMiss(__dj_ptr)
                                self = try Self(_directJSONUnordered: &parser)
                                return
                            }
                            try parser._djCheckLeafDepth()
                            __dj_ptr = __dj_ptr.advanced(by: 10)
                            _DirectJSONParser._djSkipOptSpace(&__dj_ptr, end: __dj_end)
                            let __dj_t0 = try parser._djParseInt(&__dj_ptr, end: __dj_end)
                            if !_DirectJSONParser._djSkipCommaQuote(&__dj_ptr, end: __dj_end, minLen: 12) {
                                try parser._djCommitLeafMiss(__dj_ptr)
                                let __dj_ck1: UInt8 = parser.consumeCommaIfPresent() ? 2 : 1
                                __dj_st = __dj_ck1
                                __dj_p = _DirectJSONPartial(__dj_witness: parser._witness)
                                __dj_p.v0 = __dj_t0
                                break __dj_fast
                            }
                            if !(_djMatches8(__dj_ptr, 1, 0x69, 0x74, 0x65, 0x6D, 0x5F, 0x6E, 0x61, 0x6D) && _djMatches8(__dj_ptr, 4, 0x6D, 0x5F, 0x6E, 0x61, 0x6D, 0x65, 0x22, 0x3A)) {
                                try parser._djCommitLeafMiss(__dj_ptr)
                                __dj_st = 2
                                __dj_p = _DirectJSONPartial(__dj_witness: parser._witness)
                                __dj_p.v0 = __dj_t0
                                break __dj_fast
                            }
                            __dj_ptr = __dj_ptr.advanced(by: 12)
                            _DirectJSONParser._djSkipOptSpace(&__dj_ptr, end: __dj_end)
                            let __dj_t1 = try parser._djParseStringSlice(&__dj_ptr, end: __dj_end)
                            if _DirectJSONParser._djTryCloseObject(&__dj_ptr, end: __dj_end) {
                                parser._djCur = __dj_ptr
                                self.itemId = __dj_t0
                                self.itemName = __dj_t1
                                return
                            }
                            try parser._djCommitLeafMiss(__dj_ptr)
                            if parser.consumeObjectEndIfPresent() {
                                self.itemId = __dj_t0
                                self.itemName = __dj_t1
                                return
                            }
                            __dj_st = parser.consumeCommaIfPresent() ? 2 : 1
                            __dj_p = _DirectJSONPartial(__dj_witness: parser._witness)
                            __dj_p.v0 = __dj_t0
                            __dj_p.v1 = __dj_t1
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
                        if __dj_state == 1 {
                            __dj_enterLoop = try parser.advanceToNextKeyOrObjectEndCold()
                        } else {
                            try parser.prepareKeyStart()
                        }
                        if __dj_enterLoop {
                            var __dj_ptr = parser._djCur
                            let __dj_end = parser._djEnd
                            __dj_loop: while true {
                                if __dj_ptr.distance(to: __dj_end) >= 6 {
                                    switch __dj_ptr[1] {
                                    case 0x69: // 'i'
                                        if __dj_ptr.distance(to: __dj_end) >= 9 {
                                            switch __dj_ptr[6] {
                                            case 0x69: // 'i'
                                                if _djMatches8(__dj_ptr, 1, 0x69, 0x74, 0x65, 0x6D, 0x5F, 0x69, 0x64, 0x22) {
                                                    try parser._djConsumeColon(&__dj_ptr, end: __dj_end, offset: 9)
                                                    __dj_p.v0 = try parser._djParseInt(&__dj_ptr, end: __dj_end)
                                                    if !(try parser._djAdvanceNextKeyOrEnd(&__dj_ptr, end: __dj_end)) {
                                                        break __dj_loop
                                                    }
                                                    continue __dj_loop
                                                }
                                            case 0x6E: // 'n'
                                                if __dj_ptr.distance(to: __dj_end) >= 11 && _djMatches8(__dj_ptr, 1, 0x69, 0x74, 0x65, 0x6D, 0x5F, 0x6E, 0x61, 0x6D) && _djMatches2(__dj_ptr, 9, 0x65, 0x22) {
                                                    try parser._djConsumeColon(&__dj_ptr, end: __dj_end, offset: 11)
                                                    __dj_p.v1 = try parser._djParseStringSlice(&__dj_ptr, end: __dj_end)
                                                    if !(try parser._djAdvanceNextKeyOrEnd(&__dj_ptr, end: __dj_end)) {
                                                        break __dj_loop
                                                    }
                                                    continue __dj_loop
                                                }
                                            default:
                                                break
                                            }
                                        }
                                    case 0x6E: // 'n'
                                        if _djMatches4(__dj_ptr, 1, 0x6E, 0x61, 0x6D, 0x65) && __dj_ptr[5] == 0x22 {
                                            try parser._djConsumeColon(&__dj_ptr, end: __dj_end, offset: 6)
                                            __dj_p.v1 = try parser._djParseStringSlice(&__dj_ptr, end: __dj_end)
                                            if !(try parser._djAdvanceNextKeyOrEnd(&__dj_ptr, end: __dj_end)) {
                                                break __dj_loop
                                            }
                                            continue __dj_loop
                                        }
                                    default:
                                        break
                                    }
                                }
                                parser._djCur = __dj_ptr
                                let __dj_keyOffset = parser.currentOffset
                                let __dj_key = try parser.skipOrReadEscapedKeyAndColon()
                                if __dj_key.hasEscape {
                                    __dj_esc: do {
                                        switch __dj_key.count {
                                        case 4:
                                            if __dj_key.matches4(0, 0x6E, 0x61, 0x6D, 0x65) {
                                                __dj_p.v1 = try parser.parseStringSlice()
                                                break __dj_esc
                                            }
                                        case 7:
                                            if __dj_key.matches4(0, 0x69, 0x74, 0x65, 0x6D) && __dj_key.matches4(3, 0x6D, 0x5F, 0x69, 0x64) {
                                                __dj_p.v0 = try parser.parseInt()
                                                break __dj_esc
                                            }
                                        case 9:
                                            if __dj_key.matches8(0, 0x69, 0x74, 0x65, 0x6D, 0x5F, 0x6E, 0x61, 0x6D) && __dj_key.byte(at: 8) == 0x65 {
                                                __dj_p.v1 = try parser.parseStringSlice()
                                                break __dj_esc
                                            }
                                        default:
                                            break
                                        }
                                        try _DirectJSONRuntime.failUnknownKey(offset: __dj_keyOffset)
                                    }
                                } else {
                                    try _DirectJSONRuntime.failUnknownKey(offset: __dj_keyOffset)
                                }
                                let __dj_more = try parser.advanceToNextKeyOrObjectEnd()
                                __dj_ptr = parser._djCur
                                if !__dj_more {
                                    break __dj_loop
                                }
                            }
                            parser._djCur = __dj_ptr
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

                    @inline(never)
                    @_lifetime(copy parser)
                    private nonisolated init(_directJSONUnordered parser: inout _DirectJSONParser) throws(DirectJSONError) {
                        var __dj_v0: (Int)? = nil
                        var __dj_v1: (JSONStringSlice)? = nil
                        if !parser.consumeObjectEndAtCurrent() {
                            try parser.expectQuoteAtCurrent()
                            var __dj_ptr = parser._djCur
                            let __dj_end = parser._djEnd
                            __dj_loop: while true {
                                if __dj_ptr.distance(to: __dj_end) >= 6 {
                                    switch __dj_ptr[1] {
                                    case 0x69: // 'i'
                                        if __dj_ptr.distance(to: __dj_end) >= 9 {
                                            switch __dj_ptr[6] {
                                            case 0x69: // 'i'
                                                if _djMatches8(__dj_ptr, 1, 0x69, 0x74, 0x65, 0x6D, 0x5F, 0x69, 0x64, 0x22) {
                                                    try parser._djConsumeColon(&__dj_ptr, end: __dj_end, offset: 9)
                                                    __dj_v0 = try parser._djParseInt(&__dj_ptr, end: __dj_end)
                                                    if !(try parser._djAdvanceNextKeyOrEnd(&__dj_ptr, end: __dj_end)) {
                                                        break __dj_loop
                                                    }
                                                    continue __dj_loop
                                                }
                                            case 0x6E: // 'n'
                                                if __dj_ptr.distance(to: __dj_end) >= 11 && _djMatches8(__dj_ptr, 1, 0x69, 0x74, 0x65, 0x6D, 0x5F, 0x6E, 0x61, 0x6D) && _djMatches2(__dj_ptr, 9, 0x65, 0x22) {
                                                    try parser._djConsumeColon(&__dj_ptr, end: __dj_end, offset: 11)
                                                    __dj_v1 = try parser._djParseStringSlice(&__dj_ptr, end: __dj_end)
                                                    if !(try parser._djAdvanceNextKeyOrEnd(&__dj_ptr, end: __dj_end)) {
                                                        break __dj_loop
                                                    }
                                                    continue __dj_loop
                                                }
                                            default:
                                                break
                                            }
                                        }
                                    case 0x6E: // 'n'
                                        if _djMatches4(__dj_ptr, 1, 0x6E, 0x61, 0x6D, 0x65) && __dj_ptr[5] == 0x22 {
                                            try parser._djConsumeColon(&__dj_ptr, end: __dj_end, offset: 6)
                                            __dj_v1 = try parser._djParseStringSlice(&__dj_ptr, end: __dj_end)
                                            if !(try parser._djAdvanceNextKeyOrEnd(&__dj_ptr, end: __dj_end)) {
                                                break __dj_loop
                                            }
                                            continue __dj_loop
                                        }
                                    default:
                                        break
                                    }
                                }
                                parser._djCur = __dj_ptr
                                let __dj_keyOffset = parser.currentOffset
                                let __dj_key = try parser.skipOrReadEscapedKeyAndColon()
                                if __dj_key.hasEscape {
                                    __dj_esc: do {
                                        switch __dj_key.count {
                                        case 4:
                                            if __dj_key.matches4(0, 0x6E, 0x61, 0x6D, 0x65) {
                                                __dj_v1 = try parser.parseStringSlice()
                                                break __dj_esc
                                            }
                                        case 7:
                                            if __dj_key.matches4(0, 0x69, 0x74, 0x65, 0x6D) && __dj_key.matches4(3, 0x6D, 0x5F, 0x69, 0x64) {
                                                __dj_v0 = try parser.parseInt()
                                                break __dj_esc
                                            }
                                        case 9:
                                            if __dj_key.matches8(0, 0x69, 0x74, 0x65, 0x6D, 0x5F, 0x6E, 0x61, 0x6D) && __dj_key.byte(at: 8) == 0x65 {
                                                __dj_v1 = try parser.parseStringSlice()
                                                break __dj_esc
                                            }
                                        default:
                                            break
                                        }
                                        try _DirectJSONRuntime.failUnknownKey(offset: __dj_keyOffset)
                                    }
                                } else {
                                    try _DirectJSONRuntime.failUnknownKey(offset: __dj_keyOffset)
                                }
                                let __dj_more = try parser.advanceToNextKeyOrObjectEnd()
                                __dj_ptr = parser._djCur
                                if !__dj_more {
                                    break __dj_loop
                                }
                            }
                            parser._djCur = __dj_ptr
                        }
                        guard let __dj_val0 = __dj_v0 else {
                            try _DirectJSONRuntime.failMissingField("item_id")
                        }
                        guard let __dj_val1 = __dj_v1 else {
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
                        var __dj_ptr = parser._djCur
                        let __dj_end = parser._djEnd
                        if !_DirectJSONParser._djSkipObjStart(&__dj_ptr, end: __dj_end, minLen: 7) {
                            try parser._djEnterObjectAndSkipWS()
                            self = try Self(_directJSONUnordered: &parser)
                            return
                        }
                        if !(_djMatches4(__dj_ptr, 1, 0x63, 0x6F, 0x64, 0x65) && _djMatches4(__dj_ptr, 3, 0x64, 0x65, 0x22, 0x3A)) {
                            try parser._djCommitLeafMiss(__dj_ptr)
                            self = try Self(_directJSONUnordered: &parser)
                            return
                        }
                        try parser._djEnterObject()
                        __dj_ptr = __dj_ptr.advanced(by: 7)
                        _DirectJSONParser._djSkipOptSpace(&__dj_ptr, end: __dj_end)
                        parser._djCur = __dj_ptr
                        let __dj_t0: Int
                        do {
                            var __dj_tmp: (Int)? = nil;
                            try _DirectJSONRuntime.decodeTransform(CodeTransform.self, from: &parser, into: &__dj_tmp);
                            __dj_t0 = __dj_tmp!
                        }
                        __dj_ptr = parser._djCur
                        if _DirectJSONParser._djTryCloseObject(&__dj_ptr, end: __dj_end) {
                            parser._djExitObject(__dj_ptr)
                            self.code = __dj_t0
                            return
                        }
                        parser._djCur = __dj_ptr
                        let __dj_endSt = try parser.finishObjectOrSkipUnknowns(knownFirstByteMask: 0x810000000)
                        if __dj_endSt == 0 {
                            self.code = __dj_t0
                            return
                        }
                        self = try Self(_directJSONResume: &parser, __dj_endSt, __dj_t0)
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
                            var __dj_ptr = parser._djCur
                            let __dj_end = parser._djEnd
                            __dj_loop: while true {
                                if __dj_ptr.distance(to: __dj_end) >= 6 {
                                    if _djMatches4(__dj_ptr, 1, 0x63, 0x6F, 0x64, 0x65) && __dj_ptr[5] == 0x22 {
                                        try parser._djConsumeColon(&__dj_ptr, end: __dj_end, offset: 6)
                                        parser._djCur = __dj_ptr
                                        do {
                                            var __dj_tmp: (Int)? = nil;
                                            try _DirectJSONRuntime.decodeTransform(CodeTransform.self, from: &parser, into: &__dj_tmp);
                                            __dj_v0 = __dj_tmp!
                                        }
                                        __dj_ptr = parser._djCur
                                        if !(try parser._djAdvanceNextKeyOrEnd(&__dj_ptr, end: __dj_end)) {
                                            break __dj_loop
                                        }
                                        continue __dj_loop
                                    }
                                }
                                parser._djCur = __dj_ptr
                                let __dj_sr = try parser.skipUnknownFieldsLoop(knownFirstByteMask: 0x810000000)
                                __dj_ptr = parser._djCur
                                if __dj_sr == 0 {
                                    break __dj_loop
                                }
                                if __dj_sr == 1 {
                                    continue __dj_loop
                                }
                                let __dj_key = try parser.readFallbackKeyAndColonSlow()
                                if __dj_key.hasEscape {
                                    __dj_esc: do {
                                        switch __dj_key.count {
                                        case 4:
                                            if __dj_key.matches4(0, 0x63, 0x6F, 0x64, 0x65) {
                                                do {
                                                    var __dj_tmp: (Int)? = nil;
                                                    try _DirectJSONRuntime.decodeTransform(CodeTransform.self, from: &parser, into: &__dj_tmp);
                                                    __dj_v0 = __dj_tmp!
                                                }
                                                break __dj_esc
                                            }
                                        default:
                                            break
                                        }
                                        try parser.skipValueSlow()
                                    }
                                } else {
                                    try parser.skipValueSlow()
                                }
                                let __dj_more = try parser.advanceToNextKeyOrObjectEnd()
                                __dj_ptr = parser._djCur
                                if !__dj_more {
                                    break __dj_loop
                                }
                            }
                            parser._djCur = __dj_ptr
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
                            var __dj_ptr = parser._djCur
                            let __dj_end = parser._djEnd
                            __dj_loop: while true {
                                if __dj_ptr.distance(to: __dj_end) >= 6 {
                                    if _djMatches4(__dj_ptr, 1, 0x63, 0x6F, 0x64, 0x65) && __dj_ptr[5] == 0x22 {
                                        try parser._djConsumeColon(&__dj_ptr, end: __dj_end, offset: 6)
                                        parser._djCur = __dj_ptr
                                        do {
                                            var __dj_tmp: (Int)? = nil;
                                            try _DirectJSONRuntime.decodeTransform(CodeTransform.self, from: &parser, into: &__dj_tmp);
                                            __dj_v0 = __dj_tmp!
                                        }
                                        __dj_ptr = parser._djCur
                                        if !(try parser._djAdvanceNextKeyOrEnd(&__dj_ptr, end: __dj_end)) {
                                            break __dj_loop
                                        }
                                        continue __dj_loop
                                    }
                                }
                                parser._djCur = __dj_ptr
                                let __dj_sr = try parser.skipUnknownFieldsLoop(knownFirstByteMask: 0x810000000)
                                __dj_ptr = parser._djCur
                                if __dj_sr == 0 {
                                    break __dj_loop
                                }
                                if __dj_sr == 1 {
                                    continue __dj_loop
                                }
                                let __dj_key = try parser.readFallbackKeyAndColonSlow()
                                if __dj_key.hasEscape {
                                    __dj_esc: do {
                                        switch __dj_key.count {
                                        case 4:
                                            if __dj_key.matches4(0, 0x63, 0x6F, 0x64, 0x65) {
                                                do {
                                                    var __dj_tmp: (Int)? = nil;
                                                    try _DirectJSONRuntime.decodeTransform(CodeTransform.self, from: &parser, into: &__dj_tmp);
                                                    __dj_v0 = __dj_tmp!
                                                }
                                                break __dj_esc
                                            }
                                        default:
                                            break
                                        }
                                        try parser.skipValueSlow()
                                    }
                                } else {
                                    try parser.skipValueSlow()
                                }
                                let __dj_more = try parser.advanceToNextKeyOrObjectEnd()
                                __dj_ptr = parser._djCur
                                if !__dj_more {
                                    break __dj_loop
                                }
                            }
                            parser._djCur = __dj_ptr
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
