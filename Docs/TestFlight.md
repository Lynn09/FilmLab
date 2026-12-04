# FilmLab 内部测试

首个版本为 **0.1.0 (1)**，iPhone 构建，最低 iOS 17。App Store Connect 记录应使用与归档一致的 Bundle ID：`org.filmlab.camera.mvp`。版本号和构建号定义在 `iOS/project.yml` 和 Xcode 项目中。

在 Xcode 的 Settings → Apple Accounts 中登录有 App Store Connect 权限的开发者账号。在项目的 Signing & Capabilities 里选择该团队，在真机或 Any iOS Device 目标下执行 Product → Archive。

在 Organizer 选中归档，点击 Distribute App → TestFlight Internal Only。若 Xcode 没有提供创建 App 记录的选项，先在 [App Store Connect](https://appstoreconnect.apple.com/apps) 创建 iOS App 记录，并选中相同的 Bundle ID。

Apple 处理完成后，在该 App 的 TestFlight 标签中把构建加入内部测试组。此流程不会打开公开链接或提交 App Store 审核。

已经归档时，也可以用仓库里的内部测试配置上传：

```sh
xcodebuild -exportArchive \
  -archivePath /path/to/FilmLab.xcarchive \
  -exportPath /tmp/FilmLabTestFlight \
  -exportOptionsPlist iOS/TestFlightInternal.plist \
  -allowProvisioningUpdates
```

上传配置启用了 Xcode 管理构建号。发布新版本前，在 App Store Connect 核对实际收到的构建号。
