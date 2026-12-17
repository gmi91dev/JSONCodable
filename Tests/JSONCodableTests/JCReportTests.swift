import Foundation
import Testing
@testable import JSONCodable

// ============================================================================
// 解码报告：记录「每个字段拿到了什么值、怎么处理的」
// ============================================================================

@JCCodable
struct ReportModel: Codable {
    var name: String = ""
    @JCCoerce(.scalar)
    var age: Int = 0
    var email: String = ""
    var gender: ReportGender = .unknown
    var nickname: String?
}

enum ReportGender: String, Codable {
    case male, female, unknown
}

@JCCodable
struct ReportOuter: Codable {
    var title: String = ""
    var inner: ReportInner = ReportInner()
}

@JCCodable
struct ReportInner: Codable {
    @JCCoerce(.scalar)
    var zip: String = ""
}

@Test func 记录每个字段拿到的值和处理方式() throws {
    let c = ReportCollector(level: .info)
    let m = try JCDecoder(collector: c).decode(ReportModel.self, from: Data("""
    {"name":"Tom","age":"18","email":null,"gender":"nope"}
    """.utf8))

    #expect(m.name == "Tom")
    #expect(m.age == 18)
    #expect(m.email == "")

    let byName = Dictionary(uniqueKeysWithValues: c.fields.map { ($0.propertyName, $0) })

    // 原样
    #expect(byName["name"]?.type == .origin)
    #expect(byName["name"]?.value as? String == "Tom")

    // 强转
    #expect(byName["age"]?.type == .coerced(from: "String"))
    #expect(byName["age"]?.value as? Int == 18)

    // null 兜底
    #expect(byName["email"]?.type == .fallback(.nullValue))
    #expect(byName["email"]?.value as? String == "")

    // 枚举非法兜底
    #expect(byName["gender"]?.type == .fallback(.invalidEnum))

    // 没出现过的字段（可选、缺失）
    #expect(byName["nickname"]?.type == .fallback(.missingKey))
}

@Test func 降级时报告里能看到原始值() throws {
    let c = ReportCollector(level: .info)
    _ = try JCDecoder(collector: c).decode(ReportModel.self, from: Data("""
    {"name":123,"age":"18","gender":"nope"}
    """.utf8))

    let byName = Dictionary(uniqueKeysWithValues: c.fields.map { ($0.propertyName, $0) })

    // 类型不对 -> 原始值是什么
    #expect(byName["name"]?.type == .fallback(.typeMismatch))
    #expect(byName["name"]?.detail == "原值 123（Int）")

    // 枚举非法 -> 原始值是什么
    #expect(byName["gender"]?.type == .fallback(.invalidEnum))
    #expect(byName["gender"]?.detail == "原值 \"nope\"（String）")

    // 缺失 / null 没有原始值
    #expect(byName["email"]?.detail == nil)
    #expect(byName["nickname"]?.detail == nil)
}

@Test func info级别记录全部字段_debug级别只记问题字段() throws {
    let all = ReportCollector(level: .info)
    _ = try JCDecoder(collector: all).decode(ReportModel.self, from: Data("{\"name\":\"Tom\"}".utf8))
    #expect(all.fields.count == 5)
    #expect(all.issues.count == 4)

    let onlyProblems = ReportCollector(level: .debug)
    _ = try JCDecoder(collector: onlyProblems).decode(ReportModel.self, from: Data("{\"name\":\"Tom\"}".utf8))
    #expect(onlyProblems.fields.count == 4)
    #expect(onlyProblems.fields.allSatisfy { $0.isProblem })
}

@Test func 不传收集器时行为不变() throws {
    // 不传收集器 -> 正常容错解码，不记录、不中断
    let m = try JSONDecoder().decode(ReportModel.self, from: Data("{\"age\":\"18\"}".utf8))
    #expect(m.age == 18)
    #expect(m.name == "")
}

@Test func 嵌套模型记录完整路径() throws {
    let c = ReportCollector(level: .info)
    _ = try JCDecoder(collector: c).decode(ReportOuter.self, from: Data("{\"inner\":{\"zip\":123}}".utf8))

    let zip = c.fields.first { $0.propertyName == "zip" }
    // 路径是 JSON 里的路径（不是模型名）
    #expect(zip?.codingPath == ["inner", "zip"])
    #expect(zip?.modelName == "ReportInner")
    // 123 -> String 能强转 -> 记 coerced，不是类型不符
    #expect(zip?.type == .coerced(from: "Int"))
}

@JCCodable
struct ReportHouse: Codable {
    var city: String = ""
    var zip: Int = 0
}

@JCCodable
struct ReportEstate: Codable {
    var houses: [ReportHouse] = []
}

