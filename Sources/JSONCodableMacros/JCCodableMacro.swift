//
//  JCCodableMacro.swift
//  JSONCodable
//
//  Created by gmi91 on 2026/12/14.
//
// ============================================================================
// 核心宏：为类型生成容错的 init(from:) / encode(to:) / CodingKeys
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
        let userWitnesses = Self.userWitnesses(in: declaration)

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
        // 有可选属性也要生成 encode(to:) —— 可选字段的 nil 要写 null，
        // 编译器合成的是省略（encodeIfPresent），跟约定不一致
        let hasOptional = props.contains { $0.isOptionalType }
        let wantsEncodable = wantsEncodableFromProtocol && (hasFormat || hasOptional)

        // 用户自己写了 init(from:) / encode(to:) -> 宏不再生成那一份
        //
        // 否则会报 "invalid redeclaration"（同名声明两份）。
        let generatesInit = wantsDecodable && !userWitnesses.hasInitFromDecoder
        let generatesEncode = wantsEncodable && !userWitnesses.hasEncodeToEncoder

        if userWitnesses.hasInitFromDecoder {
            context.diagnose(Diagnostic(node: Syntax(declaration),
                                        message: MacroExpansionWarningMessage(
                                            "检测到你写了 init(from:)：宏不再生成解码代码 —— 容错解码（缺失/null/类型不符兜底）对这个方法不生效，didFinishMapping() 也不会被自动调用")))
        }
        if userWitnesses.hasEncodeToEncoder {
            context.diagnose(Diagnostic(node: Syntax(declaration),
                                        message: MacroExpansionWarningMessage(
                                            "检测到你写了 encode(to:)：宏不再生成编码代码 —— 统一编码语义（可选字段写 null、@JCFormat 转换）对这个方法不生效")))
        }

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

        if generatesInit || generatesEncode {
            let constants = formatConstantsDecl(props)
            if !constants.isEmpty { body.append(constants) }
        }

        if generatesInit {
            let coercionConstants = coercionConstantsDecl(props)
            if !coercionConstants.isEmpty { body.append(coercionConstants) }

            body.append(initFromDecoder(props, typeName: typeName, didFinishMapping: didFinishMapping))
        }

        if generatesEncode {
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

// MARK: - 用户自己声明的 witness
extension JCCodableMacro {

    /// 类型体里用户自己声明的编解码方法
    struct UserWitnesses {
        /// 自己写了 `init(from: Decoder)`
        var hasInitFromDecoder = false
        /// 自己写了 `encode(to: Encoder)`
        var hasEncodeToEncoder = false
    }

    /// 扫类型体，看用户有没有自己写 `init(from:)` / `encode(to:)`
    ///
    /// ⚠️ 只能看**类型体**——写在别的 extension 里的看不到。
    static func userWitnesses(in declaration: some DeclGroupSyntax) -> UserWitnesses {
        var result = UserWitnesses()
        for member in declaration.memberBlock.members {
            if let initDecl = member.decl.as(InitializerDeclSyntax.self),
               let param = initDecl.signature.parameterClause.parameters.first,
               param.firstName.text == "from",
               param.type.trimmedDescription.contains("Decoder") {
                result.hasInitFromDecoder = true
            }
            if let funcDecl = member.decl.as(FunctionDeclSyntax.self),
               funcDecl.name.text == "encode",
               let param = funcDecl.signature.parameterClause.parameters.first,
               param.firstName.text == "to",
               param.type.trimmedDescription.contains("Encoder") {
                result.hasEncodeToEncoder = true
            }
        }
        return result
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
            /// 强转参数（`@JCCoerce` 决定要不要转、怎么转）
            let coercion = coercionArgument(p)

            if p.isRequired {
                // 必填：解不到抛错
                if p.formatExpr != nil {
                    return "        self.\(p.name) = try c.jcDecodeRequiredFormatted(\(p.typeText).self, forKey: \(key), format: Self.\(formatConstantName(p))\(alias))"
                }
                switch p.decodeType {
                case .int:
                    return "        self.\(p.name) = try c.jcDecodeRequiredInt(forKey: \(key)\(alias)\(coercion))"
                case .integer:
                    return "        self.\(p.name) = try c.jcDecodeRequiredInteger(forKey: \(key)\(alias)\(coercion))"
                case .string:
                    return "        self.\(p.name) = try c.jcDecodeRequiredString(forKey: \(key)\(alias)\(coercion))"
                case .double:
                    return "        self.\(p.name) = try c.jcDecodeRequiredDouble(forKey: \(key)\(alias)\(coercion))"
                case .bool:
                    return "        self.\(p.name) = try c.jcDecodeRequiredBool(forKey: \(key)\(alias)\(coercion))"
                default:
                    return "        self.\(p.name) = try c.jcDecodeRequired(\(p.typeText).self, forKey: \(key)\(alias)\(coercion))"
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

            return "        self.\(p.name) = \(call), default: \(def)\(alias)\(coercion))"
        }

        var body = lines.joined(separator: "\n")
        if didFinishMapping {
            body += "\n        didFinishMapping()"
        }

        return """
            init(from decoder: Decoder) throws {
                JCDecodeScope.pushModel("\(typeName)")
                defer { JCDecodeScope.popModel() }
                let c = try decoder.container(keyedBy: CodingKeys.self)
        \(body)
            }
        """
    }

    /// 生成别名兜底调用：`decoder.jcDecodeAliasInt(aliases: ["user_id"])`
    private static func aliasCall(_ p: ClassifiedProperty) -> String {
        let list = "[" + p.aliases.map { "\"\($0)\"" }.joined(separator: ", ") + "]"
        let coercion = coercionArgument(p)
        switch p.decodeType {
        case .int:
            return "decoder.jcDecodeAliasInt(aliases: \(list)\(coercion))"
        case .integer:
            return "decoder.jcDecodeAliasInteger(aliases: \(list)\(coercion))"
        case .double:
            return "decoder.jcDecodeAliasDouble(aliases: \(list)\(coercion))"
        case .float:
            return "decoder.jcDecodeAliasFloat(aliases: \(list)\(coercion))"
        case .bool:
            return "decoder.jcDecodeAliasBool(aliases: \(list)\(coercion))"
        case .string:
            return "decoder.jcDecodeAliasString(aliases: \(list)\(coercion))"
        case .any:
            return "decoder.jcDecodeAliasAny(aliases: \(list))"
        case .anyObject:
            return "decoder.jcDecodeAliasAnyObject(aliases: \(list))"
        case .anyArray:
            return "decoder.jcDecodeAliasAnyArray(aliases: \(list))"
        case .generic:
            return "decoder.jcDecodeAlias(\(p.typeText).self, aliases: \(list)\(coercion))"
        case .formatted:
            return "decoder.jcDecodeAliasFormatted(\(p.typeText).self, format: Self.\(formatConstantName(p)), aliases: \(list))"
        }
    }
    
}

// MARK: - Encode
extension JCCodableMacro {
    
    private static func encodeToEncoder(_ props: [ClassifiedProperty]) -> String {
        let lines = props.map { p -> String in
            let key = ".\(p.codingKeyName)"
            if p.formatExpr != nil {
                if p.isOptionalType {
                    // 可选 + 格式：nil 写 null（不把 nil 喂给转换器 —— 它收到 nil 会返回 nil，被当成失败）
                    return "        try c.jcEncodeFormattedOptional(self.\(p.name), forKey: \(key), format: Self.\(formatConstantName(p)))"
                }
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

    /// extension 的访问级别：跟类型走（public 类型的协议 witness 必须 public）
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

    /// `@JCFormat` 的常量：提升成 `static let`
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

    /// 强转规则的常量：private static let jcCoerce<属性名>: any JCCoercionRule = …
    private static func coercionConstantsDecl(_ props: [ClassifiedProperty]) -> String {
        let lines = props.compactMap { p -> String? in
            guard case .rule(let expr) = p.coercion else { return nil }
            return "        private static let \(coercionConstantName(p)): JCCoercion = \(expr)"
        }
        guard !lines.isEmpty else { return "" }
        return """
            \(lines.joined(separator: "\n"))
            """
    }

    /// 强转常量的名字：jcCoerce<属性名>（如 jcCoerceAge）
    private static func coercionConstantName(_ p: ClassifiedProperty) -> String {
        let name = p.name
        return "jcCoerce" + name.prefix(1).uppercased() + String(name.dropFirst())
    }

    /// 强转参数：没标 `@JCCoerce` -> 空串
    ///
    /// `JCAny` 字段和带 `@JCFormat` 的字段不带这个参数 ——
    /// 前者本来就是「任意 JSON」，后者的转换由格式决定。
    private static func coercionArgument(_ p: ClassifiedProperty) -> String {
        switch p.decodeType {
        case .any, .anyObject, .anyArray, .formatted:
            return ""
        default:
            break
        }
        switch p.coercion {
        case .none:
            return ""
        case .rule:
            return ", coercion: Self.\(coercionConstantName(p))"
        }
    }

    /// 格式常量的名字：jcFmt<属性名>（如 jcFmtCreatedAt）
    private static func formatConstantName(_ p: ClassifiedProperty) -> String {
        let name = p.name
        return "jcFmt" + name.prefix(1).uppercased() + String(name.dropFirst())
    }
    
}
