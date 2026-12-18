import Foundation
import Testing
@testable import JSONCodable

// ============================================================================
// 协议一致性：宏自己加 —— 不用管用户写没写协议
// ============================================================================

@JCCodable
struct NoDeclaredProtocol: Equatable {
    var name: String = ""
    var age: Int = 0
}

protocol MyCodable: Codable {}

@JCCodable
struct ViaMyProtocol: MyCodable {
    var name: String = ""
    var age: Int = 0
}

@JCDecodable
struct DecodeOnlyModel {
    var name: String = ""
}

@JCEncodable
struct EncodeOnlyModel {
    var name: String = ""
}

@JCCodable
public struct PublicJCModel {
    public var name: String = ""
}

@Test func 不声明协议也能容错解码() throws {
    // 以前必须写 : Codable，依赖宏去读继承列表的文本
    let v = try JSONDecoder().decode(NoDeclaredProtocol.self, from: Data(#"{"age":"18"}"#.utf8))
    #expect(v.age == 0)      // 默认不强转 -> 用默认值
    #expect(v.name == "")
}

@Test func 协议间接遵循也能容错() throws {
    // MyCodable: Codable —— 宏以前看不到这一层，根本不生成代码
    let v = try JSONDecoder().decode(ViaMyProtocol.self, from: Data(#"{"age":"18"}"#.utf8))
    #expect(v.age == 0)
    #expect(v.name == "")
}

@Test func 三个宏各自的一致性() throws {
    #expect(NoDeclaredProtocol.self is any JCCodable.Type)

    #expect(DecodeOnlyModel.self is any JCDecodable.Type)
    #expect(!(DecodeOnlyModel.self is any JCEncodable.Type))

    #expect(EncodeOnlyModel.self is any JCEncodable.Type)
    #expect(!(EncodeOnlyModel.self is any JCDecodable.Type))
}

@Test func 只解码的模型没有编码能力() throws {
    // 类型只遵循 JCDecodable -> 不是 Encodable
    #expect(!(DecodeOnlyModel.self is any Encodable.Type))
}

@Test func 只编码的模型没有解码能力() throws {
    #expect(!(EncodeOnlyModel.self is any Decodable.Type))
}

@Test func public类型也能用() throws {
    let v = try JSONDecoder().decode(PublicJCModel.self, from: Data(#"{"name":"x"}"#.utf8))
    #expect(v.name == "x")
}

// ============================================================================
// 枚举：直接遵循协议（不用宏）
// ============================================================================

enum ProtoGender: String, JCCodable { case male, female }
enum ProtoLevel: Int, JCDecodable { case low = 1, high = 2 }
enum ProtoChannel: String, JCEncodable { case alipay, wechat }

struct ProtoWrap: Decodable {
    var gender: ProtoGender = .male
    var level: ProtoLevel = .low
}

@Test func 枚举直接遵循协议就能用() throws {
    let w = try JSONDecoder().decode(ProtoWrap.self, from: Data(#"{"gender":"female","level":1}"#.utf8))
    #expect(w.gender == .female)
    #expect(w.level == .low)

    #expect(try ProtoGender.female.toJSONString() == "\"female\"")
    #expect(try ProtoChannel.alipay.toJSONString() == "\"alipay\"")
    #expect(try JSONDecoder().decode(ProtoLevel.self, from: Data("2".utf8)) == .high)
}
