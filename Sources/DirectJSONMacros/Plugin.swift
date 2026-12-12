import SwiftCompilerPlugin
import SwiftSyntaxMacros

@main
struct DirectJSONPlugin: CompilerPlugin {
    let providingMacros: [Macro.Type] = [
        DirectJSONMacro.self,
        DirectJSONDecodableMacro.self,
        DirectJSONEncodableMacro.self,
        DirectJSONViewMacro.self,
        JSONKeyMacro.self,
        JSONIgnoredMacro.self,
        JSONDateMacro.self,
        JSONDataMacro.self,
        JSONTransformMacro.self,
    ]
}
