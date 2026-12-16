import Foundation
import Testing
@testable import JSONCodable

// ============================================================================
// 集合元素：逐个解，坏元素跳过而不是整组报废
// ============================================================================

@JCCodable
struct ElemHouse: Codable {
    var city: String = ""
    var count: Int = 0
}

@JCCodable
struct ElemEstate: Codable {
    var houses: [ElemHouse] = []
    var names: [String] = []
    var numbers: [Int] = []
}

@JCCodable
struct ElemEstateRequired: Codable {
    var houses: [ElemHouse]
}

@JCCodable
struct ElemEstateAlias: Codable {
    @JCAlias("list")
    var houses: [ElemHouse] = []
}

@Test func 集合里一个元素坏掉_好元素照常拿() throws {
    // 第二个元素是数组（解不成 House）—— 不该把第一个也带走
    let json = #"{"houses":[{"city":"X"},["oops"]]}"#
    let e = try JSONDecoder().decode(ElemEstate.self, from: Data(json.utf8))
    #expect(e.houses.count == 1)
    #expect(e.houses.first?.city == "X")
}

@Test func 集合里元素完全解不出来_降级为空集合() throws {
    let json = #"{"houses":[["oops"],["nope"]]}"#
    let e = try JSONDecoder().decode(ElemEstate.self, from: Data(json.utf8))
    #expect(e.houses.isEmpty)
}

@Test func 集合快路径不受影响() throws {
    // 正常数组走原来的快路径，报告里记原样
    let c = ReportCollector(level: .info)
    let json = #"{"houses":[{"city":"X"},{"city":"Y"}]}"#
    _ = try JSONDecoder().decode(ElemEstate.self, from: Data(json.utf8), collector: c)
    let houses = c.fields.first { $0.propertyName == "houses" }
    #expect(houses?.type == .origin)
    let value = houses?.value as? [ElemHouse]
    #expect(value?.count == 2)
}

@Test func 集合丢了元素_报告记为coerced() throws {
    let c = ReportCollector(level: .info)
    let json = #"{"houses":[{"city":"X"},["oops"]]}"#
    _ = try JSONDecoder().decode(ElemEstate.self, from: Data(json.utf8), collector: c)
    let houses = c.fields.first { $0.propertyName == "houses" }
    #expect(houses?.type == .coerced(from: "Array"))
}

@Test func 必填集合里一个元素坏掉_不抛错() throws {
    let json = #"{"houses":[{"city":"X"},["oops"]]}"#
    let e = try JSONDecoder().decode(ElemEstateRequired.self, from: Data(json.utf8))
    #expect(e.houses.count == 1)
    #expect(e.houses.first?.city == "X")
}

@Test func 必填集合里元素全坏_抛错() {
    let json = #"{"houses":[["oops"]]}"#
    #expect(throws: DecodingError.self) {
        try JSONDecoder().decode(ElemEstateRequired.self, from: Data(json.utf8))
    }
}

@Test func 别名指向集合_元素坏掉_好元素照常拿() throws {
    let json = #"{"list":[{"city":"X"},["oops"]]}"#
    let e = try JSONDecoder().decode(ElemEstateAlias.self, from: Data(json.utf8))
    #expect(e.houses.count == 1)
    #expect(e.houses.first?.city == "X")
}

// ============================================================================
// 集合元素：标量强转下放
// ============================================================================

@Test func 集合里数字强转成字符串() throws {
    let json = #"{"names":[5,"ok"]}"#
    let e = try JSONDecoder().decode(ElemEstate.self, from: Data(json.utf8))
    #expect(e.names == ["5", "ok"])
}

@Test func 集合里字符串强转成数字() throws {
    let json = #"{"numbers":["18",7]}"#
    let e = try JSONDecoder().decode(ElemEstate.self, from: Data(json.utf8))
    #expect(e.numbers == [18, 7])
}

@Test func 集合里转不了的元素跳过() throws {
    let json = #"{"numbers":["abc",7]}"#
    let e = try JSONDecoder().decode(ElemEstate.self, from: Data(json.utf8))
    #expect(e.numbers == [7])
}

// ============================================================================
// 集合元素：枚举强转下放
// ============================================================================

enum ElemChannel: Int, Codable {
    case none = 0, alipay = 1, wechat = 2
}

@JCCodable
struct ElemChannels: Codable {
    var channels: [ElemChannel] = []
}

@Test func 集合里枚举按原始值重建() throws {
    // "1" -> alipay（标量枚举本来就有这个能力，现在下放到集合元素）
    let json = #"{"channels":["1",2]}"#
    let e = try JSONDecoder().decode(ElemChannels.self, from: Data(json.utf8))
    #expect(e.channels == [.alipay, .wechat])
}

@Test func 集合里枚举收到单个值_不强转() throws {
    // 单个值不会包成 1 元素数组
    let json = #"{"channels":"1"}"#
    let e = try JSONDecoder().decode(ElemChannels.self, from: Data(json.utf8))
    #expect(e.channels.isEmpty)
}

@Test func 集合里枚举非法值跳过() throws {
    let json = #"{"channels":["9",1]}"#
    let e = try JSONDecoder().decode(ElemChannels.self, from: Data(json.utf8))
    #expect(e.channels == [.alipay])
}

// ============================================================================
// 嵌套集合
// ============================================================================

@JCCodable
struct ElemMatrix: Codable {
    var matrix: [[Int]] = []
}

@Test func 嵌套集合收到一维数组_不强转() throws {
    // 单个值不会包成 1 元素数组
    let json = #"{"matrix":[1,2]}"#
    let e = try JSONDecoder().decode(ElemMatrix.self, from: Data(json.utf8))
    #expect(e.matrix.isEmpty)
}

@Test func 嵌套集合本来就是二维_不受影响() throws {
    let json = #"{"matrix":[[1,2],[3]]}"#
    let e = try JSONDecoder().decode(ElemMatrix.self, from: Data(json.utf8))
    #expect(e.matrix == [[1, 2], [3]])
}

// ============================================================================
// 集合元素：CGFloat
// ============================================================================

@JCCodable
struct ElemSizes: Codable {
    var widths: [CGFloat] = []
}

@Test func 集合里CGFloat能强转() throws {
    // bool -> 1.0（CGFloat 不是 Double 的 typealias，得单独遵循强转协议）
    let json = #"{"widths":[true,12.5]}"#
    let e = try JSONDecoder().decode(ElemSizes.self, from: Data(json.utf8))
    #expect(e.widths == [1.0, 12.5])
}
