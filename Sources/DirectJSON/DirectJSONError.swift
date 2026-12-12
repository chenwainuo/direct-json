import Foundation

public enum DirectJSONExpectedToken: UInt8, Sendable, Equatable, CustomStringConvertible {
    case objectStart
    case arrayStart
    case colon
    case comma
    case commaOrObjectEnd
    case quote
    case string
    case boolean
    case null
    case value

    public var description: String {
        switch self {
        case .objectStart: "'{'"
        case .arrayStart: "'['"
        case .colon: "':'"
        case .comma: "','"
        case .commaOrObjectEnd: "',' or '}'"
        case .quote: "'\"'"
        case .string: "string"
        case .boolean: "boolean"
        case .null: "null"
        case .value: "JSON value"
        }
    }
}

@usableFromInline
let _directJSONEmptyFieldName: StaticString = ""

public struct DirectJSONFieldName: @unchecked Sendable, Equatable, CustomStringConvertible,
    ExpressibleByStringLiteral
{
    @usableFromInline
    let ptr: UnsafePointer<UInt8>

    @inlinable
    public init(_ staticString: StaticString) {
        self.ptr =
            staticString.hasPointerRepresentation
            ? staticString.utf8Start : _directJSONEmptyFieldName.utf8Start
    }

    @inlinable
    public init(stringLiteral value: StaticString) { self.init(value) }

    public var description: String { String(cString: ptr) }

    public static func == (lhs: DirectJSONFieldName, rhs: DirectJSONFieldName) -> Bool {
        lhs.ptr == rhs.ptr || lhs.description == rhs.description
    }
}

public enum DirectJSONError: Error, Sendable, Equatable, CustomStringConvertible {
    case unexpectedEOF
    case unexpectedByte(UInt8, expected: DirectJSONExpectedToken, offset: UInt32)
    case invalidNumber(offset: Int)
    case invalidString(offset: Int)
    case invalidEscape(offset: Int)
    case invalidUTF8(offset: Int)
    case maxDepthExceeded(limit: Int)
    case missingRequiredField(DirectJSONFieldName)
    case trailingGarbage(offset: Int)
    case numberOverflow(offset: Int)
    case unknownKey(offset: Int)
    case invalidValue(offset: Int)
    case nonConformingFloat

    public var description: String {
        switch self {
        case .unexpectedEOF: "Unexpected end of JSON input"
        case .unexpectedByte(let byte, let expected, let offset):
            "Unexpected byte 0x\(String(byte, radix: 16, uppercase: true)) at offset \(offset), expected \(expected)"
        case .invalidNumber(let offset): "Invalid JSON number at offset \(offset)"
        case .invalidString(let offset): "Invalid JSON string at offset \(offset)"
        case .invalidEscape(let offset):
            "Invalid escape sequence in JSON string at offset \(offset)"
        case .invalidUTF8(let offset): "Invalid UTF-8 sequence at offset \(offset)"
        case .maxDepthExceeded(let limit): "Maximum JSON nesting depth (\(limit)) exceeded"
        case .missingRequiredField(let field): "Missing required field '\(field)'"
        case .trailingGarbage(let offset): "Trailing non-whitespace bytes at offset \(offset)"
        case .numberOverflow(let offset):
            "Numeric value out of representable range at offset \(offset)"
        case .unknownKey(let offset): "Unknown JSON key at offset \(offset)"
        case .invalidValue(let offset): "Invalid value at offset \(offset)"
        case .nonConformingFloat:
            "Non-conforming floating-point value (NaN or Infinity) cannot be encoded in JSON"
        }
    }

    public var byteOffset: Int? {
        switch self {
        case .unexpectedEOF, .maxDepthExceeded, .missingRequiredField, .nonConformingFloat: nil
        case .unexpectedByte(_, _, let offset): Int(offset)
        case .invalidNumber(let offset), .invalidString(let offset), .invalidEscape(let offset),
            .invalidUTF8(let offset), .trailingGarbage(let offset), .numberOverflow(let offset),
            .unknownKey(let offset), .invalidValue(let offset):
            offset
        }
    }

    public func diagnostic(in data: Data) -> DirectJSONDiagnostic {
        data.withUnsafeBytes { raw in
            DirectJSONDiagnostic(error: self, in: raw.bindMemory(to: UInt8.self))
        }
    }

    public func diagnostic(in string: String) -> DirectJSONDiagnostic {
        string.utf8Span.span.withUnsafeBytes { raw in
            DirectJSONDiagnostic(error: self, in: raw.bindMemory(to: UInt8.self))
        }
    }

    public func diagnostic(in bytes: borrowing RawSpan) -> DirectJSONDiagnostic {
        bytes.withUnsafeBytes { raw in
            DirectJSONDiagnostic(error: self, in: raw.bindMemory(to: UInt8.self))
        }
    }
}

public struct DirectJSONDiagnostic: Error, Sendable, Equatable, CustomStringConvertible {
    public let error: DirectJSONError
    public let offset: Int?
    public let line: Int
    public let column: Int
    public let snippet: String

    public init(error: DirectJSONError, in utf8: UnsafeBufferPointer<UInt8>) {
        self.error = error

        let resolved: Int?
        if case .unexpectedEOF = error {
            resolved = utf8.count
        } else {
            resolved = error.byteOffset.map { min(max(0, $0), utf8.count) }
        }
        self.offset = resolved

        guard let target = resolved else {
            self.line = 1
            self.column = 1
            self.snippet = ""
            return
        }

        var currentLine = 1
        var lineStart = 0
        var i = 0
        while i < target {
            if utf8[i] == 0x0A {  // '\n'
                currentLine += 1
                lineStart = i + 1
            }
            i += 1
        }

        var lineEnd = target
        while lineEnd < utf8.count && utf8[lineEnd] != 0x0A && utf8[lineEnd] != 0x0D {
            lineEnd += 1
        }
        var clamped = target
        if lineEnd == clamped && lineEnd > lineStart && utf8[lineEnd - 1] == 0x0D {
            lineEnd -= 1
            clamped = lineEnd
        }

        let prefixText = String(decoding: utf8[lineStart..<clamped], as: UTF8.self)
        self.line = currentLine
        self.column = prefixText.count + 1

        let lineText = String(decoding: utf8[lineStart..<lineEnd], as: UTF8.self)
        let caretPad = String(prefixText.map { $0 == "\t" ? "\t" : " " })
        self.snippet = "\(lineText)\n\(caretPad)^"
    }

    public var description: String {
        if snippet.isEmpty { return "\(error) (line \(line), column \(column))" }
        return "\(error) at line \(line), column \(column):\n\(snippet)"
    }
}
