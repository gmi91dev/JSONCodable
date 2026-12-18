//
//  MockServer.swift
//  iOSSample
//
// 本地「服务端」：所有接口都返回 JSON 字符串，由 JCDecoder 解码。
// 现实业务里这里会是 URLSession，示例里换成静态数据，方便在模拟器 / macOS 上直接跑。
//

import Foundation

enum MockServer {

    /// 把一个 JSON 文本再编码成 JSON 字符串（用于演示「顶层是字符串化的 JSON」）
    private static func jsonString(_ value: String) -> String {
        guard let data = try? JSONEncoder().encode(value),
              let text = String(data: data, encoding: .utf8) else {
            return "\"\""
        }
        return text
    }

    // MARK: - 登录

    static func login(scenario: LoginScenario) -> String {
        switch scenario {
        case .normal: return loginNormal
        case .dirty: return loginDirty
        case .missingToken: return loginMissingToken
        }
    }

    private static let loginNormal = """
    {
      "code": 0,
      "message": "ok",
      "data": {
        "token": "demo-token-JSONCodable",
        "expiresAt": 1893456000,
        "user": {
          "user_id": "U-1001",
          "nickname": "林小满",
          "phone": 13800138000,
          "avatar": "//cdn.example.com/avatar/u1001.png",
          "level": "gold",
          "registeredAt": "2024-03-18",
          "vipExpireAt": "2030-12-31T23:59:59Z",
          "birthday": "1996/08/16",
          "points": "1280",
          "extra": {"inviteCode": "JC2026", "source": "ios"}
        }
      }
    }
    """

    private static let loginDirty = """
    {
      "code": 0,
      "message": "ok",
      "data": {
        "token": "demo-token-dirty",
        "expiresAt": "1893456000",
        "user": {
          "uid": "U-1002",
          "nickname": null,
          "phone": null,
          "avatar": "https://cdn.example.com/avatar/u1002.png",
          "level": "platinum",
          "registeredAt": "2024-05-20",
          "vipExpireAt": null,
          "birthday": "not-a-date",
          "points": "oops",
          "extra": "{\\"inviteCode\\":\\"STRINGIFIED\\"}"
        }
      }
    }
    """

    private static let loginMissingToken = """
    {
      "code": 0,
      "message": "ok",
      "data": {
        "expiresAt": 1893456000,
        "user": {
          "user_id": "U-1009",
          "nickname": "缺字段响应",
          "phone": "13800138000",
          "avatar": "https://cdn.example.com/avatar/u1009.png",
          "level": "normal",
          "registeredAt": "2024-01-01",
          "birthday": "2000/01/01",
          "points": 10
        }
      }
    }
    """

    // MARK: - 商品

    static func catalog(dirty: Bool) -> String {
        if !dirty { return catalogNormal }
        // 脏数据版本：P1001 的 tags 里混进一个数字，P1002 的 warehouseStock 里有一个非数字 key。
        // 两个字段都会「整体降级」（[:] / []），而不是悄悄丢掉坏元素。
        return catalogNormal
            .replacingOccurrences(of: "\"tags\": [\"新品\", \"热卖\"],",
                                   with: "\"tags\": [\"新品\", 42],")
            .replacingOccurrences(of: "\"warehouseStock\": {\"1\": 5, \"2\": 8},",
                                   with: "\"warehouseStock\": {\"1\": 5, \"x\": 8},")
    }

