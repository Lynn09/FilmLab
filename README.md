# FilmLab

<img src="iOS/FilmLabCamera/Assets.xcassets/AppIcon.appiconset/FilmLab.png" width="80" alt="FilmLab 图标">

面向 iPhone 的开源胶片相机 MVP；iPad / Mac 编辑器为后续独立产品，与 iPhone 不要求同步。

## iPhone MVP

后置主摄支持实时胶片取景与曝光调整。拍摄时保留 RAW 原片，JPEG 自动存入系统 FilmLab 相册。观片台按卷浏览，支持重新印相和分享。模拟器提供 `--sample` 样张模式。预览与成片共用 Core Image 渲染路径。

用 Xcode 打开 `iOS/FilmLabCamera.xcodeproj`，选择 FilmLabCamera scheme。真机运行选择自己的开发团队，并在设备上完成开发者信任与相机授权。

内置实验预设：Portra 400、Pro 400H、Gold 200、Ektar 100、C200、Vision3 500T。拍摄页的「换卷」旁显示当前胶片与下一张幅号。轻点后可装入同款新卷，也可直接选择其他胶片开卷。重启后接着上一卷拍摄。长按观片台上的一格可分享整卷接触印样，也可选帧导出。

详见 [运行与验收](Docs/iPhone-MVP.md)、[验证记录](Docs/Validation.md)和[设计 token](Docs/DesignTokens.md)。

## 共享核心

Swift Package 支持 iOS 17 / macOS 14 起，包含编辑配方 JSON 序列化、版本和参数校验、3D .cube 解析，以及 sRGB LUT / 曝光渲染。当前 iPhone 直接使用色彩模块，不需要管理编辑配方。

```sh
swift test
```

本地沙箱测试 Core Image 时需要访问图形服务。测试缓存可指定：

```sh
CLANG_MODULE_CACHE_PATH=/private/tmp/filmlab-clang-cache \
SWIFTPM_MODULECACHE_OVERRIDE=/private/tmp/filmlab-swift-cache \
swift test --disable-sandbox --scratch-path /private/tmp/filmlab-build
```

## 胶片引擎

[spektrafilm](https://github.com/andreavolpato/spektrafilm) 是 Python 参考实现。相机 MVP 使用由它生成的 sRGB → sRGB 颜色 LUT；不声称包含完整光谱模拟、颗粒或光晕。LUT 烘焙工具是 `Tools/bake_camera_luts.py`。

iPhone 的相机输入已经过 Apple 的成像处理，仍需真机验证色彩、动态范围与预览 / 成片一致性。详细路线见 [架构](Docs/Architecture.md)。

## 许可

App 与共享核心代码：GPL-3.0-only，完整文本见 `LICENSE`。

spektrafilm by Andrea Volpato。上游 profiles 与衍生 LUT 按其独立 CC BY-SA 4.0 许可管理，随素材保留署名、来源、许可和修改记录，见 App 资源中的 `SPEKTRAFILM_LICENSE.txt`。与系统商店分发相关的条款须在正式发布前另行核对。

工程名 FilmLab 为临时名称，不暗示上游作者为本项目背书。
