# Changelog

格式参照 [Keep a Changelog](https://keepachangelog.com/zh-CN/1.1.0/)，版本号遵循 [Semantic Versioning](https://semver.org/lang/zh-CN/)。

## [Unreleased]

### Added

- `@JCCodable` 宏：生成容错的 `init(from:)` 与 `encode(to:)`、`CodingKeys`
- 容错解码：缺失 / null / 类型漂移 / 非法枚举 → 属性初始值
- 必填字段语义：无初始值的属性缺失即抛错
- 枚举零配置：`String` / `Int` 枚举、`RawRepresentable` 结构体，自动转换原始值
- `@JCFormat`：9 个内置格式（日期 / 时间戳 / 数值精度 / base64）+ `.custom(转换器)`
- 手写日期解析（固定布局），比 `ISO8601DateFormatter` 快约两个数量级
- `@JCIgnored` 字段排除；`lazy var` / 计算属性 / 静态属性自动跳过
- `@JCAlias` Key 别名，支持嵌套路径
- `didFinishMapping()` 解码后回调
- `JCAny`：任意 JSON 值，内部精确区分 int / double / bool
- `JCDiagnostics`：逐字段结构化诊断（默认关闭，零开销）
- `designatedPath`：`decode(atPath:from:)` 嵌套路径提取
- 编码便捷方法：`toJSONString` / `toJSONData` / `toDictionary`
- 自定义转换器：`JCValueTransformer` + 内置 `JCURLTransformer` / `JCDataTransformer` / `JCClosureTransformer`

### Notes

- 宏插件依赖 swift-syntax，由 SwiftPM 自动构建
