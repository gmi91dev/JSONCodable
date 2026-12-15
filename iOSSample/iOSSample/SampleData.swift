//
//  SampleData.swift
//  iOSSample
//
//  Created by gmi91 on 2026/12/15.
//
// ============================================================================
// 演示用的假数据
//
// 四份 JSON 对应四个场景：
//   normal          正常数据
//   dirty           脏数据：缺字段 / 类型漂移 / null / 非法枚举 / 别名 / 包装层
//   missingRequired 缺必填字段：解码会抛 keyNotFound
//   wrapped         带包装层：用 decode(atPath:) 取子树
// ============================================================================

import Foundation

enum SampleData {

    /// 正常数据
    static let normal = """
    {
      "id": "A202412150001",
      "status": "paid",
      "pay_type": 1,
      "delivery": "express",
      "items": [
        {"sku": "SKU-001", "title": "机械键盘", "count": 1, "price": 29900},
        {"sku": "SKU-002", "title": "鼠标垫", "count": 2, "price": 1990}
      ],
      "customer": {
        "user_id": "U-1001",
        "name": "李四",
        "phone": "13800138000",
        "avatar": "user/avatar.png",
        "city": "杭州市",
        "address": {"province": "浙江省", "city": "杭州市", "detail": "西湖区 1 号"}
      },
      "createdAt": "2024-12-15T10:30:00Z",
      "shippedDate": "2024-12-16",
      "updatedAt": 1734258600000,
      "discountRate": 0.85,
      "invoice": "aGVsbG8=",
      "extra": {"source": "app", "version": 2},
      "tags": ["3c", {"promo": true}],
      "headers": {"X-Trace": "abc123"}
    }
    """

    /// 脏数据：后端改过字段、缺字段、类型漂移、null、非法枚举、别名、字符串化 JSON
    static let dirty = """
    {
      "id": "A202412150002",
      "status": "refunded",
      "pay_type": "3",
      "delivery": "drone",
      "items": [
        {"sku": "SKU-003", "title": "显示器", "count": "1", "price": "199900"}
      ],
      "customer": {
        "userId": "U-1002",
        "name": null,
        "phone": 13800138001,
        "avatar": "user/b.png",
        "address_info": {"city": "上海市"},
        "address": {"city": "上海市"}
      },
      "createdAt": "2024-12-15T10:30:00Z",
      "shippedDate": null,
      "updatedAt": "1734258600000",
      "discountRate": "0.9",
      "invoice": "!!!not-base64!!!",
      "extra": "{\\"from\\":\\"stringified\\"}",
      "tags": "single-tag",
      "headers": [{"k": "v"}]
    }
    """

    /// 缺必填字段：id 没有初始值 -> 解码抛 DecodingError.keyNotFound
    static let missingRequired = """
    {
      "status": "paid",
      "items": []
    }
    """

    /// 带包装层：用 Order.decode(atPath: "data.order", from: data) 取子树
    static let wrapped = """
    {
      "code": 0,
      "message": "ok",
      "data": {
        "order": {
          "id": "A202412150003",
          "status": "shipped",
          "delivery": "pickup",
          "items": [
            {"sku": "SKU-004", "title": "背包", "count": 1, "price": 12900}
          ],
          "customer": {
            "user_id": "U-1003",
            "name": "王五",
            "phone": 13800138002,
            "avatar": "user/c.png",
            "address": {"province": "广东省", "city": "深圳市", "detail": "南山区 2 号"}
          },
          "createdAt": "2024-12-15T11:00:00Z",
          "shippedDate": "2024-12-17",
          "updatedAt": 1734258600000,
          "discountRate": 1,
          "invoice": "aGVsbG8="
        }
      }
    }
    """
}
