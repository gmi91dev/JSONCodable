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

    /// 别名路径挂起来的错误明细
    ///
    /// 别名命中但内容有问题时，明细挂在这里 —— 属性级记录时取走。
    var pendingDetail: String?

    /// 别名命中的 key
    ///
    /// 报告的路径要显示**命中的那个 key**（`user_id`），不是标准 key（`id`）。
    /// 记下当时的模型栈深度 —— 只有同一层的记录才算数
    /// （别名命中的是嵌套模型时，它自己的字段记录不该用这个 key）。
    var pendingAlias: (key: String, depth: Int)?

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

    /// 当前已记录的字段数
    static var recordCount: Int {
        current?.collector?.fields.count ?? 0
    }

    /// 回滚记录 —— 某次解码尝试失败时，把它留下的记录丢掉
    static func rollbackRecords(to count: Int) {
        current?.collector?.rollback(to: count)
    }

    /// 挂起错误明细（别名路径用）
    static func setPendingDetail(_ detail: String?) {
        current?.pendingDetail = detail
    }

    /// 取走挂起的错误明细
    static func takePendingDetail() -> String? {
        guard let context = current else { return nil }
        defer { context.pendingDetail = nil }
        return context.pendingDetail
    }

    /// 挂起命中的别名 key（别名路径用）
    static func setPendingAliasKey(_ key: String?) {
        guard let context = current else { return }
        context.pendingAlias = key.map { (key: $0, depth: context.modelStack.count) }
    }

    /// 取走命中的别名 key
    ///
    /// 只有跟挂起时同一层（模型栈深度相同）的记录才拿得到 ——
    /// 别名命中嵌套模型时，那个模型自己的字段记录不该被这个 key 带走。
    static func takePendingAliasKey() -> String? {
        guard let context = current, let pending = context.pendingAlias else { return nil }
        guard pending.depth == context.modelStack.count else { return nil }
        context.pendingAlias = nil
        return pending.key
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
    ///
    /// - Parameter path: 字段所在容器的 codingPath（Foundation 维护的，自带数组下标）
    ///
    /// 路径用惰性求值 —— 没有收集器时根本不会去取 codingPath（那是热路径上的开销）。
    static func record(propertyName: String, value: Any?, type: FieldReport.HandlingType, detail: String? = nil, path: () -> [CodingKey] = { [] }) {
        guard let context = current, let collector = context.collector else { return }
        // 路径用 Foundation 自己的 codingPath —— 数组下标它已经替我们记着了
        var parts = JCReportPath.format(path())
        if let aliasKey = takePendingAliasKey() {
            // 别名命中 -> 路径显示命中的那个 key（`user_id`），不是标准 key（`id`）
            parts += aliasKey.split(separator: ".").map(String.init)
        } else {
            parts += [propertyName]
        }
        collector.record(FieldReport(propertyName: propertyName,
                                    value: value,
                                    type: type,
                                    detail: detail,
                                    modelName: context.modelStack.last ?? "",
                                    codingPath: parts))
    }
}
