//
//  ContentView.swift
//  iOSSample
//
//  根视图：登录前显示 LoginView，登录后进入四个 Tab 的购物主流程。
//

import SwiftUI

struct ContentView: View {

    /// @Observable 状态源：用 @State 持有，再通过 .environment(store) 向下传递
    @State private var store = ShopStore()

    var body: some View {
        Group {
            if store.session == nil {
                LoginView()
            } else {
                MainTabView()
            }
        }
        .environment(store)
    }
}

struct MainTabView: View {

    @Environment(ShopStore.self) private var store

    var body: some View {
        @Bindable var store = store

        TabView(selection: $store.selectedTab) {
            CatalogView()
                .tabItem { Label("商品", systemImage: "bag") }
                .tag(ShopTab.catalog)

            CartView()
                .tabItem { Label("购物车", systemImage: "cart.fill") }
                .tag(ShopTab.cart)

            OrdersView()
                .tabItem { Label("订单", systemImage: "list.bullet.rectangle") }
                .tag(ShopTab.orders)

            ProfileView()
                .tabItem { Label("我的", systemImage: "person.crop.circle") }
                .tag(ShopTab.profile)
        }
    }
}

/// 底部操作栏：主操作按钮统一放在 List / Form 的 Section 外面
struct BottomActionBar<Content: View>: View {

    private let content: Content

    init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    var body: some View {
        VStack(spacing: 8) {
            content
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(.regularMaterial)
    }
}

#Preview {
    ContentView()
}
