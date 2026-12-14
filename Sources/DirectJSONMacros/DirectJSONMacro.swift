import SwiftDiagnostics
import SwiftSyntax
import SwiftSyntaxBuilder
import SwiftSyntaxMacros

struct DirectJSONDiagnostic: DiagnosticMessage, Error {
    let message: String
    let diagnosticID: MessageID
    let severity: DiagnosticSeverity
    init(_ message: String, id: String = "directjson-macro", severity: DiagnosticSeverity = .error)
    {
        self.message = message
        self.diagnosticID = MessageID(domain: "DirectJSONMacros", id: id)
        self.severity = severity
    }
}

func extractStaticString(from literal: StringLiteralExprSyntax) -> String? {
    let poundCount = literal.openingPounds?.text.count ?? 0
    var result = ""
    for segment in literal.segments {
        guard case .stringSegment(let textSegment) = segment else { return nil }
        let raw = textSegment.content.text
        var idx = raw.startIndex
        while idx < raw.endIndex {
            let ch = raw[idx]
            guard ch == "\\" else {
                result.append(ch)
                idx = raw.index(after: idx)
                continue
            }
            var after = raw.index(after: idx)
            var matched = 0
            while matched < poundCount && after < raw.endIndex && raw[after] == "#" {
                after = raw.index(after: after)
                matched += 1
            }
            guard matched == poundCount, after < raw.endIndex else {
                result.append("\\")
                idx = raw.index(after: idx)
                continue
            }
            switch raw[after] {
            case "\\":
                result.append("\\")
                idx = raw.index(after: after)
            case "\"":
                result.append("\"")
                idx = raw.index(after: after)
            case "'":
                result.append("'")
                idx = raw.index(after: after)
            case "n":
                result.append("\n")
                idx = raw.index(after: after)
            case "r":
                result.append("\r")
                idx = raw.index(after: after)
            case "t":
                result.append("\t")
                idx = raw.index(after: after)
            case "0":
                result.append("\0")
                idx = raw.index(after: after)
            case "u":
                let open = raw.index(after: after)
                if open < raw.endIndex, raw[open] == "{",
                    let close = raw[raw.index(after: open)...].firstIndex(of: "}"),
                    let val = UInt32(raw[raw.index(after: open)..<close], radix: 16),
                    let scalar = Unicode.Scalar(val)
                {
                    result.unicodeScalars.append(scalar)
                    idx = raw.index(after: close)
                    continue
                }
                result.append("\\")
                idx = raw.index(after: idx)
            default:
                result.append("\\")
                if poundCount == 0 {
                    result.append(raw[after])
                    idx = raw.index(after: after)
                } else {
                    idx = raw.index(after: idx)
                }
            }
        }
    }
    return result
}

// MARK: - Macro Entry Points

public struct DirectJSONViewMacro: MemberMacro, ExtensionMacro {
    public static func expansion(
        of node: AttributeSyntax,
        providingMembersOf declaration: some DeclGroupSyntax,
        conformingTo protocols: [TypeSyntax],
        in context: some MacroExpansionContext
    ) throws -> [DeclSyntax] {
        try DirectJSONMacro.expandMembersIfNonEscapableStruct(
            of: node,
            attachedTo: declaration,
            in: context
        )
    }
    public static func expansion(
        of node: AttributeSyntax,
        attachedTo declaration: some DeclGroupSyntax,
        providingExtensionsOf type: some TypeSyntaxProtocol,
        conformingTo protocols: [TypeSyntax],
        in context: some MacroExpansionContext
    ) throws -> [ExtensionDeclSyntax] {
        try DirectJSONMacro.expand(
            of: node,
            attachedTo: declaration,
            providingExtensionsOf: type,
            conformingTo: protocols,
            in: context,
            mode: .viewDecodeOnly
        )
    }
}

public struct DirectJSONDecodableMacro: ExtensionMacro {
    public static func expansion(
        of node: AttributeSyntax,
        attachedTo declaration: some DeclGroupSyntax,
        providingExtensionsOf type: some TypeSyntaxProtocol,
        conformingTo protocols: [TypeSyntax],
        in context: some MacroExpansionContext
    ) throws -> [ExtensionDeclSyntax] {
        try DirectJSONMacro.expand(
            of: node,
            attachedTo: declaration,
            providingExtensionsOf: type,
            conformingTo: protocols,
            in: context,
            mode: .decodeOnly
        )
    }
}

public struct DirectJSONEncodableMacro: ExtensionMacro {
    public static func expansion(
        of node: AttributeSyntax,
        attachedTo declaration: some DeclGroupSyntax,
        providingExtensionsOf type: some TypeSyntaxProtocol,
        conformingTo protocols: [TypeSyntax],
        in context: some MacroExpansionContext
    ) throws -> [ExtensionDeclSyntax] {
        try DirectJSONMacro.expand(
            of: node,
            attachedTo: declaration,
            providingExtensionsOf: type,
            conformingTo: protocols,
            in: context,
            mode: .encodeOnly
        )
    }
}

public struct DirectJSONMacro: ExtensionMacro {
    enum ExpansionMode {
        case codable, decodeOnly, encodeOnly, viewDecodeOnly
        var includesDecode: Bool { self != .encodeOnly }
        var includesEncode: Bool { self == .codable || self == .encodeOnly }
    }
    enum KeyStrategy { case useDefaultKeys, snakeCase, kebabCase, screamingSnakeCase, pascalCase }
    enum UnknownKeysStrategy { case ignore, reject }
    enum DateStrategy { case iso8601, secondsSince1970, millisecondsSince1970 }
    enum DataStrategy { case base64 }
    private enum StorageKind {
        case required, optionalNoDefault, nonOptionalWithDefault, optionalWithDefault,
            initializedLet
    }

    enum CodingStrategy {
        case standard
        case date(DateStrategy)
        case data(DataStrategy)
        case transform(String)

        private static let trivialTypes: Set<String> = [
            "Bool", "Int", "Int8", "Int16", "Int32", "Int64",
            "UInt", "UInt8", "UInt16", "UInt32", "UInt64",
            "Double", "Float", "JSONStringSlice", "RawJSONSlice",
            "Bool?", "Int?", "Int8?", "Int16?", "Int32?", "Int64?",
            "UInt?", "UInt8?", "UInt16?", "UInt32?", "UInt64?",
            "Double?", "Float?", "JSONStringSlice?", "RawJSONSlice?",
        ]

        func decodeStatements(
            targetVar: String,
            declareLet: Bool,
            typeSyntax: String,
            isOptional: Bool,
            guardNilAssign: Bool = false
        ) -> [String] {
            if case .transform(let typeName) = self {
                let body =
                    "do { var __dj_tmp: (\(typeSyntax))? = nil; try _DirectJSONRuntime.decodeTransform(\(typeName).self, from: &parser, into: &__dj_tmp); \(targetVar) = __dj_tmp! }"
                return declareLet ? ["let \(targetVar): \(typeSyntax)", body] : [body]
            }
            let expr: String =
                switch self {
                case .standard: Self.directDecodeExpr(typeSyntax)
                case .date(let s):
                    {
                        let fn =
                            s == .iso8601
                            ? "decodeISO8601Date"
                            : (s == .secondsSince1970
                                ? "decodeSecondsSince1970Date" : "decodeMillisecondsSince1970Date")
                        return isOptional
                            ? "(parser.consumeNullIfPresent() ? nil : try _DirectJSONRuntime.\(fn)(from: &parser))"
                            : "try _DirectJSONRuntime.\(fn)(from: &parser)"
                    }()
                case .data(.base64):
                    isOptional
                        ? "(parser.consumeNullIfPresent() ? nil : try _DirectJSONRuntime.decodeBase64Data(from: &parser))"
                        : "try _DirectJSONRuntime.decodeBase64Data(from: &parser)"
                case .transform: ""
                }
            if declareLet { return ["let \(targetVar) = \(expr)"] }
            let needsReleaseGuard: Bool =
                switch self {
                case .standard: guardNilAssign && !Self.trivialTypes.contains(typeSyntax)
                case .data: guardNilAssign
                case .date, .transform: false
                }
            if needsReleaseGuard {
                return [
                    "let __dj_nv = \(expr)",
                    "if \(targetVar) == nil { \(targetVar) = __dj_nv } else { \(targetVar) = __dj_nv }",
                ]
            }
            return ["\(targetVar) = \(expr)"]
        }

        private static func directDecodeExpr(_ typeSyntax: String) -> String {
            switch typeSyntax {
            case "Bool": "try parser.parseBool()"
            case "Int": "try parser.parseInt()"
            case "Int64": "try parser.parseInt64()"
            case "UInt64": "try parser.parseUInt64()"
            case "Double": "try parser.parseDouble()"
            case "Float": "try parser.parseFloat()"
            case "String": "try parser.parseString()"
            case "DirectStr": "try parser.parseDirectStr()"
            case "JSONStringSlice": "try parser.parseStringSlice()"
            case "RawJSONSlice": "try parser.readRawJSONSlice()"
            case "Bool?": "(parser.consumeNullIfPresent() ? nil : try parser.parseBool())"
            case "Int?": "(parser.consumeNullIfPresent() ? nil : try parser.parseInt())"
            case "Int64?": "(parser.consumeNullIfPresent() ? nil : try parser.parseInt64())"
            case "Double?": "(parser.consumeNullIfPresent() ? nil : try parser.parseDouble())"
            case "Float?": "(parser.consumeNullIfPresent() ? nil : try parser.parseFloat())"
            case "String?": "(parser.consumeNullIfPresent() ? nil : try parser.parseString())"
            case "DirectStr?": "(parser.consumeNullIfPresent() ? nil : try parser.parseDirectStr())"
            case "JSONStringSlice?":
                "(parser.consumeNullIfPresent() ? nil : try parser.parseStringSlice())"
            case "RawJSONSlice?":
                "(parser.consumeNullIfPresent() ? nil : try parser.readRawJSONSlice())"
            default: "try (\(typeSyntax)).init(from: &parser)"
            }
        }

        func encodeStatement(valueExpr: String, typeSyntax: String, isOptional: Bool) -> String {
            switch self {
            case .standard:
                switch typeSyntax {
                case "Bool": return "writer.writeBool(\(valueExpr))"
                case "Int": return "writer.writeInt(\(valueExpr))"
                case "Int64": return "writer.writeInt64(\(valueExpr))"
                case "UInt64": return "writer.writeUInt64(\(valueExpr))"
                case "Double": return "try writer.writeDouble(\(valueExpr))"
                case "Float": return "try writer.writeFloat(\(valueExpr))"
                case "String": return "writer.writeString(\(valueExpr))"
                case "DirectStr": return "\(valueExpr).encode(to: &writer)"
                case "JSONStringSlice": return "writer.writeStringSlice(\(valueExpr))"
                case "RawJSONSlice": return "writer.writeRawJSONSlice(\(valueExpr))"
                case "String?":
                    return
                        "if let __dj_s = \(valueExpr) { writer.writeString(__dj_s) } else { writer.writeNull() }"
                case "DirectStr?":
                    return
                        "if let __dj_s = \(valueExpr) { __dj_s.encode(to: &writer) } else { writer.writeNull() }"
                case "Double?":
                    return
                        "if let __dj_d = \(valueExpr) { try writer.writeDouble(__dj_d) } else { writer.writeNull() }"
                case "Int?":
                    return
                        "if let __dj_i = \(valueExpr) { writer.writeInt(__dj_i) } else { writer.writeNull() }"
                default: return "try _DirectJSONRuntime.encodeValue(\(valueExpr), to: &writer)"
                }
            case .date(let s):
                let fn =
                    s == .iso8601
                    ? "encodeISO8601Date"
                    : (s == .secondsSince1970
                        ? "encodeSecondsSince1970Date" : "encodeMillisecondsSince1970Date")
                return isOptional
                    ? "if let __dj_d = \(valueExpr) { try _DirectJSONRuntime.\(fn)(__dj_d, to: &writer) } else { writer.writeNull() }"
                    : "try _DirectJSONRuntime.\(fn)(\(valueExpr), to: &writer)"
            case .data(.base64):
                return isOptional
                    ? "if let __dj_b = \(valueExpr) { _DirectJSONRuntime.encodeBase64Data(__dj_b, to: &writer) } else { writer.writeNull() }"
                    : "_DirectJSONRuntime.encodeBase64Data(\(valueExpr), to: &writer)"
            case .transform(let typeName):
                return
                    "try _DirectJSONRuntime.encodeTransform(\(typeName).self, \(valueExpr), to: &writer)"
            }
        }
    }

    struct MacroOptions {
        var keyStrategy: KeyStrategy = .useDefaultKeys
        var unknownKeys: UnknownKeysStrategy = .ignore
    }
    private struct PropertyInfo {
        let index: Int, swiftName: String, typeSyntax: String, primaryKey: String
        let primaryKeyBytes: [UInt8], allKeys: [String], storageKind: StorageKind, isOptional: Bool,
            codingStrategy: CodingStrategy
    }
    private struct TrieEntry {
        let fieldID: Int
        let utf8Bytes: [UInt8]
        let emissionLines: [String]
        let regEmissionLines: [String]
    }
    private struct CollectedStruct {
        let properties: [PropertyInfo]
        let ignoredOptionalLets: [String]
        let hasInitializedLet: Bool
        let canBeInlinable: Bool
        let hasError: Bool
    }

    public static func expansion(
        of node: AttributeSyntax,
        attachedTo declaration: some DeclGroupSyntax,
        providingExtensionsOf type: some TypeSyntaxProtocol,
        conformingTo protocols: [TypeSyntax],
        in context: some MacroExpansionContext
    ) throws -> [ExtensionDeclSyntax] {
        try expand(
            of: node,
            attachedTo: declaration,
            providingExtensionsOf: type,
            conformingTo: protocols,
            in: context,
            mode: .codable
        )
    }

