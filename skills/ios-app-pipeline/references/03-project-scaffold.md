# 阶段 2 · 工程骨架与代码

## 一、工程用 XcodeGen 描述，不提交 .xcodeproj

`.xcodeproj` 是二进制式 plist 大杂烩，多人/多次生成必冲突。仓库里只留 `project.yml`，CI 每次 `xcodegen generate`。

```bash
brew install xcodegen          # 本机
xcodegen generate              # 产出 MyApp.xcodeproj
```

`project.yml` 关键项（完整模板见 `assets/project.yml.tmpl`）：

| 配置 | 值 | 原因 |
|---|---|---|
| `SWIFT_VERSION` | `5.0` | Swift 6 严格并发会让 `actor`/闭包到处报错，自用项目不值得 |
| `SWIFT_STRICT_CONCURRENCY` | `minimal` | 同上 |
| `DEPLOYMENT_TARGET` | 按需求，默认 16.0 | 覆盖绝大多数在用设备 |
| `CODE_SIGNING_ALLOWED` | `NO` | 无签名构建，TrollStore 自己签 |
| `ONLY_ACTIVE_ARCH` | `NO` + `ARCHS=arm64` | CI 上默认只编当前架构，会缺 arm64 |
| `TARGETED_DEVICE_FAMILY` | `1` | 只做 iPhone，省掉 iPad 适配 |
| `ENABLE_USER_SCRIPT_SANDBOXING` | `NO` | 否则脚本阶段读不到源码树 |

**Info.plist 用 YAML 内联写**（`targets.<name>.info.properties`），不手维护 plist 文件。生成的 plist 加进 `.gitignore`。

常用键：

```yaml
CFBundleDisplayName: 我的应用
UILaunchScreen: { UIColorName: "" }        # 没有它 iPhone 上会是黑边/兼容模式
UISupportedInterfaceOrientations: [UIInterfaceOrientationPortrait]
UIRequiresFullScreen: true
ITSAppUsesNonExemptEncryption: false       # 上架才需要，自用无害
UIFileSharingEnabled: false                # 沙盒内容不出现在「文件」App
LSSupportsOpeningDocumentsInPlace: false
```

隐私类 App 还要：`NSPhotoLibraryUsageDescription` 只写「本 App 不需要访问相册」这类说明，或者干脆不写——只要不用 `PHPhotoLibrary`，系统就不会弹权限。

## 二、目录分层

多 App 仓库（推荐）与单 App 仓库的差别只在最外层：

```
repo/
  apps/
    MyApp/
      app.json            元数据：displayName / bundleId / minIOS / scheme
      project.yml
      MyApp/              App 入口、Core、UI、Resources
      Packaging/          entitlements.plist
      Vendor/             需要编译进包的 C 源码
      tools/              桌面端辅助脚本
      docs/               界面设计稿
  .github/workflows/      共享构建 + 每个 App 一个入口（必须在仓库根）
```

App 内部固定四层：

```
MyApp/
  App/        入口、全局状态（@StateObject）、根路由
  Core/       纯逻辑：存储、加密、格式、导入导出（尽量不 import UIKit）
  UI/         一屏一文件，View + 局部状态
  Resources/  Assets.xcassets
```

约定：

- `Core` 里放 `actor`，所有磁盘/加密操作在 actor 内串行，UI 只 `await`
- `UI` 用 `@MainActor` 的 `ObservableObject` 持有 `AppModel`
- 错误统一一个 `enum XxxError: LocalizedError`，`errorDescription` 直接给中文文案，UI 层不做字符串拼装
- 一个文件不超过 400 行；超了就是职责没拆开

## 三、iOS 16 的 API 红线

写代码时手很顺就会用到 17+ 的 API，CI 才报错。常见：

| 不能用（17+） | iOS 16 替代 |
|---|---|
| `ContentUnavailableView` | 自己写 VStack(图标+标题+说明+按钮) |
| `.scrollTargetBehavior(.paging)` | `TabView(.page)` 或手写 offset |
| `.onChange(of:) { old, new in }` | `.onChange(of:) { new in }` |
| `Observation` 框架 `@Observable` | `ObservableObject` + `@Published` |
| `.symbolEffect` | 手写 `.scaleEffect` 动画 |
| `ScrollView(.horizontal)` + `.scrollClipDisabled()` | 保留默认裁剪 |

