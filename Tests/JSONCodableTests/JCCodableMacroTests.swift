import Foundation
import Testing
import SwiftParser
import SwiftSyntax
import SwiftSyntaxMacros
import SwiftSyntaxMacroExpansion
import JSONCodableMacros

// ============================================================================
// 宏展开的单元测试
//
// 直接调 `@JCCodable` 的展开，断言**生成的代码**。
//
// ⚠️ 只靠「模型能编译」是不够的：public 模型那个 bug 在测试 target 里
//    编译带 `-enable-testing`，编译器不报 witness 访问级别的错，
//    只有普通模块里才会暴露 —— 所以必须直接断言展开结果。
// ============================================================================

/// 展开 `@JCCodable`，返回生成的代码
private func expandJCCodable(_ source: String) throws -> String {
    try expandJCCodableWithDiagnostics(source).code
}

/// 展开 `@JCCodable`，返回生成的代码 + 宏的诊断
/// 按宏的种类展开（@JCCodable / @JCDecodable / @JCEncodable）
private func expandMacro(_ source: String, kind: JCMacroKind) throws -> (code: String, diagnostics: [String]) {
    let file = Parser.parse(source: source)
    let item = file.statements.first?.item
    let context = BasicMacroExpansionContext()
    let expansions: [ExtensionDeclSyntax]
    if let decl = item?.as(StructDeclSyntax.self),
       let attr = decl.attributes.first?.as(AttributeSyntax.self) {
        expansions = try expand(kind, attr, decl, name: decl.name.text, context)
    } else if let decl = item?.as(EnumDeclSyntax.self),
              let attr = decl.attributes.first?.as(AttributeSyntax.self) {
        expansions = try expand(kind, attr, decl, name: decl.name.text, context)
    } else {
        Issue.record("源码解析失败：\(source)")
        return ("", [])
    }
    let code = expansions.map { $0.trimmedDescription }.joined(separator: "\n")
    let diagnostics = context.diagnostics.map { $0.message }
    return (code, diagnostics)
}

private func expand<D: DeclGroupSyntax>(
    _ kind: JCMacroKind,
    _ attr: AttributeSyntax,
    _ decl: D,
    name: String,
    _ context: BasicMacroExpansionContext
) throws -> [ExtensionDeclSyntax] {
    let type = IdentifierTypeSyntax(name: .identifier(name))
    switch kind {
    case .codable:
        return try JCCodableMacro.expansion(of: attr, attachedTo: decl, providingExtensionsOf: type, conformingTo: [], in: context)
    case .decodable:
        return try JCDecodableMacro.expansion(of: attr, attachedTo: decl, providingExtensionsOf: type, conformingTo: [], in: context)
    case .encodable:
        return try JCEncodableMacro.expansion(of: attr, attachedTo: decl, providingExtensionsOf: type, conformingTo: [], in: context)
    }
}

private func expandJCCodableWithDiagnostics(_ source: String) throws -> (code: String, diagnostics: [String]) {
    let file = Parser.parse(source: source)
    guard let decl = file.statements.first?.item.as(StructDeclSyntax.self) else {
        Issue.record("源码解析失败：\(source)")
        return ("", [])
    }
    guard let attr = decl.attributes.first?.as(AttributeSyntax.self) else {
        Issue.record("没找到 @JCCodable：\(source)")
        return ("", [])
    }
    let context = BasicMacroExpansionContext()
    let expansions = try JCCodableMacro.expansion(
        of: attr,
        attachedTo: decl,
        providingExtensionsOf: IdentifierTypeSyntax(name: .identifier(decl.name.text)),
        conformingTo: [],
        in: context
    )
    let code = expansions.map { $0.trimmedDescription }.joined(separator: "\n")
    let diagnostics = context.diagnostics.map { $0.message }
    return (code, diagnostics)
}

@Test func public类型生成_public_extension() throws {
    let code = try expandJCCodable("""
    @JCCodable
    public struct User: Codable {
        var name: String = ""
    }
    """)
    #expect(code.hasPrefix("public extension User"))
}

@Test func internal类型不加访问级别() throws {
    let code = try expandJCCodable("""
    @JCCodable
    struct User: Codable {
        var name: String = ""
    }
    """)
    #expect(code.hasPrefix("extension User"))
}