    static func expandMembersIfNonEscapableStruct(
        of node: AttributeSyntax,
        attachedTo declaration: some DeclGroupSyntax,
        in context: some MacroExpansionContext
    ) throws -> [DeclSyntax] {
        guard let structDecl = declaration.as(StructDeclSyntax.self),
            isDeclaredNonEscapable(structDecl.inheritanceClause),
            !structDecl.memberBlock.members.contains(where: {
                $0.decl.is(InitializerDeclSyntax.self)
            }), let options = parseMacroOptions(from: node, mode: .viewDecodeOnly, in: context)
        else { return [] }
        let collected = collectProperties(
            from: structDecl,
            options: options,
            mode: .viewDecodeOnly,
            in: context
        )
        guard !collected.hasError else { return [] }
        return generateStructDecodeStrings(
            collected: collected,
            options: options,
            accessPrefix: accessModifier(for: structDecl.modifiers),
            isNonEscapable: true
        ).map { src in
            let dedented = src.split(separator: "\n", omittingEmptySubsequences: false).map {
                $0.hasPrefix("    ") ? String($0.dropFirst(4)) : String($0)
            }.joined(separator: "\n")
            return DeclSyntax(stringLiteral: dedented)
        }
    }

    static func expand(
        of node: AttributeSyntax,
        attachedTo declaration: some DeclGroupSyntax,
        providingExtensionsOf type: some TypeSyntaxProtocol,
        conformingTo protocols: [TypeSyntax],
        in context: some MacroExpansionContext,
        mode: ExpansionMode
    ) throws -> [ExtensionDeclSyntax] {
        guard let options = parseMacroOptions(from: node, mode: mode, in: context) else {
            return []
        }

        if let structDecl = declaration.as(StructDeclSyntax.self) {
            let isNonEscapable = isDeclaredNonEscapable(structDecl.inheritanceClause)
            let emitInMember =
                mode == .viewDecodeOnly && isNonEscapable
                && !structDecl.memberBlock.members.contains(where: {
                    $0.decl.is(InitializerDeclSyntax.self)
                })
            let access = accessModifier(for: structDecl.modifiers)
            let collected = collectProperties(
                from: structDecl,
                options: options,
                mode: mode,
                in: context
            )
            if collected.hasError { return [] }
            let generics = usedGenericParameters(
                clause: structDecl.genericParameterClause,
                types: collected.properties.filter {
                    if case .standard = $0.codingStrategy { return true }
                    return false
                }.map(\.typeSyntax)
            )
            let dec =
                (mode.includesDecode && !emitInMember)
                ? generateStructDecodeStrings(
                    collected: collected,
                    options: options,
                    accessPrefix: access,
                    isNonEscapable: isNonEscapable
                ).joined(separator: "\n\n") : ""
            let enc =
                mode.includesEncode
                ? generateStructEncodeMethod(
                    properties: collected.properties,
                    accessPrefix: access,
                    canBeInlinable: collected.canBeInlinable
                )
                : ""
            return buildExtensions(
                type: type,
                protocols: protocols,
                generics: generics,
                isNonEscapable: isNonEscapable,
                mode: mode,
                decodeSource: dec,
                encodeSource: enc
            )
        }

        if let enumDecl = declaration.as(EnumDeclSyntax.self) {
            let isNonEscapable = isDeclaredNonEscapable(enumDecl.inheritanceClause)
            guard
                let (dec, enc, payloadTypes) = generateEnumMembers(
                    from: enumDecl,
                    options: options,
                    accessPrefix: accessModifier(for: enumDecl.modifiers),
                    mode: mode,
                    isNonEscapable: isNonEscapable,
                    in: context
                )
            else { return [] }
            let generics = usedGenericParameters(
                clause: enumDecl.genericParameterClause,
                types: payloadTypes
            )
            return buildExtensions(
                type: type,
                protocols: protocols,
                generics: generics,
                isNonEscapable: isNonEscapable,
                mode: mode,
                decodeSource: dec,
                encodeSource: enc
            )
        }

        context.diagnose(
            Diagnostic(
                node: Syntax(declaration),
                message: DirectJSONDiagnostic("@DirectJSON can only be applied to a struct or enum")
            )
        )
        return []
    }

    private static func buildExtensions(
        type: some TypeSyntaxProtocol,
        protocols: [TypeSyntax],
        generics: [String],
        isNonEscapable: Bool,
        mode: ExpansionMode,
        decodeSource: String,
        encodeSource: String
    ) -> [ExtensionDeclSyntax] {
        if !generics.isEmpty && mode == .codable {
            let decInh =
                protocols.contains { $0.trimmedDescription == "DirectJSONDecodable" }
                ? ": DirectJSONDecodable" : ""
            let encInh =
                protocols.contains { $0.trimmedDescription == "DirectJSONEncodable" }
                ? ": DirectJSONEncodable" : ""
            let dExt: DeclSyntax =
                "extension \(type.trimmed)\(raw: decInh) where \(raw: generics.map { "\($0): DirectJSONDecodable" }.joined(separator: ", ")) {\n\(raw: decodeSource)\n}"
            let eExt: DeclSyntax =
                "extension \(type.trimmed)\(raw: encInh) where \(raw: generics.map { "\($0): DirectJSONEncodable" }.joined(separator: ", ")) {\n\(raw: encodeSource)\n}"
            return [dExt.as(ExtensionDeclSyntax.self), eExt.as(ExtensionDeclSyntax.self)].compactMap
            { $0 }
        }
        let inh =
            protocols.isEmpty
            ? "" : ": " + protocols.map(\.trimmedDescription).joined(separator: ", ")
        let whereClause: String
        if generics.isEmpty {
            whereClause = ""
        } else {
            let c =
                switch mode {
                case .codable: "DirectJSONDecodable & DirectJSONEncodable"
                case .decodeOnly: "DirectJSONDecodable"
                case .encodeOnly: "DirectJSONEncodable"
                case .viewDecodeOnly:
                    isNonEscapable
                        ? "DirectJSONViewDecodable & ~Escapable" : "DirectJSONViewDecodable"
                }
            whereClause = " where " + generics.map { "\($0): \(c)" }.joined(separator: ", ")
        }
        let body = [decodeSource, encodeSource].filter { !$0.isEmpty }.joined(separator: "\n\n")
        let decl: DeclSyntax =
            body.isEmpty
            ? "extension \(type.trimmed)\(raw: inh)\(raw: whereClause) {}"
            : "extension \(type.trimmed)\(raw: inh)\(raw: whereClause) {\n\(raw: body)\n}"
        return decl.as(ExtensionDeclSyntax.self).map { [$0] } ?? []
    }

    // MARK: - Option, Type & Attribute Parsing

    private static func isDeclaredNonEscapable(_ clause: InheritanceClauseSyntax?) -> Bool {
        clause?.inheritedTypes.contains { $0.type.trimmedDescription == "~Escapable" } ?? false
    }

    private static func usedGenericParameters(
        clause: GenericParameterClauseSyntax?,
        types: [String]
    ) -> [String] {
        guard let clause, !types.isEmpty else { return [] }
        let chars = Array(types.joined(separator: " "))
        func isIdentChar(_ c: Character) -> Bool { c.isLetter || c.isNumber || c == "_" }
        return clause.parameters.map(\.name.text).filter { name in
            let needle = Array(name)
            guard !needle.isEmpty, chars.count >= needle.count else { return false }
            for i in 0...(chars.count - needle.count)
            where Array(chars[i..<(i + needle.count)]) == needle {
                if (i == 0 || !isIdentChar(chars[i - 1]))
                    && (i + needle.count == chars.count || !isIdentChar(chars[i + needle.count]))
                {
                    return true
                }
            }
            return false
        }
    }

    private static func parseMacroOptions(
        from node: AttributeSyntax,
        mode: ExpansionMode,
        in context: some MacroExpansionContext
    ) -> MacroOptions? {
        var options = MacroOptions()
        guard case .argumentList(let arguments) = node.arguments else { return options }
        for arg in arguments {
            let label = arg.label?.text
            if label == "keys" {
                guard let m = arg.expression.as(MemberAccessExprSyntax.self) else {
                    context.diagnose(
                        Diagnostic(
                            node: Syntax(arg),
                            message: DirectJSONDiagnostic(
                                "Expected DirectJSONKeyStrategy case for 'keys:'"
                            )
                        )
                    )
                    return nil
                }
                switch m.declName.baseName.text {
                case "useDefaultKeys": options.keyStrategy = .useDefaultKeys
                case "snakeCase": options.keyStrategy = .snakeCase
                case "kebabCase": options.keyStrategy = .kebabCase
                case "screamingSnakeCase": options.keyStrategy = .screamingSnakeCase
                case "pascalCase": options.keyStrategy = .pascalCase
                default:
                    context.diagnose(
                        Diagnostic(
                            node: Syntax(arg),
                            message: DirectJSONDiagnostic(
                                "Unknown DirectJSONKeyStrategy '.\(m.declName.baseName.text)'"
                            )
                        )
                    )
                    return nil
                }
            } else if label == "unknownKeys" && mode.includesDecode {
                guard let m = arg.expression.as(MemberAccessExprSyntax.self) else {
                    context.diagnose(
                        Diagnostic(
                            node: Syntax(arg),
                            message: DirectJSONDiagnostic(
                                "Expected DirectJSONUnknownKeysStrategy case for 'unknownKeys:'"
                            )
                        )
                    )
                    return nil
                }
                switch m.declName.baseName.text {
                case "ignore": options.unknownKeys = .ignore
                case "reject": options.unknownKeys = .reject
                default:
                    context.diagnose(
                        Diagnostic(
                            node: Syntax(arg),
                            message: DirectJSONDiagnostic(
                                "Unknown DirectJSONUnknownKeysStrategy '.\(m.declName.baseName.text)'"
                            )
                        )
                    )
                    return nil
                }
            } else {
                context.diagnose(
                    Diagnostic(
                        node: Syntax(arg),
                        message: DirectJSONDiagnostic(
                            "Unknown argument '\(label ?? arg.trimmedDescription)'"
                        )
                    )
                )
                return nil
            }
        }
        return options
    }

    private static func convertKey(_ rawName: String, strategy: KeyStrategy) -> String {
        guard strategy != .useDefaultKeys else { return rawName }
        let chars = Array(rawName)
        var words: [String] = []
        var current = ""
        for i in chars.indices {
            let c = chars[i]
            if c == "_" || c == "-" {
                if !current.isEmpty {
                    words.append(current)
                    current = ""
                }
                continue
            }
            if !current.isEmpty && c.isUppercase {
                let prev = chars[i - 1]
                let nextLower = (i + 1 < chars.count) && chars[i + 1].isLowercase
                if prev.isLowercase || prev.isNumber || (prev.isUppercase && nextLower) {
                    words.append(current)
                    current = ""
                }
            }
            current.append(c)
        }
        if !current.isEmpty { words.append(current) }
        guard !words.isEmpty else { return rawName }
        return switch strategy {
        case .useDefaultKeys: rawName
        case .snakeCase: words.map { $0.lowercased() }.joined(separator: "_")
        case .kebabCase: words.map { $0.lowercased() }.joined(separator: "-")
        case .screamingSnakeCase: words.map { $0.uppercased() }.joined(separator: "_")
        case .pascalCase:
            words.map {
                ($0.first.map { String($0).uppercased() } ?? "") + $0.dropFirst().lowercased()
            }.joined()
        }
    }

    private static func stripBackticks(_ s: String) -> String {
        (s.count >= 2 && s.hasPrefix("`") && s.hasSuffix("`"))
            ? String(s.dropFirst().dropLast()) : s
    }
    private static func accessModifier(for mods: DeclModifierListSyntax) -> String {
        for m in mods {
            if m.name.tokenKind == .keyword(.public) { return "public " }
            if m.name.tokenKind == .keyword(.package) { return "package " }
        }
        return ""
    }

    private struct FieldAttributes {
        var customPrimaryKey: String?, aliases: [String] = [], isIgnored = false
        var dateStrategy: DateStrategy?, dataStrategy: DataStrategy?, transformType: String?,
            hasError = false
        var codingStrategy: CodingStrategy {
            if let d = dateStrategy { return .date(d) }
            if let d = dataStrategy { return .data(d) }
            if let t = transformType { return .transform(t) }
            return .standard
        }
    }

    private static func extractAttributes(
        from attributes: AttributeListSyntax,
        in context: some MacroExpansionContext
    ) -> FieldAttributes {
        var res = FieldAttributes()
        for el in attributes {
            guard case .attribute(let attr) = el else { continue }
            let n = attr.attributeName.trimmedDescription
            if n == "JSONIgnored" || n.hasSuffix(".JSONIgnored") {
                res.isIgnored = true
            } else if n == "JSONKey" || n.hasSuffix(".JSONKey") {
                if case .argumentList(let args) = attr.arguments, let f = args.first,
                    f.label == nil, let lit = f.expression.as(StringLiteralExprSyntax.self),
                    let k = extractStaticString(from: lit)
                {
                    res.customPrimaryKey = k
                    if args.count == 2 {
                        let s = args[args.index(after: args.startIndex)]
                        if s.label?.text == "aliases",
                            let arr = s.expression.as(ArrayExprSyntax.self)
                        {
                            res.aliases.append(
                                contentsOf: arr.elements.compactMap {
                                    $0.expression.as(StringLiteralExprSyntax.self).flatMap(
                                        extractStaticString
                                    )
                                }
                            )
                        }
                    }
                }
            } else if n == "JSONDate" || n.hasSuffix(".JSONDate") {
                if case .argumentList(let args) = attr.arguments, args.count == 1,
                    let m = args.first?.expression.as(MemberAccessExprSyntax.self)?.declName
                        .baseName.text
                {
                    res.dateStrategy =
                        m == "iso8601"
                        ? .iso8601
                        : (m == "secondsSince1970"
                            ? .secondsSince1970
                            : (m == "millisecondsSince1970" ? .millisecondsSince1970 : nil))
                }
            } else if n == "JSONData" || n.hasSuffix(".JSONData") {
                if case .argumentList(let args) = attr.arguments, args.count == 1,
                    args.first?.expression.as(MemberAccessExprSyntax.self)?.declName.baseName.text
                        == "base64"
                {
                    res.dataStrategy = .base64
                }
            } else if n == "JSONTransform" || n.hasSuffix(".JSONTransform") {
                if case .argumentList(let args) = attr.arguments, args.count == 1,
                    let f = args.first, f.label == nil,
                    let m = f.expression.as(MemberAccessExprSyntax.self),
                    m.declName.baseName.text == "self", let base = m.base
                {
                    res.transformType = base.trimmedDescription
                }
            }
        }
        if (res.dateStrategy != nil ? 1 : 0) + (res.dataStrategy != nil ? 1 : 0)
            + (res.transformType != nil ? 1 : 0) > 1
        {
            context.diagnose(
                Diagnostic(
                    node: Syntax(attributes),
                    message: DirectJSONDiagnostic(
                        "Cannot combine @JSONDate, @JSONData, and @JSONTransform on the same property"
                    )
                )
            )
            res.hasError = true
        }
        return res
    }

