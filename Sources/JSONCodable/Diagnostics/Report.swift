//
//  Report.swift
//  JSONCodable
//
//  Created by gmi91 on 2026/12/15.
//
// ============================================================================
// 解码报告
//
// 用途：一次解码结束后，告诉调用方"每个字段拿到了什么值、是怎么拿到的"。
//
// 定位：
//   · 库只提供**事实**，不做处置 —— 打印 / 断言 / 抛错 / 上报都由调用方决定。
//   · 收集器是**单次解码**的产物（per-call），没有全局开关、没有全局回调。
//   · 不传收集器时，行为与没有诊断功能时完全一致（热路径只多一次 nil 判断）。
//
// 三个概念：
//   ReportLevel  —— 记录门槛：决定记录哪些字段
//   FieldReport  —— 一个字段的报告：字段名 / 实际取值 / 处理方式 / 位置
//   ReportCollector —— 一次解码的报告收集器
// ============================================================================

import Foundation

// MARK: - 报告级别
/// 报告级别：决定记录哪些字段
///
/// - `info`：记录全部字段（原样取到的 + 各种降级的）—— 用来"看完整的解析结果"
/// - `debug`：只记录有问题的字段（没拿到原值的）—— 用来"只看异常"
public enum ReportLevel: Int, Sendable {
    case info = 1
    case debug = 2
}

// MARK: - 字段报告
/// 一个字段的解析报告
///
/// ⚠️ 不是 `Sendable`：`value` 是 `Any?`（模型里的值可能是任意类型）。
///    它是**给人看**的调试期类型，不跨并发域传递。
public struct FieldReport: CustomStringConvertible {

    /// 处理方式
    public enum HandlingType: Sendable, Equatable {
        /// 原样取到
        case origin
        /// 强转来的（服务器给的是别的类型）
        case coerced(from: String)
        /// 用默认值兜底
        case fallback(FallbackType)

        /// 兜底的原因
        public enum FallbackType: String, Sendable, Equatable {
            case missingKey       // 服务器没给这个 key
            case nullValue        // 值为 null
            case invalidEnum      // 枚举值不在预期域内
            case typeMismatch     // 类型不对且转不了
        }
    }

    /// 字段名
    public let propertyName: String
    /// 解码后的实际取值（兜底后的最终值）
    public let value: Any?
    /// 处理方式
    public let type: HandlingType
    /// 归属模型
    public let modelName: String
    /// 嵌套路径（顶层模型是 ["age"]，嵌套是 ["address", "zip"]）
    public let codingPath: [String]
    /// 字段声明处（宏在展开时能拿到真实路径与行号）
    public let file: String?
    /// 字段声明处的行号
    public let line: Int?

    public init(propertyName: String,
                value: Any?,
                type: HandlingType,
                modelName: String,
                codingPath: [String],
                file: String?,
                line: Int?) {
        self.propertyName = propertyName
        self.value = value
        self.type = type
        self.modelName = modelName
        self.codingPath = codingPath
        self.file = file
        self.line = line
    }

    /// 是否"没拿到原值"
    public var isProblem: Bool { type != .origin }

    public var description: String {
        switch type {
        case .origin:
            return "\(propertyName) = \(value) （原样取到）"
        case .coerced(let from):
            return "\(propertyName) = \(value) （从 \(from) 强转）"
        case .fallback(let reason):
            return "\(propertyName) = \(value) （\(reason.rawValue)，用默认值兜底）"
        }
    }
}

// MARK: - 收集器
/// 一次解码的报告收集器
///
/// 用法：
/// ```swift
/// let c = ReportCollector(level: .info)
/// let p = try JSONDecoder().decode(Person.self, from: data, collector: c)
/// print(c.summary)
/// ```
public final class ReportCollector {

    /// 报告级别：决定记录哪些字段
    public let level: ReportLevel
    /// 收集到的字段报告
    public private(set) var fields: [FieldReport] = []
    /// 顶层模型名（报告抬头用）
    public fileprivate(set) var modelName: String = ""

    public init(level: ReportLevel = .info) {
        self.level = level
    }

    /// 其中"没拿到原值"的那些
    public var issues: [FieldReport] {
        fields.filter(\.isProblem)
    }

    /// 排版好的文本（全量）
    public var summary: String {
        format(fields)
    }

    /// 排版好的文本（只列有问题的）
    public var issuesSummary: String {
        format(issues)
    }

    // MARK: 记录

    /// 记录一个字段的结果
    ///
    /// - 按 `level` 过滤：`debug` 级别不记录原样取到的字段
    func record(_ report: FieldReport) {
        guard level == .info || report.isProblem else { return }
        fields.append(report)
    }

