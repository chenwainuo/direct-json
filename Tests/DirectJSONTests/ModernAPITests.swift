import Foundation
import Testing
@testable import DirectJSON

@DirectJSON(keys: .snakeCase)
struct SnakeCaseUser: Equatable {
    let userID: Int
    let firstName: String
    let urlSessionTimeout: Double
    @JSONKey("custom_email", aliases: ["email_addr", "mail"])
    let emailAddress: String
    @JSONIgnored
    var localTag: String = "default-tag"
    @JSONIgnored
    var optionalNote: String?
    @JSONIgnored
    let ignoredOptionalLet: Int?
}

@DirectJSON(keys: .kebabCase)
struct KebabCaseConfig: Equatable {
    let apiKey: String
    let retryCount: Int
}

@DirectJSON(keys: .screamingSnakeCase)
struct ScreamingEnvModel: Equatable {
    let dbHost: String
    let maxPoolSize: Int
}

@DirectJSON(keys: .pascalCase)
struct PascalRecordModel: Equatable {
    let orderId: Int
    let first_name: String
}

@DirectJSON(keys: .useDefaultKeys)
private struct DefaultKeysModel: Equatable { let firstName: String }
@DirectJSON(keys: .snakeCase)
private struct SnakeKeysModel: Equatable { let firstName: String }
@DirectJSON(keys: .kebabCase)
private struct KebabKeysModel: Equatable { let firstName: String }
@DirectJSON(keys: .screamingSnakeCase)
private struct ScreamingKeysModel: Equatable { let firstName: String }
@DirectJSON(keys: .pascalCase)
private struct PascalKeysModel: Equatable { let firstName: String }

@DirectJSON(keys: .snakeCase, unknownKeys: .reject)
private struct StrictCombo: Equatable {
    @JSONKey("item_id", aliases: ["id"])
    let itemId: Int
    var note: String? = "default_note"
    var count: Int = 7
}

@DirectJSON(unknownKeys: .reject)
struct StrictModel: Equatable {
    let a: Int
    let b: String
}

@DirectJSON(unknownKeys: .reject)
struct StrictEmptyModel: Equatable {}

@DirectJSON
struct DatesAndBinaryModel: Equatable {
    let createdAt: Date // defaults to .iso8601
    @JSONDate(.iso8601)
    let updatedAt: Date?
    @JSONDate(.secondsSince1970)
    let expiresAt: Date
    @JSONDate(.millisecondsSince1970)
    let eventMs: Date?
    let rawToken: Data // defaults to .base64
    @JSONData(.base64)
    let optionalPayload: Data?
    let identifier: UUID
    let homepage: URL
    let amount: Decimal
    let roles: Set<String>
}

enum ImplicitRawEnum: Int, DirectJSONDecodable {
    case ok = 200
    case notFound = 404
}

@DirectJSON(keys: .snakeCase)
enum WorkflowState: Equatable {
    case notStarted
    case inProgress
    @JSONKey("completed_ok", aliases: ["done"])
    case completed
}

@DirectJSON
enum StringTagEnum: String, Equatable {
    case readOnly = "READ_ONLY"
    case readWrite = "READ_WRITE"
}

@DirectJSON
enum IntCodeEnum: Int, Equatable {
    case zero = 0
    case fortyTwo = 42
}

@DirectJSON
enum ScaleRatioEnum: Double, Equatable {
    case half = 0.5
    case full = 1.0
}

@DirectJSON
enum EmptyTagEnum: Equatable {}

@DirectJSON(unknownKeys: .reject)
struct InitializedLetRoundTrip: Equatable {
    let version: Int = 2
    let label = "fixed"
    let payload: String
}

@DirectJSON(keys: .snakeCase, unknownKeys: .reject)
enum ActionPayload: Equatable {
    case ping
    case logMessage(String)
    case moveCursor(targetX: Int, targetY: Int)
}

@DirectJSONView
enum ViewEvent: ~Escapable {
    case heartbeat
    case text(JSONStringSlice)
    case span(raw: RawJSONSlice)
}

struct LegacyCodableSubmodel: Codable, Equatable {
    let kind: String
    let priority: Int
}

@DirectJSON
struct HybridEnvelope: Equatable {
    let id: Int
    let dynamic: JSONValue
    let deferred: RawJSON
    let bridged: JSONCodable<LegacyCodableSubmodel>
}

