# ShotKit — 让小白拍出大师构图

打开即拍。App 实时识别主体（人脸 / 人体 / 显著区域 / 地平线），自动决定**景别、焦距、曝光倾向和裁切框**，快门后按大师构图裁切成片。

当前是可运行的 v0（算法 v8），纯 SwiftUI + AVFoundation + Vision，无第三方依赖。算法清单与进度见 [docs/algorithm.md](docs/algorithm.md)。

## 已实现

| 能力 | 说明 |
|---|---|
| 实时构图分析 | Vision：人脸、15 关节姿态、显著主体、地平线 + 亮度/裁切/锐度/行剖面，约 8 fps |
| 时序稳定 | 人脸/人体框 EMA + 短暂丢失保持 + 大跳变直接切换，取景框不抖 |
| 自动景别 | 按「裁切线切到哪一节」判定全身/半身/特写，显示中英文景别 |
| 大师取景框 | 实时画出最终成片裁切框，框外压暗，所见即所得 |
| 视线留白 | 按人脸 yaw 把人放到 0.42/0.58，看向侧多留空间 |
| 地平线三分 | 行亮度剖面找地平线，放在 0.36/0.62，而不是居中 |
| 自动变焦 | 裁切过狠时先平滑拉焦距；死区 + 持续误差 + 冷却，不拉风箱 |
| 多人合影 | 全部人脸取并集构图，面积 <12% 的路人过滤，裁切不切掉任何成员 |
| 场景语义 | ImageNet 标签分流：美食/宠物/建筑/风景自动切换参数，约 2.5s 一次 |
| 性能节流 | 脸+人体每帧，姿态/显著性/地平线隔帧，分类每 20 帧 |
| 多帧曝光融合 | ±1EV 三连拍 + 平移配准 + 亮度蒙版混合（全系统滤镜），夜景/逆光可用 |
| 文字区域保护 | Vision 文本识别 + 裁切避让，切字零容忍（对标美摄） |
| 多构图方案 | 安全/冲击力特写/环境留白三变体，拍后点选保存 |
| 偏好学习 | 记录用户构图选择，主体占比自动偏移，越用越懂你 |
| 对称/引导线 | 亮度网格镜像差测对称、简化 Hough 测引导线方向，对称锁中线、引导线定锚点 |
| 黄金分割 | 0.382/0.618 进入锚点与评分候选集，环境类默认黄金分割 |
| 热状态降频 | 热状态 × 实测耗时四档策略，老机型/发热自动降采样保 60fps |
| 陀螺仪水平 | 视觉地平线缺失时用设备 roll 兑底，暗光也能端平 |
| 决定性瞬间 | 人脸质量×锐度峰值检测，⚡ 提示 + 自动抓拍开关（冷却 2.5s） |
| 相册大师构图 | 选任意旧照片 → 静态分析 → 三变体点选保存（对标美摄编辑期构图） |
| 场景模式 | 自动 / 人像 / 风景 / 街拍 / 夜景，各自一套主体占比、画幅、曝光补偿、成片风格 |
| 大师分 + 提示 | 构图/曝光/水平/锐度/贴边/关节裁切/画质损失综合评分；提示按严重度排序 |
| 参数 HUD | 实时显示快门、ISO、光圈、EV |
| 对焦与测光 | 点按对焦，捏合变焦；场景切换自动给曝光基准 |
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
  Vision/     CompositionAnalyzer：人脸/人体/姿态/显著性/地平线 + 亮度/裁切/锐度
  Director/   MasterDirector：景别、裁切、曝光、变焦、评分（纯逻辑）
  Core/       几何与算法：CropPlanner / Stabilizer / ExposureMeter / ZoomAdvisor /
              BodyPose / HorizonLocator / CompositionRules / CropMapper / PreviewGeometry
  UI/         取景 HUD、叠加层、回看、权限
ShotKitTests/ 29 个单测（稳定、测光、变焦、姿态、构图、映射、评分）
```

数据流：

```
1080p 视频帧
   → Vision（脸/人体/15 关节/显著区/地平线 + 亮度/裁切/锐度/行剖面）
   → Stabilizer（去抖/保持/场景切换复位）
   → MasterDirector（景别、裁切、视线留白、三分地平线、大师分）
   → ExposureMeter / ZoomAdvisor（限速、死区、半步逼近）
   → 相机（曝光补偿 / 平滑变焦 / 对焦）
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
- [ ] 姿态裁切线：半身/全身切换是否稳定（走路、蹲下、转身）
- [ ] 逆光：脸部提亮是否有效，且高光不爆
- [ ] 视线留白方向与 `VNFaceObservation.yaw` 符号是否一致
- [ ] 风景：地平线是否落在上/下三分线，而不是居中
- [ ] 夜景 +0.7EV 是否过曝；高光保留
- [ ] 相册写入权限、连续拍 20 张的发热与掉帧
- [ ] 前置镜头（v0 未开放）

## 路线图

**P0（做完才算能上架）**
真机校准上面的清单；按机型区分镜头策略；夜景多帧；关掉自动构图时保留手动曝光锁定。

**P1（体验护城河）**
多人构图、引导线/对称检测、决定性瞬间（微笑/睁眼/清晰度峰值）、成片前后对比、相册内非破坏编辑。

**P2（商业化）**
风格商店（胶片/电影 LUT）、订阅、App Intents / 锁屏快捷拍、Live Photo 与视频大师模式。

## 备注

- Bundle ID：`cloud.shotkit.app`（占位，上架前改）
- 部署目标：iOS 17.0，仅 iPhone 竖屏
- 所有识别与成片处理都在本机完成，不上传照片
