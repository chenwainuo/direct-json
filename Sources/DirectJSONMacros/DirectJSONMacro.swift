import SwiftDiagnostics
import SwiftSyntax
import SwiftSyntaxBuilder
import SwiftSyntaxMacros

struct DirectJSONDiagnostic: DiagnosticMessage, Error {
    let message: String
    let diagnosticID: MessageID
    let severity: DiagnosticSeverity

    init(_ message: String, id: String = "directjson-macro", severity: DiagnosticSeverity = .error) {
        self.message = message
        self.diagnosticID = MessageID(domain: "DirectJSONMacros", id: id)
        self.severity = severity
    }
}

func extractStaticString(from literal: StringLiteralExprSyntax) -> String? {
    let poundCount = literal.openingPounds?.text.count ?? 0
    var result = ""
    for segment in literal.segments {
        guard case let .stringSegment(textSegment) = segment else {
            return nil
        }
        let raw = textSegment.content.text
        var idx = raw.startIndex
        while idx < raw.endIndex {
            let ch = raw[idx]
            guard ch == "\\" else {
                result.append(ch)
                idx = raw.index(after: idx)
                continue
            }
            var afterPounds = raw.index(after: idx)
            var matchedPounds = 0
            while matchedPounds < poundCount && afterPounds < raw.endIndex && raw[afterPounds] == "#" {
                afterPounds = raw.index(after: afterPounds)
                matchedPounds += 1
            }
            guard matchedPounds == poundCount, afterPounds < raw.endIndex else {
                result.append("\\")
                idx = raw.index(after: idx)
                continue
            }
            switch raw[afterPounds] {
            case "\\":
                result.append("\\")
                idx = raw.index(after: afterPounds)
            case "\"":
                result.append("\"")
                idx = raw.index(after: afterPounds)
            case "'":
                result.append("'")
                idx = raw.index(after: afterPounds)
            case "n":
                result.append("\n")
                idx = raw.index(after: afterPounds)
            case "r":
                result.append("\r")
                idx = raw.index(after: afterPounds)
            case "t":
                result.append("\t")
                idx = raw.index(after: afterPounds)
            case "0":
                result.append("\0")
                idx = raw.index(after: afterPounds)
            case "u":
                let braceOpen = raw.index(after: afterPounds)
                if braceOpen < raw.endIndex, raw[braceOpen] == "{",
                   let braceClose = raw[raw.index(after: braceOpen)...].firstIndex(of: "}") {
                    let hex = String(raw[raw.index(after: braceOpen)..<braceClose])
                    if let scalarVal = UInt32(hex, radix: 16), let scalar = Unicode.Scalar(scalarVal) {
                        result.unicodeScalars.append(scalar)
                        idx = raw.index(after: braceClose)
                        continue
                    }
                }
                result.append("\\")
                idx = raw.index(after: idx)
            default:
                if poundCount == 0 {
                    result.append("\\")
                    result.append(raw[afterPounds])
                    idx = raw.index(after: afterPounds)
                } else {
                    result.append("\\")
                    idx = raw.index(after: idx)
                }
            }
        }
    }
    return result
}

public struct DirectJSONViewMacro: ExtensionMacro {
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
        case codable
        case decodeOnly
        case encodeOnly
        case viewDecodeOnly

        var includesDecode: Bool {
            self != .encodeOnly
        }

        var includesEncode: Bool {
            self == .codable || self == .encodeOnly
        }