@DirectJSONView
struct RawSliceEnvelope: ~Escapable, BitwiseCopyable {
    let label: JSONStringSlice
    let payload: RawJSONSlice
}

@DirectJSON
struct KeywordModel: Equatable {
    let `default`: Bool
    let `class`: String
    var `return`: Int = 7
}

@DirectJSON
enum KeywordEnum: Equatable {
    case `default`
    case `switch`(`case`: Int, `let`: String?)
}

@DirectJSON
struct OptionalInitLetAndDataSizeModel: Equatable {
    @JSONDate(.iso8601)
    let createdAt: Date? = nil
    @JSONData(.base64)
    let emptyBlob: Data? = nil
    @JSONData(.base64)
    let payload: Data
}

@DirectJSON
enum QualifiedIntEnum: Swift.Int, Equatable {
    case one = 1
    case two = 2
}

@DirectJSON
struct RawAndControlKeyModel: Equatable {
    @JSONKey(#"a\#nb"#)
    let rawNewlineKey: Int
    @JSONKey("k\0v")
    let nulKey: String
}

@Suite
struct ModernAPITests {
    private let decoder = DirectJSONDecoder()

    // MARK: - Key Strategies, Aliases, Unknown Keys & Ignored Properties

    @Test
    func keyStrategiesAliasesAndIgnored() throws {
        let json = """
        {
            "user_id": 7,
            "first_name": "Ada",
            "url_session_timeout": 12.5,
            "email_addr": "ada@example.com",
            "localTag": "must_not_override"
        }
        """
        let u = try decoder.decode(SnakeCaseUser.self, from: json)
        #expect(u.userID == 7)
        #expect(u.firstName == "Ada")
        #expect(u.urlSessionTimeout == 12.5)
        #expect(u.emailAddress == "ada@example.com")
        #expect(u.localTag == "default-tag")
        #expect(u.optionalNote == nil)
        #expect(u.ignoredOptionalLet == nil)

        // Primary key fast path also works cleanly
        let fastJson = """
        {"user_id":1,"first_name":"Lin","url_session_timeout":3.0,"custom_email":"lin@x.io"}
        """
        #expect(try decoder.decode(SnakeCaseUser.self, from: fastJson).emailAddress == "lin@x.io")

        // Second alias
        let alias2 = """
        {"user_id":2,"first_name":"Ken","url_session_timeout":4.0,"mail":"ken@x.io"}
        """
        #expect(try decoder.decode(SnakeCaseUser.self, from: alias2).emailAddress == "ken@x.io")

        // Kebab, screaming snake, pascal case
        let kebab = try decoder.decode(KebabCaseConfig.self, from: #"{"api-key":"secret","retry-count":3}"#)
        #expect(kebab == KebabCaseConfig(apiKey: "secret", retryCount: 3))

        let screaming = try decoder.decode(ScreamingEnvModel.self, from: #"{"DB_HOST":"localhost","MAX_POOL_SIZE":16}"#)
        #expect(screaming == ScreamingEnvModel(dbHost: "localhost", maxPoolSize: 16))

        let pascal = try decoder.decode(PascalRecordModel.self, from: #"{"OrderId":9,"FirstName":"Grace"}"#)
        #expect(pascal == PascalRecordModel(orderId: 9, first_name: "Grace"))
    }

    @Test
    func unknownKeysReject() throws {
        #expect(try decoder.decode(StrictModel.self, from: #"{"a":1,"b":"ok"}"#) == StrictModel(a: 1, b: "ok"))

        for bad in [#"{"a":1,"b":"ok","extra":true}"#, #"{"b":"ok","extra":1,"a":1}"#] {
            let err = #expect(throws: DirectJSONError.self) {
                _ = try decoder.decode(StrictModel.self, from: bad)
            }
            if case .unknownKey = err {} else {
                Issue.record("Expected unknownKey, got \(String(describing: err))")
            }
        }

        _ = try decoder.decode(StrictEmptyModel.self, from: "{}")
        let emptyErr = #expect(throws: DirectJSONError.self) {
            _ = try decoder.decode(StrictEmptyModel.self, from: #"{"x":1}"#)
        }
        if case .unknownKey = emptyErr {} else {
            Issue.record("Expected unknownKey on empty strict model, got \(String(describing: emptyErr))")
        }
    }

    // MARK: - Date, Data, UUID, URL, Decimal, Set

    @Test
    func richFoundationAndStandardLibraryTypes() throws {
        let json = #"""
        {
            "createdAt": "2024-02-29T12:34:56.25Z",
            "updatedAt": "2024-02-29T20:34:56+08:00",
            "expiresAt": 1700000000.5,
            "eventMs": 1700000000500,
            "rawToken": "aGVsbG8\/d29ybGQ=",
            "optionalPayload": null,
            "identifier": "550E8400-E29B-41D4-A716-446655440000",
            "homepage": "https://swift.org/blog/",
            "amount": 12345.67890123456789,
            "roles": ["admin", "editor", "admin"]
        }
        """#
        let m = try decoder.decode(DatesAndBinaryModel.self, from: json)
        #expect(abs(m.createdAt.timeIntervalSince1970 - (m.updatedAt!.timeIntervalSince1970 + 0.25)) <= 0.001)
        #expect(abs(m.expiresAt.timeIntervalSince1970 - 1_700_000_000.5) <= 0.001)
        #expect(abs(m.eventMs!.timeIntervalSince1970 - 1_700_000_000.5) <= 0.001)
        #expect(String(decoding: m.rawToken, as: UTF8.self) == "hello?world")
        #expect(m.optionalPayload == nil)
        #expect(m.identifier.uuidString == "550E8400-E29B-41D4-A716-446655440000")
        #expect(m.homepage == URL(string: "https://swift.org/blog/")!)
        #expect(m.amount == Decimal(string: "12345.67890123456789", locale: Locale(identifier: "en_US_POSIX"))!)
        #expect(m.roles == Set(["admin", "editor"]))

        #expect(throws: DirectJSONError.self) { _ = try decoder.decode(Date.self, from: #""2023-02-29T00:00:00Z""#) }
        #expect(throws: DirectJSONError.self) { _ = try decoder.decode(Date.self, from: #""not-a-date""#) }
        #expect(throws: DirectJSONError.self) { _ = try decoder.decode(Data.self, from: #""abc""#) }
        #expect(try decoder.decode(Data.self, from: #""""#) == Data())
        #expect(throws: DirectJSONError.self) { _ = try decoder.decode(UUID.self, from: #""550E8400-E29B-41D4-A716-44665544000""#) }
        #expect(throws: DirectJSONError.self) { _ = try decoder.decode(URL.self, from: #""""#) }
        #expect(throws: DirectJSONError.self) { _ = try decoder.decode(Decimal.self, from: #""12.34""#) }
    }

    // MARK: - Enums & RawRepresentable

    @Test
    func enumsAndRawRepresentable() throws {
        #expect(try decoder.decode(ImplicitRawEnum.self, from: "200") == .ok)
        #expect(try decoder.decode(ImplicitRawEnum.self, from: "404") == .notFound)
        #expect(throws: DirectJSONError.self) { _ = try decoder.decode(ImplicitRawEnum.self, from: "500") }

        #expect(try decoder.decode(WorkflowState.self, from: #""not_started""#) == .notStarted)
        #expect(try decoder.decode(WorkflowState.self, from: #""completed_ok""#) == .completed)
        #expect(try decoder.decode(WorkflowState.self, from: #""done""#) == .completed)
        #expect(throws: DirectJSONError.self) { _ = try decoder.decode(WorkflowState.self, from: #""unknown""#) }

        #expect(try decoder.decode(StringTagEnum.self, from: #""READ_ONLY""#) == .readOnly)
        #expect(try decoder.decode(StringTagEnum.self, from: #""READ_WRITE""#) == .readWrite)

        #expect(try decoder.decode(IntCodeEnum.self, from: "42") == .fortyTwo)
        #expect(throws: DirectJSONError.self) { _ = try decoder.decode(IntCodeEnum.self, from: "99") }

        let enc = DirectJSONEncoder()
        #expect(try enc.encodeToString(ScaleRatioEnum.half) == "0.5")
        #expect(try decoder.decode(ScaleRatioEnum.self, from: "1.0") == .full)
        #expect(throws: DirectJSONError.self) { _ = try decoder.decode(ScaleRatioEnum.self, from: "2.5") }

        let initLet = InitializedLetRoundTrip(payload: "hello")
        let initLetJSON = try enc.encodeToString(initLet)
        #expect(initLetJSON == #"{"version":2,"label":"fixed","payload":"hello"}"#)
        #expect(try decoder.decode(InitializedLetRoundTrip.self, from: initLetJSON) == initLet)

        #expect(try decoder.decode(ActionPayload.self, from: #""ping""#) == .ping)
        #expect(try decoder.decode(ActionPayload.self, from: #"{"ping":{}}"#) == .ping)
        #expect(try decoder.decode(ActionPayload.self, from: #"{"log_message":"hi"}"#) == .logMessage("hi"))
        #expect(
            try decoder.decode(ActionPayload.self, from: #"{"move_cursor":{"target_y":20,"target_x":10}}"#)
                == .moveCursor(targetX: 10, targetY: 20)
        )
        #expect(throws: DirectJSONError.self) {
            _ = try decoder.decode(ActionPayload.self, from: #"{"move_cursor":{"target_x":10,"target_y":20,"extra":1}}"#)
        }
        #expect(throws: DirectJSONError.self) {
            _ = try decoder.decode(ActionPayload.self, from: #"{"ping":{},"extra":1}"#)
        }

        try decoder.withDecoded(ViewEvent.self, from: #"{"span":{"raw":{"x":[1,2]}}}"#) { ev in
            guard case let .span(rawSlice) = ev else {
                Issue.record("Expected .span")
                return
            }
            let arr = try rawSlice.withDecoded(JSONValue.self) { val in
                val["x"]?.arrayValue?.compactMap(\.intValue) ?? []
            }
            #expect(arr == [1, 2])
        }
    }

    // MARK: - Dynamic JSONValue, RawJSON & Codable Bridge

    @Test
    func dynamicRawAndCodableBridge() throws {
        let json = """
        {
            "id": 42,
            "dynamic": {
                "nums": [10, 1.5, 9223372036854775808, -7],
                "ok": true,
                "nothing": null,
                "title": "hi"
            },
            "deferred": {"a": 5, "b": "late"},
            "bridged": {"kind": "legacy", "priority": 9}
        }
        """
        let env = try decoder.decode(HybridEnvelope.self, from: json)
        #expect(env.id == 42)
        #expect(env.dynamic["ok"]?.boolValue == true)
        #expect(env.dynamic["nothing"]?.isNull == true)
        #expect(env.dynamic["title"]?.stringValue == "hi")
        #expect(env.dynamic["nums"]?[0]?.intValue == 10)
        #expect(env.dynamic["nums"]?[1]?.doubleValue == 1.5)
        #expect(env.dynamic["nums"]?[2]?.doubleValue == 9_223_372_036_854_775_808.0)
        #expect(env.dynamic["nums"]?[3]?.intValue == -7)

        let deferred = try env.deferred.decode(StrictModel.self)
        #expect(deferred == StrictModel(a: 5, b: "late"))
        #expect(env.bridged.wrappedValue == LegacyCodableSubmodel(kind: "legacy", priority: 9))

        try decoder.withDecoded(RawSliceEnvelope.self, from: #"{"label":"demo","payload":{"a":3,"b":"zc"}}"#) { v in
            let labelMatches = v.label.equals("demo")
            #expect(labelMatches)
            let decodedPayload = try v.payload.decode(StrictModel.self)
            #expect(decodedPayload == StrictModel(a: 3, b: "zc"))
            let rawStr = v.payload.toRawJSON().utf8String
            #expect(rawStr == #"{"a":3,"b":"zc"}"#)
        }
    }

    // MARK: - Diagnostics & Streaming Variants

    @Test
    func coldDiagnosticLineColumnAndSnippet() {
        let badJSON = """
        {
          "user": {
            "id": 123,
            "active": trux
          }
        }
        """
        let err = #expect(throws: DirectJSONError.self) {
            _ = try decoder.decode(JSONValue.self, from: badJSON)
        }
        if let err {
            let diag = err.diagnostic(in: badJSON)
            #expect(diag.line == 4)
            #expect(diag.column == 15)
            #expect(diag.snippet.contains("\"active\": trux"))
            #expect(diag.snippet.contains("^"))
        }

        let eofDiag = DirectJSONError.unexpectedEOF.diagnostic(in: "{\n  \"a\": 1")
        #expect(eofDiag.line == 2)
        #expect(eofDiag.column == 9)
    }

    @Test
    func ndjsonForEachLineAndAtKeyStreaming() throws {
        let ndjson = """

        {"a":1,"b":"first"}
        \r\n{"a":2,"b":"second"}\r
        {"a":3,"b":"third"}

        """
        var collected: [StrictModel] = []
        try decoder.forEachLine(of: StrictModel.self, from: Data(ndjson.utf8)) { item in
            collected.append(item)
        }
        #expect(collected == [
            StrictModel(a: 1, b: "first"),
            StrictModel(a: 2, b: "second"),
            StrictModel(a: 3, b: "third"),
        ])

