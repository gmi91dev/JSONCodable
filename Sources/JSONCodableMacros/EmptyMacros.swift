//
//  EmptyMacros.swift
//  JSONCodable
//
//  Created by gmi91 on 2026/12/14.
//
// ============================================================================
// @JCFormat / @JCIgnored / @JCAlias —— 空宏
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

public struct JCCoerceMacro: PeerMacro {
    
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
