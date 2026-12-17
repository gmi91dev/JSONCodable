import Foundation
import Testing
@testable import JSONCodable

// ============================================================================
// Int key 的字典 [Int: T]：逐项解，坏值跳过
//
// 原生 Codable 只有 String / Int 两种 key 能开箱即用；其它 key 类型
// 合成 conformance 不成立，运行时直接 typeMismatch。
// ============================================================================

@JCCodable
struct IntDictItem: Codable {
    var city: String = ""
}

@JCCodable
struct IntDictEstate: Codable {
    var map: [Int: Int] = [:]
    var items: [Int: IntDictItem] = [:]
}

@JCCodable
struct IntDictRequired: Codable {
    var map: [Int: Int]
}

@JCCodable
struct IntDictAlias: Codable {
    @JCAlias("m")
    var map: [Int: Int] = [:]
}

@JCCodable
struct OptIntDictEstate: Codable {
    var map: [Int: Int]?
}

@JCCodable
struct StringifiedIntDict: Codable {
    @JCCoerce(.stringifiedJSON)
    var map: [Int: Int] = [:]
}

@Test func Intkey字典正常数据照常解() throws {
    let json = #"{"map":{"1":10,"2":20}}"#
    let e = try JSONDecoder().decode(IntDictEstate.self, from: Data(json.utf8))
    #expect(e.map == [1: 10, 2: 20])
}

@Test func Intkey字典里一个值坏掉_整个字典降级() throws {
    // 字典不做强转："xx" 解不成 Int -> 整个字典降级，不悄悄丢掉一部分
    let json = #"{"map":{"1":10,"2":"xx"}}"#
    let e = try JSONDecoder().decode(IntDictEstate.self, from: Data(json.utf8))
    #expect(e.map.isEmpty)
}

@Test func Intkey字典值全是坏的_用默认值() throws {
    let json = #"{"map":{"1":"x","2":"y"}}"#
    let e = try JSONDecoder().decode(IntDictEstate.self, from: Data(json.utf8))
    #expect(e.map.isEmpty)
}

@Test func Intkey字典里key不是数字_整个字典降级() throws {
    let json = #"{"map":{"1":10,"x":20}}"#
    let e = try JSONDecoder().decode(IntDictEstate.self, from: Data(json.utf8))
    #expect(e.map.isEmpty)
}

@Test func Intkey字典key全都不是数字_用默认值() throws {
    let json = #"{"map":{"x":10,"y":20}}"#
    let e = try JSONDecoder().decode(IntDictEstate.self, from: Data(json.utf8))
    #expect(e.map.isEmpty)
}

@Test func Intkey字典值是模型_坏条目也降级() throws {
    let json = #"{"items":{"1":{"city":"X"},"2":["oops"]}}"#
    let e = try JSONDecoder().decode(IntDictEstate.self, from: Data(json.utf8))
    #expect(e.items.isEmpty)
}

@Test func Intkey字典收到数组_用默认值() throws {
    // 形状不符不强转
    let json = #"{"map":["oops"]}"#
    let e = try JSONDecoder().decode(IntDictEstate.self, from: Data(json.utf8))
    #expect(e.map.isEmpty)
}

@Test func Intkey字典快路径不受影响() throws {
    // 正常数据走原来的快路径，报告里记原样
    let c = ReportCollector(level: .info)
    let json = #"{"map":{"1":10,"2":20}}"#
    _ = try JCDecoder(collector: c).decode(IntDictEstate.self, from: Data(json.utf8))
    let map = c.fields.first { $0.propertyName == "map" }
    #expect(map?.type == .origin)
}

@Test func Intkey字典有坏项_报告记为invalidItems() throws {
    let c = ReportCollector(level: .info)
    let json = #"{"map":{"1":10,"2":"xx"}}"#
    _ = try JCDecoder(collector: c).decode(IntDictEstate.self, from: Data(json.utf8))
    let map = c.fields.first { $0.propertyName == "map" }
    #expect(map?.type == .fallback(.invalidItems))
    #expect(map?.detail?.contains("key 2") == true)
}

@Test func 必填Intkey字典部分坏项_用空字典不抛错() throws {
    let json = #"{"map":{"1":10,"2":"xx"}}"#
    let e = try JSONDecoder().decode(IntDictRequired.self, from: Data(json.utf8))
    #expect(e.map.isEmpty)
}

@Test func 必填Intkey字典解不出来抛错() {
    #expect(throws: DecodingError.self) {
        try JSONDecoder().decode(IntDictRequired.self, from: Data(#"{"map":["oops"]}"#.utf8))
    }
}

@Test func 可选Intkey字典缺失是nil() throws {
    let e = try JSONDecoder().decode(OptIntDictEstate.self, from: Data("{}".utf8))
    #expect(e.map == nil)
}

@Test func 可选Intkey字典里一个值坏掉_降级为nil() throws {
    let json = #"{"map":{"1":10,"2":"xx"}}"#
    let e = try JSONDecoder().decode(OptIntDictEstate.self, from: Data(json.utf8))
    #expect(e.map == nil)
}

@Test func Intkey字典也能用别名() throws {
    let json = #"{"m":{"1":10}}"#
    let e = try JSONDecoder().decode(IntDictAlias.self, from: Data(json.utf8))
    #expect(e.map == [1: 10])
}

@Test func Intkey字典别名命中但内容坏_降级并记原因() throws {
    let c = ReportCollector(level: .info)
    let json = #"{"m":{"1":10,"2":"xx"}}"#
    _ = try JCDecoder(collector: c).decode(IntDictAlias.self, from: Data(json.utf8))
    let map = c.fields.first { $0.propertyName == "map" }
    #expect(map?.type == .fallback(.invalidItems))
    #expect(map?.detail?.contains("key 2") == true)
}

@Test func Intkey字典收到字符串化JSON() throws {
    let json = #"{"map":"{\"1\":10,\"2\":20}"}"#
    let e = try JSONDecoder().decode(StringifiedIntDict.self, from: Data(json.utf8))
    #expect(e.map == [1: 10, 2: 20])
}

@Test func Intkey字典能编码回去() throws {
    let e = IntDictEstate(map: [1: 10, 2: 20], items: [:])
    let data = try JSONEncoder().encode(e)
    let back = try JSONDecoder().decode(IntDictEstate.self, from: data)
    #expect(back.map == [1: 10, 2: 20])
}
