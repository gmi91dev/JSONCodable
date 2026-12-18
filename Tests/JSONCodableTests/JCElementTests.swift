import Foundation
import Testing
@testable import JSONCodable

// ============================================================================
// 集合元素：坏元素不悄悄跳过 —— 整个集合降级，报告记明原因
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

@Test func 集合里一个元素坏掉_整个集合降级() throws {
    // 第二个元素是数组（解不成 House）—— 不悄悄丢掉一部分，整个集合降级
    let json = #"{"houses":[{"city":"X"},["oops"]]}"#
    let e = try JSONDecoder().decode(ElemEstate.self, from: Data(json.utf8))
    #expect(e.houses.isEmpty)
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

@Test func 集合有元素坏掉_报告记为invalidItems() throws {
    let c = ReportCollector(level: .info)
    let json = #"{"houses":[{"city":"X"},["oops"]]}"#
    _ = try JCDecoder(collector: c).decode(ElemEstate.self, from: Data(json.utf8))
    let houses = c.fields.first { $0.propertyName == "houses" }
    #expect(houses?.type == .fallback(.invalidItems))
}

@Test func 集合有元素坏掉_报告记明是哪个元素() throws {
    let c = ReportCollector(level: .info)
    let json = #"{"houses":[{"city":"X"},["oops"]]}"#
    _ = try JCDecoder(collector: c).decode(ElemEstate.self, from: Data(json.utf8))
    let houses = c.fields.first { $0.propertyName == "houses" }
    #expect(houses?.detail?.contains("第 2 个元素") == true)
}

@Test func 快路径失败不留脏记录() throws {
    // 快路径整组解失败时解出来的字段不该重复出现
    let c = ReportCollector(level: .info)
    let json = #"{"houses":[{"city":"X"},["oops"]]}"#
    _ = try JCDecoder(collector: c).decode(ElemEstate.self, from: Data(json.utf8))
    #expect(c.fields.filter { $0.propertyName == "city" }.isEmpty)
}

@Test func 必填集合里一个元素坏掉_用空集合不抛错() throws {
    let json = #"{"houses":[{"city":"X"},["oops"]]}"#
    let e = try JSONDecoder().decode(ElemEstateRequired.self, from: Data(json.utf8))
    #expect(e.houses.isEmpty)
}

@Test func 必填集合里元素全坏_用空集合不抛错() throws {
    let json = #"{"houses":[["oops"]]}"#
    let e = try JSONDecoder().decode(ElemEstateRequired.self, from: Data(json.utf8))
    #expect(e.houses.isEmpty)
}

@Test func 必填集合字段缺失_仍然抛错() {
    // 字段缺失是「没有这个字段」，不是「内容坏」
    #expect(throws: DecodingError.self) {
        try JSONDecoder().decode(ElemEstateRequired.self, from: Data("{}".utf8))
    }
}

@Test func 别名指向集合_元素坏掉_整个集合降级() throws {
    let json = #"{"list":[{"city":"X"},["oops"]]}"#
    let e = try JSONDecoder().decode(ElemEstateAlias.self, from: Data(json.utf8))
    #expect(e.houses.isEmpty)
}

@Test func 别名指向集合_元素坏掉_报告记明原因() throws {
    let c = ReportCollector(level: .info)
    let json = #"{"list":[{"city":"X"},["oops"]]}"#
    _ = try JCDecoder(collector: c).decode(ElemEstateAlias.self, from: Data(json.utf8))
    let houses = c.fields.first { $0.propertyName == "houses" }
    #expect(houses?.type == .fallback(.invalidItems))
    #expect(houses?.detail?.contains("第 2 个元素") == true)
}

// ============================================================================
// 集合元素：标量不强转（集合不做强转，解不出来就整个集合降级）
// ============================================================================

@Test func 集合里数字不强转_整个集合降级() throws {
    // 集合不做强转：5 解不成 String -> 集合降级
    let json = #"{"names":[5,"ok"]}"#
    let e = try JSONDecoder().decode(ElemEstate.self, from: Data(json.utf8))
    #expect(e.names.isEmpty)
}

@Test func 集合里字符串不强转_整个集合降级() throws {
    // 集合不做强转："18" 解不成 Int -> 集合降级
    let json = #"{"numbers":["18",7]}"#
    let e = try JSONDecoder().decode(ElemEstate.self, from: Data(json.utf8))
    #expect(e.numbers.isEmpty)
}

@Test func 集合里转不了的元素_整个集合降级() throws {
    let json = #"{"numbers":["abc",7]}"#
    let e = try JSONDecoder().decode(ElemEstate.self, from: Data(json.utf8))
    #expect(e.numbers.isEmpty)
}

@Test func 集合里元素坏了_报告记明期望什么类型() throws {
    let c = ReportCollector(level: .info)
    let json = #"{"numbers":["abc",7]}"#
    _ = try JCDecoder(collector: c).decode(ElemEstate.self, from: Data(json.utf8))
    let numbers = c.fields.first { $0.propertyName == "numbers" }
    #expect(numbers?.detail?.contains("第 1 个元素") == true)
    #expect(numbers?.detail?.contains("Int") == true)
}

// ============================================================================
// 集合元素：枚举不强转
// ============================================================================

enum ElemChannel: Int, Codable {
    case none = 0, alipay = 1, wechat = 2
}

@JCCodable
struct ElemChannels: Codable {
    var channels: [ElemChannel] = []
}