@Test func 用户自定义CodingKeys_属性名与case名一致时用这个case() throws {
    let code = try expandJCCodable("""
    @JCCodable
    struct User: Codable {
        var name: String = ""

        enum CodingKeys: String, CodingKey {
            case name = "user_name"
        }
    }
    """)
    #expect(code.contains("forKey: .name"))
}

@Test func 用户自定义CodingKeys_case的rawValue等于属性名时用这个case() throws {
    let code = try expandJCCodable("""
    @JCCodable
    struct User: Codable {
        var name: String = ""

        enum CodingKeys: String, CodingKey {
            case userName = "name"
        }
    }
    """)
    #expect(code.contains("forKey: .userName"))
}

@Test func 用户自定义CodingKeys_对不上就跳过该属性() throws {
    // 和 Swift 原生行为一致：没有对应 case 的属性不参与编解码
    let code = try expandJCCodable("""
    @JCCodable
    struct User: Codable {
        var name: String = ""

        enum CodingKeys: String, CodingKey {
            case userName = "user_name"
        }
    }
    """)
    #expect(!code.contains("forKey: .userName"))
    #expect(!code.contains("forKey: .name"))
}

@Test func 用户自定义CodingKeys_排除的属性不参与编解码() throws {
    let code = try expandJCCodable("""
    @JCCodable
    struct User: Codable {
        var name: String = ""
        var secret: String = "x"

        enum CodingKeys: String, CodingKey {
            case name
        }
    }
    """)
    #expect(code.contains("forKey: .name"))
    #expect(!code.contains("secret"))
}

@Test func 用户没声明CodingKeys时宏自己生成() throws {
    let code = try expandJCCodable("""
    @JCCodable
    struct User: Codable {
        var name: String = ""
    }
    """)
    #expect(code.contains("enum CodingKeys: String, CodingKey"))
    #expect(code.contains("case name"))
}

@Test func 非_Int_整型走_jcDecodeInteger() throws {
    let code = try expandJCCodable("""
    @JCCodable
    struct User: Codable {
        var small: Int8 = 0
        var unsigned: UInt64 = 0
    }
    """)
    #expect(code.contains("c.jcDecodeInteger(forKey: .small, default: 0)"))
    #expect(code.contains("c.jcDecodeInteger(forKey: .unsigned, default: 0)"))
}

@Test func Int_仍然走_jcDecodeInt() throws {
    let code = try expandJCCodable("""
    @JCCodable
    struct User: Codable {
        var count: Int = 0
    }
    """)
    #expect(code.contains("c.jcDecodeInt(forKey: .count, default: 0)"))
}

@Test func 必填字段带格式用_requiredFormatted() throws {
    let code = try expandJCCodable("""
    @JCCodable
    struct User: Codable {
        @JCFormat(.iso8601)
        var createdAt: Date
    }
    """)
    #expect(code.contains("try c.jcDecodeRequiredFormatted"))
}

@Test func 必填字段不带格式用_required() throws {
    let code = try expandJCCodable("""
    @JCCodable
    struct User: Codable {
        var id: String
    }
    """)
    #expect(code.contains("try c.jcDecodeRequiredString(forKey: .id)"))
}

@Test func 格式提升为_static_let() throws {
    let code = try expandJCCodable("""
    @JCCodable
    struct User: Codable {
        @JCFormat(.iso8601)
        var createdAt: Date = .init()
    }
    """)
    #expect(code.contains("private static let jcFmtCreatedAt: JCFormat = .iso8601"))
    #expect(code.contains("Self.jcFmtCreatedAt"))
}

@Test func let属性不参与编解码() throws {
    let code = try expandJCCodable("""
    @JCCodable
    struct User: Codable {
        let fixed: Int = 7
        var name: String = ""
    }
    """)
    #expect(!code.contains("fixed"))
}

@Test func 被忽略的属性不生成代码() throws {
    let code = try expandJCCodable("""
    @JCCodable
    struct User: Codable {
        var name: String = ""

        @JCIgnored
        var cache: [String: Any] = [:]
    }
    """)
    #expect(!code.contains("cache"))
}