`NavigationStack`、`PhotosPicker`、`.fileImporter`、`ShareLink` 都是 16 可用的，放心用。

## 四、TrollStore 需要的 entitlements

`Packaging/entitlements.plist`（模板已含）：

```xml
<key>platform-application</key><true/>
<key>com.apple.private.security.no-container</key><true/>
<key>com.apple.private.skip-library-validation</key><true/>
<key>get-task-allow</key><true/>
```

`ldid -S Packaging/entitlements.plist Payload/MyApp.app/MyApp` 打伪签名。缺 `platform-application` 时，部分系统私有目录访问会被拒。

> 这些 entitlement 只有越狱级签名环境（TrollStore）认。要上架时必须全部删掉。

## 五、编译期高频坑

按踩坑频率排序：

1. **`let` 常量传 `inout`** —— `CryptoBox.wipe(&plain)` 而 `plain` 是 `let`。改成 `var`。这类错误 `swiftc -typecheck` 一秒就能抓出来。
2. **`memset_s` 只有 Darwin 有** —— Linux 侧 typecheck 用 `base.initializeMemory(as: UInt8.self, repeating: 0, count:)`。
3. **`attrs[.protectionKey] as? FileProtectionType` 永远失败** —— 它实际是 `String`，要 `as? String` 再和 `FileProtectionType.complete.rawValue` 比。
4. **actor 里访问 `@MainActor` 属性** —— 加 `await MainActor.run {}`，或把该属性挪进 actor。
5. **`PhotosPickerItem.loadTransferable` 返回可选** —— 必须 `guard let data = try await item.loadTransferable(type: Data.self)`。
6. **C 代码混编** —— 桥接头里 `#include`，`HEADER_SEARCH_PATHS` 指向 include 目录，`OTHER_CFLAGS` 传宏。
7. **SwiftUI `List` 里放自定义背景** —— iOS 16 要 `.scrollContentBackground(.hidden)` 才生效。

推 CI 之前，先在本地把纯逻辑层过一遍类型检查：

```bash
bash scripts/typecheck_core.sh MyApp/Core/*.swift
```

它会给 `CryptoKit` 造一个 stub 模块，并自动跳过 `import UIKit/SwiftUI/Security` 的文件。**目的是把「低级编译错误」挡在 CI 之外**，不是替代真机构建。

## 六、第三方依赖

能不加就不加。SPM 依赖会让 CI 多一次网络解析，且版本漂移会让「昨天能编今天不能」。必须用时锁 `.upToNextMinor`，并把 `Package.resolved` 提交。

C 源码（如加密库）直接放 `Vendor/`，在 `project.yml` 的 `sources` 里加一行路径，比 SPM 稳。

## 七、无网络 App 的自证

如果需求写了「不联网」，不要只在文档里说。检查：

```bash
grep -rn "URLSession\|URLRequest\|NWConnection\|WKWebView" MyApp/ || echo "clean"
```

并在 Info.plist 里不声明任何 `NSAppTransportSecurity` 例外。真机上开飞行模式跑一遍全流程。

## 八、文件选择器的安全作用域（高频坑）

`.fileImporter` / `UIDocumentPickerViewController` 给的 URL 是 **security-scoped**：权限只在回调执行期间有效，而且 iCloud 上的文件此时可能还没下载到本机。

**错误写法**（会在点提交时炸）：

```swift
case .success(let urls):
    for url in urls {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        picked.append(Picked(url: url, size: ...))   // 只存了 URL
    }
// 之后在另一个异步任务里再 startAccessing → 权限已失效
```

报错是 `NSFileReadNoPermissionError`（257），系统文案「文件不能被打开，因为你没有权限去查看它」。iCloud 未下载的文件也会撞同一个错误。

**正确写法**：选完立刻复制进沙盒，之后一切基于副本。

```swift
NSFileCoordinator().coordinate(readingItemAt: url, options: [], error: &coordError) { readable in
    let data = try Data(contentsOf: readable)          // coordinate 会触发 iCloud 下载
    try data.write(to: sandboxCopy, options: [.atomic])
}
```

三条配套规则：

1. **放到后台线程**（`Task.detached`）。iCloud 文件下载可能几十秒，同步读会把界面卡死。
2. **副本用完要删**：提交成功、移除单个文件、关闭页面、重新挑选，四个时机都要清；`static let` 目录在首次访问时顺手清空上次残留。
3. **错误要翻译**：把 257 映射成「文件在 iCloud 上，先在『文件』里下载到本机」，不要把系统英文/生硬文案直接抛给用户。

