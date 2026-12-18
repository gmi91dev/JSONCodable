//
//  CartView.swift
//  iOSSample
//
//  购物车：勾选 / 改数量 / 删除 → 去结算
//

import SwiftUI

struct CartView: View {

    @Environment(ShopStore.self) private var store

    @State private var showingCheckout = false

    var body: some View {
        NavigationStack {
            List {
                if store.cartLines.isEmpty {
                    Section {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("购物车是空的")
                                .font(.headline)
                            Text("先去「商品」页挑点东西吧。")
                                .foregroundStyle(.secondary)
                        }
                        .padding(.vertical, 4)
                    }
                } else {
                    ForEach(store.cartLines, id: \.product.id) { line in
                        CartLineRow(line: line)
                    }

                    Section {
                        LabeledContent("已选 \(store.selectedCartCount) 件", value: store.selectedCartTotal.yuanText)
                    } header: {
                        Text("金额")
                    } footer: {
                        Text("去结算时会先用 toJSONData 编码 CheckoutRequest（可选字段 nil 会写成 null）。")
                    }
                }
            }
            .navigationTitle("购物车")
            .safeAreaInset(edge: .bottom) {
                BottomActionBar {
                    if store.cartLines.isEmpty {
                        Button("去逛商品") {
                            store.selectedTab = .catalog
                        }
                        .buttonStyle(.borderedProminent)
                        .frame(maxWidth: .infinity)
                    } else {
                        HStack {
                            Button("导出已选（toArray）") {
                                store.logSelectedCartArray()
                            }
                            .buttonStyle(.bordered)
                            .disabled(store.selectedCartLines.isEmpty)

                            Spacer()

                            Button("去结算") {
                                showingCheckout = true
                            }
                            .buttonStyle(.borderedProminent)
                            .disabled(store.selectedCartCount == 0)
                        }
                    }
                }
            }
            .sheet(isPresented: $showingCheckout) {
                CheckoutView()
                    .environment(store)
            }
        }
    }
}

private struct CartLineRow: View {

    @Environment(ShopStore.self) private var store

    let line: CartLine

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top, spacing: 8) {
                Button {
                    store.toggleSelection(productID: line.product.id)
                } label: {
                    Image(systemName: line.selected ? "checkmark.circle.fill" : "circle")
                        .font(.title3)
                }
                .buttonStyle(.plain)

                VStack(alignment: .leading, spacing: 3) {
                    Text(line.product.name)
                        .font(.headline)
                    Text("单价 \(line.product.priceText) · 小计 \(line.subtotal.yuanText)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Spacer()

                Button(role: .destructive) {
                    store.removeFromCart(productID: line.product.id)
                } label: {
                    Image(systemName: "trash")
                }
                .buttonStyle(.plain)
            }

            HStack(spacing: 12) {
                Button {
                    store.changeQuantity(productID: line.product.id, delta: -1)
                } label: {
                    Image(systemName: "minus.circle")
                }
                .buttonStyle(.plain)
                .disabled(line.quantity <= 1)

                Text("\(line.quantity)")
                    .font(.subheadline.monospacedDigit())
                    .frame(minWidth: 24)

                Button {
                    store.changeQuantity(productID: line.product.id, delta: 1)
                } label: {
                    Image(systemName: "plus.circle")
                }
                .buttonStyle(.plain)
                .disabled(line.quantity >= line.product.totalStock)

                Spacer()

                Text("库存 \(line.product.totalStock)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 2)
    }
}
