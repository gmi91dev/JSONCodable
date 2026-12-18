//
//  Models.swift
//  iOSSample
//
// ============================================================================
// 一个完整的购物业务模型：登录 → 浏览商品 → 加入购物车 → 结算 → 查看订单
//
// 模型用到的 JSONCodable 能力：
//   · @JCCodable / @JCDecodable / @JCEncodable 三个主宏 + 自动遵循协议
//   · @JCAlias：候选 key、嵌套路径
//   · @JCCoerce：.scalar / .stringifiedJSON / .scalarAndStringifiedJSON / .custom
//   · @JCFormat：日期格式、数值精度、base64、自定义转换器
//   · @JCIgnored / didFinishMapping()
//   · JCAny、[Int: Int]、[String: JCAny]、集合整体降级
// ============================================================================

import Foundation
import JSONCodable

// MARK: - 枚举

enum ProductCategory: String, JCCodable, Hashable, CaseIterable, Identifiable {
    case digital
    case home
    case clothing
    case food
    case other

    var id: String { rawValue }

    var title: String {
        switch self {
        case .digital: return "数码"
        case .home: return "家居"
        case .clothing: return "服饰"
        case .food: return "食品"
        case .other: return "其他"
        }
    }

    var symbolName: String {
        switch self {
        case .digital: return "headphones"
        case .home: return "house"
        case .clothing: return "tshirt"
        case .food: return "cup.and.saucer"
        case .other: return "shippingbox"
        }
    }
}

enum PaymentChannel: Int64, JCCodable, Hashable {
    case none = 0
    case alipay = 1
    case wechat = 2
    case bankCard = 3

    var title: String {
        switch self {
        case .none: return "未选择"
        case .alipay: return "支付宝"
        case .wechat: return "微信支付"
        case .bankCard: return "银行卡"
        }
    }
}

enum MemberLevel: String, JCCodable, Hashable {
    case normal
    case silver
    case gold

    var title: String {
        switch self {
        case .normal: return "普通"
        case .silver: return "白银"
        case .gold: return "黄金"
        }
    }
}

enum OrderStatus: String, JCCodable, Hashable {
    case pendingPayment = "pending_payment"
    case paid
    case shipped
    case delivered
    case cancelled
    case unknown

    var title: String {
        switch self {
        case .pendingPayment: return "待支付"
        case .paid: return "已支付"
        case .shipped: return "已发货"
        case .delivered: return "已送达"
        case .cancelled: return "已取消"
        case .unknown: return "未知状态"
        }
    }
}

/// 登录页的响应演练类型
enum LoginScenario: String, CaseIterable, Identifiable {
    case normal
    case dirty
    case missingToken

    var id: String { rawValue }

    var title: String {
        switch self {
        case .normal: return "标准响应"
        case .dirty: return "脏数据"
        case .missingToken: return "缺必填字段"
        }
    }
}

// MARK: - 强转规则 / 值转换器

/// @JCCoerce(.custom(...))：把 "3.2km" 这样的文本解析成 Double
struct DistanceRule: JCCoercionRule {
    func coerce(_ value: JCAny, to type: Any.Type) -> Any? {
        guard type == Double.self, let string = value.stringValue else { return nil }
        let cleaned = string.lowercased()
            .replacingOccurrences(of: "km", with: "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return Double(cleaned)
    }
}

/// @JCFormat(.custom(...))：JSON 用「分」，模型用「元」
struct FenToYuan: JCValueTransformer {
    func transformFromJSON(_ value: JCAny) -> Any? {
        guard let fen = value.intValue else { return nil }
        return Decimal(fen) / 100
    }

    func transformToJSON(_ value: Any) -> JCAny? {
        guard let yuan = value as? Decimal else { return nil }
        return JCAny(NSDecimalNumber(decimal: yuan * 100).intValue)
    }
}

// MARK: - 登录 / 用户

@JCCodable
struct UserProfile {
    @JCAlias("user_id", "uid")
    var id: String = ""

    var nickname: String = ""

    /// 手机号：JSON 里是数字，标了 @JCCoerce(.scalar) 才转成 String
    @JCCoerce(.scalar)
    var phone: String = ""

