import Foundation
import Testing
@testable import JSONCodable

// ============================================================================
// 字符串化 JSON：顶层与字段级
//
// 后端常把 JSON 塞进字符串字段，甚至把整个响应体做成字符串。
// 二次解析必须沿用**调用方那个 decoder** 的策略，
// 否则日期解不出来、snake_case 的 key 找不到 —— 而且是静默降级。
// ============================================================================

@JCCodable
struct StrOrder: Codable {
    var id: String = ""
    @JCFormat(.iso8601)
    var createdAt: Date = Date(timeIntervalSince1970: 0)
    var amount: Double = 0
}

/// 不用 @JCFormat —— 指望 decoder 的 dateDecodingStrategy
@JCCodable
struct StrPlain: Codable {
    var id: String = ""
    var createdAt: Date = Date(timeIntervalSince1970: 0)
}

@JCCodable
struct StrPage: Codable {
    @JCCoerce(.stringifiedJSON)
    var orders: [StrOrder] = []
}

@JCCodable
struct StrPlainPage: Codable {
    @JCCoerce(.stringifiedJSON)
    var orders: [StrPlain] = []
}

/// 2026-01-01T00:00:00Z
let isoDate = Date(timeIntervalSince1970: 1767225600)

private func configuredDecoder() -> JSONDecoder {
    let d = JSONDecoder()
    d.dateDecodingStrategy = .iso8601
    d.keyDecodingStrategy = .convertFromSnakeCase
    return d
}

// ============================================================================
// 顶层是 JSON 字符串
// ============================================================================

@Test func 顶层字符串化能解出来() throws {
    // 顶层是 JSON 字符串时自动展开一层
    let data = #""{\"orders\":[{\"id\":\"A\",\"amount\":99.5}]}""#.data(using: .utf8)!
    let page = try JCDecoder(decoder: configuredDecoder()).decode(StrPage.self, from: data)
    #expect(page.orders.count == 1)
    #expect(page.orders.first?.id == "A")
    #expect(page.orders.first?.amount == 99.5)
}

@Test func 顶层是普通JSON也能解() throws {
    // 同一个入口：不是字符串就按普通 JSON 解
    let data = #"{"orders":[{"id":"A"}]}"#.data(using: .utf8)!
    let page = try JCDecoder(decoder: configuredDecoder()).decode(StrPage.self, from: data)
    #expect(page.orders.count == 1)
    #expect(page.orders.first?.id == "A")
}

@Test func 顶层字符串化保留日期策略() throws {
    let data = #""{\"id\":\"A\",\"createdAt\":\"2026-01-01T00:00:00Z\"}""#.data(using: .utf8)!
    let o = try JCDecoder(decoder: configuredDecoder()).decode(StrPlain.self, from: data)
    #expect(o.createdAt == isoDate)
}

@Test func 顶层字符串化保留key策略() throws {
    // key 是 snake_case，靠 decoder 的 keyDecodingStrategy 转换
    let data = #""{\"id\":\"A\",\"created_at\":\"2026-01-01T00:00:00Z\"}""#.data(using: .utf8)!
    let o = try JCDecoder(decoder: configuredDecoder()).decode(StrPlain.self, from: data)
    #expect(o.createdAt == isoDate)
}

@Test func Decodable的字符串便捷方法() throws {
    let data = #""{\"id\":\"A\",\"created_at\":\"2026-01-01T00:00:00Z\"}""#.data(using: .utf8)!
    let o = try JCDecoder(decoder: configuredDecoder()).decode(StrPlain.self, from: data)
    #expect(o.createdAt == isoDate)
}

@Test func String文本_带引号_能解() throws {
    // 顶层是字符串（文本带引号）
    let text = #""{\"orders\":[{\"id\":\"A\"}]}""#
    let page = try JCDecoder(decoder: configuredDecoder()).decode(StrPage.self, from: text)
    #expect(page.orders.count == 1)
    #expect(page.orders.first?.id == "A")
}

@Test func String文本_普通JSON也能解() throws {
    let text = #"{"orders":[{"id":"A"}]}"#
    let page = try JCDecoder(decoder: configuredDecoder()).decode(StrPage.self, from: text)
    #expect(page.orders.count == 1)
    #expect(page.orders.first?.id == "A")
}