@Test func 集合里枚举不强转_整个集合降级() throws {
    // 集合不做强转："1" 解不成 Int 枚举 -> 集合降级
    let json = #"{"channels":["1",2]}"#
    let e = try JSONDecoder().decode(ElemChannels.self, from: Data(json.utf8))
    #expect(e.channels.isEmpty)
}

@Test func 集合里枚举收到单个值_不强转() throws {
    // 单个值不会包成 1 元素数组
    let json = #"{"channels":"1"}"#
    let e = try JSONDecoder().decode(ElemChannels.self, from: Data(json.utf8))
    #expect(e.channels.isEmpty)
}

@Test func 集合里枚举非法值_整个集合降级() throws {
    let json = #"{"channels":["9",1]}"#
    let e = try JSONDecoder().decode(ElemChannels.self, from: Data(json.utf8))
    #expect(e.channels.isEmpty)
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

@Test func 集合里CGFloat不强转_整个集合降级() throws {
    // 集合不做强转：true 解不成 CGFloat -> 集合降级
    let json = #"{"widths":[true,12.5]}"#
    let e = try JSONDecoder().decode(ElemSizes.self, from: Data(json.utf8))
    #expect(e.widths.isEmpty)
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

@Test func 可选集合里一个元素坏掉_降级为nil() throws {
    let json = #"{"houses":[{"city":"X"},["oops"]]}"#
    let e = try JSONDecoder().decode(OptEstate.self, from: Data(json.utf8))
    #expect(e.houses == nil)
}

@Test func 可选集合元素不强转_降级为nil() throws {
    let json = #"{"names":["a",5]}"#
    let e = try JSONDecoder().decode(OptEstate.self, from: Data(json.utf8))
    #expect(e.names == nil)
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
// 字典 [String: T]：坏条目不悄悄跳过 —— 整个字典降级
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

@Test func 字典里一个值坏掉_整个字典降级() throws {
    // 字典不做强转："2" 解不成 Int -> 整个字典降级
    let json = #"{"map":{"a":1,"b":"2","c":"xx"}}"#
    let e = try JSONDecoder().decode(DictEstate.self, from: Data(json.utf8))
    #expect(e.map.isEmpty)
}

@Test func 字典值全是坏的_用默认值() throws {
    let json = #"{"map":{"a":"x","b":"y"}}"#
    let e = try JSONDecoder().decode(DictEstate.self, from: Data(json.utf8))
    #expect(e.map.isEmpty)
}

@Test func 字典里一个值坏掉_报告记明是哪个key() throws {
    let c = ReportCollector(level: .info)
    let json = #"{"map":{"a":1,"b":"2","c":"xx"}}"#
    _ = try JCDecoder(collector: c).decode(DictEstate.self, from: Data(json.utf8))
    let map = c.fields.first { $0.propertyName == "map" }
    #expect(map?.type == .fallback(.invalidItems))
    #expect(map?.detail?.contains("key b") == true)
}

@Test func 字典值是模型_坏条目也降级() throws {
    let json = #"{"houses":{"a":{"city":"X"},"b":["oops"]}}"#
    let e = try JSONDecoder().decode(DictEstate.self, from: Data(json.utf8))
    #expect(e.houses.isEmpty)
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

@Test func 字典里的枚举不强转_整个字典降级() throws {
    // 字典不做强转："1" 解不成 Int 枚举 -> 整个字典降级
    let json = #"{"map":{"a":"1","b":2}}"#
    let e = try JSONDecoder().decode(DictEnumModel.self, from: Data(json.utf8))
    #expect(e.map.isEmpty)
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

@Test func 可选字典里一个值坏掉_降级为nil() throws {
    let json = #"{"map":{"a":1,"b":"2"}}"#
    let e = try JSONDecoder().decode(OptDictEstate.self, from: Data(json.utf8))
    #expect(e.map == nil)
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
    #expect(e.map == nil)
}

// ============================================================================
// 嵌套容错：明细要指出内层是哪个位置
// ============================================================================

@JCCodable
struct NestedDict: Codable {
    var dictOfArrays: [String: [Int]] = [:]
    var arrayOfDicts: [[String: Int]] = []
}

@Test func 嵌套字典的明细指出内层位置() throws {
    let c = ReportCollector(level: .info)
    let json = #"{"dictOfArrays":{"a":[1,"x"]}}"#
    _ = try JCDecoder(collector: c).decode(NestedDict.self, from: Data(json.utf8))

    let field = c.fields.first { $0.propertyName == "dictOfArrays" }
    #expect(field?.type == .fallback(.invalidItems))
    #expect(field?.detail == "key a → 第 2 个元素：类型不对，期望 Int")
}

@Test func 嵌套数组的明细指出内层位置() throws {
    let c = ReportCollector(level: .info)
    let json = #"{"arrayOfDicts":[{"a":1},{"b":"x"}]}"#
    _ = try JCDecoder(collector: c).decode(NestedDict.self, from: Data(json.utf8))

    let field = c.fields.first { $0.propertyName == "arrayOfDicts" }
    #expect(field?.type == .fallback(.invalidItems))
    #expect(field?.detail == "第 2 个元素 → key b：类型不对，期望 Int")
}

@Test func 嵌套坏了整个外层降级() throws {
    let json = #"{"dictOfArrays":{"a":[1,"x"]}}"#
    let e = try JSONDecoder().decode(NestedDict.self, from: Data(json.utf8))
    #expect(e.dictOfArrays.isEmpty)
}
