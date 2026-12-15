//
//  JCCodableMacro.swift
//  JSONCodable
//
//  Created by gmi91 on 2026/12/14.
//
// ============================================================================
// 核心内容
//
// 输入：
//     @JCCodable
//     struct Person: Codable {
//         var name: String = ""
//         @JCFormat(.iso8601) var createdAt: Date = .init()
//         @JCIgnored var cache: [String: Any] = [:]
//         var id: String                       // 无初始值 = 必填
//         mutating func didFinishMapping() { ... }
//     }
//
// 输出（extension）：
//     extension Person {
//         enum CodingKeys: String, CodingKey { case name, createdAt, id }
//         init(from decoder: Decoder) throws { ... }
//         func encode(to encoder: Encoder) throws { ... }   // 有 @JCFormat 且声明 Codable 时
//     }
// ============================================================================

import Foundation
import SwiftDiagnostics
import SwiftSyntax
import SwiftSyntaxBuilder
import SwiftSyntaxMacros

public struct JCCodableMacro: ExtensionMacro {

    public static func expansion(of node: AttributeSyntax, attachedTo declaration: some DeclGroupSyntax, providingExtensionsOf type: some TypeSyntaxProtocol, conformingTo protocols: [TypeSyntax], in context: some MacroExpansionContext
    ) throws -> [ExtensionDeclSyntax] {

        let typeName = type.trimmedDescription

        // 1. 用户自己声明的 CodingKeys（没声明就由宏生成）
        let userCodingKeys = PropertyClassifier.codingKeys(in: declaration)

        // 2. 收集属性
        var props: [ClassifiedProperty] = []
        var didFinishMapping = false

        for member in declaration.memberBlock.members {
            if let varDecl = member.decl.as(VariableDeclSyntax.self) {
                props.append(contentsOf: PropertyClassifier.classify(varDecl, codingKeys: userCodingKeys))
            }
            if let funcDecl = member.decl.as(FunctionDeclSyntax.self),
               funcDecl.name.text == "didFinishMapping" {
                didFinishMapping = true
            }
        }

        // 3. 决定生成哪些成员
        let inherits: [String] = declaration.inheritanceClause?.inheritedTypes
            .map { $0.type.trimmedDescription } ?? []

        let wantsDecodable = inherits.contains("Codable") || inherits.contains("Decodable")
        let wantsEncodableFromProtocol = inherits.contains("Codable") || inherits.contains("Encodable")
        let hasFormat = props.contains { $0.needsFormat }
        /// 编码方向只有「需要格式逻辑」时才生成，否则交给编译器合成
        let wantsEncodable = wantsEncodableFromProtocol && hasFormat

        // 类型必须是 struct / enum
        //
        // ⚠️ class 的 init(from:) 不能在 extension 里声明（编译器会报
        //    "designated initializer cannot be declared in an extension"），
        //    这里直接说清楚，别让用户去猜。
        if declaration.is(ClassDeclSyntax.self) {
            context.diagnose(Diagnostic(node: Syntax(declaration),
                                        message: MacroExpansionWarningMessage(
                                            "@JCCodable 只支持 struct / enum：class 的 init(from:) 不能在 extension 里声明")))
        }

        // 没声明协议就没有解码/编码能力
        //
        // ⚠️ 之前是完全静默的：宏只生成一个没人用的 CodingKeys，
        //    用户要等到调用 decode 时才发现类型不满足协议。
        if !wantsDecodable && !wantsEncodableFromProtocol {
            context.diagnose(Diagnostic(node: Syntax(declaration),
                                        message: MacroExpansionWarningMessage(
                                            "@JCCodable 需要类型声明 Codable / Decodable / Encodable，否则不会生成解码/编码代码")))
        }

        // 4. 生成
        var body: [String] = []

        if userCodingKeys == nil {
            body.append(codingKeysDecl(props))
        }

        if wantsDecodable || wantsEncodable {
            let constants = formatConstantsDecl(props)
            if !constants.isEmpty { body.append(constants) }
        }

        if wantsDecodable {
            body.append(initFromDecoder(props, typeName: typeName, didFinishMapping: didFinishMapping))
        }

        if wantsEncodable {
            body.append(encodeToEncoder(props))
        }

        guard !body.isEmpty else { return [] }

        /// 访问级别跟类型走
        let access = accessLevel(of: declaration)

        let source = """
        \(access)extension \(typeName) {
        \(body.joined(separator: "\n\n"))
        }
        """
        let decl: DeclSyntax = "\(raw: source)"
        guard let ext = decl.as(ExtensionDeclSyntax.self) else { return [] }
        return [ext]
    }

    
    
}

