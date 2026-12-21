# Hangline Mac

macOS 原生版的桌面晾衣绳原型，参考 [Miiiackok/Clothesline](https://github.com/Miiiackok/Clothesline) 的分层方式和交互约定实现，代码为本项目独立实现。

需要 macOS 13+。当前实现：

- 菜单栏常驻，不占 Dock；
- 监听系统截图目录，识别中英文截图名和 macOS 截图扩展属性；
- 鼠标停在屏幕右上角绳结约 0.2 秒后展开；移开约 1.5 秒后收回；
- 新截图自动挂到绳上；
- 可从访达拖入图片和普通文件；图片显示预览，普通文件显示系统图标；
- 单击卡片复制，双击打开默认应用；右键可复制、固定卡片、置前查看或取下；中键打开 Quick Look；
- 可拖到其他应用或访达；右键可从绳上取下，撤销只针对最近的显式取下；
- 「置前查看」一次只支持一张卡片，关闭预览窗口或点「放回绳上」会恢复到原来的位置；这是本次会话状态，不会跨重启保留；
- 「固定卡片」会写入 `photos.json`，重启后仍然固定；
- 展开时可滚动卡片，最多保留的 8 张都能访问；
- 菜单栏「截取屏幕」可选取区域、选取窗口或截取主显示器；窗口模式由 macOS 系统窗口选择器完成，主显示器模式只截取主显示器，不是当前屏幕或多屏拼接；快捷键为 Control + Option + T 切换绳子、Control + Option + Shift + A/F/W 截取区域/主显示器/窗口；
- 可选择挂上复制的图片、文字笔记和链接。剪贴板内容默认不读取，打开后只保存在本机 `~/Library/Application Support/HanglineMac/Clipboard`，不上传；系统标记为私密、临时、自动生成或文件 URL 的剪贴板内容会忽略；
- 可选择「悬停时放大图片」，需要在同一张图片上连续悬停 350 毫秒；
- 暂停自动收纳、保持绳子展开、打开数据目录、退出等菜单项。

## 编译运行

```bash
swift build
swift run HanglineMac
```

## 打包

```bash
scripts/package-app.sh
open dist/HanglineMac.app
```

打包脚本把 SwiftPM 中间文件写入 `macos/.build`，应用包与 zip 写入 `macos/dist`；这两个目录均被 Git 忽略。可通过 `HANGLINE_MAC_BUILD_DIR` 指定 SwiftPM scratch 目录，通过 `HANGLINE_MAC_OUTPUT_DIR` 指定应用与 zip 输出目录。脚本不会把构建产物写入源代码目录。

```text
dist/HanglineMac.app
dist/HanglineMac-macOS.zip
```

这是临时签名版本，不是 Developer ID 签名，也没有公证。首次运行如果被 macOS 拦截，请在「系统设置 → 隐私与安全性」中允许这一个应用。

## 当前限制

- 截图监听只覆盖系统截图保存目录；
- 当前先显示主屏右上角，不跟随多屏切换；
- 截图文件依赖系统先落盘，监听器会在扩展属性稍后写入时重试；
- 卡片数量上限为 8 张；仅有固定卡片时会优先保留新到卡片，暂存卡片返回原位后可能超过上限；
- 本机剪贴板副本不会随取下卡片自动删除，需自行从 Hangline 剪贴板文件夹清理；
- 当前机器只有 Command Line Tools，缺少 XCTest 模块，`swift test` 无法执行。可用纯 Swift runner 验证核心规则（不包含 `PhotoStoreTests` 的 XCTest 用例）：

  ```bash
  mkdir -p .build/standalone
  swiftc -module-cache-path .build/standalone/cache -D HANG_LINE_STANDALONE \
    Sources/HanglineMacCore/*.swift Tests/HanglineMacCoreTests/ParityChecks.swift \
    -o .build/standalone/parity-checks
  .build/standalone/parity-checks
  ```

  runner 覆盖暂存顺序与重启、撤销边界、容量、命中区域、滚动、悬停时长及剪贴板分类和复制规则；当前验证结果为 10/10。完整 XCTest 套件需在提供 XCTest 的 Xcode 环境运行。
