import Foundation
import Testing
@testable import JSONCodable

// ============================================================================
// 字符串化 JSON 的二次解析 + decode(atPath:) 报告 + 报告文本
//
// 目标对象收到数组、目标数组收到单个值：**不强转**，走默认值 / 抛错（精确匹配）。
// ============================================================================

@JCCodable
struct ShapeAddress: Codable {
    var city: String = ""
    var zip: String = ""
}

@JCCodable
struct ShapePerson: Codable {
    var name: String = ""
    @JCCoerce(.stringifiedJSON)
    var address: ShapeAddress = ShapeAddress()
}

@JCCodable
struct ShapeRequired: Codable {
    @JCCoerce(.stringifiedJSON)
    var address: ShapeAddress
}

@JCCodable
struct ShapeAlias: Codable {
    @JCAlias("addr")
    @JCCoerce(.stringifiedJSON)
    var address: ShapeAddress = ShapeAddress()
}

@Test func 目标对象收到数组_不强转_用默认值() throws {
    let json = #"{"name":"a","address":[{"city":"X","zip":"1"}]}"#
    let p = try JSONDecoder().decode(ShapePerson.self, from: Data(json.utf8))
    #expect(p.address.city == "")
    #expect(p.address.zip == "")
}

@Test func 值是字符串化的JSON_二次解析() throws {
    let p = try JSONDecoder().decode(ShapePerson.self, from: Data(#"{"address":"{\"city\":\"X\"}"}"#.utf8))
    #expect(p.address.city == "X")
}

@Test func 目标对象收到数组_报告记为类型不符() throws {
    let c = ReportCollector(level: .info)
    _ = try JSONDecoder().decode(ShapePerson.self, from: Data(#"{"address":[{"city":"X"}]}"#.utf8), collector: c)
    let address = c.fields.first { $0.propertyName == "address" }
    #expect(address?.type == .fallback(.typeMismatch))
}

@Test func 字符串化JSON记为coerced() throws {
    let c = ReportCollector(level: .info)
    _ = try JSONDecoder().decode(ShapePerson.self, from: Data(#"{"address":"{\"city\":\"X\"}"}"#.utf8), collector: c)
    let address = c.fields.first { $0.propertyName == "address" }
    #expect(address?.type == .coerced(from: "String"))
}

@Test func 形状对得上时行为不变() throws {
    let c = ReportCollector(level: .info)
    let json = #"{"name":"a","address":{"city":"X"}}"#
    let p = try JSONDecoder().decode(ShapePerson.self, from: Data(json.utf8), collector: c)
    #expect(p.address.city == "X")
    // 没发生强转 -> 记原样
    let address = c.fields.first { $0.propertyName == "address" }
    #expect(address?.type == .origin)
}

@Test func 别名指向模型类型_形状正确时正常() throws {
    let m = try JSONDecoder().decode(ShapeAlias.self, from: Data(#"{"addr":{"city":"X"}}"#.utf8))
    #expect(m.address.city == "X")
}

@Test func 别名指向模型类型_实际是数组时不强转() throws {
    let m = try JSONDecoder().decode(ShapeAlias.self, from: Data(#"{"addr":[{"city":"X"}]}"#.utf8))
    #expect(m.address.city == "")
}

@Test func 必填字段收到数组_抛错() throws {
    #expect(throws: DecodingError.self) {
        try JSONDecoder().decode(ShapeRequired.self, from: Data(#"{"address":[{"city":"X"}]}"#.utf8))
    }
}

@Test func 形状对不上又转不了时用默认值() throws {
    let p = try JSONDecoder().decode(ShapePerson.self, from: Data(#"{"address":"not json"}"#.utf8))
    #expect(p.address.city == "")
}

// ============================================================================
// decode(atPath:)：包装层场景也要有报告
// ============================================================================
@JCCodable
struct AtPathPerson: Codable {
    var name: String = ""
    @JCCoerce(.scalar)
    var age: Int = 0
}

@Test func atPath解码有报告() throws {
    let c = ReportCollector(level: .info)
    let json = #"{"code":0,"data":{"person":{"name":"a","age":"18"}}}"#
    let p = try JSONDecoder().decode(AtPathPerson.self, from: Data(json.utf8), atPath: "data.person", collector: c)
    #expect(p.name == "a")
    #expect(p.age == 18)
    #expect(c.fields.count == 2)
    #expect(c.fields.first { $0.propertyName == "age" }?.type == .coerced(from: "String"))
}

@Test func atPath不传收集器时行为不变() throws {
    let json = #"{"data":{"person":{"name":"a"}}}"#
    let p = try JSONDecoder().decode(AtPathPerson.self, from: Data(json.utf8), atPath: "data.person")
    #expect(p.name == "a")
}

@Test func atPath便捷方法也支持收集器() throws {
    let c = ReportCollector(level: .info)
    let json = #"{"data":{"person":{"name":"a"}}}"#
    let p = AtPathPerson.decode(atPath: "data.person", from: Data(json.utf8), collector: c)
    #expect(p?.name == "a")
    // info 级别记录全部字段：name 原样取到，age 缺失兜底
    #expect(c.fields.count == 2)
    #expect(c.fields.first { $0.propertyName == "name" }?.type == .origin)
}

// ============================================================================
// 报告文本：可选值不能带 Optional(...) 外壳
// ============================================================================

@Test func 字段描述不带Optional外壳() {
    let report = FieldReport(propertyName: "name", value: "Tom", type: .origin,
                              modelName: "M", codingPath: ["name"])
    #expect(report.description.contains("Tom"))
    #expect(!report.description.contains("Optional"))
}

@Test func 字段值为空时显示nil() {
    let report = FieldReport(propertyName: "name", value: nil, type: .fallback(.missingKey),
                              modelName: "M", codingPath: ["name"])
    #expect(report.displayValue == "nil")
    #expect(!report.description.contains("Optional"))
}

// ============================================================================
// 集合特化：目标是数组，实际是单个值 -> 包成 1 元素数组
// ============================================================================

@JCCodable
struct ShapeHouse: Codable {
    var city: String = ""
    var createdAt: Date = Date(timeIntervalSince1970: 0)
}

@JCCodable
struct ShapeEstate: Codable {
    @JCCoerce(.stringifiedJSON)
    var houses: [ShapeHouse] = []
}

@JCCodable
struct ShapeEstateRequired: Codable {
    var houses: [ShapeHouse]
}

@JCCodable
struct ShapeEstateAlias: Codable {
    @JCAlias("list")
    @JCCoerce(.stringifiedJSON)
    var houses: [ShapeHouse] = []
}

@Test func 集合属性收到单个对象_不强转_为空集合() throws {
    let json = #"{"houses":{"city":"X"}}"#
    let e = try JSONDecoder().decode(ShapeEstate.self, from: Data(json.utf8))
    #expect(e.houses.isEmpty)
}

@Test func 集合属性收到单个对象_报告记为类型不符() throws {
    let c = ReportCollector(level: .info)
    let json = #"{"houses":{"city":"X"}}"#
    _ = try JSONDecoder().decode(ShapeEstate.self, from: Data(json.utf8), collector: c)
    let houses = c.fields.first { $0.propertyName == "houses" }
    #expect(houses?.type == .fallback(.typeMismatch))
}

@Test func 集合属性收到null仍然是空集合() throws {
    let json = #"{"houses":null}"#
    let e = try JSONDecoder().decode(ShapeEstate.self, from: Data(json.utf8))
    #expect(e.houses.isEmpty)
}

@Test func 集合属性缺失仍然是空集合() throws {
    let e = try JSONDecoder().decode(ShapeEstate.self, from: Data("{}".utf8))
    #expect(e.houses.isEmpty)
}

@Test func 集合属性收到解不了的单值_为空集合() throws {
    let json = #"{"houses":"not a house"}"#
    let e = try JSONDecoder().decode(ShapeEstate.self, from: Data(json.utf8))
    #expect(e.houses.isEmpty)
}

@Test func 集合属性本来就是数组不受影响() throws {
    let json = #"{"houses":[{"city":"X"},{"city":"Y"}]}"#
    let e = try JSONDecoder().decode(ShapeEstate.self, from: Data(json.utf8))
    #expect(e.houses.count == 2)
    #expect(e.houses.map(\.city) == ["X", "Y"])
}

@Test func 必填集合属性收到单个对象_抛错() throws {
    let json = #"{"houses":{"city":"X"}}"#
    #expect(throws: DecodingError.self) {
        try JSONDecoder().decode(ShapeEstateRequired.self, from: Data(json.utf8))
    }
}

@Test func 必填集合属性收到解不了的单值仍然抛错() {
    let json = #"{"houses":"not a house"}"#
    #expect(throws: DecodingError.self) {
        try JSONDecoder().decode(ShapeEstateRequired.self, from: Data(json.utf8))
    }
}

@Test func 别名指向单个对象给集合属性_不强转() throws {
    let json = #"{"list":{"city":"X"}}"#
    let e = try JSONDecoder().decode(ShapeEstateAlias.self, from: Data(json.utf8))
    #expect(e.houses.isEmpty)
}

@Test func 别名指向字符串化JSON给集合属性也生效() throws {
    let json = #"{"list":"[{\"city\":\"X\"}]"}"#
    let e = try JSONDecoder().decode(ShapeEstateAlias.self, from: Data(json.utf8))
    #expect(e.houses.count == 1)
    #expect(e.houses.first?.city == "X")
}

@Test func 集合属性收到字符串化的JSON数组() throws {
    let json = #"{"houses":"[{\"city\":\"X\"}]"}"#
    let e = try JSONDecoder().decode(ShapeEstate.self, from: Data(json.utf8))
    #expect(e.houses.count == 1)
    #expect(e.houses.first?.city == "X")
}
