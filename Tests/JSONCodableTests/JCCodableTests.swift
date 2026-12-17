import Foundation
import Testing
@testable import JSONCodable

// ============================================================================
// 属性语义：初始值 = 默认值，无初始值 = 必填
// ============================================================================

@JCCodable
struct Person: Codable {
    @JCCoerce(.scalar)
    var name: String = ""
    @JCCoerce(.scalar)
    var age: Int = 0
    var nickname: String?
    @JCCoerce(.scalar)
    var required: String
}

@Test func 缺失字段用初始值() throws {
    let p = try JSONDecoder().decode(Person.self, from: Data("{\"required\":\"r\"}".utf8))
    #expect(p.name == "")
    #expect(p.age == 0)
    #expect(p.nickname == nil)
    #expect(p.required == "r")
}

@Test func null值用初始值() throws {
    let p = try JSONDecoder().decode(Person.self, from: Data("{\"name\":null,\"age\":null,\"required\":\"r\"}".utf8))
    #expect(p.name == "")
    #expect(p.age == 0)
}

@Test func 必填字段也能强转() throws {
    // 必填只管「在不在」，类型漂移照样强转（与容错语义一致）
    let p = try JSONDecoder().decode(Person.self, from: Data("{\"required\":123}".utf8))
    #expect(p.required == "123")
}

@Test func 类型漂移自动强转() throws {
    let p = try JSONDecoder().decode(Person.self, from: Data("{\"name\":123,\"age\":\"18\",\"required\":\"r\"}".utf8))
    #expect(p.name == "123")
    #expect(p.age == 18)
}

@Test func 必填字段缺失抛_keyNotFound() {
    let error = #expect(throws: DecodingError.self) {
        try JSONDecoder().decode(Person.self, from: Data("{}".utf8))
    }
    guard let error, case .keyNotFound = error else {
        Issue.record("期望 keyNotFound，实际 \(String(describing: error))")
        return
    }
}

@Test func 必填字段为_null_抛_valueNotFound() {
    let error = #expect(throws: DecodingError.self) {
        try JSONDecoder().decode(Person.self, from: Data("{\"required\":null}".utf8))
    }
    guard let error, case .valueNotFound = error else {
        Issue.record("期望 valueNotFound，实际 \(String(describing: error))")
        return
    }
}

@Test func 必填字段类型不符抛_typeMismatch() {
    // 对象 -> String 转不了 -> typeMismatch
    let error = #expect(throws: DecodingError.self) {
        try JSONDecoder().decode(Person.self, from: Data("{\"required\":{\"a\":1}}".utf8))
    }
    guard let error, case .typeMismatch = error else {
        Issue.record("期望 typeMismatch，实际 \(String(describing: error))")
        return
    }
}

// ============================================================================
// 字段排除 / 别名 / 解码后回调
// ============================================================================

@JCCodable
struct WithIgnored: Codable {
    var name: String = ""

    @JCIgnored
    var cache: [String: Any] = [:]
}

@JCCodable
struct WithAlias: Codable {
    @JCAlias("user_id", "userId")
    var id: String = ""
}

@JCCodable
struct Derived: Codable {
    var first: String = ""
    var last: String = ""
    var fullName: String = ""

    mutating func didFinishMapping() {
        fullName = "\(first) \(last)"
    }
}

@Test func 被忽略的属性不参与编解码() throws {
    let m = try JSONDecoder().decode(WithIgnored.self, from: Data("{\"name\":\"x\",\"cache\":{\"k\":1}}".utf8))
    #expect(m.name == "x")
    #expect(m.cache.isEmpty)
    #expect(try m.toJSONString() == "{\"name\":\"x\"}")
}

@Test func 别名按顺序命中() throws {
    let a = try JSONDecoder().decode(WithAlias.self, from: Data("{\"user_id\":\"A\"}".utf8))
    #expect(a.id == "A")
    let b = try JSONDecoder().decode(WithAlias.self, from: Data("{\"userId\":\"B\"}".utf8))
    #expect(b.id == "B")
    let c = try JSONDecoder().decode(WithAlias.self, from: Data("{}".utf8))
    #expect(c.id == "")
}

