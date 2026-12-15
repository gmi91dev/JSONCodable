import Foundation
import Testing
@testable import JSONCodable

// ============================================================================
// JCAny：任意 JSON 值
// ============================================================================

@JCCodable
struct AnyModel: Codable {
    var data: JCAny = .null
    var list: [JCAny] = []
    var map: [String: JCAny] = [:]
}

@Test func JCAny_精确区分数字和布尔() throws {
    let m = try JSONDecoder().decode(AnyModel.self, from: Data("""
    {"data":{"int":1,"double":1.5,"bool":true,"string":"s"}}
    """.utf8))
    #expect(m.data.objectValue?["int"]?.intValue == 1)
    #expect(m.data.objectValue?["double"]?.doubleValue == 1.5)
    #expect(m.data.objectValue?["bool"]?.boolValue == true)
    // rawValue 不受 NSNumber 污染：布尔不会被当成数字 1
    #expect(m.data.objectValue?["bool"]?.rawValue is Bool)
    #expect(m.data.objectValue?["int"]?.rawValue is Int)
    #expect(m.data.objectValue?["double"]?.rawValue is Double)
    #expect(m.data.objectValue?["string"]?.stringValue == "s")
}

@Test func JCAny_缺失和_null_用初始值() throws {
    let m = try JSONDecoder().decode(AnyModel.self, from: Data("{}".utf8))
    #expect(m.data.isNull)
    #expect(m.list.isEmpty)
    #expect(m.map.isEmpty)
}

@Test func JCAny_目标数组收到单值包成数组() throws {
    let m = try JSONDecoder().decode(AnyModel.self, from: Data("{\"list\":1}".utf8))
    #expect(m.list.count == 1)
    #expect(m.list.first?.intValue == 1)
}

@Test func JCAny_目标对象收到数组取第一个对象() throws {
    let m = try JSONDecoder().decode(AnyModel.self, from: Data("{\"map\":[{\"k\":\"v\"}]}".utf8))
    #expect(m.map["k"]?.stringValue == "v")
}

@Test func JCAny_字符串化的JSON二次解析() throws {
    let m = try JSONDecoder().decode(AnyModel.self, from: Data("""
    {"data":"{\\"a\\":1}"}
    """.utf8))
    #expect(m.data.objectValue?["a"]?.intValue == 1)
}

@Test func JCAny_往返一致() throws {
    let original = AnyModel(data: JCAny(["a": JCAny(1), "b": JCAny("x")]),
                            list: [JCAny(1), JCAny(2)],
                            map: ["k": JCAny("v")])
    let json = original.toJSONString() ?? ""
    let back = try JSONDecoder().decode(AnyModel.self, from: Data(json.utf8))
    #expect(back.data.objectValue?["a"]?.intValue == 1)
    #expect(back.list.count == 2)
    #expect(back.map["k"]?.stringValue == "v")
}

@Test func JCAny_rawValue给出Foundation类型() throws {
    let m = try JSONDecoder().decode(AnyModel.self, from: Data("{\"data\":{\"a\":1}}".utf8))
    let raw = m.data.rawValue as? [String: Any]
    #expect(raw?["a"] as? Int == 1)
}