        var requiresEscapable: Bool {
            self == .codable || self == .decodeOnly
        }
    }

    enum KeyStrategy {
        case useDefaultKeys
        case snakeCase
        case kebabCase
        case screamingSnakeCase
        case pascalCase
    }

    enum UnknownKeysStrategy {
        case ignore
        case reject
    }

    enum DateStrategy {
        case iso8601
        case secondsSince1970
        case millisecondsSince1970
    }

    enum DataStrategy {
        case base64
    }

    enum CodingStrategy {
        case standard
        case date(DateStrategy)
        case data(DataStrategy)
        case transform(String)

        func decodeStatements(
            targetVar: String,
            declareLet: Bool,
            typeSyntax: String,
            isOptional: Bool
        ) -> [String] {
            switch self {
            case let .transform(typeName):
                if declareLet {
                    return [
                        "let \(targetVar): \(typeSyntax)",
                        "do { var _tmp: (\(typeSyntax))? = nil; try _DirectJSONRuntime.decodeTransform(\(typeName).self, from: &parser, into: &_tmp); \(targetVar) = _tmp! }",
                    ]
                } else {
                    return [
                        "do { var _tmp: (\(typeSyntax))? = nil; try _DirectJSONRuntime.decodeTransform(\(typeName).self, from: &parser, into: &_tmp); \(targetVar) = _tmp! }",
                    ]
                }
            default:
                let expr = decodeExpression(typeSyntax: typeSyntax, isOptional: isOptional)
                return [declareLet ? "let \(targetVar) = \(expr)" : "\(targetVar) = \(expr)"]
            }
        }

        func decodeExpression(typeSyntax: String, isOptional: Bool) -> String {
            switch self {
            case .standard:
                return "try (\(typeSyntax)).init(from: &parser)"
            case let .date(strategy):
                switch (strategy, isOptional) {
                case (.iso8601, false):
                    return "try _DirectJSONRuntime.decodeISO8601Date(from: &parser)"
                case (.iso8601, true):
                    return "try _DirectJSONRuntime.decodeOptionalISO8601Date(from: &parser)"
                case (.secondsSince1970, false):
                    return "try _DirectJSONRuntime.decodeSecondsSince1970Date(from: &parser)"
                case (.secondsSince1970, true):
                    return "try _DirectJSONRuntime.decodeOptionalSecondsSince1970Date(from: &parser)"
                case (.millisecondsSince1970, false):
                    return "try _DirectJSONRuntime.decodeMillisecondsSince1970Date(from: &parser)"
                case (.millisecondsSince1970, true):
                    return "try _DirectJSONRuntime.decodeOptionalMillisecondsSince1970Date(from: &parser)"
                }
            case .data(.base64):
                return isOptional
                    ? "try _DirectJSONRuntime.decodeOptionalBase64Data(from: &parser)"
                    : "try _DirectJSONRuntime.decodeBase64Data(from: &parser)"
            case .transform:
                return "/* transform handled by decodeStatements */"
            }
        }

        func encodeStatement(valueExpr: String, isOptional: Bool) -> String {
            switch self {
            case .standard:
                return "try _DirectJSONRuntime.encodeValue(\(valueExpr), to: &writer)"
            case let .date(strategy):
                switch (strategy, isOptional) {
                case (.iso8601, false):
                    return "try _DirectJSONRuntime.encodeISO8601Date(\(valueExpr), to: &writer)"
                case (.iso8601, true):
                    return "try _DirectJSONRuntime.encodeOptionalISO8601Date(\(valueExpr), to: &writer)"
                case (.secondsSince1970, false):
                    return "try _DirectJSONRuntime.encodeSecondsSince1970Date(\(valueExpr), to: &writer)"
                case (.secondsSince1970, true):
                    return "try _DirectJSONRuntime.encodeOptionalSecondsSince1970Date(\(valueExpr), to: &writer)"
                case (.millisecondsSince1970, false):
                    return "try _DirectJSONRuntime.encodeMillisecondsSince1970Date(\(valueExpr), to: &writer)"
                case (.millisecondsSince1970, true):
                    return "try _DirectJSONRuntime.encodeOptionalMillisecondsSince1970Date(\(valueExpr), to: &writer)"
                }
            case .data(.base64):
                return isOptional
                    ? "_DirectJSONRuntime.encodeOptionalBase64Data(\(valueExpr), to: &writer)"
                    : "_DirectJSONRuntime.encodeBase64Data(\(valueExpr), to: &writer)"
            case let .transform(typeName):
                return "try _DirectJSONRuntime.encodeTransform(\(typeName).self, \(valueExpr), to: &writer)"
            }
        }
    }

    struct MacroOptions {
        var keyStrategy: KeyStrategy = .useDefaultKeys
        var unknownKeys: UnknownKeysStrategy = .ignore
    }

    private enum StorageKind {
        case required
        case optionalNoDefault
        case nonOptionalWithDefault
        case optionalWithDefault
        case initializedLet
    }

    private struct PropertyInfo {
        let swiftName: String
        let varName: String
        let typeSyntax: String
        let primaryKey: String
        let primaryKeyBytes: [UInt8]
        let allKeys: [String]
        let storageKind: StorageKind
        let isOptional: Bool
        let codingStrategy: CodingStrategy
    }

    private struct TrieEntry {
        let utf8Bytes: [UInt8]
        let emissionLines: [String]
    }

    private struct CollectedStruct {
        let properties: [PropertyInfo]
        let ignoredOptionalLets: [String]
        let hasInitializedLet: Bool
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

        let inheritance: String
        if protocols.isEmpty {
            inheritance = ""
        } else {
            inheritance = ": " + protocols.map { $0.trimmedDescription }.joined(separator: ", ")
        }

        if let structDecl = declaration.as(StructDeclSyntax.self) {
            let accessPrefix = accessModifier(for: structDecl.modifiers)
            let collected = try collectProperties(from: structDecl, options: options, mode: mode, in: context)
            if collected.hasError {
                return []
            }

            let membersSource = generateStructMembers(
                collected: collected,
                options: options,
                accessPrefix: accessPrefix,
                mode: mode
            )
            let extensionDecl: DeclSyntax = """
                extension \(type.trimmed)\(raw: inheritance) {
                \(raw: membersSource)
                }
                """
            return extensionDecl.as(ExtensionDeclSyntax.self).map { [$0] } ?? []
        }

        if let enumDecl = declaration.as(EnumDeclSyntax.self) {
            let accessPrefix = accessModifier(for: enumDecl.modifiers)
            guard let membersSource = generateEnumMembers(
                from: enumDecl,
                options: options,
                accessPrefix: accessPrefix,
                mode: mode,
                in: context
            ) else {
                return []
            }
            let extensionDecl: DeclSyntax = """
                extension \(type.trimmed)\(raw: inheritance) {
                \(raw: membersSource)
                }
                """
            return extensionDecl.as(ExtensionDeclSyntax.self).map { [$0] } ?? []
        }

        context.diagnose(
            Diagnostic(
                node: Syntax(declaration),
                message: DirectJSONDiagnostic("@DirectJSON can only be applied to a struct or enum")
            )
        )
        return []
    }

    // MARK: - Option & Key Parsing

    private static func parseMacroOptions(
        from node: AttributeSyntax,
        mode: ExpansionMode,
        in context: some MacroExpansionContext
    ) -> MacroOptions? {
        var options = MacroOptions()
        guard case let .argumentList(arguments) = node.arguments else {
            return options
        }

        for arg in arguments {
            let label = arg.label?.text
            if label == "keys" {
                guard let member = arg.expression.as(MemberAccessExprSyntax.self) else {
                    context.diagnose(
                        Diagnostic(
                            node: Syntax(arg),
                            message: DirectJSONDiagnostic("Expected DirectJSONKeyStrategy case for 'keys:'")
                        )
                    )
                    return nil
                }
                switch member.declName.baseName.text {
                case "useDefaultKeys": options.keyStrategy = .useDefaultKeys
                case "snakeCase": options.keyStrategy = .snakeCase
                case "kebabCase": options.keyStrategy = .kebabCase
                case "screamingSnakeCase": options.keyStrategy = .screamingSnakeCase
                case "pascalCase": options.keyStrategy = .pascalCase
                default:
                    context.diagnose(
                        Diagnostic(
                            node: Syntax(arg),
                            message: DirectJSONDiagnostic("Unknown DirectJSONKeyStrategy '.\(member.declName.baseName.text)'")
                        )
                    )
                    return nil
                }
            } else if label == "unknownKeys" && mode.includesDecode {
                guard let member = arg.expression.as(MemberAccessExprSyntax.self) else {
                    context.diagnose(
                        Diagnostic(
                            node: Syntax(arg),
                            message: DirectJSONDiagnostic("Expected DirectJSONUnknownKeysStrategy case for 'unknownKeys:'")
                        )
                    )
                    return nil
                }
                switch member.declName.baseName.text {
                case "ignore": options.unknownKeys = .ignore
                case "reject": options.unknownKeys = .reject
                default:
                    context.diagnose(
                        Diagnostic(
                            node: Syntax(arg),
                            message: DirectJSONDiagnostic("Unknown DirectJSONUnknownKeysStrategy '.\(member.declName.baseName.text)'")
                        )
                    )
                    return nil
                }
            } else {
                context.diagnose(
                    Diagnostic(
                        node: Syntax(arg),
                        message: DirectJSONDiagnostic("Unknown argument '\(label ?? arg.trimmedDescription)'")
                    )
                )
                return nil
            }
        }
        return options
    }

    private static func convertKey(_ rawName: String, strategy: KeyStrategy) -> String {
        guard strategy != .useDefaultKeys else {
            return rawName
        }
        let words = splitIdentifierWords(rawName)
        guard !words.isEmpty else {
            return rawName
        }
        switch strategy {
        case .useDefaultKeys:
            return rawName
        case .snakeCase:
            return words.map { $0.lowercased() }.joined(separator: "_")
        case .kebabCase:
            return words.map { $0.lowercased() }.joined(separator: "-")
        case .screamingSnakeCase:
            return words.map { $0.uppercased() }.joined(separator: "_")
        case .pascalCase:
            return words.map { word in
                guard let first = word.first else { return "" }
                return String(first).uppercased() + word.dropFirst().lowercased()
            }.joined()
        }
    }

    private static func splitIdentifierWords(_ name: String) -> [String] {
        let chars = Array(name)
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
                let nextIsLower = (i + 1 < chars.count) && chars[i + 1].isLowercase
                if prev.isLowercase || prev.isNumber || (prev.isUppercase && nextIsLower) {
                    words.append(current)
                    current = ""
                }
            }
            current.append(c)
        }
        if !current.isEmpty {
            words.append(current)
        }
        return words
    }

    private static func stripBackticks(_ ident: String) -> String {
        if ident.count >= 2 && ident.hasPrefix("`") && ident.hasSuffix("`") {
            return String(ident.dropFirst().dropLast())
        }
        return ident
    }

    private static func accessModifier(for modifiers: DeclModifierListSyntax) -> String {
        for modifier in modifiers {
            switch modifier.name.tokenKind {
            case .keyword(.public):
                return "public "
            case .keyword(.package):
                return "package "
            default:
                continue
            }
        }
        return ""
    }

    // MARK: - Attribute Extraction Helpers

    private struct FieldAttributes {
        var customPrimaryKey: String?
        var aliases: [String] = []
        var isIgnored: Bool = false
        var dateStrategy: DateStrategy?
        var dataStrategy: DataStrategy?
        var transformType: String?
        var hasError: Bool = false
    }

    private static func extractAttributes(
        from attributes: AttributeListSyntax,
        in context: some MacroExpansionContext
    ) -> FieldAttributes {
        var result = FieldAttributes()
        for element in attributes {
            guard case let .attribute(attr) = element else { continue }
            let name = attr.attributeName.trimmedDescription
            if name == "JSONIgnored" || name.hasSuffix(".JSONIgnored") {
                result.isIgnored = true
            } else if name == "JSONKey" || name.hasSuffix(".JSONKey") {
                if case let .argumentList(arguments) = attr.arguments,
                   let firstArg = arguments.first,
                   firstArg.label == nil,
                   let literal = firstArg.expression.as(StringLiteralExprSyntax.self),
                   let key = extractStaticString(from: literal) {
                    result.customPrimaryKey = key
                    if arguments.count == 2 {
                        let secondArg = arguments[arguments.index(after: arguments.startIndex)]
                        if secondArg.label?.text == "aliases",
                           let arrayExpr = secondArg.expression.as(ArrayExprSyntax.self) {
                            for el in arrayExpr.elements {
                                if let aliasLit = el.expression.as(StringLiteralExprSyntax.self),
                                   let alias = extractStaticString(from: aliasLit) {
                                    result.aliases.append(alias)
                                }
                            }
                        }
                    }
                }
            } else if name == "JSONDate" || name.hasSuffix(".JSONDate") {
                if case let .argumentList(arguments) = attr.arguments,
                   arguments.count == 1,
                   let firstArg = arguments.first,
                   let member = firstArg.expression.as(MemberAccessExprSyntax.self) {
                    switch member.declName.baseName.text {
                    case "iso8601": result.dateStrategy = .iso8601
                    case "secondsSince1970": result.dateStrategy = .secondsSince1970
                    case "millisecondsSince1970": result.dateStrategy = .millisecondsSince1970
                    default: break
                    }
                }
            } else if name == "JSONData" || name.hasSuffix(".JSONData") {
                if case let .argumentList(arguments) = attr.arguments,
                   arguments.count == 1,
                   let firstArg = arguments.first,
                   let member = firstArg.expression.as(MemberAccessExprSyntax.self),
                   member.declName.baseName.text == "base64" {
                    result.dataStrategy = .base64
                }
            } else if name == "JSONTransform" || name.hasSuffix(".JSONTransform") {
                if case let .argumentList(arguments) = attr.arguments,
                   arguments.count == 1,
                   let firstArg = arguments.first,
                   firstArg.label == nil,
                   let member = firstArg.expression.as(MemberAccessExprSyntax.self),
                   member.declName.baseName.text == "self",
                   let base = member.base {
                    result.transformType = base.trimmedDescription
                }
            }
        }
        let strategyCount = (result.dateStrategy != nil ? 1 : 0)
            + (result.dataStrategy != nil ? 1 : 0)
            + (result.transformType != nil ? 1 : 0)
        if strategyCount > 1 {
            context.diagnose(
                Diagnostic(
                    node: Syntax(attributes),
                    message: DirectJSONDiagnostic("Cannot combine @JSONDate, @JSONData, and @JSONTransform on the same property")
                )
            )
            result.hasError = true
        }
        return result
    }

    // MARK: - Struct Collection

    private static func collectProperties(
        from structDecl: StructDeclSyntax,
        options: MacroOptions,
        mode: ExpansionMode,
        in context: some MacroExpansionContext
    ) throws -> CollectedStruct {
        var properties: [PropertyInfo] = []
        var ignoredOptionalLets: [String] = []
        var seenKeys: [String: String] = [:]
        var hasInitializedLet = false
        var hasError = false

        for member in structDecl.memberBlock.members {
            guard let varDecl = member.decl.as(VariableDeclSyntax.self) else {
                continue
            }
            if varDecl.modifiers.contains(where: {
                $0.name.tokenKind == .keyword(.static) || $0.name.tokenKind == .keyword(.class)
            }) {
                continue
            }

            let isLet = varDecl.bindingSpecifier.tokenKind == .keyword(.let)
            let attrs = extractAttributes(from: varDecl.attributes, in: context)
            if attrs.hasError {
                hasError = true
            }

            for binding in varDecl.bindings {
                if isComputedProperty(binding) {
                    continue
                }
                let hasInitializer = binding.initializer != nil

                guard let identPattern = binding.pattern.as(IdentifierPatternSyntax.self) else {
                    context.diagnose(
                        Diagnostic(
                            node: Syntax(binding.pattern),
                            message: DirectJSONDiagnostic("@DirectJSON requires simple identifier property bindings")
                        )
                    )
                    hasError = true
                    continue
                }
                let swiftName = identPattern.identifier.text
                let varName = stripBackticks(swiftName)

                if attrs.isIgnored {
                    if hasInitializer {
                        continue
                    }
                    if let typeAnnotation = binding.typeAnnotation,
                       isSyntacticallyOptional(typeAnnotation.type) {
                        if isLet {
                            ignoredOptionalLets.append(swiftName)
                        }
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

                if isLet && hasInitializer {
                    hasInitializedLet = true
                    let primaryKey = attrs.customPrimaryKey ?? convertKey(varName, strategy: options.keyStrategy)
                    var allKeys: [String] = [primaryKey]
                    for alias in attrs.aliases where alias != primaryKey {
                        allKeys.append(alias)
                    }
                    if mode.includesDecode {
                        var duplicateDetected = false
                        for key in allKeys {
                            if let previousSwiftName = seenKeys[key] {
                                context.diagnose(
                                    Diagnostic(
                                        node: Syntax(varDecl),
                                        message: DirectJSONDiagnostic(
                                            "Duplicate JSON key '\(key)' on '\(swiftName)' (already used by '\(previousSwiftName)')"
                                        )
                                    )
                                )
                                hasError = true
                                duplicateDetected = true
                                break
                            }
                            seenKeys[key] = swiftName
                        }
                        if duplicateDetected {
                            continue
                        }
                    }
                    let typeSyntax = binding.typeAnnotation?.type.trimmedDescription ?? ""
                    let isOptional = binding.typeAnnotation.map { isSyntacticallyOptional($0.type) } ?? false
                    let codingStrategy: CodingStrategy
                    if let dateStrat = attrs.dateStrategy {
                        codingStrategy = .date(dateStrat)
                    } else if let dataStrat = attrs.dataStrategy {
                        codingStrategy = .data(dataStrat)
                    } else if let transformType = attrs.transformType {
                        codingStrategy = .transform(transformType)
                    } else {
                        codingStrategy = .standard
                    }
                    properties.append(
                        PropertyInfo(
                            swiftName: swiftName,
                            varName: varName,
                            typeSyntax: typeSyntax,
                            primaryKey: primaryKey,
                            primaryKeyBytes: Array(primaryKey.utf8),
                            allKeys: allKeys,
                            storageKind: .initializedLet,
                            isOptional: isOptional,
                            codingStrategy: codingStrategy
                        )
                    )
                    continue
                }

                guard let typeAnnotation = binding.typeAnnotation else {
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

                let primaryKey = attrs.customPrimaryKey ?? convertKey(varName, strategy: options.keyStrategy)
                var allKeys: [String] = [primaryKey]
                for alias in attrs.aliases where alias != primaryKey {
                    allKeys.append(alias)
                }

                if mode.includesDecode {
                    var duplicateDetected = false
                    for key in allKeys {
                        if let previousSwiftName = seenKeys[key] {
                            context.diagnose(
                                Diagnostic(
                                    node: Syntax(varDecl),
                                    message: DirectJSONDiagnostic(
                                        "Duplicate JSON key '\(key)' on '\(swiftName)' (already used by '\(previousSwiftName)')"
                                    )
                                )
                            )
                            hasError = true
                            duplicateDetected = true
                            break
                        }
                        seenKeys[key] = swiftName
                    }
                    if duplicateDetected {
                        continue
                    }
                }

                let typeSyntax = typeAnnotation.type.trimmedDescription
                let isOptional = isSyntacticallyOptional(typeAnnotation.type)
                let storageKind: StorageKind = switch (isOptional, hasInitializer) {
                case (false, false): .required
                case (true, false): .optionalNoDefault
                case (false, true): .nonOptionalWithDefault
                case (true, true): .optionalWithDefault
                }

                let codingStrategy: CodingStrategy
                if let dateStrat = attrs.dateStrategy {
                    codingStrategy = .date(dateStrat)
                } else if let dataStrat = attrs.dataStrategy {
                    codingStrategy = .data(dataStrat)
                } else if let transformType = attrs.transformType {
                    codingStrategy = .transform(transformType)
                } else {
                    codingStrategy = .standard
                }

                properties.append(
                    PropertyInfo(
                        swiftName: swiftName,
                        varName: varName,
                        typeSyntax: typeSyntax,
                        primaryKey: primaryKey,
                        primaryKeyBytes: Array(primaryKey.utf8),
                        allKeys: allKeys,
                        storageKind: storageKind,
                        isOptional: isOptional,
                        codingStrategy: codingStrategy
                    )
                )
            }
        }

        return CollectedStruct(
            properties: properties,
            ignoredOptionalLets: ignoredOptionalLets,
            hasInitializedLet: hasInitializedLet,
            hasError: hasError
        )
    }

    private static func isComputedProperty(_ binding: PatternBindingSyntax) -> Bool {
        guard let accessorBlock = binding.accessorBlock else {
            return false
        }
        switch accessorBlock.accessors {
        case .getter:
            return true
        case let .accessors(list):
            for accessor in list {
                switch accessor.accessorSpecifier.tokenKind {
                case .keyword(.willSet), .keyword(.didSet):
                    continue
                default:
                    return true
                }
            }
            return false
        }
    }

    private static func isSyntacticallyOptional(_ type: TypeSyntax) -> Bool {
        if type.is(OptionalTypeSyntax.self) || type.is(ImplicitlyUnwrappedOptionalTypeSyntax.self) {
            return true
        }
        if let ident = type.as(IdentifierTypeSyntax.self),
           ident.name.text == "Optional",
           ident.genericArgumentClause?.arguments.count == 1 {
            return true
        }
        if let member = type.as(MemberTypeSyntax.self),
           member.name.text == "Optional",
           member.genericArgumentClause?.arguments.count == 1 {
            return true
        }
        return false
    }

    // MARK: - Struct Code Generation

    private static func generateStructMembers(
        collected: CollectedStruct,
        options: MacroOptions,
        accessPrefix: String,
        mode: ExpansionMode
    ) -> String {
        let properties = collected.properties
        var sections: [String] = []

        if mode.includesDecode {
            let canUseSpeculative =
                !collected.hasInitializedLet
                && !properties.isEmpty
                && properties.count <= 24
                && properties.allSatisfy { prop in
                    prop.primaryKeyBytes.allSatisfy { $0 != 0x22 && $0 != 0x5C && $0 >= 0x20 }
                }

            if canUseSpeculative {
                sections.append(
                    generateSpeculativeAndFallback(
                        collected: collected,
                        options: options,
                        accessPrefix: accessPrefix
                    )
                )
            } else {
                sections.append(
                    generateDirectLoopInit(
                        collected: collected,
                        options: options,
                        accessPrefix: accessPrefix
                    )
                )
            }
        }

        if mode.includesEncode {
            sections.append(
                generateStructEncodeMethod(
                    properties: properties,
                    accessPrefix: accessPrefix
                )
            )
        }

        if mode.requiresEscapable {
            let checkedProps = properties.filter {
                $0.storageKind != .initializedLet
            }
            if !checkedProps.isEmpty {
                var checkLines: [String] = [
                    "    @inline(__always)",
                    "    private static func _directJSONCheckEscapable() {",
                ]
                for prop in checkedProps {
                    if case .transform = prop.codingStrategy {
                        checkLines.append("        let _esc_\(prop.varName) = _DirectJSONRuntime.assertTransformEscapable((\(prop.typeSyntax)).self)")
                        checkLines.append("        _esc_\(prop.varName).verify()")
                    } else {
                        checkLines.append("        _DirectJSONRuntime.assertEscapable((\(prop.typeSyntax)).self)")
                    }
                }
                checkLines.append("    }")
                sections.append(checkLines.joined(separator: "\n"))
            }
        }

        return sections.joined(separator: "\n\n")
    }

    private static func generateStructEncodeMethod(
        properties: [PropertyInfo],
        accessPrefix: String
    ) -> String {
        var lines: [String] = []
        if properties.isEmpty {
            lines.append("    @inline(__always)")
            lines.append("    \(accessPrefix)static var _directJSONStaticSize: Int { 2 }")
            lines.append("")
            lines.append("    @inline(__always)")
            lines.append("    \(accessPrefix)func encode(to writer: inout JSONWriter) throws(DirectJSONError) {")
            lines.append("        writer.writeStaticBytes(\"{}\")")
            lines.append("    }")
            return lines.joined(separator: "\n")
        }

        var staticFixedBytes = 1 // '}'
        var propStaticTerms: [String] = []
        var propDynamicTerms: [String] = []
        var chunkLines: [String] = []

        for (index, prop) in properties.enumerated() {
            let prefix = index == 0 ? "{" : ","
            let jsonChunk = "\(prefix)\"\(escapeForJSONString(prop.primaryKey))\":"
            staticFixedBytes += jsonChunk.utf8.count

            switch prop.codingStrategy {
            case .standard:
                if prop.typeSyntax.isEmpty {
                    staticFixedBytes += 32
                } else {
                    propStaticTerms.append("(\(prop.typeSyntax))._directJSONStaticSize")
                }
                propDynamicTerms.append("self.\(prop.swiftName)._directJSONEstimatedSize")
            case let .date(strategy):
                staticFixedBytes += (strategy == .iso8601 ? 26 : 16)
            case .data:
                staticFixedBytes += 64
                propDynamicTerms.append("self.\(prop.swiftName)._directJSONEstimatedSize")
            case .transform:
                staticFixedBytes += 32
            }

            chunkLines.append("        writer.writeStaticBytes(\"\(escapeForSwiftStringLiteral(jsonChunk))\")")
            chunkLines.append("        \(prop.codingStrategy.encodeStatement(valueExpr: "self.\(prop.swiftName)", isOptional: prop.isOptional))")
        }

        lines.append("    @inline(__always)")
        lines.append("    \(accessPrefix)static var _directJSONStaticSize: Int {")
        if propStaticTerms.isEmpty {
            lines.append("        \(staticFixedBytes)")
        } else {
            lines.append("        var _size = \(staticFixedBytes)")
            for term in propStaticTerms {
                lines.append("        _size &+= \(term)")
            }
            lines.append("        return _size")
        }
        lines.append("    }")
        if !propDynamicTerms.isEmpty {
            lines.append("")
            lines.append("    @inline(__always)")
            lines.append("    \(accessPrefix)var _directJSONEstimatedSize: Int {")
            lines.append("        var _size = \(staticFixedBytes)")
            for term in propDynamicTerms {
                lines.append("        _size &+= \(term)")
            }
            lines.append("        return _size")
            lines.append("    }")
        }
        lines.append("")
        if properties.count <= 8 {
            lines.append("    @inline(__always)")
        }
        lines.append("    \(accessPrefix)func encode(to writer: inout JSONWriter) throws(DirectJSONError) {")
        lines.append("        writer.ensureCapacity(Self._directJSONStaticSize)")
        lines.append(contentsOf: chunkLines)
        lines.append("        writer.writeByte(0x7D)")
        lines.append("    }")
        return lines.joined(separator: "\n")
    }

    private static func makeTrieEntries(
        properties: [PropertyInfo],
        trackOptionalDefaultHas: Bool
    ) -> [TrieEntry] {
        var entries: [TrieEntry] = []
        for prop in properties {
            let emitLines: [String]
            if prop.storageKind == .initializedLet {
                emitLines = ["try parser.skipValue()"]
            } else {
                var lines = prop.codingStrategy.decodeStatements(
                    targetVar: "_\(prop.varName)",
                    declareLet: false,
                    typeSyntax: prop.typeSyntax,
                    isOptional: prop.isOptional
                )
                if trackOptionalDefaultHas && prop.storageKind == .optionalWithDefault {
                    lines.append("_has_\(prop.varName) = true")
                }
                emitLines = lines
            }
            for key in prop.allKeys {
                entries.append(
                    TrieEntry(
                        utf8Bytes: Array(key.utf8),
                        emissionLines: emitLines
                    )
                )
            }
        }
        return entries
    }

    private static func resumeArgumentList(for props: ArraySlice<PropertyInfo>) -> String {
        var args: [String] = []
        for prop in props {
            args.append("_\(prop.varName): _\(prop.varName)")
            if prop.storageKind == .optionalWithDefault {
                args.append("_has_\(prop.varName): true")
            }
        }
        return args.joined(separator: ", ")
    }

    private static func generateSpeculativeAndFallback(
        collected: CollectedStruct,
        options: MacroOptions,
        accessPrefix: String
    ) -> String {
        let properties = collected.properties
        var lines: [String] = []
        if properties.count <= 8 {
            lines.append("    @inline(__always)")
        }
        lines.append("    \(accessPrefix)init(from parser: inout _DirectJSONParser) throws(DirectJSONError) {")
        lines.append("        try parser.expectObjectStart()")

        for (index, prop) in properties.enumerated() {
            let literalBytes: [UInt8] = [0x22] + prop.primaryKeyBytes + [0x22, 0x3A]
            let len = literalBytes.count
            let matchCond = swarMatchExpression(
                bytes: literalBytes,
                byteMethod: "parser.curByte",
                matchesPrefix: "parser.curMatches"
            )

            if index == 0 {
                lines.append("        guard parser.prepareSpeculativeKey(minLength: \(len)) && \(matchCond) else {")
                lines.append("            self = try Self(_directJSONResume: &parser, _state: 0)")
                lines.append("            return")
                lines.append("        }")
            } else {
                let parsedArgs = resumeArgumentList(for: properties[0..<index])
                lines.append("        guard parser.consumeCommaIfPresent() else {")
                lines.append("            self = try Self(_directJSONResume: &parser, _state: 1, \(parsedArgs))")
                lines.append("            return")
                lines.append("        }")
                lines.append("        guard parser.prepareSpeculativeKey(minLength: \(len)) && \(matchCond) else {")
                lines.append("            self = try Self(_directJSONResume: &parser, _state: 2, \(parsedArgs))")
                lines.append("            return")
                lines.append("        }")
            }
            lines.append("        parser.advanceCur(by: \(len))")
            for stmt in prop.codingStrategy.decodeStatements(
                targetVar: "_\(prop.varName)",
                declareLet: true,
                typeSyntax: prop.typeSyntax,
                isOptional: prop.isOptional
            ) {
                lines.append("        \(stmt)")
            }
        }

        lines.append("        if parser.consumeObjectEndIfPresent() {")
        for ignored in collected.ignoredOptionalLets {
            lines.append("            self.\(ignored) = nil")
        }
        for prop in properties {
            lines.append("            self.\(prop.swiftName) = _\(prop.varName)")
        }
        lines.append("            return")
        lines.append("        }")
        let allParsedArgs = resumeArgumentList(for: properties[...])
        lines.append("        if parser.consumeCommaIfPresent() {")
        lines.append("            self = try Self(_directJSONResume: &parser, _state: 2, \(allParsedArgs))")
        lines.append("            return")
        lines.append("        }")
        lines.append("        self = try Self(_directJSONResume: &parser, _state: 1, \(allParsedArgs))")
        lines.append("    }")
        lines.append("")

        var resumeParams: [String] = [
            "_directJSONResume parser: inout _DirectJSONParser",
            "_state: UInt8",
        ]
        for prop in properties {
            switch prop.storageKind {
            case .required, .nonOptionalWithDefault:
                resumeParams.append("_\(prop.varName): (\(prop.typeSyntax))? = nil")
            case .optionalNoDefault:
                resumeParams.append("_\(prop.varName): \(prop.typeSyntax) = nil")
            case .optionalWithDefault:
                resumeParams.append("_\(prop.varName): \(prop.typeSyntax) = nil")
                resumeParams.append("_has_\(prop.varName): Bool = false")
            case .initializedLet:
                continue
            }
        }
        lines.append("    @inline(never)")
        lines.append("    private init(\(resumeParams.joined(separator: ", "))) throws(DirectJSONError) {")
        for prop in properties {
            switch prop.storageKind {
            case .required, .nonOptionalWithDefault, .optionalNoDefault:
                lines.append("        var _\(prop.varName) = _\(prop.varName)")
            case .optionalWithDefault:
                lines.append("        var _\(prop.varName) = _\(prop.varName)")
                lines.append("        var _has_\(prop.varName) = _has_\(prop.varName)")
            case .initializedLet:
                continue
            }
        }
        lines.append("        var _enterLoop = true")
        lines.append("        if _state == 0 {")
        lines.append("            _enterLoop = !parser.consumeObjectEndIfPresent()")
        lines.append("        } else if _state == 1 {")
        lines.append("            _enterLoop = try parser.expectCommaOrObjectEnd()")
        lines.append("        }")
        lines.append("        if _enterLoop {")
        lines.append("            while true {")
        emitGeneralObjectLoopBody(
            entries: makeTrieEntries(properties: properties, trackOptionalDefaultHas: true),
            unknownKeys: options.unknownKeys,
            indent: "                ",
            into: &lines
        )
        lines.append("            }")
        lines.append("        }")
        emitIgnoredOptionalLetAssignments(collected.ignoredOptionalLets, indent: "        ", into: &lines)
        emitFinalizeAssignments(properties: properties, indent: "        ", into: &lines)
        lines.append("    }")
        return lines.joined(separator: "\n")
    }

    private static func generateDirectLoopInit(
        collected: CollectedStruct,
        options: MacroOptions,
        accessPrefix: String
    ) -> String {
        let properties = collected.properties
        var lines: [String] = []
        lines.append("    \(accessPrefix)init(from parser: inout _DirectJSONParser) throws(DirectJSONError) {")
        lines.append("        try parser.expectObjectStart()")
        emitLocalDeclarations(properties: properties, indent: "        ", into: &lines)
        lines.append("        if !parser.consumeObjectEndIfPresent() {")
        if properties.isEmpty && options.unknownKeys == .reject {
            lines.append("            parser.skipWhitespace()")
            lines.append("            let _keyOffset = parser.currentOffset")
            lines.append("            _ = try parser.readRawKeySlice()")
            lines.append("            try parser.expectColon()")
            lines.append("            try _DirectJSONRuntime.failUnknownKey(offset: _keyOffset)")
        } else {
            lines.append("            while true {")
            emitGeneralObjectLoopBody(
                entries: makeTrieEntries(properties: properties, trackOptionalDefaultHas: true),
                unknownKeys: options.unknownKeys,
                indent: "                ",
                into: &lines
            )
            lines.append("            }")
        }
        lines.append("        }")
        emitIgnoredOptionalLetAssignments(collected.ignoredOptionalLets, indent: "        ", into: &lines)
        emitFinalizeAssignments(properties: properties, indent: "        ", into: &lines)
        lines.append("    }")
        return lines.joined(separator: "\n")
    }

    private static func emitLocalDeclarations(
        properties: [PropertyInfo],
        indent: String,
        into lines: inout [String]
    ) {
        for prop in properties {
            switch prop.storageKind {
            case .required, .nonOptionalWithDefault:
                lines.append("\(indent)var _\(prop.varName): (\(prop.typeSyntax))? = nil")
            case .optionalNoDefault:
                lines.append("\(indent)var _\(prop.varName): \(prop.typeSyntax) = nil")
            case .optionalWithDefault:
                lines.append("\(indent)var _\(prop.varName): \(prop.typeSyntax) = nil")
                lines.append("\(indent)var _has_\(prop.varName) = false")
            case .initializedLet:
                continue
            }
        }
    }

    private static func emitIgnoredOptionalLetAssignments(
        _ ignoredOptionalLets: [String],
        indent: String,
        into lines: inout [String]
    ) {
        for ignored in ignoredOptionalLets {
            lines.append("\(indent)self.\(ignored) = nil")
        }
    }

    private static func emitFinalizeAssignments(
        properties: [PropertyInfo],
        indent: String,
        into lines: inout [String]
    ) {
        for prop in properties {
            switch prop.storageKind {
            case .required:
                let escapedKey = escapeForSwiftStringLiteral(prop.primaryKey)
                lines.append("\(indent)guard let _\(prop.varName) else {")
                lines.append("\(indent)    try _DirectJSONRuntime.failMissingField(\"\(escapedKey)\")")
                lines.append("\(indent)}")
                lines.append("\(indent)self.\(prop.swiftName) = _\(prop.varName)")
            case .optionalNoDefault:
                lines.append("\(indent)self.\(prop.swiftName) = _\(prop.varName)")
            case .nonOptionalWithDefault:
                lines.append("\(indent)if let _\(prop.varName) {")
                lines.append("\(indent)    self.\(prop.swiftName) = _\(prop.varName)")
                lines.append("\(indent)}")
            case .optionalWithDefault:
                lines.append("\(indent)if _has_\(prop.varName) {")
                lines.append("\(indent)    self.\(prop.swiftName) = _\(prop.varName)")
                lines.append("\(indent)}")
            case .initializedLet:
                continue
            }
        }
    }

    // MARK: - Enum Support

    private enum EnumParamKind {
        case unit
        case singleUnlabeled(typeSyntax: String)
        case labeled(params: [(label: String, varName: String, typeSyntax: String, isOptional: Bool)])
    }

    private struct EnumCaseInfo {
        let caseName: String
        let primaryTag: String
        let allTags: [String]
        let paramKind: EnumParamKind
    }

    private static let numericRawTypes: Set<String> = [
        "Int", "Int8", "Int16", "Int32", "Int64",
        "UInt", "UInt8", "UInt16", "UInt32", "UInt64",
        "Double", "Float",
    ]

    private static func generateEnumMembers(
        from enumDecl: EnumDeclSyntax,
        options: MacroOptions,
        accessPrefix: String,
        mode: ExpansionMode,
        in context: some MacroExpansionContext
    ) -> String? {
        let inheritedTypes: [String] = enumDecl.inheritanceClause?.inheritedTypes.map {
            $0.type.trimmedDescription
        } ?? []

        if let numRaw = inheritedTypes.first(where: { typeName in
            let bare = typeName.hasPrefix("Swift.") ? String(typeName.dropFirst(6)) : typeName
            return numericRawTypes.contains(bare)
        }) {
            var sections: [String] = []
            if mode.includesDecode {
                sections.append([
                    "    \(accessPrefix)init(from parser: inout _DirectJSONParser) throws(DirectJSONError) {",
                    "        let _offset = parser.currentOffset",
                    "        let _raw = try (\(numRaw)).init(from: &parser)",
                    "        guard let _value = Self(rawValue: _raw) else {",
                    "            try _DirectJSONRuntime.failInvalidValue(offset: _offset)",
                    "        }",
                    "        self = _value",
                    "    }",
                ].joined(separator: "\n"))
            }
            if mode.includesEncode {
                sections.append([
                    "    \(accessPrefix)func encode(to writer: inout JSONWriter) throws(DirectJSONError) {",
                    "        try _DirectJSONRuntime.encodeValue(self.rawValue, to: &writer)",
                    "    }",
                ].joined(separator: "\n"))
            }
            return sections.joined(separator: "\n\n")
        }

        var cases: [EnumCaseInfo] = []
        var seenTags: [String: String] = [:]
        var hasAssociatedValues = false
        var payloadTypesForEscapability: [String] = []
        var hasError = false

        for member in enumDecl.memberBlock.members {
            guard let caseDecl = member.decl.as(EnumCaseDeclSyntax.self) else { continue }
            let attrs = extractAttributes(from: caseDecl.attributes, in: context)
            if attrs.hasError {
                hasError = true
            }
            if attrs.isIgnored {
                context.diagnose(
                    Diagnostic(
                        node: Syntax(caseDecl),
                        message: DirectJSONDiagnostic("@JSONIgnored cannot be applied to enum cases")
                    )
                )
                hasError = true
                continue
            }

            if attrs.customPrimaryKey != nil && caseDecl.elements.count > 1 {
                context.diagnose(
                    Diagnostic(
                        node: Syntax(caseDecl),
                        message: DirectJSONDiagnostic("@JSONKey cannot be applied to an enum case declaration with multiple elements")
                    )
                )
                hasError = true
                continue
            }

            for element in caseDecl.elements {
                let caseName = element.name.text
                let rawCaseName = stripBackticks(caseName)
                var defaultTag = convertKey(rawCaseName, strategy: options.keyStrategy)
                if let rawValueExpr = element.rawValue?.value.as(StringLiteralExprSyntax.self),
                   let rawStr = extractStaticString(from: rawValueExpr) {
                    defaultTag = rawStr
                }
                let primaryTag = attrs.customPrimaryKey ?? defaultTag
                var allTags = [primaryTag]
                for alias in attrs.aliases where alias != primaryTag {
                    allTags.append(alias)
                }

                if mode.includesDecode {
                    for tag in allTags {
                        if let prev = seenTags[tag] {
                            context.diagnose(
                                Diagnostic(
                                    node: Syntax(element),
                                    message: DirectJSONDiagnostic("Duplicate JSON tag '\(tag)' on case '\(caseName)' (already used by '\(prev)')")
                                )
                            )
                            hasError = true
                            break
                        }
                        seenTags[tag] = caseName
                    }
                }

                let paramKind: EnumParamKind
                if let paramClause = element.parameterClause, !paramClause.parameters.isEmpty {
                    hasAssociatedValues = true
                    let params = Array(paramClause.parameters)
                    if params.count == 1 && (params[0].firstName == nil || params[0].firstName?.text == "_") {
                        let typeSyntax = params[0].type.trimmedDescription
                        payloadTypesForEscapability.append(typeSyntax)
                        paramKind = .singleUnlabeled(typeSyntax: typeSyntax)
                    } else {
                        var labeledParams: [(label: String, varName: String, typeSyntax: String, isOptional: Bool)] = []
                        var seenParamKeys: [String: String] = [:]
                        var validLabeled = true
                        for p in params {
                            guard let labelToken = p.firstName, labelToken.text != "_" else {
                                context.diagnose(
                                    Diagnostic(
                                        node: Syntax(p),
                                        message: DirectJSONDiagnostic("@DirectJSON enum case '\(caseName)' with multiple associated values must label every parameter")
                                    )
                                )
                                hasError = true
                                validLabeled = false
                                break
                            }
                            let labelText = labelToken.text
                            let varName = stripBackticks(labelText)
                            let paramKey = convertKey(varName, strategy: options.keyStrategy)
                            if mode.includesDecode {
                                if let prevLabel = seenParamKeys[paramKey] {
                                    context.diagnose(
                                        Diagnostic(
                                            node: Syntax(p),
                                            message: DirectJSONDiagnostic(
                                                "Duplicate JSON key '\(paramKey)' on parameter '\(varName)' of case '\(rawCaseName)' (already used by '\(prevLabel)')"
                                            )
                                        )
                                    )
                                    hasError = true
                                    validLabeled = false
                                    break
                                }
                                seenParamKeys[paramKey] = varName
                            }
                            let typeSyntax = p.type.trimmedDescription
                            payloadTypesForEscapability.append(typeSyntax)
                            labeledParams.append((
                                label: labelText,
                                varName: varName,
                                typeSyntax: typeSyntax,
                                isOptional: isSyntacticallyOptional(p.type)
                            ))
                        }
                        guard validLabeled else { continue }
                        paramKind = .labeled(params: labeledParams)
                    }
                } else {
                    paramKind = .unit
                }

                cases.append(
                    EnumCaseInfo(
                        caseName: caseName,
                        primaryTag: primaryTag,
                        allTags: allTags,
                        paramKind: paramKind
                    )
                )
            }
        }

        if hasError {
            return nil
        }

        var sections: [String] = []

        if mode.includesDecode {
            if cases.isEmpty {
                sections.append([
                    "    \(accessPrefix)init(from parser: inout _DirectJSONParser) throws(DirectJSONError) {",
                    "        try _DirectJSONRuntime.failInvalidValue(offset: parser.currentOffset)",
                    "    }",
                ].joined(separator: "\n"))
            } else if !hasAssociatedValues {
                var lines: [String] = []
                lines.append("    \(accessPrefix)init(from parser: inout _DirectJSONParser) throws(DirectJSONError) {")
                lines.append("        let _offset = parser.currentOffset")
                lines.append("        var _key = try parser.readRawKeySlice()")
                lines.append("        if _key.hasEscape {")
                lines.append("            _key = try parser.materializeUnescapedKey(_key)")
                lines.append("        }")
                var entries: [TrieEntry] = []
                for c in cases {
                    for tag in c.allTags {
                        entries.append(
                            TrieEntry(
                                utf8Bytes: Array(tag.utf8),
                                emissionLines: [
                                    "self = .\(c.caseName)",
                                    "return",
                                ]
                            )
                        )
                    }
                }
                emitTrieDispatch(
                    keyVar: "_key",
                    entries: entries,
                    mismatchLines: ["try _DirectJSONRuntime.failInvalidValue(offset: _offset)"],
                    indent: "        ",
                    into: &lines
                )
                lines.append("        try _DirectJSONRuntime.failInvalidValue(offset: _offset)")
                lines.append("    }")
                sections.append(lines.joined(separator: "\n"))
            } else {
                var lines: [String] = []
                lines.append("    \(accessPrefix)init(from parser: inout _DirectJSONParser) throws(DirectJSONError) {")
                lines.append("        let _lead = parser.peekNonWhitespaceByte()")
                lines.append("        let _offset = parser.currentOffset")
                lines.append("        switch _lead {")
                lines.append("        case 0x22:")
                let unitCases = cases.filter { if case .unit = $0.paramKind { return true }; return false }
                if unitCases.isEmpty {
                    lines.append("            _ = try parser.readRawKeySlice()")
                    lines.append("            try _DirectJSONRuntime.failInvalidValue(offset: _offset)")
                } else {
                    lines.append("            var _key = try parser.readRawKeySlice()")
                    lines.append("            if _key.hasEscape {")
                    lines.append("                _key = try parser.materializeUnescapedKey(_key)")
                    lines.append("            }")
                    var unitEntries: [TrieEntry] = []
                    for c in unitCases {
                        for tag in c.allTags {
                            unitEntries.append(
                                TrieEntry(
                                    utf8Bytes: Array(tag.utf8),
                                    emissionLines: [
                                        "self = .\(c.caseName)",
                                        "return",
                                    ]
                                )
                            )
                        }
                    }
                    emitTrieDispatch(
                        keyVar: "_key",
                        entries: unitEntries,
                        mismatchLines: ["try _DirectJSONRuntime.failInvalidValue(offset: _offset)"],
                        indent: "            ",
                        into: &lines
                    )
                    lines.append("            try _DirectJSONRuntime.failInvalidValue(offset: _offset)")
                }
                lines.append("        case 0x7B:")
                lines.append("            try parser.expectObjectStart()")
                lines.append("            if parser.consumeObjectEndIfPresent() {")
                lines.append("                try _DirectJSONRuntime.failInvalidValue(offset: _offset)")
                lines.append("            }")
                lines.append("            var _tag = try parser.readRawKeySlice()")
                lines.append("            try parser.expectColon()")
                lines.append("            if _tag.hasEscape {")
                lines.append("                _tag = try parser.materializeUnescapedKey(_tag)")
                lines.append("            }")

                var objEntries: [TrieEntry] = []
                for c in cases {
                    var caseLines: [String] = []
                    switch c.paramKind {
                    case .unit:
                        caseLines.append("try parser.expectObjectStart()")
                        caseLines.append("guard parser.consumeObjectEndIfPresent() else {")
                        caseLines.append("    try _DirectJSONRuntime.failInvalidValue(offset: parser.currentOffset)")
                        caseLines.append("}")
                        caseLines.append("self = .\(c.caseName)")
                    case let .singleUnlabeled(typeSyntax):
                        caseLines.append("let _payload = try (\(typeSyntax)).init(from: &parser)")
                        caseLines.append("self = .\(c.caseName)(_payload)")
                    case let .labeled(params):
                        caseLines.append("try parser.expectObjectStart()")
                        var fieldEntries: [TrieEntry] = []
                        for p in params {
                            caseLines.append("var _p_\(p.varName): (\(p.typeSyntax))? = nil")
                            let keyName = convertKey(p.varName, strategy: options.keyStrategy)
                            fieldEntries.append(
                                TrieEntry(
                                    utf8Bytes: Array(keyName.utf8),
                                    emissionLines: ["_p_\(p.varName) = try (\(p.typeSyntax)).init(from: &parser)"]
                                )
                            )
                        }
                        caseLines.append("if !parser.consumeObjectEndIfPresent() {")
                        caseLines.append("    while true {")
                        emitGeneralObjectLoopBody(
                            entries: fieldEntries,
                            unknownKeys: options.unknownKeys,
                            indent: "        ",
                            into: &caseLines
                        )
                        caseLines.append("    }")
                        caseLines.append("}")
                        var callArgs: [String] = []
                        for p in params {
                            if p.isOptional {
                                caseLines.append("let _val_\(p.varName): \(p.typeSyntax) = _p_\(p.varName) ?? nil")
                            } else {
                                let keyName = escapeForSwiftStringLiteral(convertKey(p.varName, strategy: options.keyStrategy))
                                caseLines.append("guard let _val_\(p.varName) = _p_\(p.varName) else {")
                                caseLines.append("    try _DirectJSONRuntime.failMissingField(\"\(keyName)\")")
                                caseLines.append("}")
                            }
                            callArgs.append("\(p.varName): _val_\(p.varName)")
                        }
                        caseLines.append("self = .\(c.caseName)(\(callArgs.joined(separator: ", ")))")
                    }

                    for tag in c.allTags {
                        objEntries.append(TrieEntry(utf8Bytes: Array(tag.utf8), emissionLines: caseLines))
                    }
                }

                emitTrieDispatch(
                    keyVar: "_tag",
                    entries: objEntries,
                    mismatchLines: ["try _DirectJSONRuntime.failInvalidValue(offset: _offset)"],
                    indent: "            ",
                    into: &lines
                )
                lines.append("            guard parser.consumeObjectEndIfPresent() else {")
                lines.append("                try _DirectJSONRuntime.failInvalidValue(offset: parser.currentOffset)")
                lines.append("            }")
                lines.append("        default:")
                lines.append("            if parser.remainingBytes == 0 {")
                lines.append("                throw .unexpectedEOF")
                lines.append("            }")
                lines.append("            try _DirectJSONRuntime.failInvalidValue(offset: _offset)")
                lines.append("        }")
                lines.append("    }")
                sections.append(lines.joined(separator: "\n"))
            }
        }

        if mode.includesEncode {
            if cases.isEmpty {
                sections.append([
                    "    \(accessPrefix)func encode(to writer: inout JSONWriter) throws(DirectJSONError) {",
                    "    }",
                ].joined(separator: "\n"))
            } else {
                var encLines: [String] = []
                encLines.append("    \(accessPrefix)func encode(to writer: inout JSONWriter) throws(DirectJSONError) {")
                encLines.append("        switch self {")
                for c in cases {
                    let escapedTag = escapeForJSONString(c.primaryTag)
                    switch c.paramKind {
                    case .unit:
                        encLines.append("        case .\(c.caseName):")
                        let jsonStr = "\"\(escapedTag)\""
                        encLines.append("            writer.writeStaticBytes(\"\(escapeForSwiftStringLiteral(jsonStr))\")")
                    case .singleUnlabeled:
                        encLines.append("        case let .\(c.caseName)(_v0):")
                        let prefix = "{\"\(escapedTag)\":"
                        encLines.append("            writer.writeStaticBytes(\"\(escapeForSwiftStringLiteral(prefix))\")")
                        encLines.append("            try _DirectJSONRuntime.encodeValue(_v0, to: &writer)")
                        encLines.append("            writer.writeByte(0x7D)")
                    case let .labeled(params):
                        let bindList = params.enumerated().map { idx, p in "\(p.varName): _p\(idx)" }.joined(separator: ", ")
                        encLines.append("        case let .\(c.caseName)(\(bindList)):")
                        for (idx, p) in params.enumerated() {
                            let keyName = escapeForJSONString(convertKey(p.varName, strategy: options.keyStrategy))
                            let chunk = idx == 0
                                ? "{\"\(escapedTag)\":{\"\(keyName)\":"
                                : ",\"\(keyName)\":"
                            encLines.append("            writer.writeStaticBytes(\"\(escapeForSwiftStringLiteral(chunk))\")")
                            encLines.append("            try _DirectJSONRuntime.encodeValue(_p\(idx), to: &writer)")
                        }
                        encLines.append("            writer.writeStaticBytes(\"}}\")")
                    }
                }
                encLines.append("        }")
                encLines.append("    }")
                sections.append(encLines.joined(separator: "\n"))
            }
        }

        if mode.requiresEscapable && !payloadTypesForEscapability.isEmpty {
            var checkLines: [String] = [
                "    @inline(__always)",
                "    private static func _directJSONCheckEscapable() {",
            ]
            for t in payloadTypesForEscapability {
                checkLines.append("        _DirectJSONRuntime.assertEscapable((\(t)).self)")
            }
            checkLines.append("    }")
            sections.append(checkLines.joined(separator: "\n"))
        }

        return sections.joined(separator: "\n\n")
    }

    // MARK: - Shared Trie & Loop Emitters

    private static func emitGeneralObjectLoopBody(
        entries: [TrieEntry],
        unknownKeys: UnknownKeysStrategy,
        indent: String,
        into lines: inout [String]
    ) {
        let mismatchLines: [String] = switch unknownKeys {
        case .ignore:
            ["try parser.skipValue()"]
        case .reject:
            ["try _DirectJSONRuntime.failUnknownKey(offset: _keyOffset)"]
        }

        if unknownKeys == .reject {
            lines.append("\(indent)parser.skipWhitespace()")
            lines.append("\(indent)let _keyOffset = parser.currentOffset")
        }

        if entries.isEmpty {
            lines.append("\(indent)_ = try parser.readKeySliceAndColon()")
            for line in mismatchLines {
                lines.append("\(indent)\(line)")
            }
        } else {
            lines.append("\(indent)let _key = try parser.readKeySliceAndColon()")
            emitTrieDispatch(
                keyVar: "_key",
                entries: entries,
                mismatchLines: mismatchLines,
                indent: indent,
                into: &lines
            )
        }

        lines.append("\(indent)if parser.consumeObjectEndIfPresent() { break }")
        lines.append("\(indent)try parser.expectComma()")
    }

    private static func emitTrieDispatch(
        keyVar: String,
        entries: [TrieEntry],
        mismatchLines: [String],
        indent: String,
        into lines: inout [String]
    ) {
        lines.append("\(indent)switch \(keyVar).count {")
        let byLength = Dictionary(grouping: entries, by: { $0.utf8Bytes.count })
        for length in byLength.keys.sorted() {
            let bucket = byLength[length]!
            lines.append("\(indent)case \(length):")
            emitBucketMatcher(
                keyVar: keyVar,
                entries: bucket,
                length: length,
                checkedOffsets: [],
                mismatchLines: mismatchLines,
                indent: indent + "    ",
                into: &lines
            )
        }
        lines.append("\(indent)default:")
        for line in mismatchLines {
            lines.append("\(indent)    \(line)")
        }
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
            let entry = entries[0]
            if checkedOffsets.count == length {
                for line in entry.emissionLines {
                    lines.append("\(indent)\(line)")
                }
            } else {
                let cond = swarMatchExpression(
                    bytes: entry.utf8Bytes,
                    byteMethod: "\(keyVar).byte",
                    matchesPrefix: "\(keyVar).matches"
                )
                lines.append("\(indent)if \(cond) {")
                for line in entry.emissionLines {
                    lines.append("\(indent)    \(line)")
                }
                lines.append("\(indent)} else {")
                for line in mismatchLines {
                    lines.append("\(indent)    \(line)")
                }
                lines.append("\(indent)}")
            }
            return
        }

        var bestPos = -1
        var bestDistinct = -1
        for pos in 0..<length where !checkedOffsets.contains(pos) {
            let distinct = Set(entries.map { $0.utf8Bytes[pos] }).count
            if distinct > bestDistinct {
                bestDistinct = distinct
                bestPos = pos
            }
        }

        guard bestPos >= 0 else {
            for line in entries[0].emissionLines {
                lines.append("\(indent)\(line)")
            }
            return
        }

        let groups = Dictionary(grouping: entries, by: { $0.utf8Bytes[bestPos] })
        lines.append("\(indent)switch \(keyVar).byte(at: \(bestPos)) {")
        let nextChecked = checkedOffsets.union([bestPos])
        for byte in groups.keys.sorted() {
            let subGroup = groups[byte]!
            let asciiNote = (0x20...0x7E).contains(byte) ? " // '\(UnicodeScalar(byte))'" : ""
            lines.append("\(indent)case \(formatByteHex(byte)):\(asciiNote)")
            emitBucketMatcher(
                keyVar: keyVar,
                entries: subGroup,
                length: length,
                checkedOffsets: nextChecked,
                mismatchLines: mismatchLines,
                indent: indent + "    ",
                into: &lines
            )
        }
        lines.append("\(indent)default:")
        for line in mismatchLines {
            lines.append("\(indent)    \(line)")
        }
        lines.append("\(indent)}")
    }

    private static func swarMatchExpression(
        bytes: [UInt8],
        byteMethod: String,
        matchesPrefix: String
    ) -> String {
        let len = bytes.count
        switch len {
        case 0:
            return "true"
        case 1:
            return "\(byteMethod)(at: 0) == \(formatByteHex(bytes[0]))"
        case 2:
            return "\(matchesPrefix)2(0, \(formatByteList(bytes[0..<2])))"
        case 3:
            return "\(matchesPrefix)2(0, \(formatByteList(bytes[0..<2]))) && \(byteMethod)(at: 2) == \(formatByteHex(bytes[2]))"
        case 4:
            return "\(matchesPrefix)4(0, \(formatByteList(bytes[0..<4])))"
        case 5:
            return "\(matchesPrefix)4(0, \(formatByteList(bytes[0..<4]))) && \(byteMethod)(at: 4) == \(formatByteHex(bytes[4]))"
        case 6...7:
            let head = "\(matchesPrefix)4(0, \(formatByteList(bytes[0..<4])))"
            let tailOffset = len - 4
            let tail = "\(matchesPrefix)4(\(tailOffset), \(formatByteList(bytes[tailOffset..<len])))"
            return "\(head) && \(tail)"
        case 8:
            return "\(matchesPrefix)8(0, \(formatByteList(bytes[0..<8])))"
        default:
            var parts: [String] = []
            var offset = 0
            while offset + 8 <= len {
                parts.append("\(matchesPrefix)8(\(offset), \(formatByteList(bytes[offset..<(offset + 8)])))")
                offset += 8
            }
            if offset < len {
                let rem = len - offset
                switch rem {
                case 1:
                    parts.append("\(byteMethod)(at: \(offset)) == \(formatByteHex(bytes[offset]))")
                case 2:
                    parts.append("\(matchesPrefix)2(\(offset), \(formatByteList(bytes[offset..<len])))")
                case 4:
                    parts.append("\(matchesPrefix)4(\(offset), \(formatByteList(bytes[offset..<len])))")
                default:
                    let tailOffset = len - 8
                    parts.append("\(matchesPrefix)8(\(tailOffset), \(formatByteList(bytes[tailOffset..<len])))")
                }
            }
            return parts.joined(separator: " && ")
        }
    }

    private static func formatByteHex(_ byte: UInt8) -> String {
        let hex = String(byte, radix: 16, uppercase: true)
        return byte < 0x10 ? "0x0\(hex)" : "0x\(hex)"
    }

    private static func formatByteList(_ slice: ArraySlice<UInt8>) -> String {
        slice.map(formatByteHex).joined(separator: ", ")
    }

    private static func escapeForJSONString(_ str: String) -> String {
        var utf8Out = ""
        for scalar in str.unicodeScalars {
            let val = scalar.value
            switch val {
            case 0x22: utf8Out += "\\\""
            case 0x5C: utf8Out += "\\\\"
            case 0x08: utf8Out += "\\b"
            case 0x0C: utf8Out += "\\f"
            case 0x0A: utf8Out += "\\n"
            case 0x0D: utf8Out += "\\r"
            case 0x09: utf8Out += "\\t"
            case 0x00..<0x20:
                let hex = String(val, radix: 16, uppercase: false)
                utf8Out += val < 0x10 ? "\\u000\(hex)" : "\\u00\(hex)"
            default:
                utf8Out.unicodeScalars.append(scalar)
            }
        }
        return utf8Out
    }

    private static func escapeForSwiftStringLiteral(_ str: String) -> String {
        var out = ""
        for scalar in str.unicodeScalars {
            let val = scalar.value
            switch val {
            case 0x5C: out += "\\\\"
            case 0x22: out += "\\\""
            case 0x0A: out += "\\n"
            case 0x0D: out += "\\r"
            case 0x09: out += "\\t"
            case 0x00: out += "\\0"
            case 0x00..<0x20, 0x7F:
                out += "\\u{\(String(val, radix: 16, uppercase: false))}"
            default:
                out.unicodeScalars.append(scalar)
            }
        }
        return out
    }
}