@Test func 别名只在解码生效_编码写标准名() throws {
    let a = WithAlias(id: "A")
    #expect(try a.toJSONString() == "{\"id\":\"A\"}")
}

@Test func 解码后回调在兜底之后执行() throws {
    let d = try JSONDecoder().decode(Derived.self, from: Data("{\"first\":\"Tom\"}".utf8))
    #expect(d.fullName == "Tom ")
}

// ============================================================================
// 数字类型
// ============================================================================

@JCCodable
struct IntegerTypes: Codable {
    var i8: Int8 = 0
    var i16: Int16 = 0
    var i32: Int32 = 0
    var i64: Int64 = 0
    var u: UInt = 0
    var u8: UInt8 = 0
    var u16: UInt16 = 0
    var u32: UInt32 = 0
    var u64: UInt64 = 0
}

@Test func 各种整型都能解码() throws {
    let m = try JSONDecoder().decode(IntegerTypes.self, from: Data("""
    {"i8":1,"i16":2,"i32":3,"i64":4,"u":5,"u8":6,"u16":7,"u32":8,"u64":9}
    """.utf8))
    #expect(m.i8 == 1)
    #expect(m.i16 == 2)
    #expect(m.i32 == 3)
    #expect(m.i64 == 4)
    #expect(m.u == 5)
    #expect(m.u8 == 6)
    #expect(m.u16 == 7)
    #expect(m.u32 == 8)
    #expect(m.u64 == 9)
}

@Test func 整型越界按类型不符处理_用默认值() throws {
    let m = try JSONDecoder().decode(IntegerTypes.self, from: Data("{\"i8\":300}".utf8))
    #expect(m.i8 == 0)
}

// ============================================================================
// key 匹配：精确匹配，多候选只靠 @JCAlias
//
// 库不做任何隐式多 key 匹配 —— 不自动转 snake_case、不做大小写不敏感。
// 命名风格转换交给 Foundation 的 keyDecodingStrategy（用户自己配），
// 需要多个候选 key 就用 @JCAlias 显式声明。
// ============================================================================

@JCCodable
struct ExactKeyModel: Codable {
    var createdAt: String = ""
}

@JCCodable
struct AliasedExactKeyModel: Codable {
    @JCAlias("created_at")
    var createdAt: String = ""
}