@Test func 顶层是字符串值时不误展开() throws {
    // 目标类型是 String：顶层字符串本身就是值，不展开
    let text = #""hello""#
    let value = try JCDecoder(decoder: configuredDecoder()).decode(String.self, from: Data(text.utf8))
    #expect(value == "hello")
}

// ============================================================================
// 字段级字符串化
// ============================================================================

@Test func 标准入口的普通数组日期策略生效() throws {
    // 标准入口 + 非字符串化：Foundation 自己就按策略解
    let data = #"{"orders":[{"id":"A","createdAt":"2026-01-01T00:00:00Z"}]}"#.data(using: .utf8)!
    let page = try configuredDecoder().decode(StrPlainPage.self, from: data)
    #expect(page.orders.count == 1)
    #expect(page.orders.first?.createdAt == isoDate)
}

@Test func 库入口的字段级字符串化保留key策略() throws {
    let data = #"{"orders":"[{\"id\":\"A\",\"created_at\":\"2026-01-01T00:00:00Z\"}]"}"#.data(using: .utf8)!
    let page = try JCDecoder(decoder: configuredDecoder()).decode(StrPlainPage.self, from: data)
    #expect(page.orders.count == 1)
    #expect(page.orders.first?.createdAt == isoDate)
}

@Test func 标准入口的字段级字符串化不保留策略() throws {
    // 已知限制：标准 decode(_:from:) 不进解码作用域，二次解析只能用默认 decoder
    // （不做反射 —— 那是 Foundation 私有实现）。
    let data = #"{"orders":"[{\"id\":\"A\",\"created_at\":\"2026-01-01T00:00:00Z\"}]"}"#.data(using: .utf8)!
    let page = try configuredDecoder().decode(StrPlainPage.self, from: data)
    #expect(page.orders.count == 1)
    #expect(page.orders.first?.createdAt == Date(timeIntervalSince1970: 0))
}

@Test func 静态便捷方法也保住策略() throws {
    // Decodable.decode(from:using:) 也走库的入口（作用域），不必退到反射
    let data = #"{"orders":[{"id":"A","created_at":"2026-01-01T00:00:00Z"}]}"#.data(using: .utf8)!
    let page = try JCDecoder(decoder: configuredDecoder()).decode(StrPlainPage.self, from: data)
    #expect(page.orders.count == 1)
    #expect(page.orders.first?.createdAt == isoDate)
}

@Test func 库的入口也保留日期策略() throws {
    // 库的入口（decode(_:from:collector:)）—— 靠解码作用域里那个 decoder
    let data = #"{"orders":[{"id":"A","createdAt":"2026-01-01T00:00:00Z"}]}"#.data(using: .utf8)!
    let page = try JCDecoder(decoder: configuredDecoder()).decode(StrPlainPage.self, from: data)
    #expect(page.orders.count == 1)
    #expect(page.orders.first?.createdAt == isoDate)
}

@Test func 两层字符串化也能解() throws {
    // 顶层是字符串，里面套的字段也是字符串
    let inner = #"{"orders":"[{\"id\":\"A\",\"created_at\":\"2026-01-01T00:00:00Z\"}]"}"#
    let data = try JSONEncoder().encode(inner)
    let page = try JCDecoder(decoder: configuredDecoder()).decode(StrPlainPage.self, from: data)
    #expect(page.orders.count == 1)
    #expect(page.orders.first?.createdAt == isoDate)
}

@Test func 用JCFormat的日期在字符串化路径里也正确() throws {
    // @JCFormat 从原始值出发，跟 decoder 策略无关
    let data = #"{"orders":"[{\"id\":\"A\",\"createdAt\":\"2026-01-01T00:00:00Z\"}]"}"#.data(using: .utf8)!
    let page = try configuredDecoder().decode(StrPage.self, from: data)
    #expect(page.orders.count == 1)
    #expect(page.orders.first?.createdAt == isoDate)
}

@Test func 库入口的字段级字符串化保留JSON5设置() throws {
    if #available(macOS 12.0, iOS 15.0, tvOS 15.0, watchOS 8.0, *) {
        // JSON5：无引号 key / 尾逗号
        let json = #"{"orders":"[{id:\"A\"}]"}"#
        let decoder = JSONDecoder()
        decoder.allowsJSON5 = true
        let page = try JCDecoder(decoder: decoder).decode(StrPage.self, from: Data(json.utf8))
        #expect(page.orders.count == 1)
        #expect(page.orders.first?.id == "A")
    }
}
