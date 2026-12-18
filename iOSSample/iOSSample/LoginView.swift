//
//  LoginView.swift
//  iOSSample
//

import SwiftUI

struct LoginView: View {

    @Environment(ShopStore.self) private var store

    @State private var phone = "13800138000"
    @State private var password = "123456"
    @State private var scenario: LoginScenario = .normal

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("手机号", text: $phone)
                    SecureField("密码", text: $password)
                } header: {
                    Text("登录")
                } footer: {
                    Text("演示账号已预填（13800138000 / 123456），点击登录即可进入。")
                }

                Section {
                    Picker("响应类型", selection: $scenario) {
                        ForEach(LoginScenario.allCases) { item in
                            Text(item.title).tag(item)
                        }
                    }
                } header: {
                    Text("服务端响应演练")
                } footer: {
                    Text("登录响应使用 JCDecoder(atPath: \"data\") + ReportCollector 解码；请求使用 JCEncoder 编码。")
                }

                if !store.loginError.isEmpty {
                    Section("登录失败") {
                        Text(store.loginError)
                            .font(.system(size: 13, design: .monospaced))
                            .foregroundStyle(.red)
                            .textSelection(.enabled)
                    }
                }

            }
            .navigationTitle("JSONCodable 商店")
            .safeAreaInset(edge: .bottom) {
                BottomActionBar {
                    Button("登录") {
                        store.login(phone: phone, password: password, scenario: scenario)
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
                    .frame(maxWidth: .infinity)
                }
            }
        }
    }
}