        #expect(throws: DirectJSONError.self) {
            try decoder.forEachLine(of: StrictModel.self, from: Data(#"{"a":1,"b":"x"} {"a":2,"b":"y"}"#.utf8)) { _ in }
        }

        let wrapped = """
        {
            "meta": {"total": 2, "ignored": [9, 8, 7]},
            "items": [
                {"a": 10, "b": "alpha"},
                {"a": 20, "b": "beta"}
            ],
            "footer": "done"
        }
        """
        var items: [StrictModel] = []
        try decoder.forEachElement(of: StrictModel.self, atKey: "items", from: Data(wrapped.utf8)) { item in
            items.append(item)
        }
        #expect(items == [StrictModel(a: 10, b: "alpha"), StrictModel(a: 20, b: "beta")])

        #expect(throws: DirectJSONError.self) {
            try decoder.forEachElement(of: StrictModel.self, atKey: "missing", from: Data(wrapped.utf8)) { _ in }
        }

        // Trailing keys after matched array key must still validate escapes and UTF-8.
        let badTrailingKeyEscape = Data(#"{"items":[{"a":1,"b":"x"}],"bad\x":"tail"}"#.utf8)
        #expect(throws: DirectJSONError.self) {
            try decoder.forEachElement(of: StrictModel.self, atKey: "items", from: badTrailingKeyEscape) { _ in }
        }
        let badTrailingKeyUTF8 = Data(#"{"items":[{"a":1,"b":"x"}],""#.utf8) + Data([0xFF]) + Data(#"":1}"#.utf8)
        #expect(throws: DirectJSONError.self) {
            try decoder.forEachElement(of: StrictModel.self, atKey: "items", from: badTrailingKeyUTF8) { _ in }
        }
    }