    private static func isComputedProperty(_ binding: PatternBindingSyntax) -> Bool {
        guard let block = binding.accessorBlock else { return false }
        switch block.accessors {
        case .getter: return true
        case .accessors(let list):
            return list.contains {
                $0.accessorSpecifier.tokenKind != .keyword(.willSet)
                    && $0.accessorSpecifier.tokenKind != .keyword(.didSet)
            }
        }
    }

    private static func normalizedTypeSyntax(_ type: TypeSyntax) -> (
        syntax: String, isOptional: Bool
    ) {
        if let iuo = type.as(ImplicitlyUnwrappedOptionalTypeSyntax.self) {
            return ("\(iuo.wrappedType.trimmedDescription)?", true)
        }
        if type.is(OptionalTypeSyntax.self) { return (type.trimmedDescription, true) }
        if let i = type.as(IdentifierTypeSyntax.self), i.name.text == "Optional",
            i.genericArgumentClause?.arguments.count == 1
        {
            return (type.trimmedDescription, true)
        }
        if let m = type.as(MemberTypeSyntax.self), m.name.text == "Optional",
            m.genericArgumentClause?.arguments.count == 1
        {
            return (type.trimmedDescription, true)
        }
        return (type.trimmedDescription, false)
    }

    // MARK: - Struct Collection & Codegen

    private static func collectProperties(
        from structDecl: StructDeclSyntax,
        options: MacroOptions,
        mode: ExpansionMode,
        in context: some MacroExpansionContext
    ) -> CollectedStruct {
        var properties: [PropertyInfo] = []
        var ignoredOptionalLets: [String] = []
        var seenKeys: [String: String] = [:]
        var hasInitializedLet = false
        var allStoredPublic = (accessModifier(for: structDecl.modifiers) == "public ")
        var hasTransform = false
        var hasError = false

        for member in structDecl.memberBlock.members {
            guard let varDecl = member.decl.as(VariableDeclSyntax.self),
                !varDecl.modifiers.contains(where: {
                    $0.name.tokenKind == .keyword(.static) || $0.name.tokenKind == .keyword(.class)
                })
            else { continue }
            let isLet = varDecl.bindingSpecifier.tokenKind == .keyword(.let)
            let isVarPublic = varDecl.modifiers.contains { $0.name.tokenKind == .keyword(.public) }
            let attrs = extractAttributes(from: varDecl.attributes, in: context)
            if attrs.hasError { hasError = true }
            if attrs.transformType != nil { hasTransform = true }

            for binding in varDecl.bindings where !isComputedProperty(binding) {
                if !isVarPublic { allStoredPublic = false }
                let hasInit = binding.initializer != nil
                guard let ident = binding.pattern.as(IdentifierPatternSyntax.self) else {
                    context.diagnose(
                        Diagnostic(
                            node: Syntax(binding.pattern),
                            message: DirectJSONDiagnostic(
                                "@DirectJSON requires simple identifier property bindings"
                            )
                        )
                    )
                    hasError = true
                    continue
                }
                let swiftName = ident.identifier.text
                let varName = stripBackticks(swiftName)
                let normType = binding.typeAnnotation.map { normalizedTypeSyntax($0.type) }

                if attrs.isIgnored {
                    if hasInit { continue }
                    if normType?.isOptional == true {
                        if isLet { ignoredOptionalLets.append(swiftName) }
                        continue
                    }
                    if mode.includesDecode {
                        context.diagnose(
                            Diagnostic(
                                node: Syntax(varDecl),
                                message: DirectJSONDiagnostic(
                                    "@JSONIgnored property '\(swiftName)' must have a default value or be Optional"
                                )
                            )
                        )
                        hasError = true
                    }
                    continue
                }

                let isInitLet = isLet && hasInit
                if isInitLet {
                    hasInitializedLet = true
                } else if normType == nil {
                    context.diagnose(
                        Diagnostic(
                            node: Syntax(binding),
                            message: DirectJSONDiagnostic(
                                "Stored property '\(swiftName)' must have an explicit type annotation for @DirectJSON"
                            )
                        )
                    )
                    hasError = true
                    continue
                }

                let primaryKey =
                    attrs.customPrimaryKey ?? convertKey(varName, strategy: options.keyStrategy)
                let allKeys = [primaryKey] + attrs.aliases.filter { $0 != primaryKey }
                if mode.includesDecode {
                    var dup = false
                    for k in allKeys {
                        if let prev = seenKeys[k] {
                            context.diagnose(
                                Diagnostic(
                                    node: Syntax(varDecl),
                                    message: DirectJSONDiagnostic(
                                        "Duplicate JSON key '\(k)' on '\(swiftName)' (already used by '\(prev)')"
                                    )
                                )
                            )
                            hasError = true
                            dup = true
                            break
                        }
                        seenKeys[k] = swiftName
                    }
                    if dup { continue }
                }

                let isOpt = normType?.isOptional ?? false
                let kind: StorageKind =
                    switch (isInitLet, isOpt, hasInit) {
                    case (true, _, _): .initializedLet
                    case (false, false, false): .required
                    case (false, true, false): .optionalNoDefault
                    case (false, false, true): .nonOptionalWithDefault
                    case (false, true, true): .optionalWithDefault
                    }
                properties.append(
                    PropertyInfo(
                        index: properties.count,
                        swiftName: swiftName,
                        typeSyntax: normType?.syntax ?? "",
                        primaryKey: primaryKey,
                        primaryKeyBytes: Array(primaryKey.utf8),
                        allKeys: allKeys,
                        storageKind: kind,
                        isOptional: isOpt,
                        codingStrategy: attrs.codingStrategy
                    )
                )
            }
        }
        let canBeInlinable =
            allStoredPublic && !hasError && !hasInitializedLet && ignoredOptionalLets.isEmpty
            && !hasTransform
            && properties.allSatisfy {
                $0.storageKind == .required || $0.storageKind == .optionalNoDefault
            }
        return CollectedStruct(
            properties: properties,
            ignoredOptionalLets: ignoredOptionalLets,
            hasInitializedLet: hasInitializedLet,
            canBeInlinable: canBeInlinable,
            hasError: hasError
        )
    }

