import Foundation
import Testing
@testable import JSONCodable

// ============================================================================
// 类型强转
// ============================================================================

@JCCodable
struct CoerceModel: Codable {
    @JCCoerce(.scalar)
    var int: Int = 0
    @JCCoerce(.scalar)
    var double: Double = 0
    @JCCoerce(.scalar)
    var bool: Bool = false
    @JCCoerce(.scalar)
    var string: String = ""
}

@Test func 字符串强转成数字和布尔() throws {
    let m = try JSONDecoder().decode(CoerceModel.self, from: Data("""
    {"int":"18","double":"3.5","bool":"true"}
    """.utf8))
    #expect(m.int == 18)
    #expect(m.double == 3.5)
    #expect(m.bool == true)
}

@Test func 数字强转成字符串() throws {
    let m = try JSONDecoder().decode(CoerceModel.self, from: Data("{\"string\":123}".utf8))
    #expect(m.string == "123")
}

@Test func 布尔强转成数字() throws {
    let m = try JSONDecoder().decode(CoerceModel.self, from: Data("{\"int\":true}".utf8))
    #expect(m.int == 1)
}

@Test func 转不了的用初始值() throws {
    let m = try JSONDecoder().decode(CoerceModel.self, from: Data("{\"int\":\"abc\"}".utf8))
    #expect(m.int == 0)
}

// ============================================================================
// 枚举：零配置
// ============================================================================

enum Gender: String, Codable {
    case male, female, unknown
}

enum Status: Int, Codable {
    case pending = 0, paid = 1
}

/// raw value 是数字的 String 枚举（测「原始值类型不匹配自动转换」）
enum Grade: String, Codable {
    case one = "1", two = "2"
}

struct WorkState: RawRepresentable, Codable {
    var rawValue: String
    static let working = WorkState(rawValue: "1")
    static let nowork = WorkState(rawValue: "-1")
}

@JCCodable
struct EnumModel: Codable {
    var gender: Gender = .unknown
    @JCCoerce(.scalar)
    var status: Status = .pending
    @JCCoerce(.scalar)
    var grade: Grade = .two
    @JCCoerce(.scalar)
    var workState: WorkState = .nowork
}

@Test func 枚举正常值() throws {
    let m = try JSONDecoder().decode(EnumModel.self, from: Data("""
    {"gender":"male","status":1,"workState":"1"}
    """.utf8))
    #expect(m.gender == .male)
    #expect(m.status == .paid)
    #expect(m.workState.rawValue == "1")
}

@Test func 枚举非法值用初始值() throws {
    let m = try JSONDecoder().decode(EnumModel.self, from: Data("""
    {"gender":"nope","status":9}
    """.utf8))
    #expect(m.gender == .unknown)
    #expect(m.status == .pending)
}

@Test func 枚举原始值类型不匹配自动转换() throws {
    let m = try JSONDecoder().decode(EnumModel.self, from: Data("""
    {"grade":1,"status":"1"}
    """.utf8))
    // String 枚举收到数字 1 -> 转成 raw value "1"
    #expect(m.grade == .one)
    // Int 枚举收到字符串 "1" -> 转成 raw value 1
    #expect(m.status == .paid)
}

@Test func RawRepresentable结构体收到原始值() throws {
    let m = try JSONDecoder().decode(EnumModel.self, from: Data("{\"workState\":-1}".utf8))
    #expect(m.workState.rawValue == "-1")
}

// ============================================================================
// 强转是扩展功能：默认关闭，@JCCoerce 开启
// ============================================================================

@JCCodable
struct StrictModel: Codable {
    var int: Int = 0
    var string: String = ""
}

