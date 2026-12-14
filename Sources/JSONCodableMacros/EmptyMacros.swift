//
//  EmptyMacros.swift
//  JSONCodable
//
//  Created by gmi91 on 2026/12/14.
//
// ============================================================================
// @JCFormat / @JCIgnored —— 空宏
//
// 它们只是让编译器接受这两个 attribute；真正的处理在 `@JCCodable` 展开时：
// 宏能读到属性上的全部 attribute
// ============================================================================

import Foundation
import SwiftSyntax
import SwiftSyntaxMacros

public struct JCFormatMacro: PeerMacro {
    
    public static func expansion(of node: AttributeSyntax, providingPeersOf declaration: some DeclSyntaxProtocol, in context: some MacroExpansionContext
    ) throws -> [DeclSyntax] {
        []
    }
    
}

public struct JCAliasMacro: PeerMacro {
    
    public static func expansion(of node: AttributeSyntax, providingPeersOf declaration: some DeclSyntaxProtocol, in context: some MacroExpansionContext
    ) throws -> [DeclSyntax] {
        []
    }
    
}

public struct JCIgnoredMacro: PeerMacro {
    
    public static func expansion(of node: AttributeSyntax, providingPeersOf declaration: some DeclSyntaxProtocol, in context: some MacroExpansionContext
    ) throws -> [DeclSyntax] {
        []
    }
    
}
