//
//  ProfileView.swift
//  iOSSample
//
//  「我的」：个人资料（登录响应）、编码演示、退出登录、解析日志入口
//

import SwiftUI

struct ProfileView: View {

    @Environment(ShopStore.self) private var store

    var body: some View {
        NavigationStack {
            List {
                if let session = store.session {
                    let user = session.user

                    Section("个人资料（登录响应）") {
                        LabeledContent("昵称", value: user.displayName)
                        LabeledContent("用户 ID（@JCAlias）", value: user.id)
                        LabeledContent("手机号（@JCCoerce）", value: user.phone)
                        LabeledContent("会员等级", value: user.level.title)
                        LabeledContent("积分", value: "\(user.points)")
                        LabeledContent("注册时间（dateOnly）", value: user.registeredAt.formatted(date: .abbreviated, time: .omitted))
                        LabeledContent("会员到期（可选 + iso8601）", value: user.vipExpireAt?.formatted(date: .abbreviated, time: .omitted) ?? "—")
                        LabeledContent("生日（自定义日期格式）", value: user.birthday.formatted(date: .abbreviated, time: .omitted))
                        LabeledContent("头像（URL 转换器）", value: user.avatar.absoluteString)
                        LabeledContent("extra.inviteCode", value: user.extra.objectValue?["inviteCode"]?.stringValue ?? "—")
                    }

                    Section("登录会话") {
                        LabeledContent("token", value: session.token)
                        LabeledContent("到期", value: session.expiresAt.formatted(date: .abbreviated, time: .shortened))
                    }

                    Section("编码说明") {
                        Text("其它入口：登录请求用 JCEncoder；加购请求用 toJSONString；提交订单用 toJSONData；购物车导出用 toArray。")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }

                    Section("诊断") {
                        NavigationLink {
                            ReportLogView()
                        } label: {
                            Label("解析 / 请求日志（\(store.logs.count) 条）", systemImage: "doc.text.magnifyingglass")
                        }
                    }
                }
            }
            .navigationTitle("我的")
            .safeAreaInset(edge: .bottom) {
                if store.session != nil {
                    BottomActionBar {
                        HStack {
                            Button("toDictionary 导出资料") {
                                store.logProfileDictionary()
                            }
                            .buttonStyle(.bordered)

                            Spacer()

                            Button("退出登录", role: .destructive) {
                                store.logout()
                            }
                            .buttonStyle(.bordered)
                        }
                    }
                }
            }
        }
    }
}

struct ReportLogView: View {

    @Environment(ShopStore.self) private var store

    var body: some View {
        List {
            if store.logs.isEmpty {
                Section {
                    Text("还没有日志。")
                        .foregroundStyle(.secondary)
                }
            }

            ForEach(store.logs) { entry in
                Section(entry.title) {
                    Text(entry.body)
                        .font(.system(size: 12, design: .monospaced))
                        .textSelection(.enabled)
                }
            }
        }
        .navigationTitle("解析日志")
    }
}