@Test func 默认不强转_类型不符用初始值() throws {
    let m = try JSONDecoder().decode(StrictModel.self, from: Data(#"{"int":"18","string":123}"#.utf8))
    #expect(m.int == 0)
    #expect(m.string == "")
}

@Test func 标了JCCoerce才强转() throws {
    let m = try JSONDecoder().decode(CoerceModel.self, from: Data(#"{"int":"18"}"#.utf8))
    #expect(m.int == 18)
}

/// 自定义规则：去掉 "#" 再按数字解析
struct StripHashRule: JCCoercionRule {
    func coerce(_ value: JCAny, to type: Any.Type) -> Any? {
        guard let s = value.stringValue else { return nil }
        let cleaned = s.replacingOccurrences(of: "#", with: "")
        return Int(cleaned) ?? Double(cleaned)
    }
}

@JCCodable
struct CustomRuleModel: Codable {
    @JCCoerce(.custom(StripHashRule()))
    var code: Int = 0
}

@Test func 自定义规则怎么转由用户定() throws {
    let m = try JSONDecoder().decode(CustomRuleModel.self, from: Data(#"{"code":"1#8"}"#.utf8))
    #expect(m.code == 18)
}

@Test func 自定义规则转不了用初始值() throws {
    let m = try JSONDecoder().decode(CustomRuleModel.self, from: Data(#"{"code":"abc"}"#.utf8))
    #expect(m.code == 0)
}

@JCCodable
struct StrictRequiredModel: Codable {
    var id: String
}

@Test func 默认不强转_必填字段类型不符抛错() {
    #expect(throws: DecodingError.self) {
        try JSONDecoder().decode(StrictRequiredModel.self, from: Data(#"{"id":123}"#.utf8))
    }
}

// ============================================================================
// 可选标量
// ============================================================================

@JCCodable
struct OptionalScalarModel: Codable {
    @JCCoerce(.scalar)
    var age: Int?
    @JCCoerce(.scalar)
    var name: String?
    @JCCoerce(.scalar)
    var flag: Bool?
}

@Test func 可选标量也按规则强转() throws {
    let m = try JSONDecoder().decode(OptionalScalarModel.self, from: Data(#"{"age":"18","name":5,"flag":"true"}"#.utf8))
    #expect(m.age == 18)
    #expect(m.name == "5")
    #expect(m.flag == true)
}

@Test func 可选标量转不了是nil() throws {
    let m = try JSONDecoder().decode(OptionalScalarModel.self, from: Data(#"{"age":"abc"}"#.utf8))
    #expect(m.age == nil)
}

// ============================================================================
// 枚举：可选 / 必填 / 字符串化
// ============================================================================

enum EnumLevel: Int, Codable { case low = 1, high = 2 }

@JCCodable
struct OptEnumModel: Codable {
    @JCCoerce(.scalar) var level: EnumLevel?
}

@JCCodable
struct RequiredEnumModel: Codable {
    @JCCoerce(.scalar) var level: EnumLevel
}

@JCCodable
struct StringifiedEnumModel: Codable {
    @JCCoerce(.stringifiedJSON) var level: EnumLevel = .low
}

@JCCodable
struct OptStringifiedEnumModel: Codable {
    @JCCoerce(.stringifiedJSON) var level: EnumLevel?
}

@Test func 可选枚举也按规则重建() throws {
    let m = try JSONDecoder().decode(OptEnumModel.self, from: Data(#"{"level":"2"}"#.utf8))
    #expect(m.level == .high)
}

@Test func 必填枚举也按规则重建() throws {
    let m = try JSONDecoder().decode(RequiredEnumModel.self, from: Data(#"{"level":"2"}"#.utf8))
    #expect(m.level == .high)
}

@Test func 枚举也能字符串化二次解析() throws {
    let m = try JSONDecoder().decode(StringifiedEnumModel.self, from: Data(#"{"level":"2"}"#.utf8))
    #expect(m.level == .high)
}

@Test func 可选枚举也能字符串化二次解析() throws {
    let m = try JSONDecoder().decode(OptStringifiedEnumModel.self, from: Data(#"{"level":"2"}"#.utf8))
    #expect(m.level == .high)
}

// ============================================================================
// .stringifiedJSON：标量 / 必填 / 别名
// ============================================================================

@JCCodable
struct StringifiedScalarModel: Codable {
    @JCCoerce(.stringifiedJSON) var age: Int = 0
}

@JCCodable
struct StringifiedRequiredScalarModel: Codable {
    @JCCoerce(.stringifiedJSON) var age: Int
}

@JCCodable
struct StringifiedAliasScalarModel: Codable {
    @JCAlias("a")
    @JCCoerce(.stringifiedJSON) var age: Int = 0
}

@JCCodable
struct StringifiedAliasEnumModel: Codable {
    @JCAlias("v")
    @JCCoerce(.stringifiedJSON) var level: EnumLevel = .low
}

@Test func 标量也能字符串化二次解析() throws {
    let m = try JSONDecoder().decode(StringifiedScalarModel.self, from: Data(#"{"age":"18"}"#.utf8))
    #expect(m.age == 18)
}

@Test func 必填标量也能字符串化二次解析() throws {
    let m = try JSONDecoder().decode(StringifiedRequiredScalarModel.self, from: Data(#"{"age":"18"}"#.utf8))
    #expect(m.age == 18)
}

@Test func 标量别名也能字符串化二次解析() throws {
    let m = try JSONDecoder().decode(StringifiedAliasScalarModel.self, from: Data(#"{"a":"18"}"#.utf8))
    #expect(m.age == 18)
}

@Test func 枚举别名也能字符串化二次解析() throws {
    let m = try JSONDecoder().decode(StringifiedAliasEnumModel.self, from: Data(#"{"v":"2"}"#.utf8))
    #expect(m.level == .high)
}

// ============================================================================
// 非常规 RawValue 的枚举（Int64 / UInt8 …）+ 标量强转
// ============================================================================

enum Level64: Int64, Codable {
    case low = 1
    case high = 2
}

@JCCodable
struct Level64Model: Codable {
    @JCCoerce(.scalar)
    var level: Level64 = .low
}

enum Level8: UInt8, Codable {
    case low = 1
    case high = 200
}

@JCCodable
struct Level8Model: Codable {
    @JCCoerce(.scalar)
    var level: Level8 = .low
}

@JCCodable
struct Int32Model: Codable {
    @JCCoerce(.scalar)
    var count: Int32 = 0
}

@Test func Int64枚举能按原始值重建() throws {
    let m = try JSONDecoder().decode(Level64Model.self, from: Data(#"{"level":"2"}"#.utf8))
    #expect(m.level == .high)
}

@Test func UInt8枚举能按原始值重建() throws {
    let m = try JSONDecoder().decode(Level8Model.self, from: Data(#"{"level":"200"}"#.utf8))
    #expect(m.level == .high)
}

@Test func 枚举原始值越界_按类型不符处理不重建() throws {
    let m = try JSONDecoder().decode(TinyModel.self, from: Data(#"{"level":"300"}"#.utf8))
    #expect(m.level == .low)
}

enum Tiny: Int8, Codable { case low = 1, high = 2 }

@JCCodable
struct TinyModel: Codable {
    @JCCoerce(.scalar)
    var level: Tiny = .low
}

@Test func 非Int整型属性也能强转() throws {
    let m = try JSONDecoder().decode(Int32Model.self, from: Data(#"{"count":"7"}"#.utf8))
    #expect(m.count == 7)
}

@Test func 非Int整型属性越界_用默认值() throws {
    let m = try JSONDecoder().decode(Int32Model.self, from: Data(#"{"count":"9999999999"}"#.utf8))
    #expect(m.count == 0)
}

// ============================================================================
// 覆盖补齐：scalarAndStringifiedJSON / 不生效的属性
// ============================================================================

@JCCodable
struct BothRulesModel: Codable {
    @JCCoerce(.scalarAndStringifiedJSON)
    var age: Int = 0
    @JCCoerce(.scalarAndStringifiedJSON)
    var list: [Int] = []
}

@Test func scalarAndStringifiedJSON_两样都能用() throws {
    // 标量
    let a = try JSONDecoder().decode(BothRulesModel.self, from: Data(#"{"age":"18"}"#.utf8))
    #expect(a.age == 18)
    // 字符串化的 JSON
    let b = try JSONDecoder().decode(BothRulesModel.self, from: Data(#"{"list":"[1,2]"}"#.utf8))
    #expect(b.list == [1, 2])
}

@JCCodable
struct CoerceOnAnyModel: Codable {
    @JCCoerce(.scalar)
    var any: JCAny = .null
}

@Test func JCCoerce对JCAny不生效() throws {
    // 标了 .scalar 也不强转 —— JCAny 原样拿到字符串 "123"
    let m = try JSONDecoder().decode(CoerceOnAnyModel.self, from: Data(#"{"any":"123"}"#.utf8))
    #expect(m.any.rawValue as? String == "123")
}

@JCCodable
struct CoerceWithFormatModel: Codable {
    // 标了强转，但同时有格式 —— 格式优先
    @JCCoerce(.scalar)
    @JCFormat(.iso8601)
    var date: Date = Date(timeIntervalSince1970: 0)
}

@Test func JCCoerce对带格式的属性不生效_格式优先() throws {
    // "18" 不是 ISO8601 日期；强转不该把 "18" 改成别的值 -> 用默认值
    let m = try JSONDecoder().decode(CoerceWithFormatModel.self, from: Data(#"{"date":"18"}"#.utf8))
    #expect(m.date == Date(timeIntervalSince1970: 0))
    // 正常 ISO8601 还是按格式解
    let ok = try JSONDecoder().decode(CoerceWithFormatModel.self, from: Data(#"{"date":"1970-01-01T00:00:00Z"}"#.utf8))
    #expect(ok.date == Date(timeIntervalSince1970: 0))
}