@Test func class模型给出明确错误() throws {
    let file = Parser.parse(source: """
    @JCCodable
    class User: Codable {
        var name: String = ""
    }
    """)
    guard let decl = file.statements.first?.item.as(ClassDeclSyntax.self),
          let attr = decl.attributes.first?.as(AttributeSyntax.self) else {
        Issue.record("源码解析失败")
        return
    }
    let context = BasicMacroExpansionContext()
    _ = try JCCodableMacro.expansion(
        of: attr,
        attachedTo: decl,
        providingExtensionsOf: IdentifierTypeSyntax(name: .identifier(decl.name.text)),
        conformingTo: [],
        in: context
    )
    #expect(context.diagnostics.contains { $0.message.contains("只支持 struct") })
}

@Test func 没声明协议也能用_宏自己加一致性() throws {
    // 宏自己加一致性 -> 不用管用户写没写 : Codable
    let result = try expandJCCodableWithDiagnostics("""
    @JCCodable
    struct User {
        var name: String = ""
    }
    """)
    #expect(!result.diagnostics.contains { $0.contains("需要类型声明") })
    #expect(result.code.contains("extension User: JCCodable"))
}

// ============================================================================
// 编码：可选字段
// ============================================================================

@Test func 可选字段编码写null() throws {
    let code = try expandJCCodable("""
    @JCCodable
    struct User: Codable {
        var name: String = ""
        var nick: String?
        @JCFormat(.iso8601)
        var birthday: Date?
    }
    """)
    // 有可选字段 -> 宏生成 encode(to:)（编译器合成会省略 nil）
    #expect(code.contains("func encode(to e: Encoder) throws"))
    // 可选非格式字段：nil 写 null
    #expect(code.contains("try c.encode(self.nick, forKey: .nick)"))
    // 可选 + 格式字段：nil 写 null，不让转换器看到 nil
    #expect(code.contains("try c.jcEncodeFormattedOptional(self.birthday, forKey: .birthday"))
    #expect(code.contains("try c.encode(self.name, forKey: .name)"))
}

@Test func 宏总是生成encode_可选字段统一写null() throws {
    // 有 @JCEncodable 的一致性在，encode(to:) 必须由宏生成（编译器合成的会省略 nil）
    let code = try expandJCCodable("""
    @JCCodable
    struct Plain: Codable {
        var name: String = ""
    }
    """)
    #expect(code.contains("func encode(to"))
}

// ============================================================================
// 用户自己声明了 init(from:) / encode(to:)
// ============================================================================

@Test func 用户自己写了encode_宏不生成() throws {
    let (code, diagnostics) = try expandJCCodableWithDiagnostics("""
    @JCCodable
    struct User: Codable {
        var name: String = ""
        func encode(to encoder: Encoder) throws {
            var c = encoder.container(keyedBy: CodingKeys.self)
            try c.encode(name, forKey: .name)
        }
    }
    """)
    #expect(!code.contains("func encode(to"))
    // 仍然要生成解码
    #expect(code.contains("init(from decoder: Decoder)"))
    #expect(diagnostics.contains { $0.contains("检测到你写了 encode(to:)") })
}

@Test func 用户自己写了init_宏不生成() throws {
    let (code, diagnostics) = try expandJCCodableWithDiagnostics("""
    @JCCodable
    struct User: Codable {
        var name: String = ""
        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            self.name = try c.decode(String.self, forKey: .name)
        }
    }
    """)
    #expect(!code.contains("init(from decoder: Decoder)"))
    // 编码还是宏生成的
    #expect(code.contains("func encode(to"))
    #expect(diagnostics.contains { $0.contains("检测到你写了 init(from:)") })
}

@Test func 用户两个都写了_宏都不生成() throws {
    let (code, _) = try expandJCCodableWithDiagnostics("""
    @JCCodable
    struct User: Codable {
        var name: String = ""
        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            self.name = try c.decode(String.self, forKey: .name)
        }
        func encode(to encoder: Encoder) throws {
            var c = encoder.container(keyedBy: CodingKeys.self)
            try c.encode(name, forKey: .name)
        }
    }
    """)
    #expect(!code.contains("init(from decoder: Decoder)"))
    #expect(!code.contains("func encode(to"))
    // CodingKeys 还是要生成的
    #expect(code.contains("enum CodingKeys"))
}