    private static func generateStructDecodeStrings(
        collected: CollectedStruct,
        options: MacroOptions,
        accessPrefix: String,
        isNonEscapable: Bool
    ) -> [String] {
        let props = collected.properties
        let canUseSpeculative =
            !collected.hasInitializedLet && !props.isEmpty && props.count <= 24
            && props.allSatisfy { p in
                p.primaryKeyBytes.allSatisfy { $0 != 0x22 && $0 != 0x5C && $0 >= 0x20 }
            }

        if !canUseSpeculative {
            var lines: [String] = []
            if isNonEscapable { lines.append("    @_lifetime(copy parser)") }
            lines.append(
                "    \(accessPrefix)nonisolated init(from parser: inout _DirectJSONParser) throws(DirectJSONError) {"
            )
            lines.append("        try parser.expectObjectStart()")
            for p in props where p.storageKind != .initializedLet {
                lines.append(
                    "        var __dj_v\(p.index): \(p.isOptional ? p.typeSyntax : "(\(p.typeSyntax))?") = nil"
                )
                if p.storageKind == .optionalWithDefault {
                    lines.append("        var __dj_has\(p.index) = false")
                }
            }
            lines.append("        if !parser.consumeObjectEndIfPresent() {")
            if props.isEmpty && options.unknownKeys == .reject {
                lines.append(contentsOf: [
                    "            parser.skipWhitespace()",
                    "            let __dj_keyOffset = parser.currentOffset",
                    "            _ = try parser.readRawKeySlice()",
                    "            try parser.expectColon()",
                    "            try _DirectJSONRuntime.failUnknownKey(offset: __dj_keyOffset)",
                ])
            } else {
                let entries = makeTrieEntries(
                    properties: props,
                    targetPrefix: "__dj_v",
                    hasPrefix: "__dj_has",
                    guardNilAssign: !isNonEscapable
                )
                let usesDirectCur = canUseDirectCurTrie(entries)
                if usesDirectCur {
                    lines.append("            try parser.prepareKeyStart()")
                }
                emitGeneralObjectLoop(
                    entries: entries,
                    unknownKeys: options.unknownKeys,
                    indent: "            ",
                    into: &lines
                )
            }
            lines.append("        }")
            for ign in collected.ignoredOptionalLets { lines.append("        self.\(ign) = nil") }
            emitFinalizeAssignments(
                properties: props,
                targetPrefix: "__dj_v",
                hasPrefix: "__dj_has",
                indent: "        ",
                into: &lines
            )
            lines.append("    }")
            return [lines.joined(separator: "\n")]
        }

        let useDirectArgs = !isNonEscapable && props.count <= 16
        let useDedicatedUnordered = props.count <= 8
        let isLeafStruct = props.allSatisfy {
            regPtrDecodeExpr($0, ptrVar: "__dj_ptr", endVar: "__dj_end") != nil
        }
        let helperAccess = collected.canBeInlinable ? "@usableFromInline internal" : "private"
        let partialMemberAttr = collected.canBeInlinable ? "@usableFromInline " : ""
        let partialInit =
            isNonEscapable
            ? "_DirectJSONPartial(__dj_witness: parser._witness)" : "_DirectJSONPartial()"
        let bodyIndent = useDirectArgs ? "        " : "            "
        let syncMissStmt = isLeafStruct ? "try parser._djCommitLeafMiss(__dj_ptr)" : "parser._djCur = __dj_ptr"

        func emitMiss(stateExpr: String, parsedCount: Int, indent: String, into out: inout [String]) {
            if stateExpr == "0" && useDedicatedUnordered {
                out.append("\(indent)self = try Self(_directJSONUnordered: &parser)")
                out.append("\(indent)return")
                return
            }
            if useDirectArgs {
                var args: [String] = []
                for k in 0..<props.count {
                    args.append(k < parsedCount ? "__dj_t\(k)" : "nil")
                    if props[k].storageKind == .optionalWithDefault {
                        args.append(k < parsedCount ? "true" : "false")
                    }
                }
                out.append(
                    "\(indent)self = try Self(_directJSONResume: &parser, \(stateExpr), \(args.joined(separator: ", ")))"
                )
                out.append("\(indent)return")
            } else {
                out.append("\(indent)__dj_st = \(stateExpr)")
                out.append("\(indent)__dj_p = \(partialInit)")
                for k in 0..<parsedCount {
                    out.append("\(indent)__dj_p.v\(k) = __dj_t\(k)")
                    if props[k].storageKind == .optionalWithDefault {
                        out.append("\(indent)__dj_p.has\(k) = true")
                    }
                }
                out.append("\(indent)break __dj_fast")
            }
        }

        var initLines: [String] = []
        if collected.canBeInlinable { initLines.append("    @inlinable") }
        if props.count <= 16 { initLines.append("    @inline(__always)") }
        if isNonEscapable { initLines.append("    @_lifetime(copy parser)") }
        initLines.append(
            "    \(accessPrefix)nonisolated init(from parser: inout _DirectJSONParser) throws(DirectJSONError) {"
        )
        if !useDirectArgs {
            initLines.append("        var __dj_p: _DirectJSONPartial")
            initLines.append("        let __dj_st: UInt8")
            initLines.append("        __dj_fast: do {")
        }

        initLines.append("\(bodyIndent)var __dj_ptr = parser._djCur")
        initLines.append("\(bodyIndent)let __dj_end = parser._djEnd")

        for (i, p) in props.enumerated() {
            let litLen = p.primaryKeyBytes.count + 3  // '"' + key + '"' + ':'
            let tailBytes: [UInt8] = p.primaryKeyBytes + [0x22, 0x3A]
            let cond = swarPtrMatchExpression(
                bytes: tailBytes,
                baseOffset: 1,
                ptrVar: "__dj_ptr"
            )
            if i == 0 {
                initLines.append(
                    "\(bodyIndent)if !_DirectJSONParser._djSkipObjStart(&__dj_ptr, end: __dj_end, minLen: \(litLen)) {"
                )
                initLines.append("\(bodyIndent)    try parser._djEnterObjectAndSkipWS()")
                emitMiss(stateExpr: "0", parsedCount: 0, indent: bodyIndent + "    ", into: &initLines)
                initLines.append("\(bodyIndent)}")
                initLines.append("\(bodyIndent)if !(\(cond)) {")
                initLines.append("\(bodyIndent)    try parser._djCommitLeafMiss(__dj_ptr)")
                emitMiss(stateExpr: "0", parsedCount: 0, indent: bodyIndent + "    ", into: &initLines)
                initLines.append("\(bodyIndent)}")
                if isLeafStruct {
                    initLines.append("\(bodyIndent)try parser._djCheckLeafDepth()")
                } else {
                    initLines.append("\(bodyIndent)try parser._djEnterObject()")
                }
            } else {
                initLines.append(
                    "\(bodyIndent)if !_DirectJSONParser._djSkipCommaQuote(&__dj_ptr, end: __dj_end, minLen: \(litLen)) {"
                )
                initLines.append("\(bodyIndent)    \(syncMissStmt)")
                initLines.append("\(bodyIndent)    let __dj_ck\(i): UInt8 = parser.consumeCommaIfPresent() ? 2 : 1")
                emitMiss(
                    stateExpr: "__dj_ck\(i)",
                    parsedCount: i,
                    indent: bodyIndent + "    ",
                    into: &initLines
                )
                initLines.append("\(bodyIndent)}")
                initLines.append("\(bodyIndent)if !(\(cond)) {")
                initLines.append("\(bodyIndent)    \(syncMissStmt)")
                emitMiss(
                    stateExpr: "2",
                    parsedCount: i,
                    indent: bodyIndent + "    ",
                    into: &initLines
                )
                initLines.append("\(bodyIndent)}")
            }
            initLines.append("\(bodyIndent)__dj_ptr = __dj_ptr.advanced(by: \(litLen))")
            initLines.append("\(bodyIndent)_DirectJSONParser._djSkipOptSpace(&__dj_ptr, end: __dj_end)")
            if let regExpr = regPtrDecodeExpr(p, ptrVar: "__dj_ptr", endVar: "__dj_end") {
                initLines.append("\(bodyIndent)let __dj_t\(i) = \(regExpr)")
            } else {
                initLines.append("\(bodyIndent)parser._djCur = __dj_ptr")
                for stmt in p.codingStrategy.decodeStatements(
                    targetVar: "__dj_t\(i)",
                    declareLet: true,
                    typeSyntax: p.typeSyntax,
                    isOptional: p.isOptional
                ) { initLines.append("\(bodyIndent)\(stmt)") }
                initLines.append("\(bodyIndent)__dj_ptr = parser._djCur")
            }
        }

        initLines.append("\(bodyIndent)if _DirectJSONParser._djTryCloseObject(&__dj_ptr, end: __dj_end) {")
        if isLeafStruct {
            initLines.append("\(bodyIndent)    parser._djCur = __dj_ptr")
        } else {
            initLines.append("\(bodyIndent)    parser._djExitObject(__dj_ptr)")
        }
        for ign in collected.ignoredOptionalLets {
            initLines.append("\(bodyIndent)    self.\(ign) = nil")
        }
        for (i, p) in props.enumerated() {
            initLines.append("\(bodyIndent)    self.\(p.swiftName) = __dj_t\(i)")
        }
        initLines.append("\(bodyIndent)    return")
        initLines.append("\(bodyIndent)}")
        initLines.append("\(bodyIndent)\(syncMissStmt)")

        let allSpecKeysValid = props.allSatisfy { p in
            p.allKeys.allSatisfy { k in k.utf8.allSatisfy { $0 != 0x22 && $0 != 0x5C && $0 >= 0x20 } }
        }
        if options.unknownKeys == .ignore && allSpecKeysValid {
            var knownMask: UInt64 = UInt64(1) << (0x5C - 0x40)
            for p in props {
                for k in p.allKeys {
                    if let b0 = k.utf8.first, b0 >= 0x40 && b0 < 0x80 {
                        knownMask |= UInt64(1) << (b0 - 0x40)
                    }
                }
            }
            let maskHex = "0x" + String(knownMask, radix: 16, uppercase: true)
            initLines.append(
                "\(bodyIndent)let __dj_endSt = try parser.finishObjectOrSkipUnknowns(knownFirstByteMask: \(maskHex))"
            )
            initLines.append("\(bodyIndent)if __dj_endSt == 0 {")
            for ign in collected.ignoredOptionalLets {
                initLines.append("\(bodyIndent)    self.\(ign) = nil")
            }
            for (i, p) in props.enumerated() {
                initLines.append("\(bodyIndent)    self.\(p.swiftName) = __dj_t\(i)")
            }
            initLines.append("\(bodyIndent)    return")
            initLines.append("\(bodyIndent)}")
            if useDirectArgs {
                var allArgs: [String] = []
                for k in 0..<props.count {
                    allArgs.append("__dj_t\(k)")
                    if props[k].storageKind == .optionalWithDefault { allArgs.append("true") }
                }
                initLines.append(
                    "        self = try Self(_directJSONResume: &parser, __dj_endSt, \(allArgs.joined(separator: ", ")))"
                )
            } else {
                initLines.append("            __dj_st = __dj_endSt")
                initLines.append("            __dj_p = \(partialInit)")
                for k in 0..<props.count {
                    initLines.append("            __dj_p.v\(k) = __dj_t\(k)")
                    if props[k].storageKind == .optionalWithDefault {
                        initLines.append("            __dj_p.has\(k) = true")
                    }
                }
                initLines.append("        }")
                initLines.append("        self = try Self(_directJSONResume: &parser, __dj_st, __dj_p)")
            }
        } else {
            initLines.append("\(bodyIndent)if parser.consumeObjectEndIfPresent() {")
            for ign in collected.ignoredOptionalLets {
                initLines.append("\(bodyIndent)    self.\(ign) = nil")
            }
            for (i, p) in props.enumerated() {
                initLines.append("\(bodyIndent)    self.\(p.swiftName) = __dj_t\(i)")
            }
            initLines.append("\(bodyIndent)    return")
            initLines.append("\(bodyIndent)}")

            if useDirectArgs {
                var allArgs: [String] = []
                for k in 0..<props.count {
                    allArgs.append("__dj_t\(k)")
                    if props[k].storageKind == .optionalWithDefault { allArgs.append("true") }
                }
                initLines.append(
                    "        self = try Self(_directJSONResume: &parser, parser.consumeCommaIfPresent() ? 2 : 1, \(allArgs.joined(separator: ", ")))"
                )
            } else {
                initLines.append("            __dj_st = parser.consumeCommaIfPresent() ? 2 : 1")
                initLines.append("            __dj_p = \(partialInit)")
                for k in 0..<props.count {
                    initLines.append("            __dj_p.v\(k) = __dj_t\(k)")
                    if props[k].storageKind == .optionalWithDefault {
                        initLines.append("            __dj_p.has\(k) = true")
                    }
                }
                initLines.append("        }")
                initLines.append("        self = try Self(_directJSONResume: &parser, __dj_st, __dj_p)")
            }
        }
        initLines.append("    }")

        var decls = [initLines.joined(separator: "\n")]

        // Build @inline(never) cold Radix Trie continuation
        var resumeLines: [String] = ["    @inline(never)"]
        let targetPrefix: String
        let hasPrefix: String
        if useDirectArgs {
            var params = [
                "_directJSONResume parser: inout _DirectJSONParser", "_ __dj_state: UInt8",
            ]
            for p in props where p.storageKind != .initializedLet {
                params.append(
                    "_ __dj_p\(p.index): \(p.isOptional ? p.typeSyntax : "(\(p.typeSyntax))?")"
                )
                if p.storageKind == .optionalWithDefault {
                    params.append("_ __dj_ph\(p.index): Bool")
                }
            }
            resumeLines.append(
                "    \(helperAccess) nonisolated init(\(params.joined(separator: ", "))) throws(DirectJSONError) {"
            )
            for p in props where p.storageKind != .initializedLet {
                resumeLines.append("        var __dj_v\(p.index) = __dj_p\(p.index)")
                if p.storageKind == .optionalWithDefault {
                    resumeLines.append("        var __dj_has\(p.index) = __dj_ph\(p.index)")
                }
            }
            targetPrefix = "__dj_v"
            hasPrefix = "__dj_has"
        } else {
            var pLines = [
                "    \(helperAccess) struct _DirectJSONPartial\(isNonEscapable ? ": ~Escapable" : "") {"
            ]
            for p in props where p.storageKind != .initializedLet {
                pLines.append(
                    "        \(partialMemberAttr)var v\(p.index): \(p.isOptional ? p.typeSyntax : "(\(p.typeSyntax))?") = nil"
                )
                if p.storageKind == .optionalWithDefault {
                    pLines.append("        \(partialMemberAttr)var has\(p.index): Bool = false")
                }
            }
            if isNonEscapable {
                pLines.append("        \(partialMemberAttr)let _witness: _DirectJSONLifetimeWitness")
                pLines.append("        @_lifetime(copy __dj_witness)")
                pLines.append(
                    "        \(partialMemberAttr)init(__dj_witness: _DirectJSONLifetimeWitness) { self._witness = __dj_witness }"
                )
            } else if collected.canBeInlinable {
                pLines.append("        @usableFromInline init() {}")
            }
            pLines.append("    }")
            decls.append(pLines.joined(separator: "\n"))
            if isNonEscapable {
                resumeLines.append("    @_lifetime(copy parser, copy __dj_partial)")
            }
            resumeLines.append(
                "    \(helperAccess) nonisolated init(_directJSONResume parser: inout _DirectJSONParser, _ __dj_state: UInt8, _ __dj_partial: consuming _DirectJSONPartial) throws(DirectJSONError) {"
            )
            resumeLines.append("        var __dj_p = __dj_partial")
            targetPrefix = "__dj_p.v"
            hasPrefix = "__dj_p.has"
        }

        let resumeEntries = makeTrieEntries(
            properties: props,
            targetPrefix: targetPrefix,
            hasPrefix: hasPrefix,
            guardNilAssign: !isNonEscapable
        )
        if canUseDirectCurTrie(resumeEntries) {
            if useDedicatedUnordered {
                resumeLines.append(contentsOf: [
                    "        var __dj_enterLoop = true",
                    "        if __dj_state == 1 {",
                    "            __dj_enterLoop = try parser.advanceToNextKeyOrObjectEndCold()",
                    "        } else {",
                    "            try parser.prepareKeyStart()",
                    "        }",
                    "        if __dj_enterLoop {",
                ])
            } else {
                resumeLines.append(contentsOf: [
                    "        var __dj_enterLoop = true",
                    "        if __dj_state == 0 {",
                    "            if parser.consumeObjectEndAtCurrent() {",
                    "                __dj_enterLoop = false",
                    "            } else {",
                    "                try parser.expectQuoteAtCurrent()",
                    "            }",
                    "        } else if __dj_state == 1 {",
                    "            __dj_enterLoop = try parser.advanceToNextKeyOrObjectEndCold()",
                    "        } else {",
                    "            try parser.prepareKeyStart()",
                    "        }",
                    "        if __dj_enterLoop {",
                ])
            }
        } else {
            resumeLines.append(contentsOf: [
                "        var __dj_enterLoop = true", "        if __dj_state == 0 {",
                "            __dj_enterLoop = !parser.consumeObjectEndAtCurrent()",
                "        } else if __dj_state == 1 {",
                "            __dj_enterLoop = try parser.expectCommaOrObjectEnd()", "        }",
                "        if __dj_enterLoop {",
            ])
        }
        emitGeneralObjectLoop(
            entries: resumeEntries,
            unknownKeys: options.unknownKeys,
            indent: "            ",
            into: &resumeLines
        )
        resumeLines.append("        }")
        for ign in collected.ignoredOptionalLets { resumeLines.append("        self.\(ign) = nil") }
        emitFinalizeAssignments(
            properties: props,
            targetPrefix: targetPrefix,
            hasPrefix: hasPrefix,
            indent: "        ",
            into: &resumeLines
        )
        resumeLines.append("    }")
        decls.append(resumeLines.joined(separator: "\n"))

        // Dedicated zero-argument unordered decoder for `state == 0` misses (pretty / out-of-order payloads):
        // eliminates Optional stack-arg marshaling, _DirectJSONPartial, and state switching on every object.
        if useDedicatedUnordered {
            var uLines: [String] = ["    @inline(never)"]
            if isNonEscapable { uLines.append("    @_lifetime(copy parser)") }
            uLines.append(
                "    \(helperAccess) nonisolated init(_directJSONUnordered parser: inout _DirectJSONParser) throws(DirectJSONError) {"
            )
            for p in props where p.storageKind != .initializedLet {
                uLines.append(
                    "        var __dj_v\(p.index): \(p.isOptional ? p.typeSyntax : "(\(p.typeSyntax))?") = nil"
                )
                if p.storageKind == .optionalWithDefault {
                    uLines.append("        var __dj_has\(p.index) = false")
                }
            }
            let unorderedEntries = makeTrieEntries(
                properties: props,
                targetPrefix: "__dj_v",
                hasPrefix: "__dj_has",
                guardNilAssign: !isNonEscapable
            )
            if canUseDirectCurTrie(unorderedEntries) {
                uLines.append(contentsOf: [
                    "        if !parser.consumeObjectEndAtCurrent() {",
                    "            try parser.expectQuoteAtCurrent()",
                ])
            } else {
                uLines.append("        if !parser.consumeObjectEndAtCurrent() {")
            }
            emitGeneralObjectLoop(
                entries: unorderedEntries,
                unknownKeys: options.unknownKeys,
                indent: "            ",
                into: &uLines
            )
            uLines.append("        }")
            for ign in collected.ignoredOptionalLets { uLines.append("        self.\(ign) = nil") }
            emitFinalizeAssignments(
                properties: props,
                targetPrefix: "__dj_v",
                hasPrefix: "__dj_has",
                indent: "        ",
                into: &uLines
            )
            uLines.append("    }")
            decls.append(uLines.joined(separator: "\n"))
        }
        return decls
    }

