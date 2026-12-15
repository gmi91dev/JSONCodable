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

@Test func class模型给出明确警告() throws {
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
    #expect(context.diagnostics.contains { $0.message.contains("只支持 struct / enum") })
}

@Test func 没声明协议给出明确警告() throws {
    let result = try expandJCCodableWithDiagnostics("""
    @JCCodable
    struct User {
        var name: String = ""
    }
    """)
    #expect(result.diagnostics.contains { $0.contains("需要类型声明") })
}
