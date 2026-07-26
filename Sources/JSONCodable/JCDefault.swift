//
//  JCDefault.swift
//  JSONCodable
//
//  Created by gmi91 on 2024/8/4.
//

import Foundation

public protocol JCDefaultable {
    associatedtype Value: Codable
    static var defaultValue: Value { get }
}

@propertyWrapper
public struct JCDefault<T: JCDefaultable> {
    public var wrappedValue: T.Value
    
    public init(wrappedValue: T.Value) {
        self.wrappedValue = wrappedValue
    }
}

extension JCDefault: Encodable {}

extension JCDefault: Decodable {
    
    public init(from decoder: any Decoder) throws {
        
        DebugPrint("[开始解析默认值字段...")
        
        let container = try decoder.singleValueContainer()
        
        var tmp: T.Value = T.defaultValue
        DebugPrint("当前字段定义类型：\(T.Value.self)")
                
        do {
            tmp = try container.decode(T.Value.self)
            DebugPrint("类型匹配成功！正常解析; \(tmp)")
        } catch {
            // 类型不匹配解析失败，尝试使用 Bool 类型来解析
            DebugPrint("类型不匹配解析失败，尝试使用 Bool 类型来解析")
            do {
                let boolResult: Bool = try container.decode(Bool.self)
                DebugPrint("使用 Bool 类型解析成功！\(boolResult)")
                
                // 转换类型 —— 使用显式三元表达式避免 init 歧义
                let doubleVal: Double = boolResult ? 1.0 : 0.0
                let intVal: Int = boolResult ? 1 : 0
                let stringVal: String = boolResult ? "true" : "false"
                
                if let tmpDouble = doubleVal as? T.Value {
                    tmp = tmpDouble
                    DebugPrint("转换成 Double：\(tmpDouble)")
                } else if let tmpInt = intVal as? T.Value {
                    tmp = tmpInt
                    DebugPrint("转换成 Int：\(tmpInt)")
                } else if let tmpString = stringVal as? T.Value {
                    tmp = tmpString
                    DebugPrint("转换成 String：\(tmpString)")
                } else {
                    DebugPrint("目标类型转换失败，使用默认值：\(T.defaultValue)")
                }
            } catch {
                // Bool 类型不匹配解析失败，尝试使用 Int 类型来解析
                DebugPrint("Bool 类型不匹配解析失败，尝试使用 Int 类型来解析")
                do {
                    let intResult: Int = try container.decode(Int.self)
                    DebugPrint("使用 Int 类型解析成功！\(intResult)")
                    
                    // 匹配类型 —— 显式标注，避免 init 歧义
                    let boolVal: Bool = (intResult != 0)
                    let doubleVal: Double = Double(intResult)
                    let stringVal: String = String(intResult)
                    
                    if let tmpBool = boolVal as? T.Value {
                        tmp = tmpBool
                        DebugPrint("转换成 Bool：\(tmpBool)")
                    } else if let tmpDouble = doubleVal as? T.Value {
                        tmp = tmpDouble
                        DebugPrint("转换成 Double：\(tmpDouble)")
                    } else if let tmpString = stringVal as? T.Value {
                        tmp = tmpString
                        DebugPrint("转换成 String：\(tmpString)")
                    } else {
                        DebugPrint("目标类型转换失败，使用默认值：\(T.defaultValue)")
                    }
                    
                } catch {
                    // Int 类型不匹配解析失败，尝试使用 Double 类型来解析
                    DebugPrint("Int 类型不匹配解析失败，尝试使用 Double 类型来解析")
                    do {
                        let doubleResult: Double = try container.decode(Double.self)
                        DebugPrint("使用 Double 类型解析成功！\(doubleResult)")
                        
                        // 匹配类型 —— 显式标注
                        let boolVal: Bool = (doubleResult != 0)
                        let intVal: Int = Int(doubleResult)
                        let stringVal: String = String(doubleResult)
                        
                        if let tmpBool = boolVal as? T.Value {
                            tmp = tmpBool
                            DebugPrint("转换成 Bool：\(tmpBool)")
                        } else if let tmpInt = intVal as? T.Value {
                            tmp = tmpInt
                            DebugPrint("转换成 Int：\(tmpInt)")
                        } else if let tmpString = stringVal as? T.Value {
                            tmp = tmpString
                            DebugPrint("转换成 String：\(tmpString)")
                        } else {
                            DebugPrint("目标类型转换失败，使用默认值：\(T.defaultValue)")
                        }
                        
                    } catch {
                        // Double 类型不匹配解析失败，尝试使用 String 类型来解析
                        DebugPrint("Double 类型不匹配解析失败，尝试使用 String 类型来解析")
                        do {
                            let stringResult: String = try container.decode(String.self)
                            DebugPrint("使用 String 类型解析成功！\(stringResult)")
                            
                            // 匹配类型 —— Bool 只识别 "true"/"false"，其它字符串视为非法
                            if let tmpBool = Bool(stringValue: stringResult) as? T.Value {
                                DebugPrint("转换成 Bool：\(tmpBool)")
                                tmp = tmpBool
                            } else if let tmpInt = Int(stringResult) as? T.Value {
                                DebugPrint("转换成 Int：\(tmpInt)")
                                tmp = tmpInt
                            } else if let tmpDouble = Double(stringResult), let tmpDtoInt = Int(tmpDouble) as? T.Value {
                                DebugPrint("转换成 DoubleToInt：\(tmpDtoInt)")
                                tmp = tmpDtoInt
                            } else if let tmpDouble = Double(stringResult) as? T.Value {
                                DebugPrint("转换成 Double：\(tmpDouble)")
                                tmp = tmpDouble
                            } else {
                                DebugPrint("目标类型转换失败，使用默认值：\(T.defaultValue)")
                            }
                            
                        } catch {
                            DebugPrint("字段解析尝试失败，使用默认值：\(T.defaultValue)")
                        }
                    }
                }
            }
        }
        wrappedValue = tmp
        DebugPrint("默认值字段解析结束...]")
    }
}