    private static func makeTrieEntries(
        properties: [PropertyInfo],
        targetPrefix: String,
        hasPrefix: String,
        guardNilAssign: Bool = false
    ) -> [TrieEntry] {
        properties.flatMap { p in
            let lines: [String] =
                if p.storageKind == .initializedLet { ["try parser.skipValue()"] } else {
                    p.codingStrategy.decodeStatements(
                        targetVar: "\(targetPrefix)\(p.index)",
                        declareLet: false,
                        typeSyntax: p.typeSyntax,
                        isOptional: p.isOptional,
                        guardNilAssign: guardNilAssign
                    )
                        + (p.storageKind == .optionalWithDefault
                            ? ["\(hasPrefix)\(p.index) = true"] : [])
                }
            let regLines: [String]
            if p.storageKind == .initializedLet {
                regLines = ["parser._djCur = __dj_ptr", "try parser.skipValue()", "__dj_ptr = parser._djCur"]
            } else if let regExpr = regPtrDecodeExpr(p, ptrVar: "__dj_ptr", endVar: "__dj_end") {
                let targetVar = "\(targetPrefix)\(p.index)"
                let needsReleaseGuard =
                    guardNilAssign
                    && (p.typeSyntax == "String" || p.typeSyntax == "String?"
                        || p.typeSyntax == "DirectStr" || p.typeSyntax == "DirectStr?")
                var rl: [String]
                if needsReleaseGuard {
                    rl = [
                        "let __dj_nv = \(regExpr)",
                        "if \(targetVar) == nil { \(targetVar) = __dj_nv } else { \(targetVar) = __dj_nv }",
                    ]
                } else {
                    rl = ["\(targetVar) = \(regExpr)"]
                }
                if p.storageKind == .optionalWithDefault {
                    rl.append("\(hasPrefix)\(p.index) = true")
                }
                regLines = rl
            } else {
                regLines = ["parser._djCur = __dj_ptr"] + lines + ["__dj_ptr = parser._djCur"]
            }
            return p.allKeys.map {
                TrieEntry(
                    fieldID: p.index,
                    utf8Bytes: Array($0.utf8),
                    emissionLines: lines,
                    regEmissionLines: regLines
                )
            }
        }
    }

    private static func emitFinalizeAssignments(
        properties: [PropertyInfo],
        targetPrefix: String,
        hasPrefix: String,
        indent: String,
        into lines: inout [String]
    ) {
        // Validate all required fields before initializing any `self` stored properties so
        // there are zero throwing paths between `self` assignments (eliminates partial-init ARC copies).
        for p in properties where p.storageKind == .required {
            let v = "\(targetPrefix)\(p.index)"
            lines.append(
                "\(indent)guard let __dj_val\(p.index) = \(v) else { try _DirectJSONRuntime.failMissingField(\"\(escapeForSwiftStringLiteral(p.primaryKey))\") }"
            )
        }
        for p in properties {
            let v = "\(targetPrefix)\(p.index)"
            switch p.storageKind {
            case .required:
                lines.append("\(indent)self.\(p.swiftName) = __dj_val\(p.index)")
            case .optionalNoDefault: lines.append("\(indent)self.\(p.swiftName) = \(v)")
            case .nonOptionalWithDefault:
                lines.append(
                    "\(indent)if let __dj_val\(p.index) = \(v) { self.\(p.swiftName) = __dj_val\(p.index) }"
                )
            case .optionalWithDefault:
                lines.append("\(indent)if \(hasPrefix)\(p.index) { self.\(p.swiftName) = \(v) }")
            case .initializedLet: continue
            }
        }
    }

    private static func emitLiteralStoreLines(
        bytes: [UInt8],
        dstVar: String,
        indent: String,
        into out: inout [String]
    ) {
        let len = bytes.count
        guard len > 0 else { return }
        func u16Hex(_ off: Int) -> String {
            let v = UInt16(bytes[off]) | (UInt16(bytes[off + 1]) << 8)
            return "0x" + String(v, radix: 16, uppercase: true)
        }
        func u32Hex(_ off: Int) -> String {
            let v =
                UInt32(bytes[off]) | (UInt32(bytes[off + 1]) << 8)
                | (UInt32(bytes[off + 2]) << 16) | (UInt32(bytes[off + 3]) << 24)
            return "0x" + String(v, radix: 16, uppercase: true)
        }
        func u64Hex(_ off: Int) -> String {
            let v =
                UInt64(bytes[off]) | (UInt64(bytes[off + 1]) << 8)
                | (UInt64(bytes[off + 2]) << 16) | (UInt64(bytes[off + 3]) << 24)
                | (UInt64(bytes[off + 4]) << 32) | (UInt64(bytes[off + 5]) << 40)
                | (UInt64(bytes[off + 6]) << 48) | (UInt64(bytes[off + 7]) << 56)
            return "0x" + String(v, radix: 16, uppercase: true)
        }
        switch len {
        case 1:
            out.append("\(indent)\(dstVar)[0] = \(formatByteHex(bytes[0]))")
        case 2:
            out.append("\(indent)JSONWriter._djStore2(\(dstVar), 0, \(u16Hex(0)))")
        case 3:
            out.append("\(indent)JSONWriter._djStore2(\(dstVar), 0, \(u16Hex(0)))")
            out.append("\(indent)\(dstVar)[2] = \(formatByteHex(bytes[2]))")
        case 4:
            out.append("\(indent)JSONWriter._djStore4(\(dstVar), 0, \(u32Hex(0)))")
        case 5...7:
            out.append("\(indent)JSONWriter._djStore4(\(dstVar), 0, \(u32Hex(0)))")
            out.append("\(indent)JSONWriter._djStore4(\(dstVar), \(len - 4), \(u32Hex(len - 4)))")
        case 8:
            out.append("\(indent)JSONWriter._djStore8(\(dstVar), 0, \(u64Hex(0)))")
        default:
            var off = 0
            while off + 8 <= len {
                out.append("\(indent)JSONWriter._djStore8(\(dstVar), \(off), \(u64Hex(off)))")
                off += 8
            }
            if off < len {
                let rem = len - off
                if rem == 1 {
                    out.append("\(indent)\(dstVar)[\(off)] = \(formatByteHex(bytes[off]))")
                } else if rem == 2 {
                    out.append("\(indent)JSONWriter._djStore2(\(dstVar), \(off), \(u16Hex(off)))")
                } else if rem == 4 {
                    out.append("\(indent)JSONWriter._djStore4(\(dstVar), \(off), \(u32Hex(off)))")
                } else {
                    out.append(
                        "\(indent)JSONWriter._djStore8(\(dstVar), \(len - 8), \(u64Hex(len - 8)))"
                    )
                }
            }
        }
        out.append("\(indent)\(dstVar) = \(dstVar).advanced(by: \(len))")
    }

    private static func fastEncodeFieldInfo(_ p: PropertyInfo) -> (fixedMax: Int, dynExpr: String?)?
    {
        guard case .standard = p.codingStrategy else { return nil }
        switch p.typeSyntax {
        case "Bool", "Bool?": return (5, nil)
        case "Int", "Int64", "Int?", "Int64?": return (21, nil)
        case "UInt64": return (20, nil)
        case "Double", "Double?": return (26, nil)
        case "String": return (20, "JSONWriter._djFastStringBytes(self.\(p.swiftName))")
        case "String?":
            return (20, "(self.\(p.swiftName).map { JSONWriter._djFastStringBytes($0) } ?? 0)")
        case "DirectStr": return (26, "self.\(p.swiftName).utf8Count")
        case "DirectStr?": return (26, "(self.\(p.swiftName)?.utf8Count ?? 0)")
        default: return nil
        }
    }