    // MARK: 排版

    private func format(_ reports: [FieldReport]) -> String {
        guard !reports.isEmpty else { return "" }

        // 列宽按内容算，超长的值截断，避免一条长字符串把整张表撑歪
        let nameWidth = reports.map { report in
            let display = report.codingPath.isEmpty
                ? report.propertyName
                : report.codingPath.joined(separator: ".")
            return display.count
        }.max() ?? 0
        let valueWidth = reports.map { min(String(describing: $0.value ?? "nil").count, 40) }.max() ?? 0

        var lines: [String] = []
        let problems = reports.filter(\.isProblem).count
        lines.append("[JSONCodable] \(modelName) — \(reports.count) 个字段，\(problems) 处降级")

        for report in reports {
            // 嵌套字段显示完整路径（模型名 + 字段名）
            let display = report.codingPath.isEmpty
                ? report.propertyName
                : report.codingPath.joined(separator: ".")
            let name = display.padding(toLength: nameWidth, withPad: " ", startingAt: 0)
            let value = truncate(String(describing: report.value ?? "nil"), limit: 40)
            let padded = value.padding(toLength: valueWidth, withPad: " ", startingAt: 0)
            lines.append("  \(marker(report)) \(name) = \(padded)  ← \(reason(report))")
        }
        return lines.joined(separator: "\n")
    }

    private func marker(_ report: FieldReport) -> String {
        switch report.type {
        case .origin: return "✅"
        case .coerced: return "🔧"
        case .fallback(.typeMismatch): return "❌"
        case .fallback: return "⚠️"
        }
    }

    private func reason(_ report: FieldReport) -> String {
        switch report.type {
        case .origin:
            return "原样取到"
        case .coerced(let from):
            return "从 \(from) 强转"
        case .fallback(let r):
            switch r {
            case .missingKey: return "key 缺失，用默认值兜底"
            case .nullValue: return "值为 null，用默认值兜底"
            case .invalidEnum: return "枚举值非法，用默认值兜底"
            case .typeMismatch: return "类型不对，无法转换，用默认值兜底"
            }
        }
    }

    private func truncate(_ text: String, limit: Int) -> String {
        text.count > limit ? String(text.prefix(limit)) + "…" : text
    }
}

// MARK: - 作用域上下文
/// 一次解码的上下文
///
/// 收集器可能是长驻的（被多次解码共用），但**模型栈**必须按解码隔离 ——
/// 所以栈放在这里，而不是放在收集器里。
final class ReportContext {
    let collector: ReportCollector?
    /// 嵌套模型名（栈）
    var modelStack: [String] = []

    init(collector: ReportCollector?) {
        self.collector = collector
    }
}

/// 作用域化上下文（线程局部）
///
/// - 同步解码全程在同一线程 -> 线程局部足够
/// - 进入时 push、退出时 pop -> 不会泄漏到下一次解码
///
/// ⚠️ 这里的三个成员是**宏生成的代码**调用的，用户不需要直接用。
public enum ReportScope {

    private static let key = "JSONCodable.reportContext"

    /// 进入一个模型的解码
    public static func pushModel(_ name: String) {
        guard let context = current else { return }
        if context.modelStack.isEmpty {
            context.collector?.modelName = name
        }
        context.modelStack.append(name)
    }

    /// 离开一个模型的解码
    public static func popModel() {
        guard let context = current, !context.modelStack.isEmpty else { return }
        context.modelStack.removeLast()
    }

    /// 当前这次解码的收集器（没有则 nil）
    public static var currentCollector: ReportCollector? {
        current?.collector
    }

    /// 在指定收集器的作用域内执行一段解码
    static func with<T>(_ collector: ReportCollector?, _ body: () throws -> T) rethrows -> T {
        guard collector != nil else { return try body() }

        let previous = current
        let context = ReportContext(collector: collector)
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

    /// 当前上下文（没有则 nil）
    static var current: ReportContext? {
        Thread.current.threadDictionary[key] as? ReportContext
    }

    /// 记录一个字段的结果
    static func record(propertyName: String, value: Any?, type: FieldReport.HandlingType) {
        guard let context = current, let collector = context.collector else { return }
        // 顶层模型不进路径，路径只表达"哪个模型的哪个字段"
        let path = context.modelStack.dropFirst() + [propertyName]
        collector.record(FieldReport(propertyName: propertyName,
                                    value: value,
                                    type: type,
                                    modelName: context.modelStack.last ?? "",
                                    codingPath: Array(path),
                                    file: nil,
                                    line: nil))
    }
}
