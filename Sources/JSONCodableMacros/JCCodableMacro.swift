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
import SwiftSyntax
import SwiftSyntaxBuilder
import SwiftSyntaxMacros

public struct JCCodableMacro: ExtensionMacro {

    public static func expansion(of node: AttributeSyntax, attachedTo declaration: some DeclGroupSyntax, providingExtensionsOf type: some TypeSyntaxProtocol, conformingTo protocols: [TypeSyntax], in context: some MacroExpansionContext
    ) throws -> [ExtensionDeclSyntax] {

        let typeName = type.trimmedDescription

        // 1. 收集属性
        var props: [ClassifiedProperty] = []
        var didFinishMapping = false

        for member in declaration.memberBlock.members {
            if let varDecl = member.decl.as(VariableDeclSyntax.self) {
                props.append(contentsOf: PropertyClassifier.classify(varDecl))
            }
            if let funcDecl = member.decl.as(FunctionDeclSyntax.self),
               funcDecl.name.text == "didFinishMapping" {
                didFinishMapping = true
            }
        }

        /// 用户已声明 CodingKeys 时以用户为准
        let userCodingKeys = findCodingKeys(in: declaration)

        // 2. 决定生成哪些成员
        let inherits: [String] = declaration.inheritanceClause?.inheritedTypes
            .map { $0.type.trimmedDescription } ?? []

        let wantsDecodable = inherits.contains("Codable") || inherits.contains("Decodable")
        let wantsEncodableFromProtocol = inherits.contains("Codable") || inherits.contains("Encodable")
        let hasFormat = props.contains { $0.needsFormat }
        /// 编码方向只有「需要格式逻辑」时才生成，否则交给编译器合成
        let wantsEncodable = wantsEncodableFromProtocol && hasFormat

        // 3. 生成
        var body: [String] = []

        if !userCodingKeys {
            body.append(codingKeysDecl(props))
        }

        if wantsDecodable {
            body.append(initFromDecoder(props, typeName: typeName, didFinishMapping: didFinishMapping))
        }

        if wantsEncodable {
            body.append(encodeToEncoder(props))
        }

        guard !body.isEmpty else { return [] }

        let source = """
        extension \(typeName) {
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
            
            let key = ".\(p.name)"

            if p.isRequired && !p.needsFormat {
                // 必填：解不到抛错
                switch p.decodeKind {
                case .int:
                    return "        self.\(p.name) = try c.jcDecodeRequiredInt(forKey: \(key))"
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

            if let fmt = p.formatExpr {
                let fallback = p.initializer ?? "nil"
                return """
                        self.\(p.name) = c.jcDecodeFormatted(\(p.typeText).self, forKey: \(key), \(fmt)) ?? \(fallback)
                """
            }

            let call: String
            let aliasFallback: String = p.aliases.isEmpty ? "" : " ?? " + aliasCall(p)

            switch p.decodeKind {
            case .int:
                call = "c.jcDecodeInt(forKey: \(key))"
            case .double:
                call = "c.jcDecodeDouble(forKey: \(key))"
            case .float:
                call = "c.jcDecodeFloat(forKey: \(key))"
            case .bool:
                call = "c.jcDecodeBool(forKey: \(key))"
            case .string:
                call = "c.jcDecodeString(forKey: \(key))"
            case .any:
                call = "c.jcDecodeAny(forKey: \(key))"
            case .anyObject:
                call = "c.jcDecodeAnyObject(forKey: \(key))"
            case .anyArray:
                call = "c.jcDecodeAnyArray(forKey: \(key))"
            case .generic:
                call = "c.jcDecodeValue(\(p.typeText).self, forKey: \(key))"
            case .formatted:
                call = "c.jcDecodeValue(\(p.typeText).self, forKey: \(key))"
            }

            let fallback = p.initializer ?? "nil"
            return "        self.\(p.name) = \(call)\(aliasFallback) ?? \(fallback)"
        }

        var body = lines.joined(separator: "\n")
        if didFinishMapping {
            body += "\n        didFinishMapping()"
        }

        return """
            init(from decoder: Decoder) throws {
                JCDiagnostics.beginModel("\(typeName)")
                defer { JCDiagnostics.endModel() }
                let c = try decoder.container(keyedBy: CodingKeys.self)
        \(body)
            }
        """
    }

    /// 生成别名兜底调用：`decoder.jcDecodeAliasInt(aliases: ["user_id"])`
    private static func aliasCall(_ p: ClassifiedProperty) -> String {
        let list = "[" + p.aliases.map { "\"\($0)\"" }.joined(separator: ", ") + "]"
        switch p.decodeKind {
        case .int:
            return "decoder.jcDecodeAliasInt(aliases: \(list))"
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
            let key = ".\(p.name)"
            if let fmt = p.formatExpr {
                return "        try c.jcEncodeFormatted(self.\(p.name), forKey: \(key), format: \(fmt))"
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

    /// 用户是否已经声明了 CodingKeys
    private static func findCodingKeys(in declaration: some DeclGroupSyntax) -> Bool {
        for member in declaration.memberBlock.members {
            guard let enumDecl = member.decl.as(EnumDeclSyntax.self) else { continue }
            if enumDecl.name.text == "CodingKeys" { return true }
        }
        return false
    }
    
}