    private static func generateStructEncodeMethod(
        properties: [PropertyInfo],
        accessPrefix: String,
        canBeInlinable: Bool = false
    ) -> String {
        let inlinableLine = canBeInlinable ? "    @inlinable\n" : ""
        if properties.isEmpty {
            return """
                \(inlinableLine)    @inline(__always)
                    \(accessPrefix)nonisolated static var _directJSONStaticSize: Int { 2 }

                \(inlinableLine)    @inline(__always)
                    \(accessPrefix)nonisolated func encode(to writer: inout JSONWriter) throws(DirectJSONError) {
                        writer.writeStaticBytes("{}")
                    }
                """
        }
        var staticFixedBytes = 1
        var staticTerms: [String] = []
        var dynTerms: [String] = []
        for (i, p) in properties.enumerated() {
            let chunk = "\(i == 0 ? "{" : ",")\"\(escapeForJSONString(p.primaryKey))\":"
            staticFixedBytes += chunk.utf8.count
            switch p.codingStrategy {
            case .standard:
                if p.typeSyntax.isEmpty {
                    staticFixedBytes += 32
                } else {
                    staticTerms.append("(\(p.typeSyntax))._directJSONStaticSize")
                }
                dynTerms.append("self.\(p.swiftName)._directJSONEstimatedSize")
            case .date(let s): staticFixedBytes += (s == .iso8601 ? 26 : 16)
            case .data:
                staticFixedBytes += 64
                dynTerms.append("self.\(p.swiftName)._directJSONEstimatedSize")
            case .transform: staticFixedBytes += 32
            }
        }

        var lines: [String] = []
        if canBeInlinable { lines.append("    @inlinable") }
        lines.append("    @inline(__always)")
        lines.append("    \(accessPrefix)nonisolated static var _directJSONStaticSize: Int {")
        if staticTerms.isEmpty {
            lines.append("        \(staticFixedBytes)")
        } else {
            lines.append("        var __dj_size = \(staticFixedBytes)")
            staticTerms.forEach { lines.append("        __dj_size &+= \($0)") }
            lines.append("        return __dj_size")
        }
        lines.append("    }")
        if !dynTerms.isEmpty {
            lines.append("")
            if canBeInlinable { lines.append("    @inlinable") }
            lines.append(contentsOf: [
                "    @inline(__always)",
                "    \(accessPrefix)nonisolated var _directJSONEstimatedSize: Int {",
                "        var __dj_size = \(staticFixedBytes)",
            ])
            dynTerms.forEach { lines.append("        __dj_size &+= \($0)") }
            lines.append(contentsOf: ["        return __dj_size", "    }"])
        }
        lines.append("")
        if canBeInlinable { lines.append("    @inlinable") }
        if properties.count <= 16 { lines.append("    @inline(__always)") }
        lines.append(
            "    \(accessPrefix)nonisolated func encode(to writer: inout JSONWriter) throws(DirectJSONError) {"
        )

        // Compute total upper-bound capacity for all fast fields + all key literals + closing '}'
        var fastReserveFixed = 1  // closing '}'
        var fastReserveDyn: [String] = []
        var hasAnyFastField = false
        for (i, p) in properties.enumerated() {
            let chunk = "\(i == 0 ? "{" : ",")\"\(escapeForJSONString(p.primaryKey))\":"
            fastReserveFixed += chunk.utf8.count
            if let info = fastEncodeFieldInfo(p) {
                hasAnyFastField = true
                fastReserveFixed += info.fixedMax
                if let d = info.dynExpr { fastReserveDyn.append(d) }
            }
        }

        if hasAnyFastField {
            if fastReserveDyn.isEmpty {
                lines.append("        let __dj_cap = \(fastReserveFixed)")
            } else {
                lines.append("        var __dj_cap = \(fastReserveFixed)")
                for d in fastReserveDyn {
                    lines.append("        __dj_cap &+= \(d)")
                }
            }
            lines.append("        var __dj_dst = writer._djBeginUnchecked(__dj_cap)")
            for (i, p) in properties.enumerated() {
                let chunk = "\(i == 0 ? "{" : ",")\"\(escapeForJSONString(p.primaryKey))\":"
                emitLiteralStoreLines(
                    bytes: Array(chunk.utf8),
                    dstVar: "__dj_dst",
                    indent: "        ",
                    into: &lines
                )
                if fastEncodeFieldInfo(p) != nil {
                    switch p.typeSyntax {
                    case "Bool":
                        lines.append(
                            "        __dj_dst = JSONWriter._djWriteBoolUnchecked(self.\(p.swiftName), to: __dj_dst)"
                        )
                    case "Bool?":
                        lines.append(
                            "        if let __dj_b = self.\(p.swiftName) { __dj_dst = JSONWriter._djWriteBoolUnchecked(__dj_b, to: __dj_dst) } else { __dj_dst = JSONWriter._djWriteNullUnchecked(__dj_dst) }"
                        )
                    case "Int":
                        lines.append(
                            "        __dj_dst = _djWriteInt64Unchecked(Int64(self.\(p.swiftName)), to: __dj_dst)"
                        )
                    case "Int?":
                        lines.append(
                            "        if let __dj_i = self.\(p.swiftName) { __dj_dst = _djWriteInt64Unchecked(Int64(__dj_i), to: __dj_dst) } else { __dj_dst = JSONWriter._djWriteNullUnchecked(__dj_dst) }"
                        )
                    case "Int64":
                        lines.append(
                            "        __dj_dst = _djWriteInt64Unchecked(self.\(p.swiftName), to: __dj_dst)"
                        )
                    case "Int64?":
                        lines.append(
                            "        if let __dj_i = self.\(p.swiftName) { __dj_dst = _djWriteInt64Unchecked(__dj_i, to: __dj_dst) } else { __dj_dst = JSONWriter._djWriteNullUnchecked(__dj_dst) }"
                        )
                    case "UInt64":
                        lines.append(
                            "        __dj_dst = _djWriteUInt64Unchecked(self.\(p.swiftName), to: __dj_dst)"
                        )
                    case "Double":
                        lines.append(
                            "        try writer._djWriteDoubleInto(self.\(p.swiftName), dst: &__dj_dst)"
                        )
                    case "Double?":
                        lines.append(
                            "        if let __dj_d = self.\(p.swiftName) { try writer._djWriteDoubleInto(__dj_d, dst: &__dj_dst) } else { __dj_dst = JSONWriter._djWriteNullUnchecked(__dj_dst) }"
                        )
                    case "String":
                        lines.append(
                            "        writer._djWriteStringInto(self.\(p.swiftName), dst: &__dj_dst, remainingReserve: __dj_cap)"
                        )
                    case "String?":
                        lines.append(
                            "        if let __dj_s = self.\(p.swiftName) { writer._djWriteStringInto(__dj_s, dst: &__dj_dst, remainingReserve: __dj_cap) } else { __dj_dst = JSONWriter._djWriteNullUnchecked(__dj_dst) }"
                        )
                    case "DirectStr":
                        lines.append(
                            "        self.\(p.swiftName)._djWriteInto(writer: &writer, dst: &__dj_dst, remainingReserve: __dj_cap)"
                        )
                    case "DirectStr?":
                        lines.append(
                            "        if let __dj_s = self.\(p.swiftName) { __dj_s._djWriteInto(writer: &writer, dst: &__dj_dst, remainingReserve: __dj_cap) } else { __dj_dst = JSONWriter._djWriteNullUnchecked(__dj_dst) }"
                        )
                    default: break
                    }
                } else {
                    lines.append("        writer._djCommitUnchecked(__dj_dst)")
                    lines.append(
                        "        \(p.codingStrategy.encodeStatement(valueExpr: "self.\(p.swiftName)", typeSyntax: p.typeSyntax, isOptional: p.isOptional))"
                    )
                    lines.append("        __dj_dst = writer._djBeginUnchecked(__dj_cap)")
                }
            }
            lines.append("        __dj_dst[0] = 0x7D")
            lines.append("        writer._djCommitUnchecked(__dj_dst.advanced(by: 1))")
        } else {
            lines.append("        writer.ensureCapacity(\(staticFixedBytes))")
            for (i, p) in properties.enumerated() {
                let chunk = "\(i == 0 ? "{" : ",")\"\(escapeForJSONString(p.primaryKey))\":"
                lines.append(
                    "        writer.writeStaticBytes(\"\(escapeForSwiftStringLiteral(chunk))\")"
                )
                lines.append(
                    "        \(p.codingStrategy.encodeStatement(valueExpr: "self.\(p.swiftName)", typeSyntax: p.typeSyntax, isOptional: p.isOptional))"
                )
            }
            lines.append("        writer.writeByte(0x7D)")
        }
        lines.append("    }")
        return lines.joined(separator: "\n")
    }

    // MARK: - Enum Support

    private struct LabeledParam {
        let rawLabel: String, varName: String, typeSyntax: String, isOptional: Bool,
            defaultExpr: String?
    }
    private enum EnumParamKind {
        case unit
        case singleUnlabeled(String)
        case labeled([LabeledParam])
    }
    private struct EnumCaseInfo {
        let caseName: String, primaryTag: String, allTags: [String], paramKind: EnumParamKind
    }
    private static let numericRawTypes: Set<String> = [
        "Int", "Int8", "Int16", "Int32", "Int64", "UInt", "UInt8", "UInt16", "UInt32", "UInt64",
        "Double", "Float",
    ]

    private static func generateEnumMembers(
        from enumDecl: EnumDeclSyntax,
        options: MacroOptions,
        accessPrefix: String,
        mode: ExpansionMode,
        isNonEscapable: Bool,
        in context: some MacroExpansionContext
    ) -> (decode: String, encode: String, payloadTypes: [String])? {
        let inherited =
            enumDecl.inheritanceClause?.inheritedTypes.map(\.type.trimmedDescription) ?? []
        if let numRaw = inherited.first(where: {
            numericRawTypes.contains($0.hasPrefix("Swift.") ? String($0.dropFirst(6)) : $0)
        }) {
            for m in enumDecl.memberBlock.members {
                guard let cd = m.decl.as(EnumCaseDeclSyntax.self) else { continue }
                let a = extractAttributes(from: cd.attributes, in: context)
                if a.customPrimaryKey != nil || a.isIgnored || a.dateStrategy != nil
                    || a.dataStrategy != nil || a.transformType != nil
                {
                    context.diagnose(
                        Diagnostic(
                            node: Syntax(cd),
                            message: DirectJSONDiagnostic(
                                "Numeric raw-value enum cases cannot use @JSONKey/@JSONIgnored/@JSONDate/@JSONData/@JSONTransform"
                            )
                        )
                    )
                    return nil
                }
            }
            let dec =
                mode.includesDecode
                ? "    \(accessPrefix)nonisolated init(from parser: inout _DirectJSONParser) throws(DirectJSONError) {\n        parser.skipWhitespace()\n        let __dj_offset = parser.currentOffset\n        guard let __dj_value = Self(rawValue: try (\(numRaw)).init(from: &parser)) else { try _DirectJSONRuntime.failInvalidValue(offset: __dj_offset) }\n        self = __dj_value\n    }"
                : ""
            let enc =
                mode.includesEncode
                ? "    \(accessPrefix)nonisolated func encode(to writer: inout JSONWriter) throws(DirectJSONError) {\n        try _DirectJSONRuntime.encodeValue(self.rawValue, to: &writer)\n    }"
                : ""
            return (dec, enc, [])
        }

        var cases: [EnumCaseInfo] = []
        var seenTags: [String: String] = [:]
        var payloadTypes: [String] = []
        var hasAssociated = false
        var hasError = false

        for m in enumDecl.memberBlock.members {
            guard let cd = m.decl.as(EnumCaseDeclSyntax.self) else { continue }
            let attrs = extractAttributes(from: cd.attributes, in: context)
            if attrs.hasError { hasError = true }
            if attrs.isIgnored {
                context.diagnose(
                    Diagnostic(
                        node: Syntax(cd),
                        message: DirectJSONDiagnostic(
                            "@JSONIgnored cannot be applied to enum cases"
                        )
                    )
                )
                hasError = true
                continue
            }
            if attrs.dateStrategy != nil || attrs.dataStrategy != nil || attrs.transformType != nil
            {
                context.diagnose(
                    Diagnostic(
                        node: Syntax(cd),
                        message: DirectJSONDiagnostic(
                            "@JSONDate, @JSONData, and @JSONTransform are not supported on enum cases"
                        )
                    )
                )
                hasError = true
                continue
            }
            if attrs.customPrimaryKey != nil && cd.elements.count > 1 {
                context.diagnose(
                    Diagnostic(
                        node: Syntax(cd),
                        message: DirectJSONDiagnostic(
                            "@JSONKey cannot be applied to an enum case declaration with multiple elements"
                        )
                    )
                )
                hasError = true
                continue
            }

            for el in cd.elements {
                let caseName = el.name.text
                let rawName = stripBackticks(caseName)
                var defTag = convertKey(rawName, strategy: options.keyStrategy)
                if let lit = el.rawValue?.value.as(StringLiteralExprSyntax.self),
                    let s = extractStaticString(from: lit)
                {
                    defTag = s
                }
                let primaryTag = attrs.customPrimaryKey ?? defTag
                let allTags = [primaryTag] + attrs.aliases.filter { $0 != primaryTag }
                if mode.includesDecode {
                    for t in allTags {
                        if let prev = seenTags[t] {
                            context.diagnose(
                                Diagnostic(
                                    node: Syntax(el),
                                    message: DirectJSONDiagnostic(
                                        "Duplicate JSON tag '\(t)' on case '\(caseName)' (already used by '\(prev)')"
                                    )
                                )
                            )
                            hasError = true
                            break
                        }
                        seenTags[t] = caseName
                    }
                }
                let kind: EnumParamKind
                if let clause = el.parameterClause, !clause.parameters.isEmpty {
                    hasAssociated = true
                    let params = Array(clause.parameters)
                    if params.count == 1
                        && (params[0].firstName == nil || params[0].firstName?.text == "_")
                    {
                        let norm = normalizedTypeSyntax(params[0].type)
                        payloadTypes.append(norm.syntax)
                        kind = .singleUnlabeled(norm.syntax)
                    } else {
                        var labeled: [LabeledParam] = []
                        var seenPK: [String: String] = [:]
                        var ok = true
                        for p in params {
                            guard let lbl = p.firstName, lbl.text != "_" else {
                                context.diagnose(
                                    Diagnostic(
                                        node: Syntax(p),
                                        message: DirectJSONDiagnostic(
                                            "@DirectJSON enum case '\(caseName)' with multiple associated values must label every parameter"
                                        )
                                    )
                                )
                                hasError = true
                                ok = false
                                break
                            }
                            let vn = stripBackticks(lbl.text)
                            let k = convertKey(vn, strategy: options.keyStrategy)
                            if mode.includesDecode {
                                if let prev = seenPK[k] {
                                    context.diagnose(
                                        Diagnostic(
                                            node: Syntax(p),
                                            message: DirectJSONDiagnostic(
                                                "Duplicate JSON key '\(k)' on parameter '\(vn)' of case '\(rawName)' (already used by '\(prev)')"
                                            )
                                        )
                                    )
                                    hasError = true
                                    ok = false
                                    break
                                }
                                seenPK[k] = vn
                            }
                            let norm = normalizedTypeSyntax(p.type)
                            payloadTypes.append(norm.syntax)
                            labeled.append(
                                LabeledParam(
                                    rawLabel: lbl.text,
                                    varName: vn,
                                    typeSyntax: norm.syntax,
                                    isOptional: norm.isOptional,
                                    defaultExpr: p.defaultValue?.value.trimmedDescription
                                )
                            )
                        }
                        guard ok else { continue }
                        kind = .labeled(labeled)
                    }
                } else {
                    kind = .unit
                }
                cases.append(
                    EnumCaseInfo(
                        caseName: caseName,
                        primaryTag: primaryTag,
                        allTags: allTags,
                        paramKind: kind
                    )
                )
            }
        }
        if hasError { return nil }

        let lt = isNonEscapable ? "    @_lifetime(copy parser)\n" : ""
        var dec = ""
        if mode.includesDecode {
            if cases.isEmpty {
                dec =
                    "\(lt)    \(accessPrefix)nonisolated init(from parser: inout _DirectJSONParser) throws(DirectJSONError) {\n        parser.skipWhitespace()\n        try _DirectJSONRuntime.failInvalidValue(offset: parser.currentOffset)\n    }"
            } else if !hasAssociated {
                var lines = [
                    "\(lt)    \(accessPrefix)nonisolated init(from parser: inout _DirectJSONParser) throws(DirectJSONError) {",
                    "        parser.skipWhitespace()",
                    "        let __dj_offset = parser.currentOffset",
                    "        var __dj_key = try parser.readRawKeySlice()",
                    "        if __dj_key.hasEscape { __dj_key = try parser.materializeUnescapedKey(__dj_key) }",
                ]
                let entries = cases.enumerated().flatMap { (ci, c) in
                    c.allTags.map {
                        TrieEntry(
                            fieldID: ci,
                            utf8Bytes: Array($0.utf8),
                            emissionLines: ["self = .\(c.caseName)", "return"],
                            regEmissionLines: ["self = .\(c.caseName)", "return"]
                        )
                    }
                }
                emitTrieDispatch(
                    keyVar: "__dj_key",
                    entries: entries,
                    mismatchLines: ["try _DirectJSONRuntime.failInvalidValue(offset: __dj_offset)"],
                    indent: "        ",
                    into: &lines
                )
                lines.append("        try _DirectJSONRuntime.failInvalidValue(offset: __dj_offset)")
                lines.append("    }")
                dec = lines.joined(separator: "\n")
            } else {
                var lines = [
                    "\(lt)    \(accessPrefix)nonisolated init(from parser: inout _DirectJSONParser) throws(DirectJSONError) {",
                    "        let __dj_lead = parser.peekNonWhitespaceByte()",
                    "        let __dj_offset = parser.currentOffset", "        switch __dj_lead {",
                    "        case 0x22:",
                ]
                let unitCases = cases.filter {
                    if case .unit = $0.paramKind { return true }
                    return false
                }
                if unitCases.isEmpty {
                    lines.append("            _ = try parser.readRawKeySlice()")
                    lines.append(
                        "            try _DirectJSONRuntime.failInvalidValue(offset: __dj_offset)"
                    )
                } else {
                    lines.append("            var __dj_key = try parser.readRawKeySlice()")
                    lines.append(
                        "            if __dj_key.hasEscape { __dj_key = try parser.materializeUnescapedKey(__dj_key) }"
                    )
                    let uEntries = unitCases.enumerated().flatMap { (ci, c) in
                        c.allTags.map {
                            TrieEntry(
                                fieldID: ci,
                                utf8Bytes: Array($0.utf8),
                                emissionLines: ["self = .\(c.caseName)", "return"],
                                regEmissionLines: ["self = .\(c.caseName)", "return"]
                            )
                        }
                    }
                    emitTrieDispatch(
                        keyVar: "__dj_key",
                        entries: uEntries,
                        mismatchLines: [
                            "try _DirectJSONRuntime.failInvalidValue(offset: __dj_offset)"
                        ],
                        indent: "            ",
                        into: &lines
                    )
                    lines.append(
                        "            try _DirectJSONRuntime.failInvalidValue(offset: __dj_offset)"
                    )
                }
                lines.append(contentsOf: [
                    "        case 0x7B:", "            try parser.expectObjectStart()",
                    "            if parser.consumeObjectEndIfPresent() { try _DirectJSONRuntime.failInvalidValue(offset: __dj_offset) }",
                    "            let __dj_tag = try parser.readKeySliceAndColon()",
                ])
                let objEntries = cases.enumerated().flatMap { (ci, c) -> [TrieEntry] in
                    var cLines: [String] = []
                    switch c.paramKind {
                    case .unit:
                        cLines = [
                            "try parser.expectObjectStart()",
                            "guard parser.consumeObjectEndIfPresent() else { try _DirectJSONRuntime.failInvalidValue(offset: parser.currentOffset) }",
                            "self = .\(c.caseName)",
                        ]
                    case .singleUnlabeled(let t):
                        cLines = ["self = .\(c.caseName)(try (\(t)).init(from: &parser))"]
                    case .labeled(let params):
                        cLines.append("try parser.expectObjectStart()")
                        var fEntries: [TrieEntry] = []
                        for (idx, p) in params.enumerated() {
                            cLines.append(
                                "var __dj_p\(idx): \(p.isOptional && p.defaultExpr == nil ? p.typeSyntax : "(\(p.typeSyntax))?") = nil"
                            )
                            fEntries.append(
                                TrieEntry(
                                    fieldID: idx,
                                    utf8Bytes: Array(
                                        convertKey(p.varName, strategy: options.keyStrategy).utf8
                                    ),
                                    emissionLines: [
                                        "__dj_p\(idx) = try (\(p.typeSyntax)).init(from: &parser)"
                                    ],
                                    regEmissionLines: [
                                        "parser._djCur = __dj_ptr",
                                        "__dj_p\(idx) = try (\(p.typeSyntax)).init(from: &parser)",
                                        "__dj_ptr = parser._djCur",
                                    ]
                                )
                            )
                        }
                        cLines.append("if !parser.consumeObjectEndIfPresent() {")
                        if canUseDirectCurTrie(fEntries) {
                            cLines.append("    try parser.prepareKeyStart()")
                        }
                        emitGeneralObjectLoop(
                            entries: fEntries,
                            unknownKeys: options.unknownKeys,
                            indent: "    ",
                            into: &cLines
                        )
                        cLines.append("}")
                        var args: [String] = []
                        for (idx, p) in params.enumerated() {
                            if p.isOptional && p.defaultExpr == nil {
                                args.append("\(p.varName): __dj_p\(idx)")
                            } else if let def = p.defaultExpr {
                                cLines.append(
                                    "let __dj_val\(idx): \(p.typeSyntax); if let __dj_u\(idx) = __dj_p\(idx) { __dj_val\(idx) = __dj_u\(idx) } else { __dj_val\(idx) = \(def) }"
                                )
                                args.append("\(p.varName): __dj_val\(idx)")
                            } else {
                                cLines.append(
                                    "guard let __dj_val\(idx) = __dj_p\(idx) else { try _DirectJSONRuntime.failMissingField(\"\(escapeForSwiftStringLiteral(convertKey(p.varName, strategy: options.keyStrategy)))\") }"
                                )
                                args.append("\(p.varName): __dj_val\(idx)")
                            }
                        }
                        cLines.append("self = .\(c.caseName)(\(args.joined(separator: ", ")))")
                    }
                    return c.allTags.map {
                        TrieEntry(
                            fieldID: ci,
                            utf8Bytes: Array($0.utf8),
                            emissionLines: cLines,
                            regEmissionLines: cLines
                        )
                    }
                }
                emitTrieDispatch(
                    keyVar: "__dj_tag",
                    entries: objEntries,
                    mismatchLines: ["try _DirectJSONRuntime.failInvalidValue(offset: __dj_offset)"],
                    indent: "            ",
                    into: &lines
                )
                lines.append(contentsOf: [
                    "            guard parser.consumeObjectEndIfPresent() else { try _DirectJSONRuntime.failInvalidValue(offset: parser.currentOffset) }",
                    "        default:",
                    "            if parser.remainingBytes == 0 { throw .unexpectedEOF }",
                    "            try _DirectJSONRuntime.failInvalidValue(offset: __dj_offset)",
                    "        }", "    }",
                ])
                dec = lines.joined(separator: "\n")
            }
        }

        var enc = ""
        if mode.includesEncode {
            if cases.isEmpty {
                enc =
                    "    \(accessPrefix)nonisolated func encode(to writer: inout JSONWriter) throws(DirectJSONError) {}"
            } else {
                var lines = [
                    "    \(accessPrefix)nonisolated func encode(to writer: inout JSONWriter) throws(DirectJSONError) {",
                    "        switch self {",
                ]
                for c in cases {
                    let escTag = escapeForJSONString(c.primaryTag)
                    switch c.paramKind {
                    case .unit:
                        lines.append(
                            "        case .\(c.caseName): writer.writeStaticBytes(\"\(escapeForSwiftStringLiteral("\"\(escTag)\""))\")"
                        )
                    case .singleUnlabeled:
                        lines.append("        case let .\(c.caseName)(__dj_v0):")
                        lines.append(
                            "            writer.writeStaticBytes(\"\(escapeForSwiftStringLiteral("{\"\(escTag)\":"))\")"
                        )
                        lines.append(
                            "            try _DirectJSONRuntime.encodeValue(__dj_v0, to: &writer)"
                        )
                        lines.append("            writer.writeByte(0x7D)")
                    case .labeled(let params):
                        let binds = params.enumerated().map {
                            "\($0.element.varName): __dj_p\($0.offset)"
                        }.joined(separator: ", ")
                        lines.append("        case let .\(c.caseName)(\(binds)):")
                        for (idx, p) in params.enumerated() {
                            let k = escapeForJSONString(
                                convertKey(p.varName, strategy: options.keyStrategy)
                            )
                            lines.append(
                                "            writer.writeStaticBytes(\"\(escapeForSwiftStringLiteral(idx == 0 ? "{\"\(escTag)\":{\"\(k)\":" : ",\"\(k)\":"))\")"
                            )
                            lines.append(
                                "            try _DirectJSONRuntime.encodeValue(__dj_p\(idx), to: &writer)"
                            )
                        }
                        lines.append("            writer.writeStaticBytes(\"}}\")")
                    }
                }
                lines.append("        }")
                lines.append("    }")
                enc = lines.joined(separator: "\n")
            }
        }
        return (dec, enc, payloadTypes)
    }

