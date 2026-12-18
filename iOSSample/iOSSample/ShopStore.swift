//
//  ShopStore.swift
//  iOSSample
//
//  @Observable 的单一状态源：登录会话、商品、购物车、结算预览、订单、解析日志。
//

import Foundation
import Observation
import JSONCodable

enum ShopTab: Hashable {
    case catalog
    case cart
    case orders
    case profile
}

struct LogEntry: Identifiable {
    let id = UUID()
    let title: String
    let body: String
}

@Observable
@MainActor
final class ShopStore {

    // MARK: - 状态

    var session: AuthSession?
    var products: [Product] = []
    var cart: [String: CartLine] = [:]
    var orders: [Order] = []
    var checkoutPreview: CheckoutPreview?
    var logs: [LogEntry] = []
    var selectedTab: ShopTab = .catalog
    var loginError: String = ""
    var catalogDirty: Bool = false

    @ObservationIgnored
    private var ordersLoaded = false

    // MARK: - 登录

    func login(phone: String, password: String, scenario: LoginScenario) {
        loginError = ""

        let trimmedPhone = phone.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedPhone.isEmpty, !password.isEmpty else {
            loginError = "请输入手机号和密码"
            return
        }

        let request = LoginRequest(phone: trimmedPhone, password: password)
        logJCEncoderRequest(request, title: "编码请求 · 登录（JCEncoder）")

        do {
            let data = try decodeLogged(LoginData.self,
                                        from: MockServer.login(scenario: scenario),
                                        atPath: "data",
                                        title: "解码响应 · 登录（含 \(scenario.title)）")
            session = AuthSession(token: data.token, user: data.user, expiresAt: data.expiresAt)
            selectedTab = .catalog
            loadProducts(dirty: false)
            loadOrdersIfNeeded()
        } catch {
            loginError = ErrorText.describe(error)
        }
    }

    func logout() {
        session = nil
        products = []
        cart = [:]
        orders = []
        checkoutPreview = nil
        logs = []
        selectedTab = .catalog
        loginError = ""
        catalogDirty = false
        ordersLoaded = false
    }

    // MARK: - 商品

    func loadProducts(dirty: Bool) {
        catalogDirty = dirty
        do {
            let data = try decodeLogged(CatalogData.self,
                                        from: MockServer.catalog(dirty: dirty),
                                        atPath: "data",
                                        title: dirty ? "解码响应 · 商品列表（脏数据）" : "解码响应 · 商品列表")
            products = data.products
        } catch {
            products = []
        }
    }

    func toggleFavorite(productID: String) {
        guard let index = products.firstIndex(where: { $0.id == productID }) else { return }
        products[index].isFavorite.toggle()
    }

    // MARK: - 购物车

    var cartLines: [CartLine] {
        cart.values.sorted { $0.product.id < $1.product.id }
    }

    var selectedCartLines: [CartLine] {
        cartLines.filter(\.selected)
    }

    var cartItemCount: Int {
        cart.values.reduce(0) { $0 + $1.quantity }
    }

    var selectedCartCount: Int {
        selectedCartLines.reduce(0) { $0 + $1.quantity }
    }

    var selectedCartTotal: Decimal {
        selectedCartLines.reduce(Decimal(0)) { $0 + $1.product.price * Decimal($1.quantity) }
    }

    @discardableResult
    func addToCart(productID: String, quantity: Int) -> Bool {
        guard quantity > 0,
              let product = products.first(where: { $0.id == productID }) else { return false }

        let existingQuantity = cart[productID]?.quantity ?? 0
        guard existingQuantity + quantity <= product.totalStock else { return false }

        let request = AddToCartRequest(productID: productID, quantity: quantity)
        logConvenienceRequest(request, title: "编码请求 · 加入购物车（toJSONString）")

        if var line = cart[productID] {
            line.quantity += quantity
            cart[productID] = line
        } else {
            cart[productID] = CartLine(product: product, quantity: quantity)
        }
        return true
    }