@Test func 数组元素的路径带下标() throws {
    let c = ReportCollector(level: .info)
    let json = #"{"houses":[{"city":"X","zip":1},{"city":"Y","zip":"bad"}]}"#
    _ = try JCDecoder(collector: c).decode(ReportEstate.self, from: Data(json.utf8))

    // 两个 House 的字段路径要能分清是第几个
    let paths = c.fields.filter { $0.propertyName == "city" }.map(\.codingPath)
    #expect(paths.contains(["houses[0]", "city"]))
    #expect(paths.contains(["houses[1]", "city"]))

    // 出问题的是第二个元素的 zip
    let badZip = c.fields.first { $0.propertyName == "zip" && $0.isProblem }
    #expect(badZip?.codingPath == ["houses[1]", "zip"])
    #expect(badZip?.detail == "原值 \"bad\"（String）")
}

@Test func summary是排版好的文本() throws {
    let c = ReportCollector(level: .info)
    _ = try JCDecoder(collector: c).decode(ReportModel.self, from: Data("{\"name\":\"Tom\",\"age\":\"18\"}".utf8))

    let text = c.summary
    #expect(text.contains("[JSONCodable] ReportModel"))
    #expect(text.contains("name"))
    #expect(text.contains("age"))
    #expect(text.contains("18"))
}

@JCCodable
struct AliasModel: Codable {
    @JCAlias("user_id", "userId")
    var id: String = ""
}

@Test func 别名命中记为别名_不误报缺失() throws {
    let c = ReportCollector(level: .info)
    let m = try JCDecoder(collector: c).decode(AliasModel.self, from: Data("{\"user_id\":\"A\"}".utf8))

    #expect(m.id == "A")
    // 别名命中 -> 记成 alias，不记成 missingKey，也不算问题
    #expect(c.fields.first?.type == .alias)
    #expect(c.issues.isEmpty)
}

@JCCodable
struct AliasPathModel: Codable {
    @JCAlias("user_id", "userId")
    var id: String = ""
}

@Test func 别名命中的路径显示命中的key() throws {
    let c = ReportCollector(level: .info)
    _ = try JCDecoder(collector: c).decode(AliasPathModel.self, from: Data(#"{"user_id":"A1"}"#.utf8))

    let id = c.fields.first { $0.propertyName == "id" }
    #expect(id?.type == .alias)
    // 路径显示命中的那个 key，不是标准 key
    #expect(id?.codingPath == ["user_id"])
}

@JCCodable
struct AliasNestedPathModel: Codable {
    @JCAlias("address_info.city")
    var city: String = ""
}

@Test func 嵌套别名的路径是完整路径() throws {
    let c = ReportCollector(level: .info)
    _ = try JCDecoder(collector: c).decode(AliasNestedPathModel.self, from: Data(#"{"address_info":{"city":"上海"}}"#.utf8))

    let city = c.fields.first { $0.propertyName == "city" }
    #expect(city?.codingPath == ["address_info", "city"])
}

@JCCodable
struct AliasCustomer: Codable {
    var name: String = ""
}

@JCCodable
struct AliasOrder: Codable {
    @JCAlias("buyer")
    var customer: AliasCustomer = AliasCustomer()
}

@Test func 别名命中嵌套模型_它自己的字段路径不受影响() throws {
    let c = ReportCollector(level: .info)
    _ = try JCDecoder(collector: c).decode(AliasOrder.self, from: Data(#"{"buyer":{"name":"Tom"}}"#.utf8))

    // 嵌套模型自己的字段路径照旧
    let name = c.fields.first { $0.propertyName == "name" }
    #expect(name?.codingPath == ["buyer", "name"])
    // 属性本身显示命中的别名
    let customer = c.fields.first { $0.propertyName == "customer" }
    #expect(customer?.codingPath == ["buyer"])
}

enum AliasPayChannel: Int, Codable {
    case none = 0, alipay = 1, wechat = 2
}

@JCCodable
struct AliasEnumModel: Codable {
    @JCAlias("pay_type")
    @JCCoerce(.scalar)
    var payChannel: AliasPayChannel = .none
}

@Test func 别名命中后枚举也做强转() throws {
    // 标准名缺失、走别名：别名拿到的是字符串 "1"，Int 枚举要能强转成 1
    let m = try JSONDecoder().decode(AliasEnumModel.self, from: Data("{\"pay_type\":\"1\"}".utf8))
    #expect(m.payChannel == .alipay)
}

@Test func 别名也没命中才算缺失() throws {
    let c = ReportCollector(level: .info)
    _ = try JCDecoder(collector: c).decode(AliasModel.self, from: Data("{}".utf8))

    #expect(c.fields.first?.type == .fallback(.missingKey))
    #expect(c.issues.count == 1)
}

@Test func 收集器可以复用_每次解码各自独立() throws {
    let c = ReportCollector(level: .info)
    _ = try JCDecoder(collector: c).decode(ReportModel.self, from: Data("{\"name\":\"a\"}".utf8))
    let first = c.fields.count
    _ = try JCDecoder(collector: c).decode(ReportModel.self, from: Data("{\"name\":\"b\"}".utf8))
    #expect(c.fields.count == first * 2)
}
