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
    _ = try JCDecoder(collector: c).decode(ElemEstate.self, from: Data(json.utf8))
    let houses = c.fields.first { $0.propertyName == "houses" }
    #expect(houses?.type == .origin)
    let value = houses?.value as? [ElemHouse]
    #expect(value?.count == 2)
}

@Test func 集合丢了元素_报告记为coerced() throws {
    let c = ReportCollector(level: .info)
    let json = #"{"houses":[{"city":"X"},["oops"]]}"#
    _ = try JCDecoder(collector: c).decode(ElemEstate.self, from: Data(json.utf8))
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

@Test func 集合里数字不强转_解不出来就跳过() throws {
    // 集合不做强转：5 解不成 String -> 跳过
    let json = #"{"names":[5,"ok"]}"#
    let e = try JSONDecoder().decode(ElemEstate.self, from: Data(json.utf8))
    #expect(e.names == ["ok"])
}

@Test func 集合里字符串不强转_解不出来就跳过() throws {
    // 集合不做强转："18" 解不成 Int -> 跳过
    let json = #"{"numbers":["18",7]}"#
    let e = try JSONDecoder().decode(ElemEstate.self, from: Data(json.utf8))
    #expect(e.numbers == [7])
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

@Test func 集合里枚举不强转_按原始值重建没有() throws {
    // 集合不做强转："1" 解不成 Int 枚举 -> 跳过
    let json = #"{"channels":["1",2]}"#
    let e = try JSONDecoder().decode(ElemChannels.self, from: Data(json.utf8))
    #expect(e.channels == [.wechat])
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

@Test func 集合里CGFloat不强转_解不出来就跳过() throws {
    // 集合不做强转：true 解不成 CGFloat -> 跳过
    let json = #"{"widths":[true,12.5]}"#
    let e = try JSONDecoder().decode(ElemSizes.self, from: Data(json.utf8))
    #expect(e.widths == [12.5])
}

// ============================================================================
// 可选集合 [T]?
// ============================================================================

@JCCodable
struct OptEstate: Codable {
    var houses: [ElemHouse]?
    @JCCoerce(.stringifiedJSON)
    var names: [String]?
}

@JCCodable
struct OptEstateAlias: Codable {
    @JCAlias("list")
    var houses: [ElemHouse]?
}

@Test func 可选集合里一个元素坏掉_好元素照常拿() throws {
    let json = #"{"houses":[{"city":"X"},["oops"]]}"#
    let e = try JSONDecoder().decode(OptEstate.self, from: Data(json.utf8))
    #expect(e.houses?.count == 1)
    #expect(e.houses?.first?.city == "X")
}

@Test func 可选集合元素不强转_解不出来就跳过() throws {
    let json = #"{"names":["a",5]}"#
    let e = try JSONDecoder().decode(OptEstate.self, from: Data(json.utf8))
    #expect(e.names == ["a"])
}

@Test func 可选集合收到字符串化JSON() throws {
    let json = #"{"names":"[\"a\",\"b\"]"}"#
    let e = try JSONDecoder().decode(OptEstate.self, from: Data(json.utf8))
    #expect(e.names == ["a", "b"])
}

@Test func 可选集合缺失和null都是nil() throws {
    let m1 = try JSONDecoder().decode(OptEstate.self, from: Data("{}".utf8))
    #expect(m1.houses == nil)
    let m2 = try JSONDecoder().decode(OptEstate.self, from: Data(#"{"houses":null}"#.utf8))
    #expect(m2.houses == nil)
}

@Test func 可选集合也能用别名() throws {
    let json = #"{"list":[{"city":"X"}]}"#
    let e = try JSONDecoder().decode(OptEstateAlias.self, from: Data(json.utf8))
    #expect(e.houses?.first?.city == "X")
}

// ============================================================================
// 字典 [String: T]：逐项解，坏值跳过
// ============================================================================

@JCCodable
struct DictEstate: Codable {
    @JCCoerce(.stringifiedJSON)
    var map: [String: Int] = [:]
    var houses: [String: ElemHouse] = [:]
}

@JCCodable
struct DictRequired: Codable {
    var map: [String: Int]
}

@Test func 字典里一个值坏掉_其它照常拿() throws {
    // 字典不做强转："2" 解不成 Int -> 跳过这一项
    let json = #"{"map":{"a":1,"b":"2","c":"xx"}}"#
    let e = try JSONDecoder().decode(DictEstate.self, from: Data(json.utf8))
    #expect(e.map == ["a": 1])
}

@Test func 字典值全部坏掉_用默认值() throws {
    let json = #"{"map":{"a":"x","b":"y"}}"#
    let e = try JSONDecoder().decode(DictEstate.self, from: Data(json.utf8))
    #expect(e.map.isEmpty)
}

@Test func 字典值是模型_单个坏项跳过() throws {
    let json = #"{"houses":{"a":{"city":"X"},"b":["oops"]}}"#
    let e = try JSONDecoder().decode(DictEstate.self, from: Data(json.utf8))
    #expect(e.houses.count == 1)
    #expect(e.houses["a"]?.city == "X")
}

@Test func 字典收到字符串化JSON() throws {
    let json = #"{"map":"{\"a\":1,\"b\":2}"}"#
    let e = try JSONDecoder().decode(DictEstate.self, from: Data(json.utf8))
    #expect(e.map == ["a": 1, "b": 2])
}

@Test func 必填字典解不出来抛错() {
    #expect(throws: DecodingError.self) {
        try JSONDecoder().decode(DictRequired.self, from: Data(#"{"map":["oops"]}"#.utf8))
    }
}

enum DictEnum: Int, Codable { case a = 1, b = 2 }

@JCCodable
struct DictEnumModel: Codable {
    @JCCoerce(.stringifiedJSON)
    var map: [String: DictEnum] = [:]
}

@Test func 字典里的枚举不强转_按原始值重建没有() throws {
    // 字典不做强转："1" 解不成 Int 枚举 -> 跳过这一项
    let json = #"{"map":{"a":"1","b":2}}"#
    let e = try JSONDecoder().decode(DictEnumModel.self, from: Data(json.utf8))
    #expect(e.map["a"] == nil)
    #expect(e.map["b"] == .b)
}

// ============================================================================
// 可选字典 [String: T]?
// ============================================================================

@JCCodable
struct OptDictEstate: Codable {
    @JCCoerce(.stringifiedJSON)
    var map: [String: Int]?
}

@JCCodable
struct OptDictAliasEstate: Codable {
    @JCAlias("m")
    @JCCoerce(.stringifiedJSON)
    var map: [String: Int]?
}

@Test func 可选字典里一个值坏掉_其它照常拿() throws {
    let json = #"{"map":{"a":1,"b":"2"}}"#
    let e = try JSONDecoder().decode(OptDictEstate.self, from: Data(json.utf8))
    #expect(e.map == ["a": 1])
}

@Test func 可选字典缺失是nil() throws {
    let e = try JSONDecoder().decode(OptDictEstate.self, from: Data("{}".utf8))
    #expect(e.map == nil)
}

@Test func 可选字典收到字符串化JSON() throws {
    let json = #"{"map":"{\"a\":1,\"b\":2}"}"#
    let e = try JSONDecoder().decode(OptDictEstate.self, from: Data(json.utf8))
    #expect(e.map == ["a": 1, "b": 2])
}

@Test func 可选字典也能用别名() throws {
    let json = #"{"m":{"a":1,"b":"2"}}"#
    let e = try JSONDecoder().decode(OptDictAliasEstate.self, from: Data(json.utf8))
    #expect(e.map == ["a": 1])
}
