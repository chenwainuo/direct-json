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

public struct DirectJSONFieldName: @unchecked Sendable, Equatable, CustomStringConvertible, ExpressibleByStringLiteral {
    @usableFromInline
    let ptr: UnsafePointer<UInt8>

    @inlinable
    public init(_ staticString: StaticString) {
        self.ptr = staticString.utf8Start
    }

    @inlinable
    public init(stringLiteral value: StaticString) {
        self.ptr = value.utf8Start
    }

    public var description: String {
        String(cString: ptr)
    }

    public static func == (lhs: DirectJSONFieldName, rhs: DirectJSONFieldName) -> Bool {
        if lhs.ptr == rhs.ptr {
            return true
        }
        return lhs.description == rhs.description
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
        case .unexpectedEOF:
            "Unexpected end of JSON input"
        case let .unexpectedByte(byte, expected, offset):
            "Unexpected byte 0x\(String(byte, radix: 16, uppercase: true)) at offset \(offset), expected \(expected)"
        case let .invalidNumber(offset):
            "Invalid JSON number at offset \(offset)"
        case let .invalidString(offset):
            "Invalid JSON string at offset \(offset)"
        case let .invalidEscape(offset):
            "Invalid escape sequence in JSON string at offset \(offset)"
        case let .invalidUTF8(offset):
            "Invalid UTF-8 sequence at offset \(offset)"
        case let .maxDepthExceeded(limit):
            "Maximum JSON nesting depth (\(limit)) exceeded"
        case let .missingRequiredField(field):
            "Missing required field '\(field)'"
        case let .trailingGarbage(offset):
            "Trailing non-whitespace bytes at offset \(offset)"
        case let .numberOverflow(offset):
            "Numeric value out of representable range at offset \(offset)"
        case let .unknownKey(offset):
            "Unknown JSON key at offset \(offset)"
        case let .invalidValue(offset):
            "Invalid value at offset \(offset)"
        case .nonConformingFloat:
            "Non-conforming floating-point value (NaN or Infinity) cannot be encoded in JSON"
        }
    }

    public var byteOffset: Int? {
        switch self {
        case .unexpectedEOF, .maxDepthExceeded, .missingRequiredField, .nonConformingFloat:
            nil
        case let .unexpectedByte(_, _, offset):
            Int(offset)
        case let .invalidNumber(offset),
             let .invalidString(offset),
             let .invalidEscape(offset),
             let .invalidUTF8(offset),
             let .trailingGarbage(offset),
             let .numberOverflow(offset),
             let .unknownKey(offset),
             let .invalidValue(offset):
            offset
        }
    }

    public func diagnostic(in data: Data) -> DirectJSONDiagnostic {
        data.withUnsafeBytes { raw in
            DirectJSONDiagnostic(error: self, in: raw.bindMemory(to: UInt8.self))
        }
    }

    public func diagnostic(in string: String) -> DirectJSONDiagnostic {
        var copy = string
        return copy.withUTF8 { utf8 in
            DirectJSONDiagnostic(error: self, in: utf8)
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

        let resolvedOffset: Int?
        switch error {
        case .unexpectedEOF:
            resolvedOffset = utf8.count
        default:
            if let off = error.byteOffset {
                resolvedOffset = min(max(0, off), utf8.count)
            } else {
                resolvedOffset = nil
            }
        }
        self.offset = resolvedOffset

        guard let targetOffset = resolvedOffset else {
            self.line = 1
            self.column = 1
            self.snippet = ""
            return
        }

        var currentLine = 1
        var lineStart = 0
        var i = 0
        while i < targetOffset {
            if utf8[i] == 0x0A { // '\n'
                currentLine += 1
                lineStart = i + 1
            }
            i += 1
        }

        var lineEnd = targetOffset
        while lineEnd < utf8.count && utf8[lineEnd] != 0x0A && utf8[lineEnd] != 0x0D {
            lineEnd += 1
        }
        if lineEnd == targetOffset && lineEnd > lineStart && utf8[lineEnd - 1] == 0x0D {
            lineEnd -= 1
        }

        let prefixBytes = utf8[lineStart..<targetOffset]
        let prefixChars = String(decoding: prefixBytes, as: UTF8.self).count
        self.line = currentLine
        self.column = prefixChars + 1

        let lineBytes = utf8[lineStart..<lineEnd]
        let lineText = String(decoding: lineBytes, as: UTF8.self)
        let caretPad = String(repeating: " ", count: prefixChars)
        self.snippet = "\(lineText)\n\(caretPad)^"
    }

    public var description: String {
        if snippet.isEmpty {
            return "\(error) (line \(line), column \(column))"
        }
        return "\(error) at line \(line), column \(column):\n\(snippet)"
    }
}
