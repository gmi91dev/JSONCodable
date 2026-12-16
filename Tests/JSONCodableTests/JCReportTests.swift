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
    let m = try JSONDecoder().decode(ReportModel.self, from: Data("""
    {"name":"Tom","age":"18","email":null,"gender":"nope"}
    """.utf8), collector: c)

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

@Test func info级别记录全部字段_debug级别只记问题字段() throws {
    let all = ReportCollector(level: .info)
    _ = try JSONDecoder().decode(ReportModel.self, from: Data("{\"name\":\"Tom\"}".utf8), collector: all)
    #expect(all.fields.count == 5)
    #expect(all.issues.count == 4)

    let onlyProblems = ReportCollector(level: .debug)
    _ = try JSONDecoder().decode(ReportModel.self, from: Data("{\"name\":\"Tom\"}".utf8), collector: onlyProblems)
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
    _ = try JSONDecoder().decode(ReportOuter.self, from: Data("{\"inner\":{\"zip\":123}}".utf8), collector: c)

    let zip = c.fields.first { $0.propertyName == "zip" }
    #expect(zip?.codingPath == ["ReportInner", "zip"])
    #expect(zip?.modelName == "ReportInner")
    // 123 -> String 能强转 -> 记 coerced，不是类型不符
    #expect(zip?.type == .coerced(from: "Int"))
}

@Test func summary是排版好的文本() throws {
    let c = ReportCollector(level: .info)
    _ = try JSONDecoder().decode(ReportModel.self, from: Data("{\"name\":\"Tom\",\"age\":\"18\"}".utf8), collector: c)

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

@Test func 别名命中记为原样_不误报缺失() throws {
    let c = ReportCollector(level: .info)
    let m = try JSONDecoder().decode(AliasModel.self, from: Data("{\"user_id\":\"A\"}".utf8), collector: c)

    #expect(m.id == "A")
    // 别名命中 -> 拿到了真值 -> 不该记成 missingKey
    #expect(c.fields.first?.type == .origin)
    #expect(c.issues.isEmpty)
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
    _ = try JSONDecoder().decode(AliasModel.self, from: Data("{}".utf8), collector: c)

    #expect(c.fields.first?.type == .fallback(.missingKey))
    #expect(c.issues.count == 1)
}

@Test func 收集器可以复用_每次解码各自独立() throws {
    let c = ReportCollector(level: .info)
    _ = try JSONDecoder().decode(ReportModel.self, from: Data("{\"name\":\"a\"}".utf8), collector: c)
    let first = c.fields.count
    _ = try JSONDecoder().decode(ReportModel.self, from: Data("{\"name\":\"b\"}".utf8), collector: c)
    #expect(c.fields.count == first * 2)
}
