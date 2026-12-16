//
//  PropertyClassifier.swift
//  JSONCodable
//
//  Created by gmi91 on 2026/12/14.
//
// ============================================================================
// 属性分类：给定一个属性声明，判断它参不参与编解码、必填还是可选、用什么解码入口
// ============================================================================

import Foundation
import SwiftSyntax
import SwiftSyntaxMacros

/// 属性在编解码中的角色
enum PropertyRole {
    /// 跳过（@JCIgnored / lazy / 计算属性 / let / static / 属性包装器）
    case skip
    /// 有初始值 —— 缺失 / null / 类型不符都兜底
    case optional
    /// 无初始值 —— 必填，解不到抛错
    case required
}

/// 属性上的强转标注
enum CoercionKind {
    /// 没标 `@JCCoerce` —— 不强转
    case none
    /// 标了 `@JCCoerce` —— 规则表达式（源码）
    case rule(String)
}

/// 解码入口的形态
enum DecodeType {
    case int, double, float, bool, string
    /// Int8 / Int16 / Int32 / Int64 / UInt … —— 走 Int 快路径再精确转换
    case integer
    case any, anyObject, anyArray
    // jcDecodeValue(T.self, forKey:)
    case generic
    // jcDecodeFormatted(T.self, forKey:, format)
    case formatted
}

/// 用户自己声明的 `CodingKeys` 里的一个 case
struct CodingKeyCase: Equatable {
    /// case 名（源码标识符）
    let name: String
    /// 显式 rawValue；没写时为 nil（隐式 rawValue 等于 case 名）
    let rawValue: String?
}

/// 用户自己声明的 `enum CodingKeys`
struct CodingKeysInfo {

    /// 所有 case（按声明顺序）
    let cases: [CodingKeyCase]

    /// 属性名 -> 该属性使用的 case 名
    ///
    /// - 属性名与 case 名一致 -> 用这个 case
    /// - case 的 rawValue 等于属性名 -> 用这个 case
    /// - 都对不上 -> nil：**该属性被用户排除，不参与编解码**
    func caseName(forProperty property: String) -> String? {
        if let c = cases.first(where: { $0.name == property }) { return c.name }
        if let c = cases.first(where: { $0.rawValue == property }) { return c.name }
        return nil
    }
}

struct ClassifiedProperty {
    let name: String
    let typeText: String
    // T?
    let isOptionalType: Bool
    let role: PropertyRole
    let decodeType: DecodeType
    let coercion: CoercionKind
    // 初始值源码
    let initializer: String?
    // @JCFormat(...) 的参数源码
    let formatExpr: String?
    // @JCAlias(...) 的别名列表
    let aliases: [String]
    // JSON key 名（默认等于属性名）
    let codingKeyName: String
    
    var needsFormat: Bool { formatExpr != nil }
    var isRequired: Bool { role == .required }
}

enum PropertyClassifier {
    
    /// `@JCIgnored` 是否存在
    static func hasIgnoredAttribute(_ decl: VariableDeclSyntax) -> Bool {
        attributes(of: decl, named: "JCIgnored") != nil
    }
    
    /// `@JCFormat(...)` 的参数表达式源码
    static func formatExpression(_ decl: VariableDeclSyntax) -> String? {
        attributes(of: decl, named: "JCFormat")
    }
    
    /// `@JCCoerce` 的强转标注
    static func coercionKind(_ decl: VariableDeclSyntax) -> CoercionKind {
        guard let arg = attributes(of: decl, named: "JCCoerce") else { return .none }
        return .rule(arg)
    }

    /// `@JCAlias("a", "b")` 的别名列表
    static func aliasList(_ decl: VariableDeclSyntax) -> [String] {
        for attr in decl.attributes {
            guard case .attribute(let a) = attr else { continue }
            guard a.attributeName.trimmedDescription == "JCAlias" else { continue }
            guard let args = a.arguments?.as(LabeledExprListSyntax.self) else { return [] }
            return args.compactMap { element in
                guard let lit = element.expression.as(StringLiteralExprSyntax.self) else { return nil }
                return lit.segments.compactMap { seg -> String? in
                    if case .stringSegment(let s) = seg { return s.content.text }
                    return nil
                }.joined()
            }
        }
        return []
    }

    /// 解析用户自己声明的 `enum CodingKeys`
    ///
    /// - 用户没声明 -> nil（宏自己生成一个）
    static func codingKeys(in declaration: some DeclGroupSyntax) -> CodingKeysInfo? {
        for member in declaration.memberBlock.members {
            guard let enumDecl = member.decl.as(EnumDeclSyntax.self) else { continue }
            guard enumDecl.name.text == "CodingKeys" else { continue }

            var cases: [CodingKeyCase] = []
            for caseMember in enumDecl.memberBlock.members {
                guard let caseDecl = caseMember.decl.as(EnumCaseDeclSyntax.self) else { continue }
                for element in caseDecl.elements {
                    cases.append(CodingKeyCase(name: element.name.text,
                                              rawValue: rawValue(of: element)))
                }
            }
            return CodingKeysInfo(cases: cases)
        }
        return nil
    }

    /// case 的显式 rawValue（字符串字面量）
    private static func rawValue(of element: EnumCaseElementSyntax) -> String? {
        guard let literal = element.rawValue?.value.as(StringLiteralExprSyntax.self) else { return nil }
        return literal.segments.compactMap { segment -> String? in
            if case .stringSegment(let s) = segment { return s.content.text }
            return nil
        }.joined()
    }

}