    /// 协议相对地址：JCURLTransformer 补上 https: 前缀
    @JCFormat(.custom(JCURLTransformer(prefix: "https:")))
    var avatar: URL = URL(string: "https://example.com/avatar.png")!

    var level: MemberLevel = .normal

    @JCFormat(.dateOnly)
    var registeredAt: Date = .init()

    /// 可选 + @JCFormat：nil 时编码也写 null
    @JCFormat(.iso8601)
    var vipExpireAt: Date? = nil

    /// 自定义日期格式
    @JCFormat(.date("yyyy/MM/dd"))
    var birthday: Date = .init()

    @JCCoerce(.scalar)
    var points: Int = 0

    /// 任意 JSON（后端附加字段）
    var extra: JCAny = .null

    @JCIgnored
    var displayName: String = ""

    mutating func didFinishMapping() {
        displayName = nickname.isEmpty ? "会员 \(id)" : nickname
    }
}

/// 只解码的响应：登录接口的 data 部分
@JCDecodable
struct LoginData {
    var token: String

    @JCFormat(.timestampSeconds)
    var expiresAt: Date = .init()

    var user: UserProfile = UserProfile()
}

/// 只编码的请求
@JCEncodable
struct LoginRequest {
    var phone: String
    var password: String
    var rememberMe: Bool = true
    /// 可选字段为 nil 时编码成 null（不是省略）
    var inviteCode: String? = nil
}

struct AuthSession {
    let token: String
    let user: UserProfile
    let expiresAt: Date
}

// MARK: - 商品

@JCCodable
struct Product {
    @JCAlias("product_id", "sku")
    var id: String = ""

    @JCAlias("title", "product_name")
    var name: String = ""

    var subtitle: String = ""

    var category: ProductCategory = .other

    /// JSON 是「分」，模型是「元」
    @JCFormat(.custom(FenToYuan()))
    var price: Decimal = 0

    /// 数字或数字字符串都可以，由 @JCFormat 处理
    @JCFormat(.number(digits: 2))
    var rating: Double = 0

    @JCCoerce(.scalar)
    var soldCount: Int = 0

    @JCFormat(.custom(JCURLTransformer(prefix: "https:")))
    var image: URL = URL(string: "https://example.com/product.png")!

    @JCFormat(.iso8601WithMillis)
    var releasedAt: Date = .init()

    /// Int key 字典（原生不支持这种 key 的合成解码）
    var warehouseStock: [Int: Int] = [:]

    var tags: [String] = []

    /// [String: JCAny]：任意 JSON 字典
    var specs: [String: JCAny] = [:]

    /// 闭包转换器：把角标文字转大写
    @JCFormat(.custom(JCClosureTransformer(fromJSON: { $0.stringValue?.uppercased() },
                                            toJSON: { (value: String) in JCAny(value) })))
    var badge: String = ""

    /// 本地 UI 状态：不参与编解码
    @JCIgnored
    var isFavorite: Bool = false

    @JCIgnored
    var summaryText: String = ""

    var totalStock: Int {
        warehouseStock.values.reduce(0, +)
    }

    var priceText: String { price.yuanText }
    var ratingText: String { String(format: "%.1f", rating) }

    mutating func didFinishMapping() {
        summaryText = "已售 \(soldCount) 件 · 库存 \(totalStock) 件"
    }
}

/// 只解码的商品列表 data
@JCDecodable
struct CatalogData {
    var products: [Product] = []
}

@JCEncodable
struct AddToCartRequest {
    var productID: String
    var quantity: Int
    var note: String? = nil
}

// MARK: - 购物车

@JCCodable
struct CartLine {
    var product: Product
    var quantity: Int = 1
    var selected: Bool = true

    @JCIgnored
    var note: String = ""

    var subtotal: Decimal {
        product.price * Decimal(quantity)
    }
}

// MARK: - 结算

@JCDecodable
struct Coupon {
    @JCAlias("coupon_code", "code")
    var code: String = ""

    var title: String = ""

    @JCFormat(.custom(FenToYuan()))
    var amount: Decimal = 0

    @JCFormat(.custom(FenToYuan()))
    var minSpend: Decimal = 0

    @JCFormat(.iso8601)
    var expiresAt: Date = .init()

