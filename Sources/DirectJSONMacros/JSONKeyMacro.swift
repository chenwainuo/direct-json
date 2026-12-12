import SwiftDiagnostics
import SwiftSyntax
import SwiftSyntaxMacros

public struct JSONKeyMacro: PeerMacro {
    public static func expansion(
        of node: AttributeSyntax,
        providingPeersOf declaration: some DeclSyntaxProtocol,
        in context: some MacroExpansionContext
    ) throws -> [DeclSyntax] {
        guard case let .argumentList(arguments) = node.arguments,
              (1...2).contains(arguments.count),
              let firstArg = arguments.first,
              firstArg.label == nil,
              let stringLiteral = firstArg.expression.as(StringLiteralExprSyntax.self),
              extractStaticString(from: stringLiteral) != nil
        else {
            context.diagnose(
                Diagnostic(
                    node: Syntax(node),
                    message: DirectJSONDiagnostic("@JSONKey requires a single static string literal argument")
                )
            )
            return []
        }

        if arguments.count == 2 {
            let secondArg = arguments[arguments.index(after: arguments.startIndex)]
            guard secondArg.label?.text == "aliases",
                  let arrayExpr = secondArg.expression.as(ArrayExprSyntax.self)
            else {
                context.diagnose(
                    Diagnostic(
                        node: Syntax(secondArg),
                        message: DirectJSONDiagnostic("@JSONKey second argument must be 'aliases: [...]'")
                    )
                )
                return []
            }
            for element in arrayExpr.elements {
                guard let lit = element.expression.as(StringLiteralExprSyntax.self),
                      extractStaticString(from: lit) != nil
                else {
                    context.diagnose(
                        Diagnostic(
                            node: Syntax(element),
                            message: DirectJSONDiagnostic("@JSONKey aliases must contain static string literals")
                        )
                    )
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
        if let args = node.arguments {
            if case let .argumentList(list) = args, !list.isEmpty {
                context.diagnose(
                    Diagnostic(
                        node: Syntax(node),
                        message: DirectJSONDiagnostic("@JSONIgnored does not take any arguments")
                    )
                )
            }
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
        guard case let .argumentList(arguments) = node.arguments,
              arguments.count == 1,
              let firstArg = arguments.first,
              firstArg.label == nil,
              let member = firstArg.expression.as(MemberAccessExprSyntax.self),
              ["iso8601", "secondsSince1970", "millisecondsSince1970"].contains(member.declName.baseName.text)
        else {
            context.diagnose(
                Diagnostic(
                    node: Syntax(node),
                    message: DirectJSONDiagnostic("@JSONDate requires a DirectJSONDateStrategy case (.iso8601, .secondsSince1970, or .millisecondsSince1970)")
                )
            )
            return []
        }
        return []
    }
}

public struct JSONDataMacro: PeerMacro {
    public static func expansion(
        of node: AttributeSyntax,
        providingPeersOf declaration: some DeclSyntaxProtocol,
        in context: some MacroExpansionContext
    ) throws -> [DeclSyntax] {
        guard case let .argumentList(arguments) = node.arguments,
              arguments.count == 1,
              let firstArg = arguments.first,
              firstArg.label == nil,
              let member = firstArg.expression.as(MemberAccessExprSyntax.self),
              member.declName.baseName.text == "base64"
        else {
            context.diagnose(
                Diagnostic(
                    node: Syntax(node),
                    message: DirectJSONDiagnostic("@JSONData requires .base64")
                )
            )
            return []
        }
        return []
    }
}

public struct JSONTransformMacro: PeerMacro {
    public static func expansion(
        of node: AttributeSyntax,
        providingPeersOf declaration: some DeclSyntaxProtocol,
        in context: some MacroExpansionContext
    ) throws -> [DeclSyntax] {
        guard case let .argumentList(arguments) = node.arguments,
              arguments.count == 1,
              let firstArg = arguments.first,
              firstArg.label == nil,
              let member = firstArg.expression.as(MemberAccessExprSyntax.self),
              member.declName.baseName.text == "self",
              member.base != nil
        else {
            context.diagnose(
                Diagnostic(
                    node: Syntax(node),
                    message: DirectJSONDiagnostic("@JSONTransform requires a transformer metatype argument (e.g. @JSONTransform(MyTransform.self))")
                )
            )
            return []
        }
        return []
    }
}