    // MARK: - Shared Trie & SWAR Helpers

    private static func canUseDirectCurTrie(_ entries: [TrieEntry]) -> Bool {
        !entries.isEmpty
            && entries.allSatisfy { e in
                e.utf8Bytes.allSatisfy { $0 != 0x22 && $0 != 0x5C && $0 >= 0x20 }
            }
    }

    private static func emitGeneralObjectLoop(
        entries: [TrieEntry],
        unknownKeys: UnknownKeysStrategy,
        indent: String,
        into lines: inout [String]
    ) {
        let bodyIndent = indent + "    "
        let mismatch =
            unknownKeys == .reject
            ? ["try _DirectJSONRuntime.failUnknownKey(offset: __dj_keyOffset)"]
            : ["try parser.skipValue()"]
        if canUseDirectCurTrie(entries) {
            // Invariant: `parser.cur` already points at the opening `"` (`0x22`).
            lines.append("\(indent)var __dj_ptr = parser._djCur")
            lines.append("\(indent)let __dj_end = parser._djEnd")
            lines.append("\(indent)__dj_loop: while true {")
            let minLenWithQuote = entries.map { $0.utf8Bytes.count + 1 }.min()!
            let rootMinRem = minLenWithQuote + 1
            lines.append("\(bodyIndent)if __dj_ptr.distance(to: __dj_end) >= \(rootMinRem) {")
            emitDirectCurTrie(
                entries: entries,
                checkedOffsets: [],
                verifiedRem: rootMinRem,
                indent: bodyIndent + "    ",
                into: &lines
            )
            lines.append("\(bodyIndent)}")
            lines.append("\(bodyIndent)parser._djCur = __dj_ptr")
            if unknownKeys == .reject {
                lines.append("\(bodyIndent)let __dj_keyOffset = parser.currentOffset")
            }
            if unknownKeys == .ignore {
                var knownMask: UInt64 = UInt64(1) << (0x5C - 0x40)
                for e in entries {
                    if let b0 = e.utf8Bytes.first, b0 >= 0x40 && b0 < 0x80 {
                        knownMask |= UInt64(1) << (b0 - 0x40)
                    }
                }
                let maskHex = "0x" + String(knownMask, radix: 16, uppercase: true)
                lines.append(
                    "\(bodyIndent)let __dj_sr = try parser.skipUnknownFieldsLoop(knownFirstByteMask: \(maskHex))"
                )
                lines.append("\(bodyIndent)__dj_ptr = parser._djCur")
                lines.append("\(bodyIndent)if __dj_sr == 0 { break __dj_loop }")
                lines.append("\(bodyIndent)if __dj_sr == 1 { continue __dj_loop }")
                lines.append("\(bodyIndent)let __dj_key = try parser.readFallbackKeyAndColonSlow()")
                lines.append("\(bodyIndent)if __dj_key.hasEscape {")
                lines.append("\(bodyIndent)    __dj_esc: do {")
                emitTrieDispatchSingleExit(
                    keyVar: "__dj_key",
                    entries: entries,
                    breakLabel: "__dj_esc",
                    indent: bodyIndent + "        ",
                    into: &lines
                )
                lines.append("\(bodyIndent)        try parser.skipValueSlow()")
                lines.append("\(bodyIndent)    }")
                lines.append("\(bodyIndent)} else {")
                lines.append("\(bodyIndent)    try parser.skipValueSlow()")
                lines.append("\(bodyIndent)}")
            } else {
                lines.append("\(bodyIndent)let __dj_key = try parser.skipOrReadEscapedKeyAndColon()")
                lines.append("\(bodyIndent)if __dj_key.hasEscape {")
                lines.append("\(bodyIndent)    __dj_esc: do {")
                emitTrieDispatchSingleExit(
                    keyVar: "__dj_key",
                    entries: entries,
                    breakLabel: "__dj_esc",
                    indent: bodyIndent + "        ",
                    into: &lines
                )
                mismatch.forEach { lines.append("\(bodyIndent)        \($0)") }
                lines.append("\(bodyIndent)    }")
                lines.append("\(bodyIndent)} else {")
                mismatch.forEach { lines.append("\(bodyIndent)    \($0)") }
                lines.append("\(bodyIndent)}")
            }
            lines.append("\(bodyIndent)let __dj_more = try parser.advanceToNextKeyOrObjectEnd()")
            lines.append("\(bodyIndent)__dj_ptr = parser._djCur")
            lines.append("\(bodyIndent)if !__dj_more { break __dj_loop }")
            lines.append("\(indent)}")
            lines.append("\(indent)parser._djCur = __dj_ptr")
            return
        }
        lines.append("\(indent)__dj_loop: while true {")
        if unknownKeys == .reject {
            lines.append("\(bodyIndent)parser.skipWhitespace()")
            lines.append("\(bodyIndent)let __dj_keyOffset = parser.currentOffset")
        }
        if entries.isEmpty {
            lines.append("\(bodyIndent)_ = try parser.readKeySliceAndColon()")
            mismatch.forEach { lines.append("\(bodyIndent)\($0)") }
        } else {
            lines.append("\(bodyIndent)let __dj_key = try parser.readKeySliceAndColon()")
            lines.append("\(bodyIndent)__dj_match: do {")
            emitTrieDispatchSingleExit(
                keyVar: "__dj_key",
                entries: entries,
                breakLabel: "__dj_match",
                indent: bodyIndent + "    ",
                into: &lines
            )
            mismatch.forEach { lines.append("\(bodyIndent)    \($0)") }
            lines.append("\(bodyIndent)}")
        }
        lines.append("\(bodyIndent)if !(try parser.expectCommaOrObjectEnd()) { break __dj_loop }")
        lines.append("\(indent)}")
    }

    private static func emitDirectCurTrie(
        entries: [TrieEntry],
        checkedOffsets: Set<Int>,
        verifiedRem: Int,
        indent: String,
        into lines: inout [String]
    ) {
        if entries.count == 1 {
            let e = entries[0]
            let kwq = e.utf8Bytes + [0x22]
            let needRem = kwq.count + 1
            let remCond = needRem > verifiedRem ? "__dj_ptr.distance(to: __dj_end) >= \(needRem)" : nil
            let matchCond: String? =
                checkedOffsets.count == kwq.count
                ? nil
                : swarPtrMatchExpression(
                    bytes: kwq,
                    baseOffset: 1,
                    ptrVar: "__dj_ptr"
                )
            let conds = [remCond, matchCond].compactMap { $0 }
            if conds.isEmpty {
                lines.append(
                    "\(indent)try parser._djConsumeColon(&__dj_ptr, end: __dj_end, offset: \(kwq.count + 1))"
                )
                e.regEmissionLines.forEach { lines.append("\(indent)\($0)") }
                lines.append(
                    "\(indent)if !(try parser._djAdvanceNextKeyOrEnd(&__dj_ptr, end: __dj_end)) { break __dj_loop }"
                )
                lines.append("\(indent)continue __dj_loop")
            } else {
                lines.append("\(indent)if \(conds.joined(separator: " && ")) {")
                lines.append(
                    "\(indent)    try parser._djConsumeColon(&__dj_ptr, end: __dj_end, offset: \(kwq.count + 1))"
                )
                e.regEmissionLines.forEach { lines.append("\(indent)    \($0)") }
                lines.append(
                    "\(indent)    if !(try parser._djAdvanceNextKeyOrEnd(&__dj_ptr, end: __dj_end)) { break __dj_loop }"
                )
                lines.append("\(indent)    continue __dj_loop")
                lines.append("\(indent)}")
            }
            return
        }

        let groupMinLen = entries.map { $0.utf8Bytes.count + 1 }.min()!
        let needRem = groupMinLen + 1
        let innerIndent: String
        let nextVerified: Int
        if needRem > verifiedRem {
            lines.append("\(indent)if __dj_ptr.distance(to: __dj_end) >= \(needRem) {")
            innerIndent = indent + "    "
            nextVerified = needRem
        } else {
            innerIndent = indent
            nextVerified = verifiedRem
        }

        var bestPos = -1
        var bestDistinct = -1
        var pos0Distinct = -1
        for pos in 0..<groupMinLen where !checkedOffsets.contains(pos) {
            let d = Set(entries.map { pos < $0.utf8Bytes.count ? $0.utf8Bytes[pos] : 0x22 }).count
            if pos == 0 { pos0Distinct = d }
            if d > bestDistinct {
                bestDistinct = d
                bestPos = pos
            }
        }
        // Prefer byte 0 at the root when it already achieves near-max fan-out (reduces false-positive
        // collisions with common vowels at byte 1 on unknown keys in sparse payloads).
        if checkedOffsets.isEmpty && pos0Distinct >= 3 && pos0Distinct >= bestDistinct - 1 {
            bestPos = 0
        }
        let groups = Dictionary(grouping: entries) {
            bestPos < $0.utf8Bytes.count ? $0.utf8Bytes[bestPos] : 0x22
        }
        lines.append("\(innerIndent)switch __dj_ptr[\(1 + bestPos)] {")
        let nextChecked = checkedOffsets.union([bestPos])
        for b in groups.keys.sorted() {
            let note = (0x20...0x7E).contains(b) ? " // '\(UnicodeScalar(b))'" : ""
            lines.append("\(innerIndent)case \(formatByteHex(b)):\(note)")
            emitDirectCurTrie(
                entries: groups[b]!,
                checkedOffsets: nextChecked,
                verifiedRem: nextVerified,
                indent: innerIndent + "    ",
                into: &lines
            )
        }
        lines.append("\(innerIndent)default: break")
        lines.append("\(innerIndent)}")

        if needRem > verifiedRem {
            lines.append("\(indent)}")
        }
    }

