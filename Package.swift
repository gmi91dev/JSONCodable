// swift-tools-version: 6.1
// The swift-tools-version declares the minimum version of Swift required to build this package.

import PackageDescription
// ⚠️ 必须有这一行：`.macro` target 工厂在 CompilerPluginSupport 里，不在 PackageDescription 里。
//    缺了它会报 `type 'Array<Target>.ArrayLiteralElement' (aka 'Target') has no member 'macro'`。
import CompilerPluginSupport

let package = Package(
    name: "JSONCodable",
    platforms: [.iOS(.v13), .macOS(.v10_15)],
    products: [
        // 只有一个库：运行时 + 宏声明都在 JSONCodable 里，用户 `import JSONCodable` 一步到位。
        .library(name: "JSONCodable", targets: ["JSONCodable"]),
    ],
    dependencies: [
        // 宏插件依赖 swift-syntax。注意它是**构建期**依赖，产物不进 App。
        .package(url: "https://github.com/swiftlang/swift-syntax.git", from: "600.0.0"),
    ],
    targets: [
        // 运行时 + 宏声明（跨平台）。
        // 依赖 JSONCodableMacros 是为了让 SwiftPM 在编译本 target 及其使用者时
        // 用 -load-plugin-executable 把插件传给 swiftc。
        .target(name: "JSONCodable", dependencies: ["JSONCodableMacros"]),

        // 宏插件（host-only）：纯语法变换，**不依赖运行时**，避免循环依赖。
        // 产物是 macOS 可执行文件，由编译器在构建期加载。
        .macro(
            name: "JSONCodableMacros",
            dependencies: [
                .product(name: "SwiftSyntax", package: "swift-syntax"),
                .product(name: "SwiftSyntaxBuilder", package: "swift-syntax"),   // DeclSyntax 字符串插值
                .product(name: "SwiftSyntaxMacros", package: "swift-syntax"),
                .product(name: "SwiftCompilerPlugin", package: "swift-syntax"),   // CompilerPlugin / @main
            ]
        ),

        .testTarget(
            name: "JSONCodableTests",
            dependencies: [
                "JSONCodable",
                // 宏插件：测试要直接断言「宏展开出了什么代码」
                "JSONCodableMacros",
                .product(name: "SwiftParser", package: "swift-syntax"),
                .product(name: "SwiftSyntax", package: "swift-syntax"),
                .product(name: "SwiftSyntaxMacros", package: "swift-syntax"),
                .product(name: "SwiftSyntaxMacroExpansion", package: "swift-syntax"),
            ]
        ),
    ]
)