// ============================================================================
// 三个宏：生成什么 + 遵循哪个协议
// ============================================================================

@Test func JCCodable宏生成解码和编码_遵循JCCodable() throws {
    let (code, _) = try expandMacro("""
    @JCCodable
    struct User {
        var name: String = ""
    }
    """, kind: .codable)
    #expect(code.contains("init(from decoder: Decoder)"))
    #expect(code.contains("func encode(to e: Encoder)"))
    #expect(code.contains("extension User: JCCodable"))
}

@Test func JCDecodable宏只生成解码_遵循JCDecodable() throws {
    let (code, _) = try expandMacro("""
    @JCDecodable
    struct User {
        var name: String = ""
    }
    """, kind: .decodable)
    #expect(code.contains("init(from decoder: Decoder)"))
    #expect(!code.contains("func encode(to e: Encoder)"))
    #expect(code.contains("extension User: JCDecodable"))
}

@Test func JCEncodable宏只生成编码_遵循JCEncodable() throws {
    let (code, _) = try expandMacro("""
    @JCEncodable
    struct User {
        var name: String = ""
    }
    """, kind: .encodable)
    #expect(!code.contains("init(from decoder: Decoder)"))
    #expect(code.contains("func encode(to e: Encoder)"))
    #expect(code.contains("extension User: JCEncodable"))
}

@Test func 用户自己声明了我们的协议_宏不重复加() throws {
    let (code, _) = try expandMacro("""
    @JCCodable
    struct User: JCCodable {
        var name: String = ""
    }
    """, kind: .codable)
    // 用户声明过了 -> 宏不再加一致性（否则报 redundant conformance）
    #expect(!code.contains("extension User: JCCodable"))
    #expect(code.contains("init(from decoder: Decoder)"))
}

@Test func public类型的一致性单独一个扩展() throws {
    // 带访问级别的 extension 不能声明协议一致性 —— 一致性要单独一个
    let (code, _) = try expandMacro("""
    @JCCodable
    public struct User {
        var name: String = ""
    }
    """, kind: .codable)
    #expect(code.contains("public extension User"))
    #expect(code.contains("extension User: JCCodable"))
}

// ============================================================================
// 枚举：不该用宏 —— 直接遵循协议
// ============================================================================

@Test func 枚举用宏_编译错误不生成代码() throws {
    let (code, diagnostics) = try expandMacro("""
    @JCCodable
    enum Gender: String, Codable {
        case male, female
    }
    """, kind: .codable)
    #expect(diagnostics.contains { $0.contains("只支持 struct") })
    #expect(code.isEmpty)
}

// ============================================================================
// 覆盖补齐：宏组合
// ============================================================================

@Test func JCEncodable加格式也能生成编码() throws {
    let (code, _) = try expandMacro("""
    @JCEncodable
    struct User {
        var name: String = ""
        @JCFormat(.iso8601)
        var date: Date
    }
    """, kind: .encodable)
    #expect(code.contains("jcEncodeFormatted"))
    #expect(!code.contains("init(from decoder"))
}

@Test func 自定义CodingKeys加格式也能用() throws {
    let code = try expandJCCodable("""
    @JCCodable
    struct User {
        @JCFormat(.iso8601)
        var createdAt: Date = Date(timeIntervalSince1970: 0)
        enum CodingKeys: String, CodingKey {
            case createdAt = "created_at"
        }
    }
    """)
    // 用户自己声明了 CodingKeys -> 宏不再生成
    #expect(!code.contains("enum CodingKeys"))
    // 用用户声明的 case 名
    #expect(code.contains("forKey: .createdAt"))
    #expect(code.contains("jcDecodeFormatted"))
}

@Test func 带格式的属性不传强转参数() throws {
    let code = try expandJCCodable("""
    @JCCodable
    struct User {
        @JCCoerce(.scalar)
        @JCFormat(.iso8601)
        var date: Date = Date(timeIntervalSince1970: 0)
    }
    """)
    #expect(code.contains("jcDecodeFormatted"))
    // 格式分支不带 coercion 参数
    #expect(!code.contains("coercion:"))
}