    @Test
    func allFiveKeyStrategiesAndMixedMacroCombinations() throws {
        let enc = DirectJSONEncoder()

        let defOut = try enc.encodeToString(DefaultKeysModel(firstName: "A"))
        #expect(defOut == #"{"firstName":"A"}"#)
        #expect(try decoder.decode(DefaultKeysModel.self, from: defOut) == DefaultKeysModel(firstName: "A"))

        let snkOut = try enc.encodeToString(SnakeKeysModel(firstName: "B"))
        #expect(snkOut == #"{"first_name":"B"}"#)
        #expect(try decoder.decode(SnakeKeysModel.self, from: snkOut) == SnakeKeysModel(firstName: "B"))

        let kebOut = try enc.encodeToString(KebabKeysModel(firstName: "C"))
        #expect(kebOut == #"{"first-name":"C"}"#)
        #expect(try decoder.decode(KebabKeysModel.self, from: kebOut) == KebabKeysModel(firstName: "C"))

        let scrOut = try enc.encodeToString(ScreamingKeysModel(firstName: "D"))
        #expect(scrOut == #"{"FIRST_NAME":"D"}"#)
        #expect(try decoder.decode(ScreamingKeysModel.self, from: scrOut) == ScreamingKeysModel(firstName: "D"))

        let pasOut = try enc.encodeToString(PascalKeysModel(firstName: "E"))
        #expect(pasOut == #"{"FirstName":"E"}"#)
        #expect(try decoder.decode(PascalKeysModel.self, from: pasOut) == PascalKeysModel(firstName: "E"))

        #expect(
            try decoder.decode(StrictCombo.self, from: #"{"item_id":1,"note":"hi","count":9}"#)
                == StrictCombo(itemId: 1, note: "hi", count: 9)
        )
        #expect(
            try decoder.decode(StrictCombo.self, from: #"{"note":null,"id":5}"#)
                == StrictCombo(itemId: 5, note: nil, count: 7)
        )

        for bad in [#"{"unknown":1,"id":5}"#, #"{"item_id":1,"note":"hi","count":9,"extra":0}"#] {
            let err = #expect(throws: DirectJSONError.self) {
                _ = try decoder.decode(StrictCombo.self, from: bad)
            }
            if case .unknownKey = err {} else {
                Issue.record("Expected unknownKey, got \(String(describing: err))")
            }
        }
    }

    @Test
    func regressionEdgeCasesAndDiagnostics() throws {
        let enc = DirectJSONEncoder()

        // 1. Backtick-escaped Swift keywords on struct properties & enum cases/params
        let kwModel = KeywordModel(default: true, class: "A", return: 42)
        let kwJSON = try enc.encodeToString(kwModel)
        #expect(kwJSON == #"{"default":true,"class":"A","return":42}"#)
        #expect(try decoder.decode(KeywordModel.self, from: kwJSON) == kwModel)
        #expect(try decoder.decode(KeywordModel.self, from: #"{"class":"B","default":false}"#) == KeywordModel(default: false, class: "B", return: 7))

        for kwCase in [KeywordEnum.default, .switch(case: 9, let: nil), .switch(case: 3, let: "ok")] {
            let json = try enc.encodeToString(kwCase)
            #expect(try decoder.decode(KeywordEnum.self, from: json) == kwCase)
        }

        // 2. Optional initialized `let` with @JSONDate/@JSONData and dynamic @JSONData size estimation
        let optBlob = Data(repeating: 0xAB, count: 1500)
        let optModel = OptionalInitLetAndDataSizeModel(payload: optBlob)
        #expect(optModel._directJSONEstimatedSize > 2000)
        let optJSON = try enc.encodeToString(optModel)
        #expect(try decoder.decode(OptionalInitLetAndDataSizeModel.self, from: optJSON) == optModel)

        // 3. Module-qualified numeric RawRepresentable enum (`Swift.Int`)
        #expect(try enc.encodeToString(QualifiedIntEnum.two) == "2")
        #expect(try decoder.decode(QualifiedIntEnum.self, from: "1") == .one)

        // 4. Raw string `#`-escape key and NUL-byte key
        let rkModel = RawAndControlKeyModel(rawNewlineKey: 11, nulKey: "yes")
        let rkJSON = try enc.encodeToString(rkModel)
        #expect(try decoder.decode(RawAndControlKeyModel.self, from: rkJSON) == rkModel)
        #expect(throws: DirectJSONError.missingRequiredField(DirectJSONFieldName("k\0v"))) {
            _ = try decoder.decode(RawAndControlKeyModel.self, from: #"{"a\nb":1}"#)
        }

        // 5. fastSkipUnknownValues: true must not bypass strict validation for RawJSON / RawJSONSlice
        let fastDec = DirectJSONDecoder(configuration: .init(fastSkipUnknownValues: true))
        #expect(throws: DirectJSONError.self) {
            _ = try fastDec.decode(RawJSON.self, from: #"{]"#)
        }
        #expect(throws: DirectJSONError.self) {
            try fastDec.withDecoded(RawJSONSlice.self, from: #"{]"#) { _ in }
        }
        let deepBad = String(repeating: "{", count: 70) + #""a":1"# + String(repeating: "]", count: 70)
        #expect(throws: DirectJSONError.self) {
            _ = try fastDec.decode(RawJSON.self, from: deepBad)
        }

        // 6. unknownKeys: .reject reports offset of opening '"' after leading whitespace
        let unknownErr = #expect(throws: DirectJSONError.self) {
            _ = try decoder.decode(StrictModel.self, from: #"{   "extra":1}"#)
        }
        #expect(unknownErr == .unknownKey(offset: 4))

        // 7. DirectJSONDiagnostic aligns column & caret by characters on multi-byte UTF-8 lines
        let utf8Bad = "{\n  \"文本\": trux\n}"
        let utf8Err = #expect(throws: DirectJSONError.self) {
            _ = try decoder.decode(JSONValue.self, from: utf8Bad)
        }
        if let utf8Err {
            let diag = utf8Err.diagnostic(in: utf8Bad)
            #expect(diag.line == 2)
            #expect(diag.column == 9)
            #expect(diag.snippet == "  \"文本\": trux\n        ^")
        }
    }
}
