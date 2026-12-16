//
//  ContentView.swift
//  iOSSample
//
//  Created by gmi91 on 2026/12/15.
//
// ============================================================================
// 演示界面
//
// 顶部选场景（正常 / 脏数据 / 缺必填 / 包装层），下面依次展示：
//   · 解码出来的订单（容错兜底后的值）
//   · 解码报告（每个字段拿到了什么值、怎么处理的）
//   · 编码结果（toJSONString）
//   · 解析失败时的错误信息（必填字段的 DecodingError）
// ============================================================================

import SwiftUI
import Foundation
import JSONCodable

struct ContentView: View {

    @StateObject
    private var vm = ViewModel()

    var body: some View {
        NavigationStack {
            List {
                Section("场景") {
                    Picker("数据", selection: $vm.scenario) {
                        ForEach(Scenario.allCases) { scenario in
                            Text(scenario.title).tag(scenario)
                        }
                    }
                    .pickerStyle(.segmented)
                }

                if !vm.error.isEmpty {
                    Section("解析失败") {
                        Text(vm.error)
                            .font(.system(size: 13, design: .monospaced))
                            .foregroundStyle(.red)
                            .textSelection(.enabled)
                    }
                }

                if let order = vm.order {
                    orderSections(order)
                }

                Section("解码报告") {
                    Text(vm.report.isEmpty ? "（没有记录）" : vm.report)
                        .font(.system(size: 12, design: .monospaced))
                        .textSelection(.enabled)
                }

                Section("编码结果") {
                    Text(vm.encoded.isEmpty ? "—" : vm.encoded)
                        .font(.system(size: 12, design: .monospaced))
                        .textSelection(.enabled)
                }
            }
            .navigationTitle("JSONCodable 示例")
            .onAppear { vm.load() }
        }
    }

    @ViewBuilder
    private func orderSections(_ order: Order) -> some View {
        Section("订单") {
            LabeledContent("订单号", value: order.id)
            LabeledContent("状态", value: order.status.rawValue)
            LabeledContent("支付渠道", value: "\(order.payChannel)")
            LabeledContent("配送方式", value: order.delivery.rawValue.isEmpty ? "（未知）" : order.delivery.rawValue)
            LabeledContent("创建时间", value: order.createdAt.formatted(date: .abbreviated, time: .shortened))
            LabeledContent("发货日期", value: order.shippedDate.formatted(date: .abbreviated, time: .omitted))
            LabeledContent("更新时间", value: order.updatedAt.formatted(date: .abbreviated, time: .shortened))
            LabeledContent("折扣率", value: String(format: "%.2f", order.discountRate))
            LabeledContent("发票", value: "\(order.invoice.count) 字节")
            LabeledContent("摘要（didFinishMapping）", value: order.summary)
            LabeledContent("已支付", value: order.isPaid ? "是" : "否")
        }

        Section("订单项") {
            ForEach(order.items.indices, id: \.self) { index in
                let item = order.items[index]
                VStack(alignment: .leading, spacing: 2) {
                    Text(item.title.isEmpty ? "（未知商品）" : item.title)
                    Text("\(item.sku) · x\(item.count) · ¥\(item.price)")
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                }
            }
        }

        Section("买家") {
            LabeledContent("ID", value: order.customer.id)
            LabeledContent("姓名", value: order.customer.name.isEmpty ? "（未提供）" : order.customer.name)
            LabeledContent("电话", value: order.customer.phone)
            LabeledContent("头像", value: order.customer.avatar.absoluteString)
            LabeledContent("城市（嵌套别名）", value: order.customer.city)
            LabeledContent("地址", value: addressText(order.customer.address))
        }

        Section("任意 JSON（JCAny）") {
            LabeledContent("extra.source", value: order.extra.objectValue?["source"]?.stringValue ?? "—")
            LabeledContent("tags 数量", value: "\(order.tags.count)")
            LabeledContent("headers 数量", value: "\(order.headers.count)")
        }
    }

    private func addressText(_ address: Address) -> String {
        let text = address.province + address.city + address.detail
        return text.isEmpty ? "（未提供）" : text
    }
}

#Preview {
    ContentView()
}

// MARK: - 场景

enum Scenario: String, CaseIterable, Identifiable {
    case normal
    case dirty
    case missingRequired
    case wrapped

    var id: String { rawValue }

    var title: String {
        switch self {
        case .normal: return "正常"
        case .dirty: return "脏数据"
        case .missingRequired: return "缺必填"
        case .wrapped: return "包装层"
        }
    }
}

// MARK: - ViewModel

@MainActor
final class ViewModel: ObservableObject {

    @Published
    var scenario: Scenario = .normal {
        didSet { load() }
    }

    @Published
    var order: Order?

    @Published
    var report: String = ""

    @Published
    var encoded: String = ""

    @Published
    var error: String = ""

    func load() {
        order = nil
        report = ""
        encoded = ""
        error = ""

        // ① 解码 + 收集报告
        let collector = ReportCollector(level: .info)
        do {
            let data = Data(scenario.data.utf8)
            switch scenario {
            case .normal, .dirty, .missingRequired:
                order = try JSONDecoder().decode(Order.self, from: data, collector: collector)
            case .wrapped:
                // designatedPath：从包装层里直接取子树
                order = Order.decode(atPath: "data.order", from: data)
            }
            report = collector.summary
        } catch {
            self.error = Self.describe(error)
        }

        // ② 编码（失败抛错）
        if let order {
            encoded = (try? order.toJSONString()) ?? "编码失败"
        }
    }

    /// 把 DecodingError 翻译成人话（必填字段的三种失败原因）
    private static func describe(_ error: Error) -> String {
        guard let decodingError = error as? DecodingError else {
            return error.localizedDescription
        }
        switch decodingError {
        case .keyNotFound(let key, let context):
            return "必填字段缺失：\(key.stringValue)\n\(context.debugDescription)"
        case .valueNotFound(_, let context):
            return "必填字段为 null\n\(context.debugDescription)"
        case .typeMismatch(_, let context):
            return "必填字段类型不符\n\(context.debugDescription)"
        case .dataCorrupted(let context):
            return "数据损坏\n\(context.debugDescription)"
        @unknown default:
            return "\(decodingError)"
        }
    }
}

private extension Scenario {
    var data: String {
        switch self {
        case .normal: return SampleData.normal
        case .dirty: return SampleData.dirty
        case .missingRequired: return SampleData.missingRequired
        case .wrapped: return SampleData.wrapped
        }
    }
}
