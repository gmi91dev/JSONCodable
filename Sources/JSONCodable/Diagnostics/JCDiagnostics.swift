//
//  JCDiagnostics.swift
//  JSONCodable
//
//  Created by gmi91 on 2026/12/14.
//
// ============================================================================
// 逐字段解析诊断，查看解析出的模型「哪里不对、怎么兜底的」
//
// 开销：
//   · 关闭时热路径只有一次普通 Bool 读（不加锁、不分配）
//   · 打开时才构造 detail 字符串
//
// 用法：
//     JCDiagnostics.isEnabled = true
//     JCDiagnostics.reporter = { report in print(report.summary) }
//     let p = try JSONDecoder().decode(Person.self, from: data)
// ============================================================================

import Foundation

public enum JCDiagnostics {
    
    public struct Diagnostic: Sendable, CustomStringConvertible {
        
        public enum Kind: String, Sendable {
            case missingKey      // key 不存在
            case nullValue       // 值是 null
            case typeMismatch    // 类型不符且转不了
            case coerced         // 类型不符但强转成功
            case fallback        // 用了默认值兜底
            case invalidEnum     // 枚举原始值非法
        }
        
        public let kind: Kind
        /// 出问题的模型名（嵌套时是最内层那个）
        public let modelName: String
        /// 属性名
        public let propertyName: String
        /// 期望的类型
        public let expectedType: String
        /// 实际拿到的 JSON 类型（拿不到时为 nil）
        public let actualType: String?
        /// 人话描述
        public let detail: String
        
        public var description: String {
            "[\(kind.rawValue)] \(modelName).\(propertyName): \(detail)"
        }
    }
    
    public struct Report: Sendable {
        public let modelName: String
        public let diagnostics: [Diagnostic]
        
        public var summary: String {
            guard !diagnostics.isEmpty else { return "" }
            var lines = ["────── [JSONCodable] \(modelName) ──────"]
            for d in diagnostics {
                let name = d.propertyName.padding(toLength: 20, withPad: " ", startingAt: 0)
                lines.append("  \(name) \(d.detail)")
            }
            lines.append("──────────────────────────────────")
            lines.append("\(diagnostics.count) issue(s)")
            return lines.joined(separator: "\n")
        }
    }
    
    /// 调试开关
    /// 热路径读的就是这个 Bool —— 普通读，不加锁、不分配。
    /// - 约定：**只在启动时设置**（如 App 启动 / 调试开关）。
    ///   运行中切换对已在进行中的解析不保证可见。
    nonisolated(unsafe) private static var _enabled = false
    
    @inline(__always)
    public static var isEnabled: Bool {
        get { _enabled }
        set { _enabled = newValue }
    }
    
    /// 逐条回调函数
    nonisolated(unsafe) public static var handler: (@Sendable (Diagnostic) -> Void)?
    
    /// 每次顶层模型解析完成后回调一次
    nonisolated(unsafe) public static var reporter: (@Sendable (Report) -> Void)?
    
}

extension JCDiagnostics {
    
    private static let lock = NSLock()
    nonisolated(unsafe) private static var modelStack: [String] = []
    nonisolated(unsafe) private static var records: [Diagnostic] = []
    
    /// 进入一个模型的 `init(from:)`
    @inline(__always)
    public static func beginModel(_ name: String) {
        guard _enabled else { return }
        
        lock.lock()
        modelStack.append(name)
        if modelStack.count == 1 { records.removeAll(keepingCapacity: true) }
        lock.unlock()
    }
    
    /// 离开一个模型的 `init(from:)`；栈空时出报告
    public static func endModel() {
        guard _enabled else { return }
        
        lock.lock()
        let wasTop = modelStack.count == 1
        let name = modelStack.last ?? ""
        if !modelStack.isEmpty { modelStack.removeLast() }
        let snapshot = wasTop ? records : []
        if wasTop { records.removeAll(keepingCapacity: true) }
        lock.unlock()
        
        guard wasTop else { return }
        let report = Report(modelName: name, diagnostics: snapshot)
        reporter?(report)
    }
    
    @inline(__always)
    public static func record(_ kind: Diagnostic.Kind, model: String, property: String, expected: String, actual: String?, detail: String) {
        guard _enabled else { return }
        
        let d = Diagnostic(kind: kind, modelName: model, propertyName: property, expectedType: expected, actualType: actual, detail: detail)
        handler?(d)
        lock.lock(); records.append(d); lock.unlock()
    }
    
    /// 取走当前累积的诊断（不触发 reporter）
    public static func drain() -> [Diagnostic] {
        lock.lock()
        defer { lock.unlock() }
        
        let out = records
        records.removeAll(keepingCapacity: true)
        return out
    }
    
    /// 当前栈顶的模型名（给 record 用）
    @inline(__always)
    public static func currentModel() -> String {
        guard _enabled else { return "" }
        
        lock.lock()
        defer { lock.unlock() }
        
        return modelStack.last ?? ""
    }
}
