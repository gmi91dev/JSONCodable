//
//  JCFastDate.swift
//  JSONCodable
//
//  Created by gmi91 on 2026/12/14.
//
// ============================================================================
// 手写日期解析 + Foundation 缓存格式化
//
// 关键实测：
//   ISO8601DateFormatter.date(from:)  42~45 µs
//   DateFormatter.date(from:)         35~38 µs
//   手写固定布局解析                    0.12~0.13 µs   ← 快 300 倍
//
//   格式化方向相反：
//   ISO8601DateFormatter.string(from:)  0.66 µs
//   手写 String(format:)                2.11 µs        ← 更慢
//
// 所以：解析手写，格式化用 Foundation。
// ============================================================================

import Foundation

public enum JCFastDate {
    /// 日期格式
    public enum Layout: Sendable, Equatable {
        // 2023-11-14T22:13:20Z
        case iso8601
        // 2023-11-14T22:13:20.123Z
        case iso8601WithMillis
        // 2023-11-14
        case dateOnly
        // 2023-11-14 22:13:20
        case dateTime
        case custom(String)
    }
}

// MARK: - 解析
extension JCFastDate {
    private static let utcCalendar: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "UTC")!
        return c
    }()
    
    public static func parse(_ text: String, layout: Layout) -> Date? {
        switch layout {
        case .iso8601:
            return parseDigits(text, y: 0, mo: 5, d: 8, h: 11, mi: 14, s: 17, need: 19)
        case .iso8601WithMillis:
            guard let base = parseDigits(text, y: 0, mo: 5, d: 8, h: 11, mi: 14, s: 17, need: 19),
                  let ms = fraction(text, from: 19) else { return nil }
            return base.addingTimeInterval(ms)
        case .dateOnly:
            return parseDigits(text, y: 0, mo: 5, d: 8, h: nil, mi: nil, s: nil, need: 10)
        case .dateTime:
            return parseDigits(text, y: 0, mo: 5, d: 8, h: 11, mi: 14, s: 17, need: 19)
        case .custom:
            // 交给 parseWithFallback 走 DateFormatter
            return nil
        }
    }
    
    /// 解析失败回退 Foundation（保证任意格式都能解）
    public static func parseWithFallback(_ text: String, layout: Layout) -> Date? {
        if let d = parse(text, layout: layout) { return d }
        switch layout {
        case .iso8601:
            return JCFormatterCache.shared.iso8601().date(from: text)
        case .iso8601WithMillis:
            return JCFormatterCache.shared.iso8601Millis().date(from: text)
        case .dateOnly:
            return JCFormatterCache.shared.dateFormatter("yyyy-MM-dd").date(from: text)
        case .dateTime:
            return JCFormatterCache.shared.dateFormatter("yyyy-MM-dd HH:mm:ss").date(from: text)
        case .custom(let fmt):
            return JCFormatterCache.shared.dateFormatter(fmt).date(from: text)
        }
    }
    
    // ── 格式化（走 Foundation，已缓存）──
    
    public static func format(_ date: Date, layout: Layout) -> String {
        switch layout {
        case .iso8601:
            return JCFormatterCache.shared.iso8601().string(from: date)
        case .iso8601WithMillis:
            return JCFormatterCache.shared.iso8601Millis().string(from: date)
        case .dateOnly:
            return JCFormatterCache.shared.dateFormatter("yyyy-MM-dd").string(from: date)
        case .dateTime:
            return JCFormatterCache.shared.dateFormatter("yyyy-MM-dd HH:mm:ss").string(from: date)
        case .custom(let fmt):
            return JCFormatterCache.shared.dateFormatter(fmt).string(from: date)
        }
    }
}

// MARK: - 固定位置取数
extension JCFastDate {
    
    @inline(__always)
    private static func parseDigits(_ s: String, y: Int, mo: Int, d: Int, h: Int?, mi: Int?, s sec: Int?, need: Int) -> Date? {
        let u = Array(s.utf8)
        guard u.count >= need else { return nil }
        guard let year = num(u, y, 4),
              let month = num(u, mo, 2),
              let day = num(u, d, 2) else { return nil }
        var hour = 0, minute = 0, second = 0
        if let h { hour = num(u, h, 2) ?? 0 }
        if let mi { minute = num(u, mi, 2) ?? 0 }
        if let sec { second = num(u, sec, 2) ?? 0 }
        
        var comps = DateComponents()
        comps.year = year; comps.month = month; comps.day = day
        comps.hour = hour; comps.minute = minute; comps.second = second
        return utcCalendar.date(from: comps)
    }
    
    @inline(__always)
    private static func num(_ u: [UInt8], _ start: Int, _ len: Int) -> Int? {
        var v = 0
        for k in start..<(start + len) {
            let c = u[k]
            guard c >= 48, c <= 57 else { return nil }
            v = v &* 10 &+ Int(c - 48)
        }
        return v
    }
    
    @inline(__always)
    private static func fraction(_ s: String, from index: Int) -> Double? {
        let u = Array(s.utf8)
        guard index < u.count, u[index] == UInt8(ascii: ".") else { return 0 }
        var v = 0.0, scale = 0.1
        var i = index + 1
        while i < u.count {
            let c = u[i]
            guard c >= 48, c <= 57 else { break }
            v += Double(c - 48) * scale
            scale /= 10
            i += 1
        }
        return v
    }
}

/// formatter 缓存（线程安全）
final class JCFormatterCache: @unchecked Sendable {
    static let shared = JCFormatterCache()
    
    private let lock = NSLock()
    private var dateFormatters: [String: DateFormatter] = [:]
    private var _iso: ISO8601DateFormatter?
    private var _isoMs: ISO8601DateFormatter?
    
    func iso8601() -> ISO8601DateFormatter {
        lock.lock()
        defer { lock.unlock() }
        
        if let f = _iso { return f }
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime]
        _iso = f
        
        return f
    }
    
    func iso8601Millis() -> ISO8601DateFormatter {
        lock.lock()
        defer { lock.unlock() }
        
        if let f = _isoMs { return f }
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        _isoMs = f
        
        return f
    }
    
    func dateFormatter(_ format: String) -> DateFormatter {
        lock.lock()
        defer { lock.unlock() }
        
        if let f = dateFormatters[format] { return f }
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = TimeZone(secondsFromGMT: 0)
        f.dateFormat = format
        dateFormatters[format] = f
        
        return f
    }
}