// MARK: - 方法
extension PropertyClassifier {
    
    /// 读取指定名字的 attribute；有参数则返回参数源码（原文），无参数返回空串
    static func attributes(of decl: VariableDeclSyntax, named name: String) -> String? {
        for attr in decl.attributes {
            guard case .attribute(let a) = attr else { continue }
            guard a.attributeName.trimmedDescription == name else { continue }
            guard let args = a.arguments?.as(LabeledExprListSyntax.self),
                  let first = args.first else { return "" }
            return first.expression.trimmedDescription
        }
        return nil
    }
    
    static func isLazy(_ decl: VariableDeclSyntax) -> Bool {
        decl.modifiers.contains { $0.name.tokenKind == .keyword(.lazy) }
    }
    
    static func isStatic(_ decl: VariableDeclSyntax) -> Bool {
        decl.modifiers.contains {
            $0.name.tokenKind == .keyword(.static) || $0.name.tokenKind == .keyword(.class)
        }
    }
    
    static func hasPropertyWrapper(_ decl: VariableDeclSyntax) -> Bool {
        for attr in decl.attributes {
            guard case .attribute(let a) = attr else { continue }
            let name = a.attributeName.trimmedDescription
            // 已知的本库注解不算属性包装器
            if name == "JCFormat" || name == "JCIgnored" || name == "JCAlias" || name == "JCCoerce" { continue }
            return true
        }
        return false
    }
    
    /// 是否计算属性（有 getter / willSet 等访问器块）
    static func isComputed(_ binding: PatternBindingSyntax) -> Bool {
        if binding.accessorBlock != nil { return true }
        return false
    }
    
    /// 分类单个属性
    ///
    /// - codingKeys: 用户自己声明的 `CodingKeys`；nil = 用户没声明（宏自己生成）
    static func classify(_ decl: VariableDeclSyntax, codingKeys: CodingKeysInfo?) -> [ClassifiedProperty] {
        guard !isStatic(decl) else { return [] }
        guard !isLazy(decl) else { return [] }
        guard !hasPropertyWrapper(decl) else { return [] }
        guard !hasIgnoredAttribute(decl) else { return [] }
        
        let format = formatExpression(decl)
        var out: [ClassifiedProperty] = []
        
        for binding in decl.bindings {
            guard let pattern = binding.pattern.as(IdentifierPatternSyntax.self) else { continue }
            guard let typeAnn = binding.typeAnnotation?.type else { continue }
            if isComputed(binding) { continue }
            
            let name = pattern.identifier.text
            let typeText = typeAnn.trimmedDescription
            let isOptionalType = typeAnn.is(OptionalTypeSyntax.self)
            || (typeAnn.as(IdentifierTypeSyntax.self)?.name.text == "Optional")
            
            let initSource: String?
            if let initExpr = binding.initializer?.value {
                initSource = initExpr.trimmedDescription
            } else {
                initSource = nil
            }
            
            // let 属性不能在 init 里赋值 -> 跳过（不参与编解码）
            //
            // ⚠️ 有初始值的 let 同样跳过：它已经是常量，再赋一次会报
            //    "immutable value may only be initialized once"。
            let isLet = decl.bindingSpecifier.tokenKind == .keyword(.let)
            if isLet { continue }
            
            // 用的 CodingKeys case 名
            //
            // 用户声明了 CodingKeys 时：属性名匹配 case 名、或者 case 的 rawValue
            // 等于属性名 -> 用这个 case；都对不上 -> 用户显式排除了该属性 -> 跳过。
            let codingKeyName: String
            if let codingKeys {
                guard let caseName = codingKeys.caseName(forProperty: name) else { continue }
                codingKeyName = caseName
            } else {
                codingKeyName = name
            }
            
            let role: PropertyRole
            if initSource == nil {
                if isOptionalType {
                    // var x: T? 天然可选
                    role = .optional
                } else {
                    role = .required
                }
            } else {
                role = .optional
            }
            
            out.append(ClassifiedProperty(
                name: name,
                typeText: typeText,
                isOptionalType: isOptionalType,
                role: role,
                decodeType: decodeType(for: typeText, hasFormat: format != nil),
                coercion: coercionKind(decl),
                initializer: initSource,
                formatExpr: format,
                aliases: aliasList(decl),
                codingKeyName: codingKeyName
            ))
        }
        return out
    }
    
    /// 类型 -> 解码入口
    static func decodeType(for typeText: String, hasFormat: Bool) -> DecodeType {
        if hasFormat { return .formatted }
        
        let t = typeText.trimmingCharacters(in: .whitespaces)
        switch t {
        case "Int":
            return .int
        case "Int8", "Int16", "Int32", "Int64",
            "UInt", "UInt8", "UInt16", "UInt32", "UInt64":
            // 这些类型走 Int 快路径再精确转换（越界 -> 默认值）
            return .integer
        case "Double", "CGFloat":
            return .double
        case "Float":
            return .float
        case "Bool":
            return .bool
        case "String":
            return .string
        case "JCAny":
            return .any
        case "[String: JCAny]":
            return .anyObject
        case "[JCAny]":
            return .anyArray
        default:
            return .generic
        }
    }
}