    func changeQuantity(productID: String, delta: Int) {
        guard let line = cart[productID],
              let product = products.first(where: { $0.id == productID }) else { return }
        let newQuantity = line.quantity + delta
        guard newQuantity >= 1, newQuantity <= product.totalStock else { return }
        var updated = line
        updated.quantity = newQuantity
        cart[productID] = updated
    }

    func toggleSelection(productID: String) {
        guard var line = cart[productID] else { return }
        line.selected.toggle()
        cart[productID] = line
    }

    func removeFromCart(productID: String) {
        cart.removeValue(forKey: productID)
    }

    /// 演示 Encodable 便捷方法 toArray()
    func logSelectedCartArray() {
        guard !selectedCartLines.isEmpty else { return }
        do {
            let array = try selectedCartLines.toArray()
            logs.append(LogEntry(title: "编码 · 已选购物车（toArray）",
                                 body: prettyJSON(array)))
        } catch {
            logs.append(LogEntry(title: "编码 · 已选购物车（toArray）",
                                 body: "编码失败：\(ErrorText.describe(error))"))
        }
    }

    // MARK: - 结算

    func prepareCheckout() {
        guard checkoutPreview == nil else { return }
        do {
            checkoutPreview = try decodeLogged(CheckoutPreview.self,
                                               from: MockServer.checkoutPreview,
                                               atPath: "data",
                                               title: "解码响应 · 结算预览")
        } catch {
            checkoutPreview = nil
        }
    }

    /// 返回新订单；失败（比如没有已选商品）返回 nil
    func placeOrder(coupon: Coupon?, channel: PaymentChannel, points: Int) -> Order? {
        guard let preview = checkoutPreview else { return nil }
        let lines = selectedCartLines
        guard !lines.isEmpty else { return nil }

        let goodsTotal = selectedCartTotal
        var address = preview.address
        address.city = preview.city
        if address.receiver.isEmpty {
            address.receiver = session?.user.displayName ?? "会员"
        }
        if address.phone.isEmpty {
            address.phone = session?.user.phone ?? ""
        }

        let usableCoupon = coupon.flatMap { $0.isApplicable(to: goodsTotal) ? $0 : nil }
        let couponDiscount = usableCoupon.map { min($0.amount, goodsTotal) } ?? 0
        let availablePoints = min(max(points, 0), preview.availablePoints)
        let pointsDiscount = min(Decimal(availablePoints) / 100, goodsTotal / 2)
        let shippingFee = preview.shippingFee
        let total = max(Decimal(0), goodsTotal + shippingFee - couponDiscount - pointsDiscount)

        let items = lines.map {
            OrderItem(productID: $0.product.id,
                      name: $0.product.name,
                      quantity: $0.quantity,
                      unitPrice: $0.product.price)
        }

        let request = CheckoutRequest(address: address,
                                      items: items,
                                      couponCode: usableCoupon?.code,
                                      paymentChannel: channel,
                                      points: availablePoints,
                                      remark: preview.deliveryNote.isEmpty ? nil : preview.deliveryNote)
        logConvenienceDataRequest(request, title: "编码请求 · 提交订单（toJSONData）")

        let now = Date()
        let orderID = "A" + String(Int(now.timeIntervalSince1970))
        var order = Order(id: orderID,
                          status: .paid,
                          channel: channel,
                          items: items,
                          total: total,
                          createdAt: now,
                          paidAt: now,
                          deliveredAt: now,
                          updatedAt: now,
                          invoice: Data("JSONCodable 电子发票".utf8),
                          address: address,
                          trackingNo: "",
                          remark: request.remark,
                          extra: .null)
        order.didFinishMapping()

        orders.insert(order, at: 0)
        for line in lines {
            cart.removeValue(forKey: line.product.id)
        }
        checkoutPreview = nil
        return order
    }

    // MARK: - 订单