// MARK: - Decode
extension JCCodableMacro {
    
    private static func initFromDecoder(_ props: [ClassifiedProperty], typeName: String, didFinishMapping: Bool) -> String {
        
        let lines = props.map { p -> String in
            
            let key = ".\(p.codingKeyName)"
            /// 默认值（`@autoclosure` 传进去，用得上才构造）
            let def = p.initializer ?? "nil"
            /// 别名兜底（没有别名就是空串）
            let alias = p.aliases.isEmpty ? "" : ", alias: { \(aliasCall(p)) }"

            if p.isRequired {
                // 必填：解不到抛错
                if p.formatExpr != nil {
                    return "        self.\(p.name) = try c.jcDecodeRequiredFormatted(\(p.typeText).self, forKey: \(key), format: Self.\(formatConstantName(p)))"
                }
                switch p.decodeType {
                case .int:
                    return "        self.\(p.name) = try c.jcDecodeRequiredInt(forKey: \(key))"
                case .integer:
                    return "        self.\(p.name) = try c.jcDecodeRequiredInteger(forKey: \(key))"
                case .string:
                    return "        self.\(p.name) = try c.jcDecodeRequiredString(forKey: \(key))"
                case .double:
                    return "        self.\(p.name) = try c.jcDecodeRequiredDouble(forKey: \(key))"
                case .bool:
                    return "        self.\(p.name) = try c.jcDecodeRequiredBool(forKey: \(key))"
                default:
                    return "        self.\(p.name) = try c.jcDecodeRequired(\(p.typeText).self, forKey: \(key))"
                }
            }

            if p.formatExpr != nil {
                return "        self.\(p.name) = c.jcDecodeFormatted(\(p.typeText).self, forKey: \(key), default: \(def), format: Self.\(formatConstantName(p))\(alias))"
            }

            // 注意：调用串不带右括号，`default:` / `alias:` 跟在后面补
            let call: String
            switch p.decodeType {
            case .int:
                call = "c.jcDecodeInt(forKey: \(key)"
            case .integer:
                call = "c.jcDecodeInteger(forKey: \(key)"
            case .double:
                call = "c.jcDecodeDouble(forKey: \(key)"
            case .float:
                call = "c.jcDecodeFloat(forKey: \(key)"
            case .bool:
                call = "c.jcDecodeBool(forKey: \(key)"
            case .string:
                call = "c.jcDecodeString(forKey: \(key)"
            case .any:
                call = "c.jcDecodeAny(forKey: \(key)"
            case .anyObject:
                call = "c.jcDecodeAnyObject(forKey: \(key)"
            case .anyArray:
                call = "c.jcDecodeAnyArray(forKey: \(key)"
            case .generic:
                call = "c.jcDecodeValue(\(p.typeText).self, forKey: \(key)"
            case .formatted:
                call = "c.jcDecodeValue(\(p.typeText).self, forKey: \(key)"
            }

            return "        self.\(p.name) = \(call), default: \(def)\(alias))"
        }

        var body = lines.joined(separator: "\n")
        if didFinishMapping {
            body += "\n        didFinishMapping()"
        }

        return """
            init(from decoder: Decoder) throws {
                ReportScope.pushModel("\(typeName)")
                defer { ReportScope.popModel() }
                let c = try decoder.container(keyedBy: CodingKeys.self)
        \(body)
            }
        """
    }

