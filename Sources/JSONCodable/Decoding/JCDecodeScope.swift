//
//  JCDecodeScope.swift
//  JSONCodable
//
//  Created by gmi91 on 2026/12/16.
//
// ============================================================================
// 解码作用域：一次解码的上下文（线程局部）
// ============================================================================

import Foundation

/// 一次解码的上下文（收集器 + 模型栈 + 二次解析用 decoder）
final class JCDecodeContext {

    /// 报告收集器（没有则不记录）
    let collector: ReportCollector?
    /// 嵌套模型名（栈）
    var modelStack: [String] = []

    /// 源 decoder —— 字符串化 JSON 二次解析时要沿用它的策略
    private let source: JSONDecoder
    /// 二次解析用的 decoder（用到时才建）
    private var cachedStringifiedDecoder: JSONDecoder?

    init(collector: ReportCollector?, source: JSONDecoder) {
        self.collector = collector
        self.source = source
    }

    /// 字符串化 JSON 二次解析用的 decoder（按源 decoder 的策略配出来）
    var stringifiedDecoder: JSONDecoder {
        if let cachedStringifiedDecoder { return cachedStringifiedDecoder }
        let d = JSONDecoder()
        d.dateDecodingStrategy = source.dateDecodingStrategy
        d.keyDecodingStrategy = source.keyDecodingStrategy
        d.dataDecodingStrategy = source.dataDecodingStrategy
        d.nonConformingFloatDecodingStrategy = source.nonConformingFloatDecodingStrategy
        d.userInfo = source.userInfo
        if #available(macOS 12.0, iOS 15.0, tvOS 15.0, watchOS 8.0, *) {
            d.allowsJSON5 = source.allowsJSON5
        }
        cachedStringifiedDecoder = d
        return d
    }
}

/// 解码作用域（线程局部，内部使用）
public enum JCDecodeScope {

    private static let key = "JSONCodable.decodeContext"

    /// 在指定 decoder / 收集器的作用域里执行一次解码
    ///
    /// 字符串化 JSON 的二次解析会沿用这个 decoder 的策略。
    static func with<T>(_ decoder: JSONDecoder, collector: ReportCollector?, _ body: () throws -> T) rethrows -> T {
        let previous = current
        let context = JCDecodeContext(collector: collector, source: decoder)
        Thread.current.threadDictionary[key] = context
        defer {
            if let previous {
                Thread.current.threadDictionary[key] = previous
            } else {
                Thread.current.threadDictionary.removeObject(forKey: key)
            }
        }
        return try body()
    }

    /// 当前这次解码二次解析用的 decoder（没有则 nil）
    static var currentStringifiedDecoder: JSONDecoder? {
        current?.stringifiedDecoder
    }

    /// 当前上下文（没有则 nil）
    static var current: JCDecodeContext? {
        Thread.current.threadDictionary[key] as? JCDecodeContext
    }

    /// 进入一个模型的解码
    public static func pushModel(_ name: String) {
        guard let context = current, let collector = context.collector else { return }
        if context.modelStack.isEmpty {
            collector.modelName = name
        }
        context.modelStack.append(name)
    }

    /// 离开一个模型的解码
    public static func popModel() {
        guard let context = current, !context.modelStack.isEmpty else { return }
        context.modelStack.removeLast()
    }

    /// 记录一个字段的结果
    static func record(propertyName: String, value: Any?, type: FieldReport.HandlingType) {
        guard let context = current, let collector = context.collector else { return }
        // 顶层模型不进路径，路径只表达"哪个模型的哪个字段"
        let path = context.modelStack.dropFirst() + [propertyName]
        collector.record(FieldReport(propertyName: propertyName, value: value, type: type, modelName: context.modelStack.last ?? "", codingPath: Array(path)))
    }
}
