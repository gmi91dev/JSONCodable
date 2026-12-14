//
//  JCDynamicKey.swift
//  JSONCodable
//
//  Created by gmi91 on 2026/12/14.
//

import Foundation

/// 动态 key：用来遍历任意 JSON 对象
struct JCDynamicKey: CodingKey {
    
    var stringValue: String
    var intValue: Int? { nil }
    
    init?(stringValue: String) {
        self.stringValue = stringValue
    }
    
    init?(intValue: Int) {
        nil
    }
}
