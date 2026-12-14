//
//  PropertyClassifier.swift
//  JSONCodable
//
//  Created by gmi91 on 2026/12/14.
//
// ============================================================================
// PropertyClassifier - 属性分类（纯函数，可单测）
//
// 把 @JCCodable 的职责里最需要测试的部分抽出来：给定一个属性声明，
// 判断它「参不参与编解码」「是必填还是可选」「用什么解码入口」。
// ============================================================================

import Foundation
import SwiftSyntax
import SwiftSyntaxMacros

/// 属性在编解码中的角色
enum PropertyRole {
    /// 跳过（@JCIgnored / lazy / 计算属性 / let 无初始值 / static / 属性包装器）
    case skip
    /// 有初始值 —— 缺失 / null / 类型不符都兜底
    case optional
    /// 无初始值 —— 必填，解不到抛错
    case required
}

/// 解码入口的形态
enum DecodeKind {
    case int, double, float, bool, string
    case any, anyObject, anyArray
    // jcDecodeValue(T.self, forKey:)
    case generic
    // jcDecodeFormatted(T.self, forKey:, format)
    case formatted
}

struct ClassifiedProperty {
    let name: String
    let typeText: String
    // T?
    let isOptionalType: Bool
    let role: PropertyRole
    let decodeKind: DecodeKind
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
            if name == "JCFormat" || name == "JCIgnored" || name == "JCAlias" { continue }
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
    static func classify(_ decl: VariableDeclSyntax) -> [ClassifiedProperty] {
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
            
            // let 无初始值不可赋值 -> 跳过
            let isLet = decl.bindingSpecifier.tokenKind == .keyword(.let)
            if isLet && initSource == nil { continue }
            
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
                decodeKind: decodeKind(for: typeText, hasFormat: format != nil),
                initializer: initSource,
                formatExpr: format,
                aliases: aliasList(decl),
                codingKeyName: name
            ))
        }
        return out
    }
    
    /// 类型 -> 解码入口
    static func decodeKind(for typeText: String, hasFormat: Bool) -> DecodeKind {
        if hasFormat { return .formatted }
        
        let t = typeText.trimmingCharacters(in: .whitespaces)
        switch t {
        case "Int", "Int8", "Int16", "Int32", "Int64",
            "UInt", "UInt8", "UInt16", "UInt32", "UInt64":
            return .int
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
