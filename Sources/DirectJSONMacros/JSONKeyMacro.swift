import SwiftDiagnostics
import SwiftSyntax
import SwiftSyntaxMacros

private func diag(_ node: some SyntaxProtocol, _ msg: String, in ctx: some MacroExpansionContext) {
    ctx.diagnose(Diagnostic(node: Syntax(node), message: DirectJSONDiagnostic(msg)))
}

private func validateSingleMember(
    _ node: AttributeSyntax,
    allowed: Set<String>,
    msg: String,
    in ctx: some MacroExpansionContext
) {
    guard case .argumentList(let args) = node.arguments, args.count == 1, let first = args.first,
        first.label == nil, let member = first.expression.as(MemberAccessExprSyntax.self),
        allowed.contains(member.declName.baseName.text)
    else {
        diag(node, msg, in: ctx)
        return
    }
}

public struct JSONKeyMacro: PeerMacro {
    public static func expansion(
        of node: AttributeSyntax,
        providingPeersOf declaration: some DeclSyntaxProtocol,
        in context: some MacroExpansionContext
    ) throws -> [DeclSyntax] {
        guard case .argumentList(let args) = node.arguments, (1...2).contains(args.count),
            let first = args.first, first.label == nil,
            let lit = first.expression.as(StringLiteralExprSyntax.self),
            extractStaticString(from: lit) != nil
        else {
            diag(node, "@JSONKey requires a single static string literal argument", in: context)
            return []
        }
        if args.count == 2 {
            let second = args[args.index(after: args.startIndex)]
            guard second.label?.text == "aliases",
                let arr = second.expression.as(ArrayExprSyntax.self)
            else {
                diag(second, "@JSONKey second argument must be 'aliases: [...]'", in: context)
                return []
            }
            for el in arr.elements {
                guard let aLit = el.expression.as(StringLiteralExprSyntax.self),
                    extractStaticString(from: aLit) != nil
                else {
                    diag(el, "@JSONKey aliases must contain static string literals", in: context)
                    return []
                }
            }
        }
        return []
    }
}

public struct JSONIgnoredMacro: PeerMacro {
    public static func expansion(
        of node: AttributeSyntax,
        providingPeersOf declaration: some DeclSyntaxProtocol,
        in context: some MacroExpansionContext
    ) throws -> [DeclSyntax] {
        if case .argumentList(let list) = node.arguments, !list.isEmpty {
            diag(node, "@JSONIgnored does not take any arguments", in: context)
        }
        return []
    }
}

public struct JSONDateMacro: PeerMacro {
    public static func expansion(
        of node: AttributeSyntax,
        providingPeersOf declaration: some DeclSyntaxProtocol,
        in context: some MacroExpansionContext
    ) throws -> [DeclSyntax] {
        validateSingleMember(
            node,
            allowed: ["iso8601", "secondsSince1970", "millisecondsSince1970"],
            msg:
                "@JSONDate requires a DirectJSONDateStrategy case (.iso8601, .secondsSince1970, or .millisecondsSince1970)",
            in: context
        )
        return []
    }
}

public struct JSONDataMacro: PeerMacro {
    public static func expansion(
        of node: AttributeSyntax,
        providingPeersOf declaration: some DeclSyntaxProtocol,
        in context: some MacroExpansionContext
    ) throws -> [DeclSyntax] {
        validateSingleMember(
            node,
            allowed: ["base64"],
            msg: "@JSONData requires .base64",
            in: context
        )
        return []
    }
}

public struct JSONTransformMacro: PeerMacro {
    public static func expansion(
        of node: AttributeSyntax,
        providingPeersOf declaration: some DeclSyntaxProtocol,
        in context: some MacroExpansionContext
    ) throws -> [DeclSyntax] {
        guard case .argumentList(let args) = node.arguments, args.count == 1,
            let first = args.first, first.label == nil,
            let member = first.expression.as(MemberAccessExprSyntax.self),
            member.declName.baseName.text == "self", member.base != nil
        else {
            diag(
                node,
                "@JSONTransform requires a transformer metatype argument (e.g. @JSONTransform(MyTransform.self))",
                in: context
            )
            return []
        }
        return []
    }
}