    var isUsable: Bool = true

    var amountText: String { amount.yuanText }

    func isApplicable(to goodsTotal: Decimal) -> Bool {
        isUsable && goodsTotal >= minSpend
    }
}

@JCDecodable
struct CheckoutPreview {
    /// 嵌套别名：address_info.city
    @JCAlias("address_info.city")
    var city: String = ""

    var address: ShippingAddress = ShippingAddress()

    /// 字段值是「字符串化的 JSON」：二次解析成数组
    @JCCoerce(.stringifiedJSON)
    var coupons: [Coupon] = []

    /// 标量或字符串化 JSON 都行：服务器给的是 "320"
    @JCCoerce(.scalarAndStringifiedJSON)
    var availablePoints: Int = 0

    var deliveryNote: String = ""

    /// 自定义强转规则：把 "3.2km" 这样的文本解析成 Double
    @JCCoerce(.custom(DistanceRule()))
    var deliveryDistanceKm: Double = 0

    var paymentChannels: [PaymentChannel] = []

    @JCFormat(.custom(FenToYuan()))
    var shippingFee: Decimal = 0

    /// 数值精度
    @JCFormat(.number(digits: 2))
    var discountRate: Double = 1

    @JCFormat(.timestampSeconds)
    var expiresAt: Date = .init()

    @JCFormat(.dateTime)
    var deliverySlot: Date = .init()
}

// MARK: - 订单

@JCCodable
struct ShippingAddress {
    var receiver: String = ""

    @JCCoerce(.scalar)
    var phone: String = ""

    var province: String = ""
    var city: String = ""
    var detail: String = ""

    @JCAlias("is_default")
    var isDefault: Bool = false

    var fullText: String {
        "\(province)\(city)\(detail)"
    }
}

@JCCodable
struct OrderItem {
    @JCAlias("product_id", "sku")
    var productID: String = ""

    var name: String = ""

    @JCCoerce(.scalar)
    var quantity: Int = 1

    @JCFormat(.custom(FenToYuan()))
    var unitPrice: Decimal = 0

    var subtotal: Decimal {
        unitPrice * Decimal(quantity)
    }
}

@JCCodable
struct Order {
    var id: String

    var status: OrderStatus = .unknown

    /// 别名 + 强转：pay_type 是字符串 "1"，RawValue 是 Int64
    @JCAlias("pay_type")
    @JCCoerce(.scalar)
    var channel: PaymentChannel = .none

    var items: [OrderItem] = []

    @JCFormat(.custom(FenToYuan()))
    var total: Decimal = 0

    @JCFormat(.iso8601)
    var createdAt: Date = .init()

    /// 可选 + 格式：nil 写 null
    @JCFormat(.iso8601)
    var paidAt: Date? = nil

    @JCFormat(.dateTime)
    var deliveredAt: Date = .init()

    @JCFormat(.timestampMillis)
    var updatedAt: Date = .init()

    @JCFormat(.base64)
    var invoice: Data = .init()

    var address: ShippingAddress = ShippingAddress()

    @JCAlias("tracking_no")
    var trackingNo: String = ""

    var remark: String? = nil

    var extra: JCAny = .null

    @JCIgnored
    var summary: String = ""

    mutating func didFinishMapping() {
        summary = "\(items.count) 件商品 · \(status.title)"
    }
}

/// 只解码的订单列表 data
@JCDecodable
struct OrdersData {
    var orders: [Order] = []
}

@JCEncodable
struct CheckoutRequest {
    var address: ShippingAddress
    var items: [OrderItem]
    var couponCode: String? = nil
    var paymentChannel: PaymentChannel
    var points: Int = 0
    var remark: String? = nil
}

// MARK: - 展示辅助

extension Decimal {
    var yuanText: String {
        String(format: "¥%.2f", NSDecimalNumber(decimal: self).doubleValue)
    }
}

extension JCAny {
    /// 给 demo 展示用的简短文本
    var displayText: String {
        if isNull { return "null" }
        if let string = stringValue { return string }
        if let array = arrayValue { return "[\(array.count) 项]" }
        if let object = objectValue { return "{\(object.count) 个字段}" }
        return String(describing: rawValue)
    }
}