同样的坑也适用于 `UIDocumentPickerViewController`、拖拽进 App 的文件、以及「用其他 App 打开」传入的 URL。

## 九、自绘导航栏与系统导航栏（高频坑）

用 `NavigationStack` + 自绘 `PVNavBar` 时，若只在根视图写 `.toolbar(.hidden, for: .navigationBar)`，
**push 出来的每个二级页仍会显示系统返回按钮**，与自绘返回叠成两层。

正确做法是在 `navigationDestination` 的出口统一包一层：

```swift
private func destination(_ route: Route) -> some View {
    routeContent(route)
        .navigationBarBackButtonHidden(true)
        .toolbar(.hidden, for: .navigationBar)
}
```

iOS 18/26 上系统返回可能变成一个悬浮小圆钮，肉眼更容易误认为「页面自带返回」，别被表象骗了。

## 十、PHPicker 读取失败（高频坑）

`provider.loadFileRepresentation(forTypeIdentifier: UTType.image.identifier)` 在真机上经常直接失败：
provider 只保证具体类型（`public.heic` / `public.jpeg`），对抽象类型不保证。表现就是
「选了图，提示未能读取所选照片」。

三级兜底，缺一不可：

1. 遍历 `provider.registeredTypeIdentifiers` 里 conform 到 `.image` 的**具体类型**，逐个试文件表示；
2. 仍失败则对这些类型试 `loadDataRepresentation`，自己写 tmp；
3. 最后 `loadObject(ofClass: UIImage.self)` 解码后转 JPEG（截图、第三方 App 生成的图常只支持这条）。

配套规则：

- **每张都要有超时**（20–25s）。iCloud 未下载完时系统回调可能永远不来，`withCheckedContinuation`
  会一直挂着，界面卡在「准备中」。用 `DispatchWorkItem` + 只执行一次的续体守卫。
- **并发抓取**（3–4 张并发），iCloud 场景比串行快数倍。
- **单张失败不能让整批回滚**：入库循环里逐张 `do/catch`，记录失败数，结果页告知「另有 N 张没能导入」，
  并提示多半是 iCloud 未下载完。

## 十一、全屏图片查看器的两个常用手势

- **下滑退出**：直接给分页 `UIScrollView` 的 `panGestureRecognizer` 加一个 target（不要另建手势，
  否则会被滚动视图吞掉）。前 10–18pt 判定主轴：水平就让给翻页，垂直向下才接管；位移超过约 120pt
  或速度超过 900pt/s 关闭，否则弹回。放大状态（`zoomScale > 1`）和双指缩放中必须直接返回，
  否则会和「放大后平移」抢手势。老页面要按 id 重建，否则删除后索引前移会串图。

**隐藏导航栏会连带禁用左滑返回。** `interactivePopGestureRecognizer` 的手势代理是导航控制器自己，
它在「没有返回按钮 / 正在转场 / 栈深为 1」时会把 `isEnabled` 置 false。恢复办法：

```swift
final class PopDelegate: NSObject, UIGestureRecognizerDelegate {
    static let shared = PopDelegate()
    weak var navigation: UINavigationController?
    func gestureRecognizerShouldBegin(_ g: UIGestureRecognizer) -> Bool {
        (navigation?.viewControllers.count ?? 0) > 1   // 根页面绝不放行，否则会卡死
    }
}
// 在每个页面 appear 后（DispatchQueue.main.async）执行：
nav.interactivePopGestureRecognizer?.delegate = PopDelegate.shared
nav.interactivePopGestureRecognizer?.isEnabled = true
```

三个细节：代理要**单例持有**（delegate 是 weak，页面销毁后变 nil，回到根页面就可能误触发）；
转场中（`transitionCoordinator != nil`）不要改 `isEnabled`；转场结束后 0.3–0.4s 再补装一次，
因为系统有时会在动画收尾时按自己的规则重新关掉。

**下滑退出的手感**：图片 1:1 跟手、不做阻尼，阈值压到 60pt / 400pt·s⁻¹；松手后**不要再自己播一段
滑出动画**，直接交给 `dismiss()`——否则「图片下滑」和「页面下滑」会叠成两次位移，观感很拖沓。