@Test func key精确匹配_不自动转snake_case() throws {
    let m = try JSONDecoder().decode(ExactKeyModel.self, from: Data(#"{"created_at":"x"}"#.utf8))
    #expect(m.createdAt == "")
}

@Test func key精确匹配_不做大小写不敏感() throws {
    let m = try JSONDecoder().decode(ExactKeyModel.self, from: Data(#"{"CREATEDAT":"x"}"#.utf8))
    #expect(m.createdAt == "")
}

@Test func 配了keyDecodingStrategy就按它的来() throws {
    let decoder = JSONDecoder()
    decoder.keyDecodingStrategy = .convertFromSnakeCase
    let m = try decoder.decode(ExactKeyModel.self, from: Data(#"{"created_at":"x"}"#.utf8))
    #expect(m.createdAt == "x")
}

@Test func 需要多候选key用JCAlias声明() throws {
    let m = try JSONDecoder().decode(AliasedExactKeyModel.self, from: Data(#"{"created_at":"x"}"#.utf8))
    #expect(m.createdAt == "x")
}

// ============================================================================
// public 模型（跨模块使用场景）
// ============================================================================

@JCCodable
public struct PublicModel: Codable {
    public var name: String = ""
    @JCCoerce(.scalar)
    public var age: Int = 0
}

@Test func public模型能正常编解码() throws {
    let m = try JSONDecoder().decode(PublicModel.self, from: Data("{\"name\":\"x\",\"age\":\"7\"}".utf8))
    #expect(m.name == "x")
    #expect(m.age == 7)
}

// ============================================================================
// 必填字段 + @JCAlias
// ============================================================================

@JCCodable
struct RequiredAliasModel: Codable {
    @JCAlias("user_id")
    var id: String
}

@JCCodable
struct RequiredFormattedAliasModel: Codable {
    @JCAlias("created_at")
    @JCFormat(.iso8601)
    var createdAt: Date
}

@JCCodable
struct OptionalFormattedAliasModel: Codable {
    @JCAlias("created_at")
    @JCFormat(.iso8601)
    var createdAt: Date = Date(timeIntervalSince1970: 0)
}

@JCCodable
struct RequiredArrayAliasModel: Codable {
    @JCAlias("items")
    var list: [String]
}

enum RequiredAliasEnum: Int, Codable { case a = 1, b = 2 }

@JCCodable
struct RequiredEnumAliasModel: Codable {
    @JCAlias("v")
    var e: RequiredAliasEnum
}

@Test func 必填字段也能用别名() throws {
    let m = try JSONDecoder().decode(RequiredAliasModel.self, from: Data(#"{"user_id":"A"}"#.utf8))
    #expect(m.id == "A")
}

@Test func 必填字段标准名优先于别名() throws {
    let m = try JSONDecoder().decode(RequiredAliasModel.self, from: Data(#"{"id":"B","user_id":"A"}"#.utf8))
    #expect(m.id == "B")
}

@Test func 必填字段别名没命中仍然抛错() {
    #expect(throws: DecodingError.self) {
        try JSONDecoder().decode(RequiredAliasModel.self, from: Data("{}".utf8))
    }
}

@Test func 必填字段的格式别名能解() throws {
    let m = try JSONDecoder().decode(RequiredFormattedAliasModel.self, from: Data(#"{"created_at":"2026-01-01T00:00:00Z"}"#.utf8))
    #expect(m.createdAt == Date(timeIntervalSince1970: 1767225600))
}

@Test func 可选字段的格式别名能解() throws {
    let m = try JSONDecoder().decode(OptionalFormattedAliasModel.self, from: Data(#"{"created_at":"2026-01-01T00:00:00Z"}"#.utf8))
    #expect(m.createdAt == Date(timeIntervalSince1970: 1767225600))
}

@Test func 必填集合字段也能用别名() throws {
    let m = try JSONDecoder().decode(RequiredArrayAliasModel.self, from: Data(#"{"items":["a"]}"#.utf8))
    #expect(m.list == ["a"])
}

@Test func 必填枚举字段也能用别名() throws {
    let m = try JSONDecoder().decode(RequiredEnumAliasModel.self, from: Data(#"{"v":2}"#.utf8))
    #expect(m.e == .b)
}

// ============================================================================
// Double / Float rawValue 枚举
// ============================================================================

enum DoubleRawEnum: Double, Codable { case low = 1.0, high = 2.0 }

@JCCodable
struct DoubleRawEnumModel: Codable {
    @JCCoerce(.scalar)
    var level: DoubleRawEnum = .low
}

@Test func Double枚举原始值也能强转() throws {
    let m = try JSONDecoder().decode(DoubleRawEnumModel.self, from: Data(#"{"level":"2.0"}"#.utf8))
    #expect(m.level == .high)
}

enum FloatRawEnum: Float, Codable { case low = 1.0, high = 2.0 }

@JCCodable
struct FloatRawEnumModel: Codable {
    @JCCoerce(.scalar)
    var level: FloatRawEnum = .low
}

@Test func Float枚举原始值也能强转() throws {
    let m = try JSONDecoder().decode(FloatRawEnumModel.self, from: Data(#"{"level":"2.0"}"#.utf8))
    #expect(m.level == .high)
}

@JCCodable
struct DoubleRawEnumArrayModel: Codable {
    var levels: [DoubleRawEnum] = []
}

@Test func Double枚举数组里不强转_整个集合降级() throws {
    // 集合不做强转："2.0" 解不成 Double 枚举 -> 整个集合降级
    let m = try JSONDecoder().decode(DoubleRawEnumArrayModel.self, from: Data(#"{"levels":["2.0",1]}"#.utf8))
    #expect(m.levels.isEmpty)
}
