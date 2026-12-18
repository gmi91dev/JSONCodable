//
//  CatalogView.swift
//  iOSSample
//
//  浏览商品：商品列表 + 商品详情
//

import SwiftUI

struct CatalogView: View {

    @Environment(ShopStore.self) private var store

    @State private var selectedCategory: ProductCategory? = nil
    @State private var searchText = ""

    private var filteredProducts: [Product] {
        store.products.filter { product in
            let matchesCategory = selectedCategory == nil || product.category == selectedCategory
            let matchesSearch = searchText.isEmpty || product.name.localizedCaseInsensitiveContains(searchText)
            return matchesCategory && matchesSearch
        }
    }

    var body: some View {
        NavigationStack {
            List {
                if let user = store.session?.user {
                    Section {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("你好，\(user.displayName)")
                                .font(.headline)
                            Text("\(user.level.title)会员 · \(user.points) 积分")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                }

                Section("演示开关") {
                    Picker("分类", selection: $selectedCategory) {
                        Text("全部").tag(ProductCategory?.none)
                        ForEach(ProductCategory.allCases) { category in
                            Text(category.title).tag(Optional(category))
                        }
                    }

                    Toggle("脏数据响应（集合 / 字典整体降级）", isOn: Binding(
                        get: { store.catalogDirty },
                        set: { store.loadProducts(dirty: $0) }
                    ))

                    Text("脏数据里 P1001 的 tags 混进数字、P1002 的 warehouseStock 混进非数字 key —— 对应字段整体降级，不会悄悄跳过坏元素。")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Section("商品（\(filteredProducts.count)）") {
                    if filteredProducts.isEmpty {
                        Text(store.products.isEmpty ? "暂无商品" : "这个分类下没有商品")
                            .foregroundStyle(.secondary)
                    }

                    ForEach(filteredProducts, id: \.id) { product in
                        NavigationLink(value: product.id) {
                            ProductRow(product: product)
                        }
                    }
                }
            }
            .navigationTitle("选购商品")
            .searchable(text: $searchText, prompt: "搜索商品")
            .navigationDestination(for: String.self) { productID in
                ProductDetailView(productID: productID)
            }
        }
    }
}

private struct ProductRow: View {

    let product: Product

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: product.category.symbolName)
                .font(.title2)
                .frame(width: 44, height: 44)
                .background(Color.accentColor.opacity(0.12))
                .clipShape(RoundedRectangle(cornerRadius: 10))

            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Text(product.name)
                        .font(.headline)
                    if !product.badge.isEmpty {
                        Text(product.badge)
                            .font(.caption2)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Color.orange.opacity(0.18))
                            .clipShape(Capsule())
                    }
                }

                Text(product.subtitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)

                HStack(spacing: 8) {
                    Text(product.priceText)
                        .font(.subheadline)
                        .fontWeight(.semibold)
                        .foregroundStyle(.red)
                    Text("★ \(product.ratingText)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Text("已售 \(product.soldCount)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .padding(.vertical, 2)
    }
}

struct ProductDetailView: View {

    @Environment(ShopStore.self) private var store

    let productID: String

    @State private var quantity = 1
    @State private var showAdded = false
    @State private var showStockError = false

    var body: some View {
        if let product = store.products.first(where: { $0.id == productID }) {
            List {
                Section("商品") {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(product.name)
                            .font(.title2.bold())
                        Text(product.subtitle)
                            .foregroundStyle(.secondary)
                        Text(product.priceText)
                            .font(.title3.bold())
                            .foregroundStyle(.red)
                        Text("★ \(product.ratingText) · 已售 \(product.soldCount) 件")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                        Text(product.summaryText)
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                    .padding(.vertical, 4)
                }

                Section("库存（[Int: Int] 字典）") {
                    let keys = product.warehouseStock.keys.sorted()
                    if keys.isEmpty {
                        Text("库存信息不可用（可能已整体降级，见解析日志）")
                            .foregroundStyle(.secondary)
                    } else {
                        ForEach(keys, id: \.self) { key in
                            LabeledContent("\(key) 号仓", value: "\(product.warehouseStock[key] ?? 0) 件")
                        }
                    }
                }

                Section("标签（集合降级演示）") {
                    if product.tags.isEmpty {
                        Text("（无标签）")
                            .foregroundStyle(.secondary)
                    } else {
                        Text(product.tags.joined(separator: " · "))
                    }
                }

                Section("规格（[String: JCAny]）") {
                    if product.specs.isEmpty {
                        Text("（无规格）")
                            .foregroundStyle(.secondary)
                    } else {
                        ForEach(product.specs.keys.sorted(), id: \.self) { key in
                            LabeledContent(key, value: product.specs[key]?.displayText ?? "—")
                        }
                    }
                }

                Section("时间") {
                    LabeledContent("上架时间", value: product.releasedAt.formatted(date: .abbreviated, time: .shortened))
                    LabeledContent("分类", value: product.category.title)
                }

                Section {
                    Stepper("数量：\(quantity)", value: $quantity, in: 1...max(1, product.totalStock))
                } header: {
                    Text("购买数量")
                } footer: {
                    if product.totalStock <= 0 {
                        Text("库存信息已降级或商品已售罄，无法加入购物车。")
                    } else {
                        Text("「收藏」是 @JCIgnored 的本地 UI 状态，不参与编解码。")
                    }
                }
            }
            .navigationTitle("商品详情")
            .safeAreaInset(edge: .bottom) {
                BottomActionBar {
                    HStack {
                        Button {
                            store.toggleFavorite(productID: productID)
                        } label: {
                            Label(product.isFavorite ? "已收藏" : "收藏",
                                  systemImage: product.isFavorite ? "heart.fill" : "heart")
                        }
                        .buttonStyle(.bordered)

                        Button {
                            if store.addToCart(productID: productID, quantity: quantity) {
                                showAdded = true
                            } else {
                                showStockError = true
                            }
                        } label: {
                            Label("加入购物车", systemImage: "cart.badge.plus")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.borderedProminent)
                        .disabled(product.totalStock <= 0)
                    }
                }
            }
            .alert("已加入购物车", isPresented: $showAdded) {
                Button("好", role: .cancel) {}
            } message: {
                Text("\(product.name) × \(quantity)")
            }
            .alert("无法加入购物车", isPresented: $showStockError) {
                Button("好", role: .cancel) {}
            } message: {
                Text("库存不足，或库存信息已降级。可在「我的 → 解析日志」查看报告。")
            }
        } else {
            Text("商品不存在")
                .foregroundStyle(.secondary)
        }
    }
}
