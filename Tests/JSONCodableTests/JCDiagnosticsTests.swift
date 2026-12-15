import Foundation
import Testing
@testable import JSONCodable

// ============================================================================
// 诊断系统
//
// ⚠️ `isEnabled` / `handler` / `reporter` 是**全局开关** —— 用 `.serialized`
//    让这个 suite 独占执行，否则并行测试会把开关翻掉、诊断互相串。
// ============================================================================

@JCCodable
struct DiagModel: Codable {
    var name: String = ""
    var age: Int = 0
    var gender: DiagGender = .unknown
}

enum DiagGender: String, Codable {
    case male, female, unknown
}

/// 收集诊断的盒子（`handler` 是 `@Sendable` 闭包，跨线程安全地收集）
private final class DiagnosticBox: @unchecked Sendable {
    private let lock = NSLock()
    private var items: [JCDiagnostics.Diagnostic] = []

    func append(_ d: JCDiagnostics.Diagnostic) {
        lock.lock()
        items.append(d)
        lock.unlock()
    }

    func append(contentsOf ds: [JCDiagnostics.Diagnostic]) {
        lock.lock()
        items.append(contentsOf: ds)
        lock.unlock()
    }

    var all: [JCDiagnostics.Diagnostic] {
        lock.lock()
        defer { lock.unlock() }
        return items
    }
}

/// 收集错误的盒子
private final class ErrorBox: @unchecked Sendable {
    private let lock = NSLock()
    private var items: [Error] = []

    func append(_ e: Error) {
        lock.lock()
        items.append(e)
        lock.unlock()
    }

    var all: [Error] {
        lock.lock()
        defer { lock.unlock() }
        return items
    }
}

@Suite(.serialized)
struct JCDiagnosticsTests {

    /// 打开诊断跑一段代码，返回收集到的诊断
    private func withDiagnostics(_ body: () -> Void) -> [JCDiagnostics.Diagnostic] {
        let box = DiagnosticBox()
        JCDiagnostics.isEnabled = true
        JCDiagnostics.handler = { d in box.append(d) }
        defer {
            JCDiagnostics.isEnabled = false
            JCDiagnostics.handler = nil
            _ = JCDiagnostics.drain()
        }
        body()
        return box.all.filter { $0.modelName == "DiagModel" }
    }

    @Test func 缺失字段记_missingKey() {
        let diagnostics = withDiagnostics {
            _ = try? JSONDecoder().decode(DiagModel.self, from: Data("{}".utf8))
        }
        #expect(diagnostics.contains { $0.kind == .missingKey })
    }

    @Test func null值记_nullValue() {
        let diagnostics = withDiagnostics {
            _ = try? JSONDecoder().decode(DiagModel.self, from: Data("{\"name\":null}".utf8))
        }
        #expect(diagnostics.contains { $0.kind == .nullValue })
    }

    @Test func 类型漂移强转成功记_coerced() {
        let diagnostics = withDiagnostics {
            _ = try? JSONDecoder().decode(DiagModel.self, from: Data("{\"age\":\"18\"}".utf8))
        }
        #expect(diagnostics.contains { $0.kind == .coerced })
    }

    @Test func 非法枚举记_invalidEnum() {
        let diagnostics = withDiagnostics {
            _ = try? JSONDecoder().decode(DiagModel.self, from: Data("{\"gender\":\"nope\"}".utf8))
        }
        #expect(diagnostics.contains { $0.kind == .invalidEnum })
    }

    @Test func 干净数据不产生诊断() {
        let diagnostics = withDiagnostics {
            _ = try? JSONDecoder().decode(DiagModel.self, from: Data("""
            {"name":"x","age":1,"gender":"male"}
            """.utf8))
        }
        #expect(diagnostics.isEmpty)
    }

    @Test func 诊断关闭时不记录任何东西() {
        JCDiagnostics.isEnabled = false
        let box = DiagnosticBox()
        JCDiagnostics.handler = { d in box.append(d) }
        defer {
            JCDiagnostics.handler = nil
            _ = JCDiagnostics.drain()
        }

        _ = try? JSONDecoder().decode(DiagModel.self, from: Data("{}".utf8))
        #expect(box.all.isEmpty)
    }

    @Test func 顶层模型结束后出报告() {
        let box = DiagnosticBox()
        JCDiagnostics.isEnabled = true
        JCDiagnostics.handler = { d in box.append(d) }
        JCDiagnostics.reporter = { report in
            if report.modelName == "DiagModel" {
                box.append(.init(kind: .fallback,
                                 modelName: report.modelName,
                                 propertyName: "",
                                 expectedType: "",
                                 actualType: nil,
                                 detail: report.summary))
            }
        }
        defer {
            JCDiagnostics.isEnabled = false
            JCDiagnostics.handler = nil
            JCDiagnostics.reporter = nil
            _ = JCDiagnostics.drain()
        }

        _ = try? JSONDecoder().decode(DiagModel.self, from: Data("{}".utf8))

        let reports = box.all.filter { $0.detail.contains("[JSONCodable] DiagModel") }
        #expect(!reports.isEmpty)
    }

    @Test func 编码失败能拿到原因() {
        // NaN 编不出来 -> toJSONString 返回 nil，原因走 encodingFailureHandler
        let box = ErrorBox()
        JCDiagnostics.encodingFailureHandler = { error in box.append(error) }
        defer { JCDiagnostics.encodingFailureHandler = nil }

        struct NaNModel: Codable { var value: Double = .nan }
        #expect(NaNModel().toJSONString() == nil)
        #expect(box.all.count == 1)
    }

    @Test func drain取走累积的诊断() {
        // 顶层模型结束时诊断会被清掉，所以 drain 要在解析过程中用
        JCDiagnostics.isEnabled = true
        let box = DiagnosticBox()
        JCDiagnostics.handler = { _ in box.append(contentsOf: JCDiagnostics.drain()) }
        defer {
            JCDiagnostics.isEnabled = false
            JCDiagnostics.handler = nil
            _ = JCDiagnostics.drain()
        }

        _ = try? JSONDecoder().decode(DiagModel.self, from: Data("{}".utf8))
        #expect(box.all.contains { $0.modelName == "DiagModel" })
    }
}