    /// 生成别名兜底调用：`decoder.jcDecodeAliasInt(aliases: ["user_id"])`
    private static func aliasCall(_ p: ClassifiedProperty) -> String {
        let list = "[" + p.aliases.map { "\"\($0)\"" }.joined(separator: ", ") + "]"
        switch p.decodeType {
        case .int:
            return "decoder.jcDecodeAliasInt(aliases: \(list))"
        case .integer:
            return "decoder.jcDecodeAliasInteger(aliases: \(list))"
        case .double:
            return "decoder.jcDecodeAliasDouble(aliases: \(list))"
        case .float:
            return "decoder.jcDecodeAliasFloat(aliases: \(list))"
        case .bool:
            return "decoder.jcDecodeAliasBool(aliases: \(list))"
        case .string:
            return "decoder.jcDecodeAliasString(aliases: \(list))"
        case .any:
            return "decoder.jcDecodeAliasAny(aliases: \(list))"
        case .anyObject:
            return "decoder.jcDecodeAliasAnyObject(aliases: \(list))"
        case .anyArray:
            return "decoder.jcDecodeAliasAnyArray(aliases: \(list))"
        case .generic, .formatted:
            return "decoder.jcDecodeAlias(\(p.typeText).self, aliases: \(list))"
        }
    }
    
}

// MARK: - Encode
extension JCCodableMacro {
    
    private static func encodeToEncoder(_ props: [ClassifiedProperty]) -> String {
        let lines = props.map { p -> String in
            let key = ".\(p.codingKeyName)"
            if p.formatExpr != nil {
                return "        try c.jcEncodeFormatted(self.\(p.name), forKey: \(key), format: Self.\(formatConstantName(p)))"
            }
            return "        try c.encode(self.\(p.name), forKey: \(key))"
        }.joined(separator: "\n")

        return """
            func encode(to e: Encoder) throws {
                var c = e.container(keyedBy: CodingKeys.self)
        \(lines)
            }
        """
    }
    
}

// MARK: - CodingKeys
extension JCCodableMacro {
    
    private static func codingKeysDecl(_ props: [ClassifiedProperty]) -> String {
        let cases = props.map { "        case \($0.name)" }.joined(separator: "\n")
        return """
            enum CodingKeys: String, CodingKey {
        \(cases)
            }
        """
    }
    
}

// MARK: - 访问级别
extension JCCodableMacro {

    /// extension 的访问级别：跟类型走
    ///
    /// ⚠️ public 类型的协议 witness 必须 public，否则编译器报
    ///    "initializer 'init(from:)' must be declared public"
    ///    （普通模块里必现；测试 target 编译带 `-enable-testing`，反而看不出来）。
    private static func accessLevel(of declaration: some DeclGroupSyntax) -> String {
        for modifier in declaration.modifiers {
            switch modifier.name.tokenKind {
            case .keyword(.public), .keyword(.open):
                return "public "
            case .keyword(.package):
                return "package "
            default:
                continue
            }
        }
        return ""
    }
    
}

// MARK: - 格式常量
extension JCCodableMacro {

    /// `@JCFormat` 的常量：提升成 `static let`，**构造只发生一次**
    ///
    /// ⚠️ 不提升的话，每次编解码都会重新构造一次 `JCFormat`
    ///    （`.custom(X())` 还会连转换器实例一起重建）。
    private static func formatConstantsDecl(_ props: [ClassifiedProperty]) -> String {
        let lines = props.compactMap { p -> String? in
            guard let fmt = p.formatExpr else { return nil }
            return "        private static let \(formatConstantName(p)): JCFormat = \(fmt)"
        }
        guard !lines.isEmpty else { return "" }
        return """
            \(lines.joined(separator: "\n"))
        """
    }

    /// 格式常量的名字：jcFmt<属性名>（如 jcFmtCreatedAt）
    ///
    /// 名字取决于用户的属性名，宏声明用 `names: arbitrary` 覆盖。
    private static func formatConstantName(_ p: ClassifiedProperty) -> String {
        let name = p.name
        return "jcFmt" + name.prefix(1).uppercased() + String(name.dropFirst())
    }
    
}
