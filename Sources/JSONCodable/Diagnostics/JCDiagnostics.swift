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
    
    /// 编码失败时的回调
    ///
    /// ⚠️ 编码不走模型栈（`Report` 是解码侧的概念），所以单独一个通道。
    ///   `toJSONString()` / `toJSONData()` 返回 nil 时，原因从这里拿。
    nonisolated(unsafe) public static var encodingFailureHandler: (@Sendable (Error) -> Void)?
    
}

extension JCDiagnostics {
    
    /// 诊断上下文的 key（存在 `Thread.current.threadDictionary` 里）
    private enum ContextKey {
        static let stack = "JSONCodable.modelStack"
        static let records = "JSONCodable.records"
    }
    
    /// 模型栈：**按线程隔离**
    ///
    /// ⚠️ 之前是进程级全局 —— 两个线程并发解码会互相串：
    ///    模型名张冠李戴、一方清空另一方的诊断。
    ///    解码是同步的，不会跨线程，所以按线程隔离就够了。
    private static var modelStack: [String] {
        get { Thread.current.threadDictionary[ContextKey.stack] as? [String] ?? [] }
        set { Thread.current.threadDictionary[ContextKey.stack] = newValue }
    }
    
    /// 累积的诊断：**按线程隔离**（理由同 `modelStack`）
    private static var records: [Diagnostic] {
        get { Thread.current.threadDictionary[ContextKey.records] as? [Diagnostic] ?? [] }
        set { Thread.current.threadDictionary[ContextKey.records] = newValue }
    }
    
    /// 进入一个模型的 `init(from:)`
    @inline(__always)
    public static func beginModel(_ name: String) {
        guard _enabled else { return }
        
        var stack = modelStack
        stack.append(name)
        if stack.count == 1 { records.removeAll(keepingCapacity: true) }
        modelStack = stack
    }
    
    /// 离开一个模型的 `init(from:)`；栈空时出报告
    public static func endModel() {
        guard _enabled else { return }
        
        var stack = modelStack
        let wasTop = stack.count == 1
        let name = stack.last ?? ""
        if !stack.isEmpty { stack.removeLast() }
        let snapshot = wasTop ? records : []
        if wasTop { records.removeAll(keepingCapacity: true) }
        modelStack = stack
        
        guard wasTop else { return }
        let report = Report(modelName: name, diagnostics: snapshot)
        reporter?(report)
    }
    
    @inline(__always)
    public static func record(_ kind: Diagnostic.Kind, model: String, property: String, expected: String, actual: String?, detail: String) {
        guard _enabled else { return }
        
        let d = Diagnostic(kind: kind, modelName: model, propertyName: property, expectedType: expected, actualType: actual, detail: detail)
        // 先入队再回调：`drain()` 在 handler 里能取到当前这条
        records.append(d)
        handler?(d)
    }
    
    /// 取走当前累积的诊断（不触发 reporter）
    public static func drain() -> [Diagnostic] {
        let out = records
        records.removeAll(keepingCapacity: true)
        return out
    }
    
    /// 当前栈顶的模型名（给 record 用）
    @inline(__always)
    public static func currentModel() -> String {
        guard _enabled else { return "" }
        
        return modelStack.last ?? ""
    }
}
