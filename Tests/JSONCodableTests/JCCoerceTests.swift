import Foundation
import Testing
@testable import JSONCodable

// ============================================================================
// 类型强转
// ============================================================================

@JCCodable
struct CoerceModel: Codable {
    var int: Int = 0
    var double: Double = 0
    var bool: Bool = false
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
    var status: Status = .pending
    var grade: Grade = .two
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
