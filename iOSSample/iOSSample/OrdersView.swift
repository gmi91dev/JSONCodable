//
//  OrdersView.swift
//  iOSSample
//
//  订单列表 + 订单详情（包含空值 / 降级字段 / 编码预览）
//

import SwiftUI

struct OrdersView: View {

    @Environment(ShopStore.self) private var store

    var body: some View {
        NavigationStack {
            List {
                if store.orders.isEmpty {
                    Section {
                        VStack(alignment: .leading, spacing: 6) {
                            Text("还没有订单")
                                .font(.headline)
                            Text("去「商品」页挑点喜欢的，结算后会出现在这里。")
                                .foregroundStyle(.secondary)
                        }
                        .padding(.vertical, 4)
                    }
                }

                ForEach(store.orders, id: \.id) { order in
                    NavigationLink {
                        OrderDetailView(orderID: order.id)
                    } label: {
                        OrderRow(order: order)
                    }
                }
            }
            .navigationTitle("我的订单")
            .onAppear {
                store.loadOrdersIfNeeded()
            }
        }
    }
}

private struct OrderRow: View {

    let order: Order

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("订单 \(order.id)")
                    .font(.subheadline.monospaced())
                Spacer()
                Text(order.status.title)
                    .font(.caption)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(Color.accentColor.opacity(0.12))
                    .clipShape(Capsule())
            }

            Text("\(order.items.count) 件商品 · 合计 \(order.total.yuanText)")
                .font(.subheadline)

            Text(order.createdAt.formatted(date: .abbreviated, time: .shortened))
                .font(.caption)
                .foregroundStyle(.secondary)

            if !order.summary.isEmpty {
                Text(order.summary)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 2)
    }
}

struct OrderDetailView: View {

    @Environment(ShopStore.self) private var store

    let orderID: String

    @State private var showJSON = false

    var body: some View {
        if let order = store.orders.first(where: { $0.id == orderID }) {
            List {
                Section("订单信息") {
                    LabeledContent("订单号", value: order.id)
                    LabeledContent("状态", value: order.status.title)
                    LabeledContent("支付方式（别名 + 强转）", value: order.channel.title)
                    LabeledContent("下单时间", value: order.createdAt.formatted(date: .abbreviated, time: .shortened))
                    LabeledContent("支付时间", value: order.paidAt.map {
                        $0.formatted(date: .abbreviated, time: .shortened)
                    } ?? "未支付")
                    LabeledContent("送达时间", value: order.deliveredAt.formatted(date: .abbreviated, time: .shortened))
                    LabeledContent("最近更新", value: order.updatedAt.formatted(date: .abbreviated, time: .shortened))
                    if !order.trackingNo.isEmpty {
                        LabeledContent("物流单号", value: order.trackingNo)
                    }
                    LabeledContent("备注", value: order.remark ?? "（无）")
                    LabeledContent("摘要（didFinishMapping）", value: order.summary)
                }

                Section("商品") {
                    ForEach(order.items.indices, id: \.self) { index in
                        let item = order.items[index]
                        HStack(alignment: .top) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(item.name)
                                Text("\(item.unitPrice.yuanText) × \(item.quantity)")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            Text(item.subtotal.yuanText)
                        }
                    }
                    LabeledContent("合计", value: order.total.yuanText)
                        .fontWeight(.semibold)
                }

                Section("收货信息") {
                    LabeledContent("收货人", value: order.address.receiver)
                    LabeledContent("电话", value: order.address.phone)
                    LabeledContent("地址", value: order.address.fullText)
                    if order.address.isDefault {
                        Text("默认地址")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }

                Section("其它字段") {
                    LabeledContent("发票（base64）", value: order.invoice.isEmpty ? "无效 / 已降级为 0 字节" : "\(order.invoice.count) 字节")
                    LabeledContent("extra.source", value: order.extra.objectValue?["source"]?.stringValue ?? "—")
                    if showJSON {
                        Text(encodedJSON(order))
                            .font(.system(size: 12, design: .monospaced))
                            .textSelection(.enabled)
                    }
                }
            }
            .navigationTitle("订单详情")
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button(showJSON ? "隐藏 JSON" : "订单 JSON") {
                        showJSON.toggle()
                    }
                }
            }
        } else {
            Text("订单不存在")
                .foregroundStyle(.secondary)
        }
    }

    private func encodedJSON(_ order: Order) -> String {
        do {
            return try order.toJSONString(options: [.prettyPrinted, .sortedKeys])
        } catch {
            return "编码失败：\(error)"
        }
    }
}
