//
//  Plugin.swift
//  JSONCodable
//
//  Created by gmi91 on 2026/12/14.
//

import Foundation
import SwiftCompilerPlugin
import SwiftSyntaxMacros

@main
struct JCCodablePlugin: CompilerPlugin {
    let providingMacros: [Macro.Type] = [
        JCCodableMacro.self,
        JCDecodableMacro.self,
        JCEncodableMacro.self,
        JCFormatMacro.self,
        JCIgnoredMacro.self,
        JCAliasMacro.self,
        JCCoerceMacro.self,
    ]
}