    private static let catalogNormal = """
    {
      "code": 0,
      "message": "ok",
      "data": {
        "products": [
          {
            "product_id": "P1001",
            "title": "机械键盘 K8",
            "subtitle": "红轴 · 三模连接",
            "category": "digital",
            "price": 29900,
            "rating": 4.8,
            "soldCount": "1280",
            "image": "//cdn.example.com/product/keyboard.png",
            "releasedAt": "2024-11-01T08:00:00.000Z",
            "warehouseStock": {"1": 12, "2": 3},
            "tags": ["新品", "热卖"],
            "specs": {"轴体": "红轴", "连接": "蓝牙 / 2.4G / USB-C", "续航": "200 小时"},
            "badge": "hot"
          },
          {
            "product_id": "P1002",
            "title": "细口手冲咖啡壶",
            "subtitle": "304 不锈钢 · 600ml",
            "category": "home",
            "price": 15900,
            "rating": "4.6",
            "soldCount": 860,
            "image": "https://cdn.example.com/product/kettle.png",
            "releasedAt": "2024-09-12T02:30:00.500Z",
            "warehouseStock": {"1": 5, "2": 8},
            "tags": ["厨房", "好物"],
            "specs": {"材质": "304 不锈钢", "容量": "600ml", "可用洗碗机": true},
            "badge": "new"
          },
          {
            "product_id": "P1003",
            "title": "降噪耳机 Pro",
            "subtitle": "主动降噪 · 40 小时续航",
            "category": "digital",
            "price": 89900,
            "rating": 4.9,
            "soldCount": "562",
            "image": "https://cdn.example.com/product/headphone.png",
            "releasedAt": "2025-02-20T06:15:00.000Z",
            "warehouseStock": {"1": 4, "3": 6},
            "tags": ["旗舰", "降噪"],
            "specs": {"降噪深度": "48 dB", "蓝牙": "5.4", "充电": "USB-C"},
            "badge": "new"
          },
          {
            "product_id": "P1004",
            "title": "轻量缓震跑鞋",
            "subtitle": "日常慢跑 · 透气网面",
            "category": "clothing",
            "price": 39900,
            "rating": 4.5,
            "soldCount": 320,
            "image": "//cdn.example.com/product/shoes.png",
            "releasedAt": "2025-03-01T00:00:00.000Z",
            "warehouseStock": {"2": 9},
            "tags": ["运动", "透气"],
            "specs": {"鞋面": "飞织网面", "重量": "220g"},
            "badge": "sale"
          }
        ]
      }
    }
    """

    // MARK: - 结算预览

    static var checkoutPreview: String {
        let couponsJSON = """
        [
          {
            "coupon_code": "NEW10",
            "title": "新人立减 10 元",
            "amount": 1000,
            "minSpend": 5000,
            "expiresAt": "2030-01-01T00:00:00Z",
            "isUsable": true
          },
          {
            "coupon_code": "VIP20",
            "title": "会员满 300 减 20",
            "amount": 2000,
            "minSpend": 30000,
            "expiresAt": "2030-06-30T23:59:59Z",
            "isUsable": true
          }
        ]
        """

        return """
        {
          "code": 0,
          "message": "ok",
          "data": {
            "address_info": {"city": "杭州市"},
            "address": {
              "receiver": "林小满",
              "phone": 13800138000,
              "province": "浙江省",
              "detail": "西湖区文三路 100 号",
              "is_default": true
            },
            "coupons": \(jsonString(couponsJSON)),
            "availablePoints": "320",
            "deliveryNote": "工作日送达，放前台",
            "deliveryDistanceKm": "3.2km",
            "paymentChannels": [1, 2, 3],
            "shippingFee": 800,
            "discountRate": "0.95",
            "expiresAt": 1893456000,
            "deliverySlot": "2026-12-20 10:00:00"
          }
        }
        """
    }

    // MARK: - 订单列表（顶层响应是字符串化的 JSON）

    static func ordersResponse() -> String {
        jsonString(ordersPayload)
    }

    private static let ordersPayload = """
    {
      "code": 0,
      "message": "ok",
      "data": {
        "orders": [
          {
            "id": "A202612150001",
            "status": "shipped",
            "pay_type": "1",
            "items": [
              {"product_id": "P1001", "name": "机械键盘 K8", "quantity": "1", "unitPrice": 29900},
              {"product_id": "P1003", "name": "降噪耳机 Pro", "quantity": "1", "unitPrice": 89900}
            ],
            "total": 119800,
            "createdAt": "2026-12-15T10:30:00Z",
            "paidAt": "2026-12-15T10:31:20Z",
            "deliveredAt": "2026-12-17 15:20:00",
            "updatedAt": 1797380000000,
            "invoice": "aGVsbG8=",
            "address": {
              "receiver": "李四",
              "phone": 13800138000,
              "province": "浙江省",
              "city": "杭州市",
              "detail": "西湖区 1 号",
              "is_default": true
            },
            "tracking_no": "SF1234567890",
            "remark": "请轻放",
            "extra": {"source": "app", "channel": "ios"}
          },
          {
            "id": "A202612100002",
            "status": "refunded",
            "pay_type": "2",
            "items": [
              {"product_id": "P1002", "name": "细口手冲咖啡壶", "quantity": "2", "unitPrice": 15900}
            ],
            "total": 31800,
            "createdAt": "2026-12-10T09:05:00Z",
            "paidAt": null,
            "deliveredAt": "2026-12-13 11:00:00",
            "updatedAt": 1797000000000,
            "invoice": "!!!not-base64!!!",
            "address": {
              "receiver": "林小满",
              "phone": 13800138000,
              "province": "广东省",
              "city": "深圳市",
              "detail": "南山区 2 号"
            },
            "tracking_no": "",
            "remark": null,
            "extra": "{\\"source\\":\\"stringified\\"}"
          }
        ]
      }
    }
    """
}
