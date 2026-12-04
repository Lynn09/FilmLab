# FilmLab 设计 token

FilmLab 的视觉重点是正在取景的画面和观片台上的胶片。取景页像一台安静的相机，只有需要确认的参数发亮。观片台采用中性透射底色，让相邻底片能放在同一块背景上比较。两侧使用相同的读数规则和拇指操作位置。SwiftUI 定义见 [FilmLabDesign.swift](../iOS/FilmLabCamera/Design/FilmLabDesign.swift)。

## 颜色

所有数值为 sRGB。界面按所在环境选择语义色。取景器采用深色主题，观片台和放大镜采用浅色主题。

| 角色 | Token | 值 | 用途 |
| --- | --- | --- | --- |
| 取景底色 | `cameraSurface` | `#141618` | 相机页面和画幅之外的区域 |
| 相机面板 | `cameraPanel` | `#202428` | 曝光入口与浮层基色 |
| 相机主文字 | `cameraText` | `#F3F4F4` | 主读数、图标和快门 |
| 相机次文字 | `cameraSecondary` | `#B7BABD` | 辅助读数和等待提示 |
| 相机强调 | `cameraAccent` | `#E8BF7A` | 当前焦段、曝光变化、幅号及入卷确认 |
| 相机边线 | `cameraOutline` | 主文字 18% | 叠在取景画面上的控件边缘 |
| 取景浮层 | `finderOverlay` | 相机面板 94% | 跨明暗场景保持读数可读 |
| 选中填充 | `selectedFill` | 相机强调 16% | 拨盘的选中底 |
| 观片台 | `lightTable` | `#E4E4E4` | 底板与透光齿孔 |
| 观片按钮 | `tableControl` | `#F7F7F7` | 返回相机、关闭放大、前后帧 |
| 观片主文字 | `tableText` | `#181A1B` | 图标和主要信息 |
| 观片次文字 | `tableSecondary` | `#52565A` | 空状态和辅助说明 |
| 观片强调 | `tableAccent` | `#744810` | 印相、分享与观片台上的主操作 |
| 胶片底边 | `filmBase` | `#101010` | 观片台上的胶片底和放大镜舞台 |
| 片边印字 | `rebateInk` | `#D5A153` | 胶片型号与边码 |
| 放大镜边框 | `loupeRim` | `#2B2D2F` | 勾勒放大镜的当前一格 |

成功反馈由确认图形、已有的触觉和琥珀色共同表达。错误和删除确认使用系统语义。上述片边色用于观片界面，导出 JPEG 的片边和照片色彩由渲染核心管理。

## 字体

| 角色 | Token | 定义 |
| --- | --- | --- |
| 品牌字样 | `wordmark` | 系统无衬线，16 pt，semibold，字距 2.4 pt |
| 控件标签 | `label` | 系统 Caption，medium |
| 幅号与曝光读数 | `readout` | 系统 Caption，semibold，等宽数字 |
| 焦段拨盘读数 | `dialReadout` | 系统 Subheadline，semibold，等宽数字 |
| 系统菜单和正文 | SwiftUI 语义字号 | 跟随系统文字大小 |

胶片型号允许单行中间截断。幅号、曝光和焦距使用等宽数字，调节数值时基线和数字宽度保持稳定。图标按钮提供 VoiceOver 名称，选中选项也提供可访问性状态。

## 尺寸和节奏

| Token | 值 | 用途 |
| --- | --- | --- |
| `compact` / `inline` / `group` | 4 / 8 / 12 pt | 紧凑间距、同一组的元素、不同组的分隔 |
| `screenInset` / `panelInset` | 16 / 24 pt | 页面水平留白、独立面板留白 |
| `rollGap` | 40 pt | 分隔不同卷 |
| `minimumTarget` | 44 pt | iPhone 的常用触控目标 |
| `modeDiameter` | 54 pt | 相机和观片台的往返入口 |
| `shutterDiameter` / `shutterCore` | 74 / 60 pt | 快门外圈和内芯 |
| `panelRadius` / `loupeRadius` | 16 / 14 pt | 工具面板与放大镜 |

取景画面保持居中。胶片型号和幅号居中悬浮在上方，拨盘在下方。相机和观片台的切换按钮共享落点，快门居于底栏中央。观片台以相邻连片和卷间距分组。胶片画幅、齿孔和片边的物理尺寸来自 FilmLabCore。

## 动效和状态

| Token | 表现 |
| --- | --- |
| `press` | 90 ms 触控反馈 |
| `control` | 150 ms 展开和收起，亦用于简化状态切换 |
| `fade` | 180 ms 渐隐 |
| `stage` | 0.48 s 响应值的弹簧，用于相机与观片台切换 |
| `loupeEnter` / `loupeExit` | 0.48 / 0.40 s 响应值的弹簧，用于放大镜出入 |
| `shutterHit` / `shutterRelease` | 35 / 160 ms 的曝光反馈 |
| `insertFeedback` | 入卷确认停留 1 s |

开启「减少动态效果」时，页面切换使用短淡入淡出，拨盘取消位移动画，快门反馈取消缩放并降低遮光强度。待拍、拍摄中、入卷确认、曝光预览和已应用印相各自沿用现有操作状态。

iPad 和 macOS 的编辑器可以复用颜色角色、数字排版与胶片视觉。工具栏布局、指针反馈、键盘焦点和面板尺寸按编辑场景定义。当前 SwiftUI 接入覆盖 iPhone 的相机、焦段拨盘、观片台和放大镜。
