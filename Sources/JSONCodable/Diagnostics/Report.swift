//
//  Report.swift
//  JSONCodable
//
//  Created by gmi91 on 2026/12/15.
//
// ============================================================================
// 解码报告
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
public struct FieldReport: CustomStringConvertible {

    /// 处理方式
    public enum HandlingType: Sendable, Equatable {
        /// 原样取到
        case origin
        /// 别名命中（标准 key 取不到，从 @JCAlias 的候选 key 取到）
        case alias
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
    public init(propertyName: String,
                value: Any?,
                type: HandlingType,
                modelName: String,
                codingPath: [String]) {
        self.propertyName = propertyName
        self.value = value
        self.type = type
        self.modelName = modelName
        self.codingPath = codingPath
    }

    /// 是否"没拿到原值"
    public var isProblem: Bool {
        switch type {
        case .origin, .alias:
            return false
        case .coerced, .fallback:
            return true
        }
    }

    /// 值的文本表示
    public var displayValue: String {
        value.map { String(describing: $0) } ?? "nil"
    }

    public var description: String {
        switch type {
        case .origin:
            return "\(propertyName) = \(displayValue) （原样取到）"
        case .alias:
            return "\(propertyName) = \(displayValue) （别名命中）"
        case .coerced(let from):
            return "\(propertyName) = \(displayValue) （从 \(from) 强转）"
        case .fallback(let reason):
            return "\(propertyName) = \(displayValue) （\(reason.rawValue)，用默认值兜底）"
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
    public internal(set) var modelName: String = ""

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
        let valueWidth = reports.map { min($0.displayValue.count, 40) }.max() ?? 0

        var lines: [String] = []
        let problems = reports.filter(\.isProblem).count
        lines.append("[JSONCodable] \(modelName) — \(reports.count) 个字段，\(problems) 处降级")

        for report in reports {
            // 嵌套字段显示完整路径（模型名 + 字段名）
            let display = report.codingPath.isEmpty
                ? report.propertyName
                : report.codingPath.joined(separator: ".")
            let name = display.padding(toLength: nameWidth, withPad: " ", startingAt: 0)
            let value = truncate(report.displayValue, limit: 40)
            let padded = value.padding(toLength: valueWidth, withPad: " ", startingAt: 0)
            lines.append("  \(marker(report)) \(name) = \(padded)  ← \(reason(report))")
        }
        return lines.joined(separator: "\n")
    }

    private func marker(_ report: FieldReport) -> String {
        switch report.type {
        case .origin: return "✅"
        case .alias: return "🔗"
        case .coerced: return "🔧"
        case .fallback(.typeMismatch): return "❌"
        case .fallback: return "⚠️"
        }
    }

    private func reason(_ report: FieldReport) -> String {
        switch report.type {
        case .origin:
            return "原样取到"
        case .alias:
            return "别名命中"
        case .coerced(let from):
            return "从 \(from) 强转"
        case .fallback(let r):
            switch r {
            case .missingKey:
                return "key 缺失，用默认值兜底"
            case .nullValue:
                return "值为 null，用默认值兜底"
            case .invalidEnum:
                return "枚举值非法，用默认值兜底"
            case .typeMismatch:
                return "类型不对，无法转换，用默认值兜底"
            }
        }
    }

    private func truncate(_ text: String, limit: Int) -> String {
        text.count > limit ? String(text.prefix(limit)) + "…" : text
    }
}