    private static func emitTrieDispatchSingleExit(
        keyVar: String,
        entries: [TrieEntry],
        breakLabel: String?,
        indent: String,
        into lines: inout [String]
    ) {
        lines.append("\(indent)switch \(keyVar).count {")
        let byLen = Dictionary(grouping: entries, by: \.utf8Bytes.count)
        for len in byLen.keys.sorted() {
            lines.append("\(indent)case \(len):")
            emitBucketMatcherSingleExit(
                keyVar: keyVar,
                entries: byLen[len]!,
                length: len,
                checkedOffsets: [],
                breakLabel: breakLabel,
                indent: indent + "    ",
                into: &lines
            )
        }
        lines.append("\(indent)default: break")
        lines.append("\(indent)}")
    }

    private static func emitBucketMatcherSingleExit(
        keyVar: String,
        entries: [TrieEntry],
        length: Int,
        checkedOffsets: Set<Int>,
        breakLabel: String?,
        indent: String,
        into lines: inout [String]
    ) {
        if entries.count == 1 {
            let e = entries[0]
            if checkedOffsets.count == length {
                e.emissionLines.forEach { lines.append("\(indent)\($0)") }
                if let breakLabel { lines.append("\(indent)break \(breakLabel)") }
                return
            }
            lines.append(
                "\(indent)if \(swarMatchExpression(bytes: e.utf8Bytes, byteMethod: "\(keyVar).byte", matchesPrefix: "\(keyVar).matches")) {"
            )
            e.emissionLines.forEach { lines.append("\(indent)    \($0)") }
            if let breakLabel { lines.append("\(indent)    break \(breakLabel)") }
            lines.append("\(indent)}")
            return
        }
        var bestPos = -1
        var bestDistinct = -1
        for pos in 0..<length where !checkedOffsets.contains(pos) {
            let d = Set(entries.map { $0.utf8Bytes[pos] }).count
            if d > bestDistinct {
                bestDistinct = d
                bestPos = pos
            }
        }
        guard bestPos >= 0 else {
            entries[0].emissionLines.forEach { lines.append("\(indent)\($0)") }
            if let breakLabel { lines.append("\(indent)break \(breakLabel)") }
            return
        }
        let groups = Dictionary(grouping: entries) { $0.utf8Bytes[bestPos] }
        lines.append("\(indent)switch \(keyVar).byte(at: \(bestPos)) {")
        let next = checkedOffsets.union([bestPos])
        for b in groups.keys.sorted() {
            let note = (0x20...0x7E).contains(b) ? " // '\(UnicodeScalar(b))'" : ""
            lines.append("\(indent)case \(formatByteHex(b)):\(note)")
            emitBucketMatcherSingleExit(
                keyVar: keyVar,
                entries: groups[b]!,
                length: length,
                checkedOffsets: next,
                breakLabel: breakLabel,
                indent: indent + "    ",
                into: &lines
            )
        }
        lines.append("\(indent)default: break")
        lines.append("\(indent)}")
    }

    private static func emitTrieDispatch(
        keyVar: String,
        entries: [TrieEntry],
        mismatchLines: [String],
        indent: String,
        into lines: inout [String]
    ) {
        lines.append("\(indent)switch \(keyVar).count {")
        let byLen = Dictionary(grouping: entries, by: \.utf8Bytes.count)
        for len in byLen.keys.sorted() {
            lines.append("\(indent)case \(len):")
            emitBucketMatcher(
                keyVar: keyVar,
                entries: byLen[len]!,
                length: len,
                checkedOffsets: [],
                mismatchLines: mismatchLines,
                indent: indent + "    ",
                into: &lines
            )
        }
        lines.append("\(indent)default:")
        mismatchLines.forEach { lines.append("\(indent)    \($0)") }
        lines.append("\(indent)}")
    }

    private static func emitBucketMatcher(
        keyVar: String,
        entries: [TrieEntry],
        length: Int,
        checkedOffsets: Set<Int>,
        mismatchLines: [String],
        indent: String,
        into lines: inout [String]
    ) {
        if entries.count == 1 {
            let e = entries[0]
            if checkedOffsets.count == length {
                e.emissionLines.forEach { lines.append("\(indent)\($0)") }
                return
            }
            lines.append(
                "\(indent)if \(swarMatchExpression(bytes: e.utf8Bytes, byteMethod: "\(keyVar).byte", matchesPrefix: "\(keyVar).matches")) {"
            )
            e.emissionLines.forEach { lines.append("\(indent)    \($0)") }
            lines.append("\(indent)} else {")
            mismatchLines.forEach { lines.append("\(indent)    \($0)") }
            lines.append("\(indent)}")
            return
        }
        var bestPos = -1
        var bestDistinct = -1
        for pos in 0..<length where !checkedOffsets.contains(pos) {
            let d = Set(entries.map { $0.utf8Bytes[pos] }).count
            if d > bestDistinct {
                bestDistinct = d
                bestPos = pos
            }
        }
        guard bestPos >= 0 else {
            entries[0].emissionLines.forEach { lines.append("\(indent)\($0)") }
            return
        }
        let groups = Dictionary(grouping: entries) { $0.utf8Bytes[bestPos] }
        lines.append("\(indent)switch \(keyVar).byte(at: \(bestPos)) {")
        let next = checkedOffsets.union([bestPos])
        for b in groups.keys.sorted() {
            let note = (0x20...0x7E).contains(b) ? " // '\(UnicodeScalar(b))'" : ""
            lines.append("\(indent)case \(formatByteHex(b)):\(note)")
            emitBucketMatcher(
                keyVar: keyVar,
                entries: groups[b]!,
                length: length,
                checkedOffsets: next,
                mismatchLines: mismatchLines,
                indent: indent + "    ",
                into: &lines
            )
        }
        lines.append("\(indent)default:")
        mismatchLines.forEach { lines.append("\(indent)    \($0)") }
        lines.append("\(indent)}")
    }

    private static func regPtrDecodeExpr(_ p: PropertyInfo, ptrVar: String, endVar: String)
        -> String?
    {
        guard case .standard = p.codingStrategy else { return nil }
        switch p.typeSyntax {
        case "Bool": return "try parser._djParseBool(&\(ptrVar), end: \(endVar))"
        case "Int": return "try parser._djParseInt(&\(ptrVar), end: \(endVar))"
        case "Int64": return "try parser._djParseInt64(&\(ptrVar), end: \(endVar))"
        case "Double": return "try parser._djParseDouble(&\(ptrVar), end: \(endVar))"
        case "String": return "try parser._djParseString(&\(ptrVar), end: \(endVar))"
        case "DirectStr": return "try parser._djParseDirectStr(&\(ptrVar), end: \(endVar))"
        case "JSONStringSlice":
            return "try parser._djParseStringSlice(&\(ptrVar), end: \(endVar))"
        case "Bool?": return "try parser._djParseOptBool(&\(ptrVar), end: \(endVar))"
        case "Int?": return "try parser._djParseOptInt(&\(ptrVar), end: \(endVar))"
        case "Int64?": return "try parser._djParseOptInt64(&\(ptrVar), end: \(endVar))"
        case "Double?": return "try parser._djParseOptDouble(&\(ptrVar), end: \(endVar))"
        case "String?": return "try parser._djParseOptString(&\(ptrVar), end: \(endVar))"
        case "DirectStr?": return "try parser._djParseOptDirectStr(&\(ptrVar), end: \(endVar))"
        case "JSONStringSlice?":
            return "try parser._djParseOptStringSlice(&\(ptrVar), end: \(endVar))"
        default: return nil
        }
    }

    private static func swarPtrMatchExpression(
        bytes: [UInt8],
        baseOffset: Int = 0,
        ptrVar: String
    ) -> String {
        let len = bytes.count
        switch len {
        case 0: return "true"
        case 1: return "\(ptrVar)[\(baseOffset)] == \(formatByteHex(bytes[0]))"
        case 2: return "_djMatches2(\(ptrVar), \(baseOffset), \(formatByteList(bytes[0..<2])))"
        case 3:
            return
                "_djMatches2(\(ptrVar), \(baseOffset), \(formatByteList(bytes[0..<2]))) && \(ptrVar)[\(baseOffset + 2)] == \(formatByteHex(bytes[2]))"
        case 4: return "_djMatches4(\(ptrVar), \(baseOffset), \(formatByteList(bytes[0..<4])))"
        case 5:
            return
                "_djMatches4(\(ptrVar), \(baseOffset), \(formatByteList(bytes[0..<4]))) && \(ptrVar)[\(baseOffset + 4)] == \(formatByteHex(bytes[4]))"
        case 6...7:
            return
                "_djMatches4(\(ptrVar), \(baseOffset), \(formatByteList(bytes[0..<4]))) && _djMatches4(\(ptrVar), \(baseOffset + len - 4), \(formatByteList(bytes[(len - 4)..<len])))"
        case 8: return "_djMatches8(\(ptrVar), \(baseOffset), \(formatByteList(bytes[0..<8])))"
        default:
            var parts: [String] = []
            var off = 0
            while off + 8 <= len {
                parts.append(
                    "_djMatches8(\(ptrVar), \(baseOffset + off), \(formatByteList(bytes[off..<(off + 8)])))"
                )
                off += 8
            }
            if off < len {
                let rem = len - off
                if rem == 1 {
                    parts.append("\(ptrVar)[\(baseOffset + off)] == \(formatByteHex(bytes[off]))")
                } else if rem == 2 {
                    parts.append(
                        "_djMatches2(\(ptrVar), \(baseOffset + off), \(formatByteList(bytes[off..<len])))"
                    )
                } else if rem == 4 {
                    parts.append(
                        "_djMatches4(\(ptrVar), \(baseOffset + off), \(formatByteList(bytes[off..<len])))"
                    )
                } else {
                    parts.append(
                        "_djMatches8(\(ptrVar), \(baseOffset + len - 8), \(formatByteList(bytes[(len - 8)..<len])))"
                    )
                }
            }
            return parts.joined(separator: " && ")
        }
    }

    private static func swarMatchExpression(
        bytes: [UInt8],
        baseOffset: Int = 0,
        byteMethod: String,
        matchesPrefix: String
    ) -> String {
        let len = bytes.count
        switch len {
        case 0: return "true"
        case 1: return "\(byteMethod)(at: \(baseOffset)) == \(formatByteHex(bytes[0]))"
        case 2: return "\(matchesPrefix)2(\(baseOffset), \(formatByteList(bytes[0..<2])))"
        case 3:
            return
                "\(matchesPrefix)2(\(baseOffset), \(formatByteList(bytes[0..<2]))) && \(byteMethod)(at: \(baseOffset + 2)) == \(formatByteHex(bytes[2]))"
        case 4: return "\(matchesPrefix)4(\(baseOffset), \(formatByteList(bytes[0..<4])))"
        case 5:
            return
                "\(matchesPrefix)4(\(baseOffset), \(formatByteList(bytes[0..<4]))) && \(byteMethod)(at: \(baseOffset + 4)) == \(formatByteHex(bytes[4]))"
        case 6...7:
            return
                "\(matchesPrefix)4(\(baseOffset), \(formatByteList(bytes[0..<4]))) && \(matchesPrefix)4(\(baseOffset + len - 4), \(formatByteList(bytes[(len - 4)..<len])))"
        case 8: return "\(matchesPrefix)8(\(baseOffset), \(formatByteList(bytes[0..<8])))"
        default:
            var parts: [String] = []
            var off = 0
            while off + 8 <= len {
                parts.append(
                    "\(matchesPrefix)8(\(baseOffset + off), \(formatByteList(bytes[off..<(off + 8)])))"
                )
                off += 8
            }
            if off < len {
                let rem = len - off
                if rem == 1 {
                    parts.append(
                        "\(byteMethod)(at: \(baseOffset + off)) == \(formatByteHex(bytes[off]))"
                    )
                } else if rem == 2 {
                    parts.append(
                        "\(matchesPrefix)2(\(baseOffset + off), \(formatByteList(bytes[off..<len])))"
                    )
                } else if rem == 4 {
                    parts.append(
                        "\(matchesPrefix)4(\(baseOffset + off), \(formatByteList(bytes[off..<len])))"
                    )
                } else {
                    parts.append(
                        "\(matchesPrefix)8(\(baseOffset + len - 8), \(formatByteList(bytes[(len - 8)..<len])))"
                    )
                }
            }
            return parts.joined(separator: " && ")
        }
    }

    private static func formatByteHex(_ b: UInt8) -> String {
        let h = String(b, radix: 16, uppercase: true)
        return b < 0x10 ? "0x0\(h)" : "0x\(h)"
    }
    private static func formatByteList(_ s: ArraySlice<UInt8>) -> String {
        s.map(formatByteHex).joined(separator: ", ")
    }

    private static func escapeForJSONString(_ str: String) -> String {
        var out = ""
        for sc in str.unicodeScalars {
            switch sc.value {
            case 0x22: out += "\\\""
            case 0x5C: out += "\\\\"
            case 0x08: out += "\\b"
            case 0x0C: out += "\\f"
            case 0x0A: out += "\\n"
            case 0x0D: out += "\\r"
            case 0x09: out += "\\t"
            case 0x00..<0x20:
                let h = String(sc.value, radix: 16)
                out += sc.value < 0x10 ? "\\u000\(h)" : "\\u00\(h)"
            default: out.unicodeScalars.append(sc)
            }
        }
        return out
    }

    private static func escapeForSwiftStringLiteral(_ str: String) -> String {
        var out = ""
        for sc in str.unicodeScalars {
            switch sc.value {
            case 0x5C: out += "\\\\"
            case 0x22: out += "\\\""
            case 0x0A: out += "\\n"
            case 0x0D: out += "\\r"
            case 0x09: out += "\\t"
            case 0x00: out += "\\0"
            case 0x00..<0x20, 0x7F: out += "\\u{\(String(sc.value, radix: 16))}"
            default: out.unicodeScalars.append(sc)
            }
        }
        return out
    }
}