    func loadOrdersIfNeeded() {
        guard !ordersLoaded else { return }
        ordersLoaded = true
        do {
            let data = try decodeLogged(OrdersData.self,
                                        from: MockServer.ordersResponse(),
                                        atPath: "data",
                                        title: "解码响应 · 订单列表（顶层是字符串化 JSON）")
            orders = data.orders
        } catch {
            orders = []
        }
    }

    // MARK: - 日志：编码便捷方法

    /// toDictionary()
    func logProfileDictionary() {
        guard let user = session?.user else { return }
        do {
            let dictionary = try user.toDictionary()
            logs.append(LogEntry(title: "编码 · 个人资料（toDictionary）",
                                 body: prettyJSON(dictionary)))
        } catch {
            logs.append(LogEntry(title: "编码 · 个人资料（toDictionary）",
                                 body: "编码失败：\(ErrorText.describe(error))"))
        }
    }

    // MARK: - 私有：日志 + 解码

    private func logJCEncoderRequest<T: Encodable>(_ value: T, title: String) {
        do {
            let text = try JCEncoder(outputFormatting: [.prettyPrinted, .sortedKeys]).encodeToString(value)
            logs.append(LogEntry(title: title, body: text))
        } catch {
            logs.append(LogEntry(title: title, body: "编码失败：\(ErrorText.describe(error))"))
        }
    }

    private func logConvenienceRequest<T: Encodable>(_ value: T, title: String) {
        do {
            let text = try value.toJSONString(options: [.prettyPrinted, .sortedKeys])
            logs.append(LogEntry(title: title, body: text))
        } catch {
            logs.append(LogEntry(title: title, body: "编码失败：\(ErrorText.describe(error))"))
        }
    }

    private func logConvenienceDataRequest<T: Encodable>(_ value: T, title: String) {
        do {
            let data = try value.toJSONData(options: [.prettyPrinted, .sortedKeys])
            logs.append(LogEntry(title: title, body: String(decoding: data, as: UTF8.self)))
        } catch {
            logs.append(LogEntry(title: title, body: "编码失败：\(ErrorText.describe(error))"))
        }
    }

    private func decodeLogged<T: Decodable>(_ type: T.Type,
                                            from json: String,
                                            atPath path: String = "",
                                            title: String) throws -> T {
        let collector = ReportCollector(level: .info)
        do {
            let value = try JCDecoder(collector: collector).decode(type, atPath: path, from: json)
            let report = collector.summary
            logs.append(LogEntry(title: title, body: report.isEmpty ? "（没有字段报告）" : report))
            return value
        } catch {
            let report = collector.summary
            let suffix = report.isEmpty ? "" : "\n\n" + report
            logs.append(LogEntry(title: title,
                                 body: "解码失败：\(ErrorText.describe(error))" + suffix))
            throw error
        }
    }

    private func prettyJSON(_ object: Any) -> String {
        guard JSONSerialization.isValidJSONObject(object),
              let data = try? JSONSerialization.data(withJSONObject: object,
                                                      options: [.prettyPrinted, .sortedKeys]),
              let text = String(data: data, encoding: .utf8) else {
            return String(describing: object)
        }
        return text
    }
}

enum ErrorText {
    static func describe(_ error: Error) -> String {
        guard let decodingError = error as? DecodingError else {
            return error.localizedDescription
        }
        switch decodingError {
        case .keyNotFound(let key, let context):
            return "必填字段缺失：\(key.stringValue)\(pathText(context))\n\(context.debugDescription)"
        case .valueNotFound(let type, let context):
            return "必填字段为 null：\(type)\(pathText(context))\n\(context.debugDescription)"
        case .typeMismatch(let type, let context):
            return "必填字段类型不符：期望 \(type)\(pathText(context))\n\(context.debugDescription)"
        case .dataCorrupted(let context):
            return "数据损坏\n\(context.debugDescription)"
        @unknown default:
            return "\(decodingError)"
        }
    }

    private static func pathText(_ context: DecodingError.Context) -> String {
        let path = context.codingPath.map(\.stringValue).joined(separator: ".")
        return path.isEmpty ? "" : "（路径：\(path)）"
    }
}
