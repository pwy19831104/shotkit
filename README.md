# ShotKit — 让小白拍出大师构图

打开即拍。App 实时识别主体（人脸 / 人体 / 显著区域 / 地平线），自动决定**景别、焦距、曝光倾向和裁切框**，快门后按大师构图裁切成片。

当前是可运行的 v0，纯 SwiftUI + AVFoundation + Vision，无第三方依赖。

## 已实现

| 能力 | 说明 |
|---|---|
| 实时构图分析 | Vision：人脸、人体、显著主体、地平线 + Y 平面亮度统计，约 8 fps |
| 自动景别 | 按「主体高度 / 目标占比」反推大特写→远景，显示中英文景别 |
| 大师取景框 | 实时画出最终成片裁切框，框外压暗，所见即所得 |
| 自动变焦 | 裁切过狠时先平滑拉焦距（人像最高 2.8x），再裁切；手动变焦后 6 秒不抢镜头 |
| 场景模式 | 自动 / 人像 / 风景 / 街拍 / 夜景，各自一套主体占比、画幅、曝光补偿、成片风格 |
| 大师分 + 提示 | 构图/曝光/水平/画质损失综合评分；给出「靠近一点」「手机端平」等短提示 |
| 参数 HUD | 实时显示快门、ISO、光圈、EV |
| 对焦与测光 | 点按对焦，捏合变焦，模式切换自动设置曝光补偿 |
| 成片管线 | Core Image 裁切 + 三种 look（自然 / 电影 / 黑白）→ 写入相册 |
| 回看 | 成片预览 + 画幅说明 |

## iOS 的硬边界（必须先说清）

| 想做的事 | 系统限制 | 本项目的做法 |
|---|---|---|
| 调光圈 f/1.4 / f/8 | 手机光圈物理固定 | 用景别、暗角、虚化观感模拟；不承诺真实光圈 |
| 换焦距 35/50/85mm | 每颗镜头焦距固定 | 在 0.5x / 1x / 2x / 5x 之间切镜头 + 数码变焦 |
| 改快门 / ISO | 可调，但自动曝光在多数场景更稳 | 只做曝光补偿、对焦点、后期曲线；HUD 只做展示 |
| 自动裁景别 | 裁切必然掉像素 | 先变焦把主体“喂大”，再裁；裁切面积 <55% 时提示靠近 |

所谓「大师参数」= 主体占比 + 眼睛位置 + 头顶留白 + 地平线 + 曝光倾向 + 成片调色，而不是伪造光圈值。

## 架构

```
ShotKit/
  App/        入口与装配（相机 ↔ 导演）
  Camera/     AVCaptureSession、预览层、拍照、Core Image 成片
  Vision/     CompositionAnalyzer：人脸/人体/显著性/地平线/亮度
  Director/   MasterDirector：景别、裁切、变焦、评分（纯逻辑）
  Core/       几何与规则：CropPlanner / CompositionRules / CropMapper / PreviewGeometry
  UI/         取景 HUD、叠加层、回看、权限
ShotKitTests/ 13 个单测（景别、裁切、映射、几何、评分）
```

数据流：

```
1080p 视频帧
   → Vision（主体框 / 眼睛 / 地平线 / 亮度）
   → MasterDirector（裁切框、景别、大师分、提示、变焦请求）
   → 相机（平滑变焦 / 曝光补偿 / 对焦）
   → 快门 → Core Image（裁切 + look）→ 相册
```

## 运行

```bash
xcodegen generate
xcodebuild -project ShotKit.xcodeproj -scheme ShotKit \
  -destination 'platform=iOS Simulator,name=iPhone 18 Pro' build
xcodebuild -project ShotKit.xcodeproj -scheme ShotKit \
  -destination 'platform=iOS Simulator,name=iPhone 18 Pro' test
```

真机：用 Xcode 打开 `ShotKit.xcodeproj`，选自己的 Team，插机运行。
模拟器没有相机，会显示占位页。

## 真机验收清单

- [ ] 三摄机型上 0.5/1/2/5 与 `videoZoomFactor` 对得上（`min/maxAvailableVideoZoomFactor`、`virtualDeviceSwitchOverVideoZoomFactors`）
- [ ] 照片是否全尺寸（`photoOutput.maxPhotoDimensions` 与 activeFormat 的 `supportedMaxPhotoDimensions`）
- [ ] 预览画面与 Vision 框、裁切框是否严格对齐（旋转 / 镜像）
- [ ] 人像：头顶留白约 10%，眼睛落在画面上部
- [ ] 夜景 +0.7EV 是否过曝；高光保留
- [ ] 相册写入权限、连续拍 20 张的发热与掉帧
- [ ] 前置镜头（v0 未开放）

## 路线图

**P0（做完才算能上架）**
真机校准上面的清单；按机型区分镜头策略；夜景多帧；关掉自动构图时保留手动曝光锁定。

**P1（体验护城河）**
人体姿态识别区分半身/全身；视线方向决定留白侧；引导线/对称检测；成片前后对比；相册内非破坏编辑。

**P2（商业化）**
风格商店（胶片/电影 LUT）、订阅、App Intents / 锁屏快捷拍、Live Photo 与视频大师模式。

## 备注

- Bundle ID：`cloud.shotkit.app`（占位，上架前改）
- 部署目标：iOS 17.0，仅 iPhone 竖屏
- 所有识别与成片处理都在本机完成，不上传照片
