//
//  CheckoutView.swift
//  iOSSample
//
//  结算：以 sheet 形式展示结算预览，提交后生成订单。
//

import SwiftUI

struct CheckoutView: View {

    @Environment(ShopStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    @State private var selectedCouponCode: String? = nil
    @State private var selectedChannel: PaymentChannel = .alipay
    @State private var usePoints = false
    @State private var didAttempt = false
    @State private var showingSuccess = false
    @State private var showingError = false
    @State private var placedOrderID = ""
    @State private var errorMessage = ""

    var body: some View {
        NavigationStack {
            Group {
                if let preview = store.checkoutPreview {
                    checkoutList(preview)
                } else if didAttempt {
                    Text("无法生成结算预览，请查看「我的 → 解析日志」。")
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                        .padding()
                } else {
                    ProgressView("正在加载结算预览…")
                }
            }
            .navigationTitle("确认订单")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("关闭") {
                        dismiss()
                    }
                }
            }
            .onAppear {
                store.prepareCheckout()
                didAttempt = true
            }
        }
    }

    private func checkoutList(_ preview: CheckoutPreview) -> some View {
        let goodsTotal = store.selectedCartTotal
        let selectedCoupon = preview.coupons.first { $0.code == selectedCouponCode }
        let couponDiscount = selectedCoupon.map { min($0.amount, goodsTotal) } ?? 0
        let pointsToUse = usePoints ? preview.availablePoints : 0
        let pointsDiscount = min(Decimal(pointsToUse) / 100, goodsTotal / 2)
        let shippingFee = preview.shippingFee
        let total = max(Decimal(0), goodsTotal + shippingFee - couponDiscount - pointsDiscount)

        return List {
            Section("收货信息") {
                LabeledContent("收货人", value: preview.address.receiver)
                LabeledContent("电话", value: preview.address.phone)
                LabeledContent("地址", value: "\(preview.address.province)\(preview.city)\(preview.address.detail)")
                LabeledContent("城市（嵌套别名 address_info.city）", value: preview.city)
            }

            Section("优惠券（字段是字符串化 JSON）") {
                Picker("优惠券", selection: $selectedCouponCode) {
                    Text("不使用优惠券").tag(String?.none)
                    ForEach(preview.coupons, id: \.code) { coupon in
                        Text("\(coupon.code) · \(coupon.title) · \(coupon.amountText)")
                            .tag(Optional(coupon.code))
                    }
                }
                Text("共 \(preview.coupons.count) 张券。@JCCoerce(.stringifiedJSON) 把字符串二次解析成 [Coupon]。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section("积分与配送") {
                Toggle("使用 \(preview.availablePoints) 积分（抵 \(pointsDiscount.yuanText)）", isOn: $usePoints)

                LabeledContent("配送费", value: shippingFee.yuanText)
                LabeledContent("折扣率", value: String(format: "%.2f", preview.discountRate))
                LabeledContent("期望送达", value: preview.deliverySlot.formatted(date: .abbreviated, time: .shortened))
                LabeledContent("配送距离", value: String(format: "%.1f km", preview.deliveryDistanceKm))
                LabeledContent("配送备注", value: preview.deliveryNote)
                LabeledContent("优惠有效期至", value: preview.expiresAt.formatted(date: .abbreviated, time: .omitted))
            }

            Section("支付方式") {
                Picker("支付方式", selection: $selectedChannel) {
                    ForEach(preview.paymentChannels, id: \.self) { channel in
                        Text(channel.title).tag(channel)
                    }
                }
            }

            Section("已选商品（\(store.selectedCartCount) 件）") {
                ForEach(store.selectedCartLines, id: \.product.id) { line in
                    HStack {
                        Text(line.product.name)
                        Spacer()
                        Text("×\(line.quantity)")
                            .foregroundStyle(.secondary)
                        Text(line.subtotal.yuanText)
                    }
                }
            }

            Section {
                LabeledContent("商品合计", value: goodsTotal.yuanText)
                LabeledContent("运费", value: shippingFee.yuanText)
                LabeledContent("优惠券", value: "-" + couponDiscount.yuanText)
                LabeledContent("积分抵扣", value: "-" + pointsDiscount.yuanText)
                LabeledContent("应付", value: total.yuanText)
                    .fontWeight(.semibold)
            } header: {
                Text("金额")
            } footer: {
                Text("请求由 toJSONData 编码；提交成功后清掉已选购物车、进入「订单」页。")
            }
        }
        .alert("下单成功", isPresented: $showingSuccess) {
            Button("查看订单") {
                store.selectedTab = .orders
                dismiss()
            }
            Button("继续购物", role: .cancel) {
                store.selectedTab = .catalog
                dismiss()
            }
        } message: {
            Text("订单 \(placedOrderID) 已创建")
        }
        .alert("无法下单", isPresented: $showingError) {
            Button("好", role: .cancel) {}
        } message: {
            Text(errorMessage)
        }
        .safeAreaInset(edge: .bottom) {
            BottomActionBar {
                Button {
                    submit(preview: preview, coupon: selectedCoupon, points: pointsToUse)
                } label: {
                    Text("提交订单")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .disabled(store.selectedCartLines.isEmpty)
            }
        }
    }

    private func submit(preview: CheckoutPreview, coupon: Coupon?, points: Int) {
        if let order = store.placeOrder(coupon: coupon, channel: selectedChannel, points: points) {
            placedOrderID = order.id
            showingSuccess = true
        } else {
            errorMessage = "没有已选商品，或结算预览已失效。"
            showingError = true
        }
    }
}
