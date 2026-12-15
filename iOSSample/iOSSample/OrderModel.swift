//
//  OrderModel.swift
//  iOSSample
//
//  Created by gmi91 on 2026/12/15.
//
// ============================================================================
// 订单详情 —— 演示 JSONCodable 的全部用法
//
// 这个 demo 用一个「电商订单详情」的真实场景，覆盖：
//   · 容错解码：缺字段 / null / 类型漂移 / 非法枚举 -> 用初始值兜底
//   · 必填字段：没有初始值 = 必填，缺失 / 为 null / 类型转不了 -> 抛 DecodingError
//   · @JCFormat：日期、时间戳、base64、数值精度、自定义转换器
//   · @JCAlias：多候选 key + 嵌套路径
//   · @JCIgnored：不参与编解码（属性可以是任意类型）
//   · didFinishMapping：解码后回调（派生字段）
//   · JCAny：任意 JSON（类型不确定的字段）
//   · ReportCollector：一次解码的字段级报告
//   · designatedPath：从包装层里直接取子树
//   · 编码：toJSONString / toJSONData / toDictionary（失败抛错）
// ============================================================================

import Foundation
import JSONCodable

// MARK: - 枚举与结构体

/// 订单状态（String 枚举，带兜底 case）
enum OrderStatus: String, Codable {
    case pending, paid, shipped, delivered, cancelled, unknown
}

/// 支付渠道（Int 枚举）
enum PayChannel: Int, Codable {
    case none = 0
    case alipay = 1
    case wechat = 2
    case bankCard = 3
}

/// 配送方式（`RawRepresentable` 结构体 —— 不是枚举也能零配置转换原始值）
struct DeliveryType: RawRepresentable, Codable {
    var rawValue: String
    static let express = DeliveryType(rawValue: "express")
    static let pickup = DeliveryType(rawValue: "pickup")
    static let unknown = DeliveryType(rawValue: "")
}

// MARK: - 自定义转换器

/// 金额转换：JSON 里是「分」（整数），模型里是「元」（Decimal）
struct FenToYuan: JCValueTransformer {
    func transformFromJSON(_ value: JCAny) -> Any? {
        value.intValue.map { Decimal($0) / 100 }
    }

    func transformToJSON(_ value: Any) -> JCAny? {
        (value as? Decimal).map { JCAny(NSDecimalNumber(decimal: $0 * 100).intValue) }
    }
}

// MARK: - 模型

/// 收货地址（嵌套模型）
@JCCodable
struct Address: Codable {
    var province: String = ""
    var city: String = ""
    var detail: String = ""
}

/// 订单项
@JCCodable
struct OrderItem: Codable {
    var sku: String = ""
    var title: String = ""
    var count: Int = 0

    /// 单价：JSON 是「分」，模型是「元」
    @JCFormat(.custom(FenToYuan()))
    var price: Decimal = 0
}

/// 买家
@JCCodable
struct Customer: Codable {
    /// 别名：后端有三套历史拼法
    @JCAlias("user_id", "userId")
    var id: String = ""

    var name: String = ""

    /// 手机号：JSON 里是数字，类型漂移自动强转成字符串
    var phone: String = ""

    /// 头像：JSON 里可能不带协议头，转换器负责补前缀
    @JCFormat(.custom(JCURLTransformer(prefix: "https://")))
    var avatar: URL = URL(string: "https://example.com/avatar.png")!

    /// 别名 + 嵌套路径：address_info.city
    @JCAlias("address_info.city")
    var city: String = ""

    var address: Address = Address()
}

/// 订单
@JCCodable
struct Order: Codable {

    /// 必填：没有初始值 —— 缺失 / null / 类型转不了都会抛 DecodingError
    var id: String

    var status: OrderStatus = .unknown

    /// 别名：pay_type
    @JCAlias("pay_type")
    var payChannel: PayChannel = .none

    /// 配送方式：RawRepresentable 结构体，零配置
    var delivery: DeliveryType = .unknown

    var items: [OrderItem] = []
    var customer: Customer = Customer()

    // ── 格式化 ──

    @JCFormat(.iso8601)
    var createdAt: Date = .init()

    @JCFormat(.dateOnly)
    var shippedDate: Date = .init()

    @JCFormat(.timestampMillis)
    var updatedAt: Date = .init()

    @JCFormat(.number(digits: 2))
    var discountRate: Double = 0

    @JCFormat(.base64)
    var invoice: Data = .init()

    // ── 任意 JSON ──

    /// 后端附加的未知结构（类型不确定）—— 用 JCAny
    var extra: JCAny = .null

    var tags: [JCAny] = []

    var headers: [String: JCAny] = [:]

    // ── 不参与编解码 ──

    /// 本地 UI 缓存（不需要 Codable）—— 被 @JCIgnored 排除
    @JCIgnored
    var uiCache: [String: Any] = [:]

    /// 解码后回调：所有字段兜底完成后调用
    /// - 派生字段用 `@JCIgnored`：它不在 JSON 里，也不该被编码出去
    @JCIgnored
    var summary: String = ""

    mutating func didFinishMapping() {
        summary = "\(items.count) 件商品 · \(status.rawValue)"
    }

    /// 计算属性：不参与编解码
    var isPaid: Bool {
        status == .paid || status == .shipped || status == .delivered
    }
}
