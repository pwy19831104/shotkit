# 算法优化列表

手机摄影的「大师感」可以拆成 6 个可计算量：**主体位置、景别/裁切线、视线留白、地平线、曝光（脸/高光）、清晰度**。
本文件按优先级列出优化项；全部在本机逐帧计算，纯逻辑部分都有单测。

## 状态总表

| # | 优化项 | 解决的问题 | 状态 |
|---|---|---|---|
| A1 | 时序稳定 | 人脸框/裁切框抖动、分数闪烁 | ✅ v2 |
| A2 | 主体加权测光 | 逆光脸黑、高光爆掉、EV 呼吸 | ✅ v2 |
| A3 | 变焦收敛 | 镜头拉风箱、过冲、来回切镜头 | ✅ v2 |
| A4 | 姿态景别 | 只按框大小猜景别，切在膝盖上 | ✅ v2 |
| A5 | 视线留白 | 主体永远居中，画面没有呼吸 | ✅ v2 |
| A6 | 地平线构图 | 只测倾角不测位置，地平线居中 | ✅ v2 |
| A7 | 评分重构 | 分数虚高、无法指导用户改进 | ✅ v2 |
| A8 | 多人构图 | 只选最大脸，容易裁掉第二个人 | ✅ v3 |
| A9 | 引导线/对称 | 建筑、街道缺构图约束 | ✅ v6 |
| A10 | 多帧曝光融合 | 大光比单帧必丢一头 | ✅ v4 |
| A11 | 场景语义 | 只有「有没有人」，分不清食物/宠物/建筑 | ✅ v3 |
| A12 | 端侧风格模型 | 三种固定 look，缺风格上限 | 待做 |
| A13 | 性能自适应 | 5 个 Vision 请求全速跑，老机型发热 | ✅ v7 |
| A14 | 陀螺仪水平 | 只靠视觉地平线，暗光不稳 | ✅ v7 |
| A15 | 决定性瞬间 | 快门时机靠人，错过表情峰值 | ✅ v7 |
| A16 | 文字区域保护 | 裁切会切到招牌/字幕，美摄「零容忍」项 | ✅ v5 |
| A17 | 多构图方案 | 强制单一裁切，用户无选择权 | ✅ v5 |
| A18 | 偏好学习 | 构图参数固定，不懂用户审美 | ✅ v5 |
| A19 | 相册照片大师构图 | 只能拍时构图，旧照片无法增值 | ✅ v8 |
| B1 | 生命周期状态机 | 零散布尔值管理会话，迁移不幂等 | ✅ v9 |
| B2 | desired/applied 分离 | 会话未就绪时变焦/曝光被静默丢弃 | ✅ v9 |
| B4 | 分析帧新鲜度 | 快门用过期分析帧，构图框与画面错位 | ✅ v9 |
| B5 | 会话中断恢复 | 来电/切后台后变焦、曝光状态丢失 | ✅ v9 |
| B6 | 设备分级门控 | HDR 不看设备，老机型会卡 | ✅ v10 |
| C1 | 相册批量 | 只能一张张处理旧照片 | ✅ v11 |
| C2 | 成片前后对比 | 看不到大师改了什么 | ✅ v11 |
| C3 | 横屏照片 | 静态分析只支持竖图，横图变形 | ✅ v12 |
| C4 | 风格 look 扩展 | 只有 3 种风格，选择器不暴露 | ✅ v12 |
| C5 | 非破坏编辑 | 成片一次性，不能重构图 | ✅ v13 |
| C6 | 前后镜头+闪光灯 | 只有后置、无闪光控制 | ✅ v14 |
| C7 | 真机自检页 | 验收靠肉眼看，无诊断工具 | ✅ v14 |
| D1 | 导演全链路测试 | 核心导演模块无直接测试 | ✅ v15 |
| E1 | 构图教学点评 | 大师怎么裁的不解释，小白学不会 | ✅ v16 |
| E2 | 批量入库闭环 | 批量成片不入作品库，不能重构图 | ✅ v16 |
| E3 | UI 冒烟测试 | 0 个 UI 测试，启动/权限流无回归保护 | ✅ v17 |
| E4 | AE/AF 锁定 | 长按不能锁曝光，逆光/背光场景漂移 | ✅ v18 |
| E5 | 一键保存全部变体 | 三变体要点选三次，效率低 | ✅ v19 |
| E6 | 性能基准测试 | 算法耗时无回归观测 | ✅ v19 |
| E7 | CI + 覆盖率门禁 | 无自动化测试，推送无回归保护 | ✅ v20 |
| E8 | 批量 look + 自检页分享 | 批量页风格固定；验收信息不可导出 | ✅ v21 |
| E9 | 连拍队列 | 拍摄中按快门被静默丢弃 | ✅ v22 |
| E10 | 作品库容量管理 | 作品库无界增长，存储压力 | ✅ v23 |
| E11 | 算法性能测试补齐 | 只有 2 个模块有吞吐基准 | ✅ v24 |
| E12 | 能力位掩码 | Vision 请求全跑，无按场景裁剪 | ✅ v26 |
| E14 | 人脸遮挡降级 | 遮脸时构图用残缺人脸框 | ✅ v26 |
| E23 | 节流+跟踪门控 | BoxTracker 无决策接入点；检测节流与跟踪未联动 | ✅ v34 |
| E24 | 机型分档 | 只有热状态自适应；无按机型镜头/性能策略 | ✅ v35 |
| E25 | 手动曝光锁保留 | AE/AF 锁无「关自动构图仍保留」语义 | ✅ v35 |
| E26 | 微笑/睁眼瞬间 | 决定性瞬间只有锐度峰值；无表情信号 | ✅ v35 |
| E27 | Pro 权益单一数据源 | 付费墙/门控无统一数据源 | ✅ v36 |
| E28 | LUT 解析管线 | 风格商店无 .cube 加载能力 | ✅ v36 |
| E29 | App Intents 骨架 | 无锁屏/快捷指令入口 | ✅ v36 |
| E30 | 视频大师决策层 | 视频模式无曝光缓动/切镜时机/节奏建议 | ✅ v37 |
| E31 | 接线层：机型/锁/商店/付费墙 | 算法层完成但未接入相机与 UI | ✅ v38 |
| E32 | 视频录制接线 | VideoDirector 无录制驱动与 UI 入口 | ✅ v39 |
| E33 | CropMapper 不变形验证 | 纵横比补偿无数学验证；变形根因不明 | ✅ v40 |
| E34 | 静物裁切保守化 | food/pet 特写裁切最大放大 3.3 倍，细节损失 | ✅ v41 |
| E35 | 横拍方向修复 | orientation 恒竖假设，横拍成片拉伸扭曲 | ✅ v42 |
| E36 | 竖拍转正宽高修复 | normalized 画布不交换宽高，竖拍横向拉伸 | ✅ v43 |
| E37 | 转正尺寸彻底修复 | v43 启发式仍依赖 cgImage 方向假设，HEIC 路径双重旋转 | ✅ v44 |
| E38 | 水平仪平滑 | 10Hz 采样无滤波，陀螺仪水平仪跳动滞后 | ✅ v45 |
| E39 | 模式条可见性 | 模式条被 Spacer 挤压只露「自动/人像」，用户找不到风景 | ✅ v46 |
| E40 | 清晰度专项 | 锐化太弱/缺失；HDR 触发太严，普通场景无多帧降噪 | ✅ v47 |
| E41 | 裁切后上采样 | 裁切成片直接输出裁切分辨率，无数码放大管线 | ✅ v48 |
| E42 | 始终多帧合成 | HDR 按场景触发，普通场景单帧噪点大（对比 SmartHDR） | ✅ v49 |
| E43 | 专业化升级批次 1 | 三目标差距：对焦/调色/角度指导未达专业水准 | ✅ v50 |
| E44 | 专业化升级批次 2 | 无大师 LUT；无脸场景曝光不收敛；曝光决策无文案 | ✅ v51 |
| E45 | 真机反馈修复 | 变体差距不明显；锐化/LUT 渲染痕迹 | ✅ v52 |
| E46 | 评分制构图 | 构图是单一规则链，非多因素权衡 | ✅ v53 |
| E47 | 能力升级批次 | 地平线未入评分制；瞬间无手抖抑制 | ✅ v54 |
| E48 | 跟踪稳定接入 | BoxTracker 引擎就绪但未接入分析管线 | ✅ v55 |
| E49 | 48MP 输出 | 15/16 Pro 高分辨率硬件潜力未用 | ✅ v56 |
| E50 | 自动抓拍修复 | 触发阈值过严，开启后无反应 | ✅ v57 |
| E51 | 边缘感知锐化 | 强边缘锐化过冲（专家报告 007 halo） | ✅ v58 |
| E52 | 融合门控+大光比曝光 | 融合无质量门控；隔窗大光比高光无豁免 | ✅ v59 |
| E53 | 遮挡启发式+实时警告 | 无遮挡估计；无拍摄端警告 | ✅ v60 |
| E54 | 质检+EXIF+回归 | 无成片质检；保存丢 EXIF；无回归测试 | ✅ v61 |
| E55 | 画幅决策+色彩统一 | 画幅静态表；无色彩空间声明；无噪声感知降噪 | ✅ v62 |
| E56 | 二轮评估修复 | 玻璃反射无检测；白平衡无温限；雾灰无增强 | ✅ v63 |
| E57 | 二轮评估 P1 | 主体贴边裁切；高瘦主体画幅一刀切 | ✅ v64 |
| E58 | 受控反射柔化 | 偏振模拟/受控去反光未落地（仅检测） | ✅ v65 |
| E59 | 指标快照采集 | 客观 gate 指标集缺失，无法配对回归 | ✅ v66 |
| E60 | 缺口接线批次 1 | 手抖抑制空转；roll/halo 指标占位 | ✅ v67 |
| E61 | 缺口接线批次 2 | 表情地标空转；TrackingGate 空转 | ✅ v68 |
| E62 | 融合旋转配准 | align 仅平移，手持连拍旋转鬼影 | ✅ v69 |
| E63 | 清晰度结构性修复 | 48MP 形同虚设；融合软化无门控；USM 半径固定；8bit 管线 | ✅ v70 |
| E64 | 人像几何保真回归 | 拉伸疑云需实证 | ✅ v71 |
| E65 | 高光恢复语义反转 | 高光越爆越不恢复→整墙吹爆；亮场景 boost 对比度 | ✅ v72 |
| E66 | 阴影感知降噪 | 降噪只看平均亮度，漏掉亮墙+暗钢琴暗部噪点 | ✅ v73 |
| E67 | 卡快门+引导不稳定 | 48MP 包围曝光不支持回调永不到来；候选逐帧横跳；角度建议无上限 | ✅ v74 |
| E68 | 亮房间 48MP 路由 | shadowClipping<0.15 误判亮房间+黑钢琴为需降噪→12MP→偏软 | ✅ v75 |
| E69 | 横屏 UI 支持 | App 锁竖屏+预览固定 90°，横拍提示仍竖拍排列 | ✅ v76 |
| E70 | 距离提示卡死+裁切框半暗 | 距离提示用裁切后 fill 被自动构图归一→卡死；框外压暗过重 | ✅ v77 |
| E71 | Code review bug 修复 | Lanczos 强解包；bracket 状态三队列数据竞争 | ✅ v78 |
| E13 | 检测+跟踪混合 | 全量检测每帧跑；无帧间跟踪短帧框 | ✅ v33 |
| E15 | 场景参数表 | 参数硬编码，不可读不可调 | ✅ v26 |
| E16 | 成片分享 | 拍完只能存相册，无分享闭环 | ✅ v27 |
| E17 | 拍摄统计 | 无使用数据，验收/调优无依据 | ✅ v27 |
| E18 | 批量点评+耗时+清零 | 批量页无点评；耗时不可见；统计不可清零 | ✅ v28 |
| E19 | 取景教学+保存反馈 | 拍前不解释构图；保存失败静默 | ✅ v29 |
| E20 | 隐私清单+新手引导 | 缺上架必需的隐私清单；首次启动无引导 | ✅ v30 |
| E21 | App 图标+版本 1.0 | 无图标资源；版本号 0.1.0 | ✅ v31 |
| E22 | look 说明+验收预期值 | look 条只有名字无说明；验收无量化判据 | ✅ v32 |

---

## A1 时序稳定 ✅

- **问题**：Vision 在 8fps 下的人脸框有 1–3% 抖动；裁切框、大师分跟着闪；主体短暂丢失时构图会跳回全景。
- **方案**：
  - 人脸/人体框 EMA（α=0.32 / 0.26），IoU < 0.05 视为新主体直接切换（不拖影）。
  - 丢失后保持 3 帧（≈0.4s），避免眨眼/转头导致构图崩。
  - 地平线、亮度、脸亮度分别做限幅平滑，突变超阈值直接 snap。
  - 裁切框只平滑「中心 + 高度」，宽度按画幅反算，保证 4:5 永不变形；位移 > 0.20 直接切新框。
- **测试**：`StabilizerTests`（抖动收敛、大跳变 snap、短暂丢失保持、裁切比例）。
- **效果**：取景框从「跟手但有毛刺」变成「像云台一样跟着人」。

## A2 主体加权测光 ✅

- **问题**：iPhone 全局测光在逆光/白墙前会把脸压暗；只加固定 EV 会让夜景死黑或高光爆。
- **方案**：
  - 在 Y 平面按人脸 ROI 算平均亮度（竖屏归一化 → 传感器横屏：`x_b=y_u, y_b=1-x_u-w_u`）。
  - 目标亮度按场景：人像/自动 0.52、风景 0.46、街拍 0.48、夜景 0.42。
  - 脸部低于目标就提亮，高光裁切 >4% 反向压 EV；夜景额外照顾暗部。
  - 死区 0.12EV、限速 1.2s、每次只走 55%，避免画面呼吸。
- **测试**：`ExposureMeterTests`（暗脸提亮、限速、高光压暗）。
- **效果**：逆光人像先保脸，再保高光，不会来回抽。

## A3 变焦收敛 ✅

- **问题**：旧逻辑「裁切面积小就拉焦距」会过冲、反复拉、和用户抢镜头。
- **方案**：
  - `log(desired/current)` 误差死区 0.10（≈10%）。
  - 同方向连续 0.35s 才动作；拉远更谨慎（0.8s）。
  - 冷却 1.2s（拉近）/ 3.0s（拉远）；单步最多 1.35×，避免一帧跳档。
  - 置信度 <0.35 不动作；用户手动变焦后 6 秒完全让位。
- **测试**：`ZoomAdvisorTests`（死区、持续误差单步、冷却、低置信度）。
- **效果**：变焦像摄影师在慢慢推，而不是马达在找焦点。

## A4 姿态景别 ✅

- **问题**：只用人体框高度判景别，蹲下/裁腿/背身都会误判；裁切线经常压在膝盖上。
- **方案**：
  - Vision 15 个人体关节，求关节包围盒（补头发/脚底），双踝可见才算全身。
  - 景别改由「画面从哪儿切开身体」决定：踝→全身、膝/髋→中景、肩→半身，否则回退到脸占比。
  - 新增「关节裁切距离」：裁切线离最近关节 <1.5% 记为切在关节上，扣分并提示。
  - 整身可见且画面装得下（高度 0.32–0.72）时优先全身构图，不硬切半身。
- **测试**：`CompositionIntelligenceTests`（全身保留脚、裁切线景别、关节距离）。
- **效果**：景别标签与成片真正一致，裁切不再「切在关节」。

## A5 视线留白 ✅

- **问题**：人像永远居中，脸看向哪边都没有留白，画面显得堵。
- **方案**：
  - 用 `VNFaceObservation.yaw` 判断视线；|yaw| > 0.22rad（约 13°）时，主体放到 0.42/0.58 位置，看向侧留空间。
  - 主体贴裁切框边缘（<1.2%）标记 `edgeClipped`，提示退半步并扣分。
- **测试**：`testGazeLeavesRoomOnLookingSide`。
- **注意**：yaw 正负与画面左右方向的对应关系需真机确认；若反了，只改一行 anchor 映射。

## A6 地平线构图 ✅

- **问题**：Vision 只给倾角，不给高度；风景照最容易犯的错是地平线放正中。
- **方案**：
  - 把传感器画面按「竖屏行方向」切成 48 档，算每行平均亮度，取最大梯度行作为地平线，置信度 >0.35 才采用。
  - 风景裁切时把地平线放到 0.36（多留地面）或 0.62（多留天空），依据显著区域在天空还是地面决定。
  - 位置做限幅平滑与边界 clamp，避免跳出画面。
- **测试**：`testHorizonDetectorFindsRow`、`testHorizonPlacedOffCenterInLandscapeCrop`。
- **注意**：纯亮度梯度对「天空/地面」有效，对墙面/桌面会误判，已有置信度门槛兜底。

## A7 评分重构 ✅

- **问题**：旧分数只看裁切框自身，几乎永远 90+，用户不知道改哪儿。
- **方案**：分数 = 以下分项加权，缺项自动归一化：
  - 主体占比（26%）、头顶留白（16%）、眼睛位置/三分（14%）
  - 曝光（18%，脸亮度优先 + 高光/暗部裁切扣分）
  - 关节裁切（8%）、地平线（10%）、锐度（4%）、贴边（4%）、分辨率损失（4%）
  - 提示按严重度排序，只显示前 2 条；可执行（靠近/端平/拿稳/退半步）。
- **测试**：`testFaceToneAndSharpnessLowerScore`。
- **效果**：分数能区分「能拍」和「值得拍」，并给出下一步动作。

---

## B 批：相机生命周期健壮性（对标美摄 SDK 接入工程模式）✅

审查美摄 NveEffectKit 接入包（SKILL.md + 工程模板）后落地四个工程模式：

- **B1 显式生命周期状态机**：`idle→requestingPermission→configuring→running↔interrupted→stopped`，非法迁移返回 nil（幂等）。CameraSession 弃用零散布尔值，中断通知驱动迁移。
- **B2 desired/applied 分离**：`LatestValueControls`（每键一个槽位的最新值队列，对标美摄 LatestValueQueue）——会话未就绪时变焦/曝光写入 pending，就绪后 drain 回放。
- **B4 分析帧新鲜度**：`FrameAnalysis.capturedAt` + 150ms 阈值（对标美摄 100ms 配对上限，按 8fps 放宽）。快门/自动捕捉时分析帧过期就用原图拍摄，不套错位构图框。
- **B5 中断恢复**：监听 `AVCaptureSessionWasInterrupted/InterruptionEnded`，恢复后回放 pending 控件状态。

测试：`CameraLifecycleTests`（合法/非法/幂等迁移）、`LatestValueControlsTests`（最新值胜出、drain 清空）、`FrameFreshnessTests`（阈值边界、缺失时间戳）。

**注意**：中断恢复需真机验证（模拟器不触发 AVCaptureSession 中断）。

## 下一批（v79）

1. **真机验收**：用自检页（含分享导出 + 使用统计 + 处理耗时 + 机型档位/策略表 + 最近拍摄指标）+ README 验收清单（已含预期值）上真机验证 A1-E71。
2. **性能基准**：旧机型帧率/发热实测，调 AnalysisThrottle 参数（模拟器基线已在 v24 就位）。

---

## E71 Code review bug 修复 ✅

全面 code review（78 个 Swift 文件）。代码整体防御化良好：数组访问均有守卫、除法均为常量、无 main.sync 死锁、26 处 weak self 捕获。确认并修复两个真实 bug：

1. **Lanczos 强解包**：`PhotoProcessor` 的 `CIFilter(name: "CILanczosScaleTransform")!` → guard let（全项目唯一不一致的强解包；CameraPreview 的 `as!` 有 layerClass 保证，安全）。
2. **bracket 数据竞争**：`bracketPhotos/bracketTotal/pendingRequest` 被 sessionQueue（beginCapture）+ photo 回调队列（didFinishProcessingPhoto）+ main（看门狗）三处无同步访问 → 统一串行到 sessionQueue（photo 回调包 sessionQueue.async，看门狗复位 dispatch 到 sessionQueue）。
- 345 测试全绿。


## E70 距离提示卡死 + 裁切框半暗 ✅

用户反馈两个体验问题：

1. **「让我后退，后退了没变化」**：距离提示用 `fill = subject/crop`，而自动裁切+自动变焦会把 fill 归一到 target——用户后退/前进被补偿，提示卡死。修复：距离提示**只在裁切被钳制时触发**（cropAtMax ≥0.97×visible / cropAtMin ≤0.55×visible）——自动构图无法补偿时用户才真需移动；移动后裁切解除钳制→提示正确清除。
2. **裁切框切上半/下半、半暗半亮**：框外压暗 0.42 过重。修复：0.42 → 0.25，压暗引导更柔和。
- 1 个单测（钳制才提示后退），344 → 345。


## E69 横屏 UI 支持 ✅

- **问题**（用户反馈：横拍时各种提示还是竖拍排列）：`UISupportedInterfaceOrientations` 只有 Portrait（界面锁竖屏）+ 预览连接固定 `videoRotationAngle = 90`。
- **修复**：启用 LandscapeLeft/Right；`CameraPolicy.videoRotationAngle(for:)` 界面方向→旋转角映射（portrait 90 / upsideDown 270 / landscapeLeft 0 / landscapeRight 180）；预览 layoutSubviews 跟随界面方向，并经 `updateConnectionOrientation` 同步视频分析/拍照连接——分析方向（v42）与裁切管线自动适应横屏。
- 2 个单测（方向映射 + 横屏分析方向），342 → 344。
- **待真机验证**：landscapeLeft/Right 映射方向（模拟器无相机）；若横拍成像上下颠倒，交换 0/180 即可。


## E68 亮房间 48MP 路由 ✅

- **问题**（真机：光照充足的室内全帧偏软）：v70 策略 `shadowClipping < 0.15` 把「亮房间+黑钢琴/电视」误判为需降噪的暗场景 → 12MP 三连拍+融合 → 偏软。但亮房间的暗家具是**低 ISO 纯暗（非噪点）**，v73 阴影感知降噪已能处理。
- **修复**：`brightness > 0.5 && highlightClipping < 0.10` → 48MP 单拍（分辨率优先），不再受暗家具占比影响；严重过曝（高光>10%）仍三连拍恢复。现有测试边界兼容。
- 2 个单测（亮房间暗家具→单拍 + 严重过曝→三连拍），340 → 342。


## E67 卡快门 + 引导不稳定 ✅

用户真机反馈两个严重体验问题：

1. **卡快门（一直加载）**：configure 把 `photoOutput.maxPhotoDimensions` 设 48MP，`makeBracketSettings` 未显式设尺寸 → 继承 48MP 上限 → **iPhone 不支持 48MP 包围曝光** → 三连拍回调永不到来 → isCapturing 永不复位。修复：包围曝光显式用 12MP 级尺寸（≤4032）；新增 **8 秒拍摄看门狗**（isCapturing didSet 计时/取消），回调超时强制复位防永久加载。
2. **取景框/提示忽上忽下**：scoredPlan 每帧重选最优，近似候选在锚点/填充间横跳。修复：**候选滞回**（previous 参数，新候选须超上一帧 0.06 裕量才切换）；MasterDirector 传 lastScoredPlan、模式切换重置；compositionReasons 去重减闪烁。
3. **「镜头抬高 97°」荒谬建议**：AngleAdvisor 无上限。修复：|delta|>30° 抑制建议（场景模式假设与实际拍摄不符，如风景模式拍键盘特写）。
- 2 个单测（滞回保持 + 极端角度抑制），338 → 340。


## E66 阴影感知降噪 ✅

- **问题**（真机图3：钢琴黑面/电视屏/琴凳布满颗粒噪点，亮区干净）：CINoiseReduction 触发门控 `luma < 0.25` 只看整图平均亮度——亮墙占主导、平均亮度不低 → 降噪跳过，暗部噪点又被提暗放大。
- **修复**：`NoiseReductionPlan.noiseLevel(luma:shadowFraction:)`——整图偏暗 OR 暗部占比 >0.15 即触发降噪，强度随暗部占比缩放（0.02+shadow×0.12，封顶 0.08）；**移到提暗之前**（先压制再提亮，避免放大噪声）。
- 5 个单测（含图3 「亮墙+暗钢琴」场景），333 → 338。


## E64 人像几何保真回归 ✅

用户反复反馈「人像横向拉伸」——写实证测试测量整条人像路径：裁切框逐帧像素宽高比=4:5 ✓、render 全帧/人像裁切正方形保持正方形 ✓、预览 resizeAspectFill ✓、显示 scaledToFit ✓。**管线几何保真，无拉伸 bug**（前两次测试「失败」是测量步骤把竖版图塞进正方形网格的假象，已修正）。几何回归测试入库防未来真出现拉伸。

## E65 高光恢复语义反转 ✅

- **问题**（真机图2：整面墙过曝成奶油色 + 色彩断层）：`CIHighlightShadowAdjust.inputHighlightAmount` 语义是**越小越压高光**（1.0=不动，0=最强恢复），但旧代码高光爆（>8%）设 1.0（不恢复）、正常设 0.85（反而压）——**完全反转**，高光越爆越不恢复。
- **修复**：正常→1.0（不动）、轻微过曝→0.8、高光爆→0.5（强恢复）、大光比→0.7（适度保留天空层次）。另：lowContrast boost 加 `luma < 0.6` guard——亮场景不 boost 对比度（避免推爆）。
- 5 处测试同步修正（旧测试编码了反转 bug），333 全绿。


## E63 清晰度结构性修复 ✅

用户反馈「N 轮调参后清晰度仍差距大」——彻查管线发现四个未动过的结构性根因，全部坐实并修复：

1. **48MP 形同虚设**：v49 恒开三连拍 → 几乎每张走 makeBracketSettings（12MP），v56 的 48MP 单拍路径基本不触发。修复：`CaptureQualityStrategy`——好光（亮度>0.45 且暗部<15% 且高光<6%）→ 48MP 单拍（分辨率优先）；暗光/大光比 → 三连拍（降噪优先）——对标原相机策略。
2. **融合软化无门控**：均值亮度门控查不出错位融合（=低通滤波=「渲染感不清晰」）。修复：`FusionQuality.alignmentResidual`（亮度归一化消除 ±1EV 曝光差后的 MAD）；fuse 在同一窗口 32×32 采样，残差 >0.30 判对齐失败回退基准单帧。
3. **USM 半径固定 1.2px**：4000px+ 图上几乎不可见。修复：`AdaptiveSharpness.radius(forShortEdge:)` 随分辨率缩放（1.2px@2400，clamp 1.2...4.0）。
4. **8bit 中间处理**：十几道滤镜链量化累积。修复：CIContext `.workingFormat: RGBAh`（16bit 半精度管线）。
- 10 个单测（策略分流 4 + 残差门控 4 + 半径 2），320 → 330。


## E62 融合旋转配准 ✅

- **问题**（code review 缺口⑤）：align 仅平移配准（translationX），手持连拍带小旋转时融合留旋转鬼影。
- **修复**：`VNHomographicImageRegistrationRequest` 单应估计 → `rigidTransform` 刚度门控（透视≈0 / 尺度 0.95-1.05 / 无剪切 / 旋转≤5° / 平移≤2%宽）→ 相似变换（平移+旋转）；坐标共轭 F∘T∘F 保证旋转轴心正确（纯平移时退化为 tx/−ty 与原实现一致）；门控不过回退原平移配准——宁可不修也不输出扭曲融合。
- 修复记录：SDK 属性名是 `warpTransform`（非 perspectiveWarp，头文件 VNObservation.h 核实）。
- 7 个单测（纯平移/小旋转轴心不变量/大旋转·透视·尺度·剪切·大平移拒绝），313 → 320。
- **至此 code review 发现的 6 个缺口全部处置完毕**（②③ v67、①④ v68、⑤ v69、⑥经核实已存在）。


## E61 缺口接线批次 2 ✅

- **① 表情地标接线（E26 引擎真实生效）**：analyzer 新增 `VNDetectFaceLandmarksRequest`（第二层隔帧）；`ExpressionSignal.scores(outerLips:eye:)` 从地标点集提取嘴角/上唇/眼睑 → 微笑/睁眼评分；FrameAnalysis 新增 smileScore/eyeOpenScore；MasterDirector 传入 MomentDetector——微笑/睁眼提升瞬间质量真实生效。坐标修复：smileScore 是 y-down 约定（v35）、Vision 地标 y-up → 适配层翻转（单测抓到）。
- **④ TrackingGate 接入 analyzer（E23 引擎真实生效）**：全量人脸/人体检测隔帧跑（N=2），中间帧速度外推保持主体 + 附属字段（yaw/eyeCenter/quality/表情）沿用上次检测——Vision 检测负载约减半，构图连续性由外推+Stabilizer 保障。
- 5 个单测（微笑/中性/睁眼/闭眼/点数不足），308 → 313。


## E60 缺口接线批次 1 ✅

逐项 code review 发现 6 个「引擎就绪但未接线」缺口，本批修复低成本两个（⑥变焦持续误差经核实已存在——pendingDirection+settleTime，review 误报）：

- **② 手抖抑制接线**：MotionTilt 新增 roll 角速度计算（原始样本差分 + EMA 0.2）→ `stability(fromRollVelocity:)`（≥20°/s → 0）；RootView → MasterDirector.motionStability → MomentDetector.stability 全链路打通——手抖时瞬间质量打折真实生效。
- **③ 指标占位接线**：CameraSession.currentRollDegrees（RootView 写入）；`PhotoProcessor.measureHalo`（64×64 降采样行扫描，背景取两侧较亮平台 max——自然阶梯边缘不误判）；CaptureMetrics rollDegrees/haloOvershoot 实测 + OutputQC halo 实测（QC 也不再是假指标）；QC/指标移到渲染后（测成片而非分析帧）。
- 6 个单测（稳定度映射 3 + halo 实测 3：平坦/亮线过冲/自然边缘），302 → 308。


## E59 指标快照采集 ✅

- **背景**（专家 P2-8「样本扩展与配对回归」代码侧）：需保留「原图+输出+日志」配对并建立客观 gate 指标集。
- **修复**：`CaptureMetrics`（反射残留/色温目标/高光暗部裁切/主体占比/遮挡占比/水平偏差/halo 过冲 + 算法版本，Codable）；拍摄时自动采集入 `ShotStats.lastMetrics`（UserDefaults JSON 持久化）；诊断页新增「最近拍摄指标」展示（summary 一行）。
- 配对基础：作品库已存成片原图（v13 非破坏）——原图+成片+指标快照构成完整配对回归证据链。
- 用户侧配合项：样本扩展（晴天/逆光/夜景/发光屏/街道/不同玻璃）与人工盲评。
- 2 个单测，300 → 302。


## E58 受控反射柔化 ✅

- **背景**（专家 P2-9 最后两项：偏振模拟/受控去反光）：无模型单图去反光不可靠，但「柔和压暗反射灯斑」可落地。
- **修复**：`ReflectionSuppressor`——CIDissolveTransition 把「压高光版」与原图按 0.3 保守强度溶解混合；PhotoProcessor 在反射嫌疑（ReflectionHeuristic）时自动柔化，不硬修不产生伪影。
- **引导文案升级**：反射警告补「加偏振镜」建议——把问题消灭在快门前。
- 至此专家 P2-9「拍摄端实时引导与进阶能力」6 子项全部落地：构图框 ✅/水平仪 ✅/反射与过曝警告 ✅/多帧 HDR ✅/偏振模拟（保守版）✅/受控去反光（柔化版）✅。
- 2 个单测，298 → 300。


## E57 二轮评估 P1 ✅

- **主体贴边惩罚**（治主楼贴边裁切）：`CompositionScorer` 新增第 8 因素——主体距裁切边缘 <8% 时扣分（×1.5），构图自动留呼吸空间；total clamp 0...1。
- **主体形状画幅**（治 2.37:1 一刀切）：`AspectAdvisor` 新增 subjectAspectRatio 参数——高瘦主体（宽高比 <0.6，如高楼）→ 9:16 极致竖幅；MasterDirector 接线用 person/pose/salient 宽高比。
- 3 个单测，295 → 298。


## E56 二轮评估修复 ✅

专家二轮（v62 样片）P0 三项：

- **玻璃反射检测**（治顶灯/球灯鬼影）：`ReflectionHeuristic`——中等亮度带（0.35-0.75）+ 高光块（1%-8%）→ 反射嫌疑；拍摄端实时警告「可能玻璃反光，建议贴近玻璃或改变角度」（不硬修——单图去反光无模型不可靠）。
- **白平衡温限**（治全局暖黄罩）：whiteBalance clamp ≤6700K + tint ±4——food 7200K 压到 6700，street 6650 保留。
- **雾灰增强**（治 v2_002 发平）：低对比场景（analysis.contrast<0.15）natural 对比度 1.03→1.10。
- 6 个单测，289 → 295。


## E55 画幅决策 + 色彩统一 ✅

- **P1-5 画幅决策**：`AspectAdvisor`——引导线强（street）→ 9:16 极致竖幅；对称风景 → 3:4 偏宽；默认按场景表。MasterDirector 每帧按分析特征自适应（不再纯静态表）。
- **P1-6 色彩空间 + 降噪联动**：CIContext 声明 workingColorSpace/outputColorSpace = sRGB（统一色彩空间）；applyLook 低亮度（luma<0.25）自动 CINoiseReduction 降噪（与锐化联合调参——先降噪后锐化）。
- 3 个单测，286 → 289。


## E54 质检 + EXIF + 回归 ✅

- **P1-7 成片质检**：`OutputQC`——halo 过冲/高光裁剪/暗部裁剪三指标 → 合格或警告提示（finishCapture 时评估，警告入 lastError 提示）。
- **EXIF 保留**：`PhotoProcessor.jpegDataWithOriginalMetadata`（ImageIO 写回原图 metadata）+ save 走 `PHAssetCreationRequest.addResource` 数据保存路径；单拍/三连拍两路径均传递原始 Data。
- **回归测试**：同图两次渲染结果确定性一致（专家五-13）。
- 5 个单测，281 → 286。


## E53 遮挡启发式 + 实时警告 ✅

- **P0-4 遮挡启发式**（专家治 001/003/006）：`OcclusionEstimator`——无窗框检测 API，用「中等亮度 + 高暗部占比」近似边缘遮挡（窗框/木梁）；区分夜景（整体暗≠遮挡）。
- **P2-9 拍摄端实时警告**：MasterDirector 新增 `captureWarnings`（遮挡提示「建议靠近或调整机位」/高光过曝提示「点按亮处降低曝光」），CameraScreen 橙色警告行显示。
- 3 个单测，278 → 281。


## E52 融合门控 + 大光比曝光 ✅

- **P0-1 融合质量门控**（专家治 005）：`FusionQuality`——融合结果与原始中间帧亮度差 > 0.25 判定异常，回退原图不输出异常合成。
- **P0-3 大光比高光豁免**（专家治 001/003/005）：`ToneMapping` 新增「隔窗大光比场景」（暗部 >15% 且高光 >3%）判定——天空/发光屏超亮区不压暗（豁免），只提阴影，避免「窗外死白/室内死黑」两端。
- 5 个单测，273 → 278。


## E51 边缘感知锐化 ✅

- **背景**（专家评估 P0-2，样片 007）：屏幕边框/键盘/皮包边缘出现白边 halo，纹理被锐化涂抹。
- **修复**：① `EdgeAwareSharpening`——CIEdges 边缘掩码（+高斯模糊 3px）混合「未锐化图」与「锐化图」：强边缘区用未锐化图（抑制过冲），纹理区用锐化图（保留细节）② `HaloDetector`——边缘剖面过冲比量化（峰值-背景）/背景，阈值 0.35，供质检门控 ③ applyLook 重构：5 处各自 USM 收敛为尾部统一锐化 + 边缘抑制。
- 5 个单测，268 → 273。


## E50 自动抓拍修复 ✅

- **问题**（真机反馈「自动抓拍打开后没反应」）：接线完整但触发条件过严——质量取 min(人脸, 锐度) 且阈值 0.72，真实场景 faceQuality 0.4-0.7、锐度 0.4-0.8 → min 后永远到不了阈值。
- **修复**：① 质量计算 min → 加权（人脸×0.6 + 锐度×0.4）② 阈值 0.72 → 0.58 ③ 自动抓拍按钮实时显示瞬间质量百分比（「自动抓拍 · 62%」），开启后可见检测在工作。
- 3 处测试预期同步更新，268 全绿。


## E49 48MP 输出 ✅

- **实现**（用户「先 1 后 2」的 2）：`CameraSession.makeHighResSettings`——拍摄时从设备当前格式的 `supportedMaxPhotoDimensions` 选 ≥6000px 的最高档（15/16 Pro 主摄 8064×6048），设置 `settings.maxPhotoDimensions`；设备不支持时回退默认 12MP。
- **真机验证点**：15/16 Pro 上拍摄后自检页「照片最大尺寸」应显示 48MP 档；连拍/三连拍保持默认（兼容性优先）。
- 修复记录：尺寸来源是 `device.activeFormat.supportedMaxPhotoDimensions`（photoOutput 无此属性）。
- 3 个单测，265 → 268。


## E48 跟踪稳定接入 ✅

- **接入**（用户要求「先 1 后 2」的 1）：`MasterDirector.ingest` 在遮挡降级后新增「1.5 主体框跟踪稳定」——face/person 框过 `BoxTracker`（EMA 0.3 + 速度外推 3 帧）稳定；短帧丢失外推保持，大跳变 IoU 匹配失败自动切新跟踪。时序稳定从简单 EMA 升级为 ID 跟踪。
- 与既有链路协同：Stabilizer.stabilize（帧间平滑）→ 遮挡降级 → BoxTracker 跟踪 → 评分制构图。
- 当前：265 测试全绿。


## E47 能力升级批次 ✅

用户 28 项能力全面盘点后的升级批次：

- **地平线进评分制**：`CompositionScorer` 新增 horizon 因素（权重 0.13，七因素总和 1.0）——地平线在裁切框内落 0.36/0.62 加分；`scoredPlan` 候选集加垂直锚点（地平线三分位置），地平线不再是孤立规则。
- **决定性瞬间手抖抑制**：`MomentDetector.update` 新增 stability 参数（质量 ×(0.6+0.4×稳定度)）——手抖时瞬间质量打 6 折，模糊瞬间不误触发；接线留真机（陀螺仪 roll 变化率）。
- 修复记录：evaluate 签名 horizonRow 默认值；OverlayCanvas person 框误删恢复。
- 3 个新单测，263 → 265。


## E46 评分制构图 ✅

- **问题**（用户真机质疑「构图逻辑是写死的？」）：正确——原构图是确定性规则链（合影→视线→对称→引导线），每个场景只走一条规则，不做多因素权衡。
- **修复**：`CompositionScorer`（6 因素能量函数：视线留白 0.25/对称 0.20/三分 0.15/头部空间 0.15/引导线 0.15/裁切损失 0.10）+ `CropPlanner.scoredPlan`（候选锚点×填充变体 12 组合评分选最优）+ MasterDirector 接线（compositionReasons 输出获胜理由，liveCoachText 优先展示「为什么选这个构图」）。
- 效果：不同场合各因素自然权衡出不同构图（如人像同时考虑视线留白+头部空间+三分），文案解释获胜因素。
- 9 个单测（各因素 + 端到端），255 → 263。


## E45 真机反馈修复 ✅

- **变体差距拉大**（真机反馈「冲击力特写和环境留白区别不明显」）：fillMultiplier closeUp 1.35→1.5、room 0.65→0.55（主体尺寸差约 2.7 倍）。
- **锐化回落**（「看得出渲染过」）：满锐化 0.60→0.52，减轻高锐化 halo 渲染痕迹。
- **LUT 精度提升**：8³（512 项）→ 16³（4096 项），消除低精度 LUT 色阶痕迹。
- 单测同步更新，255 全绿。


## E44 专业化升级批次 2 ✅

- **B3 大师 LUT**：`MasterLUT`——3 个程序化生成的 3D LUT（青橙电影/日系清新/暗调灰，8³=512 项），CIColorCube 渲染（RGBA 四元组布局），接 `PhotoProcessor.render(masterLUT:)`。
- **B4 无脸场景亮度收敛**：ExposureMeter 无脸分支从「仅救 <0.30 极暗」升级为「向场景目标亮度双向收敛」（提暗/压亮）。
- **C3 曝光决策文案**：MasterDirector 存储 `exposureReason`（脸部提亮/保住高光等），拼入 liveCoachText——取景指导升级为「为什么这样调光 + 为什么这样构图」。
- 修复记录：CIColorCube 需 RGBA 四元组（非 RGB 三元组）；moodyGray 降饱和断言阈值修正。
- 6 个单测，249 → 255。


## E43 专业化升级批次 1 ✅

用户三大目标（清晰度/光影调色/景别角度）全面 review 后的第一批落地：

- **A1 主体自动对焦驱动**：分析主体中心（人脸/人体/显著性）每帧节流驱动 `focusPointOfInterest` 连续对焦——根治「对焦在背景」；锁定时或用户手动对焦 3 秒内不驱动。
- **A2 自适应锐化**：`AdaptiveSharpness`——亮度 <0.25 弱锐化 0.35（防噪点放大）、>0.5 满锐化 0.60；CIAreaAverage 实测亮度驱动。
- **B1 场景自适应白平衡**：`SceneMode.whiteBalance` 表（night 5500K 冷调/food 7200K 暖调/portrait 6600K 肤色保护），替换固定色温。
- **B2 直方图驱动影调**：`ToneMapping`——暗部占比→提暗强度（0.20/0.35/0.55）、高光裁剪→压高光（0.85/0.95/1.0），接拍摄分析帧。
- **C1 角度建议引擎**：`AngleAdvisor`——food 俯拍 45°、landscape 微仰 -10°、其余眼平；陀螺仪 pitch（MotionTilt 新增输出）+ 场景语义 → 实时「镜头俯低/抬高 x°」指导。
- **C2 景别标签**：取景框上方显示「景别：半身」等（ShotSize.title）。
- 12 个单测（自适应锐化/影调决策/角度引擎），236 → 249。


## E42 始终多帧合成 ✅

- **问题**（用户确认「要上」）：对标原相机 SmartHDR 恒开多帧合成——单张高 ISO 噪点是清晰度差距的最后一环。
- **修复**：`ExposureFusion.shouldBracket` 改为恒 true（有分析时）——所有场景三连拍融合。热状态降级门控保留在 `MasterDirector.shouldUseBracket`（serious/critical 仍单张保快门，符合验收项「热状态 serious 时 HDR 自动禁用」）。
- 代价：每次拍摄多等约 1 秒（三连拍 + 融合），已与用户确认接受。
- 单测：shouldBracket 断言更新为恒触发语义。
- 当前：236 测试全绿。


## E41 裁切后上采样 ✅

- **问题**（用户要求重新 review 算法）：自动构图裁切损失像素，成片直接输出裁切分辨率——比原相机全像素低一档，是「清晰度低」的结构性来源。
- **修复**：`PhotoProcessor.render` 裁切后新增 Lanczos 高质量上采样——成片最短边低于 2800px 时用 `CILanczosScaleTransform` 放大（最多 2 倍封顶），配合 v47 的 USM 锐化组成完整数码放大管线。
- 2 个新单测：裁切后上采样生效、小图 2 倍封顶；既有 look 测试断言同步更新。
- 测试 234 → 236。


## E40 清晰度专项 ✅

- **问题**（用户真机反馈，多轮）：「清晰度和原相机差距太大」。
- **根因**：① 锐化太弱（natural USM 0.28、cinematic 0.22）或缺失（mono/film/noir 完全无锐化）；② HDR 三连拍触发阈值太严（highlight>0.04 && shadow>0.30），普通室内场景不触发多帧融合——而原相机 SmartHDR 恒开多帧合成，单帧高 ISO 噪点就是差距来源。
- **修复**：① 锐化全面加强——natural 0.60（radius 1.2）、cinematic 0.55、mono/film/noir 补齐 0.55；② 触发阈值放宽到 highlight>0.02 && shadow>0.15，室内大光比也走三连拍融合（多帧降噪）。
- 当前：234 测试全绿。


## E39 模式条可见性 ✅

- **问题**（用户真机反馈）：「为什么只有人像模式，拍景色的呢」——模式条实际有 5 个（自动/人像/风景/街拍/夜景），但 HStack 里 Spacer 挤压 ScrollView 宽度，只露出前两个 chip，且无滑动指示。
- **修复**：去掉 Spacer + ScrollView.layoutPriority(1) 吃满剩余宽度；chip 紧凑化（字号 13→12、水平 padding 12→9）——5 个模式在竖屏基本全部可见。
- 使用说明：拍景色可直接选「风景」；或保持「自动」模式，SceneClassifier 会自动识别风景场景。
- 当前：234 测试全绿。


## E38 水平仪平滑 ✅

- **问题**（用户真机反馈）：水平陀螺仪「很不稳，也不灵敏」。
- **根因**：`deviceMotionUpdateInterval = 0.1`（10Hz）转动时水平仪 0.1s 跳一次（不灵敏）；roll 原始值无滤波直传 UI，传感器噪声直接跳动（不稳）。
- **修复**：采样率 10Hz → 60Hz（跟手）；新增 `TiltSmoother`（EMA α=0.35 低通 + 0.1° 死区）——静止滤噪声、转动快速跟随；stop 时重置平滑状态。
- 6 个单测：首值直通、EMA 压制噪声、死区滤微抖、大角度立即响应、收敛、重置。
- 测试 228 → 234。


## E37 转正尺寸彻底修复 ✅

- **问题**（用户真机反馈，v43 后复现）：竖拍仍被横向拉宽、清晰度差。
- **根因**：v43 的「cgImage 尺寸 + ±90° 交换」启发式仍假设 cgImage 是 sensor 横方向。真机 HEIC 解码路径（UIImage(data:)）可能给出**已转正竖像素但 EXIF 仍标 .right** 的 cgImage——v43 交换后画布变横，draw 再按 EXIF 旋转 → 双重旋转 + 拉伸。
- **修复**：画布尺寸改用 `image.size × image.scale`——UIImage.size 是 UIKit 按 EXIF 转正后的显示尺寸，无论 cgImage 物理像素方向如何都正确。
- 新增单测：输出尺寸 = UIKit 转正显示尺寸。
- 测试 227 → 228。


## E36 竖拍转正宽高修复 ✅

- **问题**（用户真机反馈，v42 后复现）：「竖拍的照片被横向拉伸了」。
- **根因**：`PhotoProcessor.normalized` 转正画布用 CGImage 原始宽高（sensor 横方向 4032×3024），±90° orientation 转正时必须交换宽高——不交换导致旋转后的竖内容塞进横画布被横向拉伸。后续裁切/渲染全部在这个错误画布上，分辨率与构图一并失真。
- **修复**：normalized 按 orientation 交换画布宽高（.right/.left/.rightMirrored/.leftMirrored → swap；.up/.down → 保持）。
- 5 个单测：横 CGImage+.right → 竖输出；.left 同；.down 保持；.up 原样；端到端 render 成片为竖图且不变形（宽高比 0.482 判据）。
- 测试 222 → 227。


## E35 横拍方向修复 ✅

- **问题**（用户真机反馈，v41 后复现）：成片「拉伸扭曲 + 分辨率很低」。
- **根因**：`CameraPolicy.orientation` 恒返回 `.right`（竖持假设）→ 横拍时 Vision 分析坐标系/analysisSize/cropPlan 全按竖 9:16 计算；成片 render 时照片是横 4:3 → CropMapper 按「预览更窄」分支左右裁 58% + 框错位 → 拉伸扭曲、等效像素损失过半。
- **修复**：orientation 跟随 `AVCaptureConnection.videoRotationAngle`（0°/90°/180°/270° → up/right/down/left + 前置 Mirrored 变体）；`uprightSize` 纯函数按方向决定宽高交换（±90° 交换，0/180° 不交换）。
- 7 个单测：4 角度映射、8 方向尺寸、横拍端到端 analysisAspect = 16:9。
- 测试 215 → 222。


## E34 静物裁切保守化 ✅

- **问题**（用户真机反馈）：食物/静物拍摄清晰度差。排查排除：默认变焦 1x（非 0.5x）、HDR 普通场景不触发、CropMapper 映射不变形（v40）。
- **根因**：CropPlanner 裁切下限 30% 画面高度 → 小静物「俯拍特写」最大放大 3.3 倍，等效损失 90% 像素。
- **修复**：food/pet 场景最小裁切高度提到 50%（最大放大 2 倍，保留 2.8 倍像素）；其他场景保持 30% 不变。
- 5 个单测：food/pet 保守裁切、portrait 紧特写保留、auto 不变、大主体不过度约束。
- 测试 210 → 215。


## E33 CropMapper 不变形验证 ✅

- **CropMapperAspectTests**（10 个测试）：验证预览（分析画面）归一化框 → 照片归一化框的纵横比补偿数学。
- **关键结论**：映射不变形——任意框映射前后「像素宽高比」相等（竖拍 9:16→3:4 左右各裁 12.5%、横拍 16:9→4:3 上下各裁 12.5%、相等纵横比原样通过、y 翻转正确）。
- **对变形问题的诊断意义**：排除 CropMapper 数学错误这一根因。剩余嫌疑：超广角 0.5x 物理畸变、近距离透视、横拍时 analysisAspect 传递（真机验证）。
- 修复记录：类名与 CoreTests 冲突改名；三个断言方向写反（竖拍是左右裁非上下裁）——代码数学本就正确。
- 测试 201 → 210。


## E32 视频录制接线 ✅

- **CameraSession**（P2-视频大师）：`AVCaptureMovieFileOutput` 接入 session；`startRecording/stopRecording`（临时文件 + delegate 回调）；`driveVideoDirective` 每帧驱动 VideoDirector（构图变化/变焦速率/曝光 → 缓动/切镜/节奏建议）。
- **RootView**：wire() 在 ingest 后调 drive——视频决策与构图分析同帧同步。
- **CameraScreen**：视频模式 toggle（gear 旁）+ `VideoMasterBar`（决策建议条 + 录制按钮）；模拟器可完整验证 UI/状态流转，真实录制需真机相机。
- 当前：201 测试全绿。


## E31 接线层：机型/锁/商店/付费墙 ✅

- **机型档接入 CameraSession**（P0-②）：`deviceProfile` 由 uname 机型字符串分类（模拟器读 SIMULATOR_MODEL_IDENTIFIER）；变焦切换点为空的单摄/模拟器用档位表兜底；诊断页展示档位 + 变焦档策略 + 策略表（HDR 默认/采样率/连拍容量）。
- **曝光锁接入**（P0-④）：CameraSession 持有 `lockPolicy`，锁定/解锁时同步 `lockExposure()/unlockExposure()`；RootView.wire 在 ingest 前查 `autoAdjustmentAllowed`——锁定时自动构图不调整曝光。
- **风格商店 UI**（P2）：`StyleStoreScreen` 列出内置风格（免费/锁定态），`PaywallView` 双档对照 + 模拟购买（@AppStorage 状态，StoreKit 接入点已留注释）；诊断页新增入口。
- 三轮修复：插值内嵌引号改 description 单值；lockPolicy let→var；deviceProfile 初始化移到 super.init 前。
- 当前：201 测试全绿。


## E30 视频大师决策层 ✅

- **ExposureRampPlanner**（`Core/ExposureRampPlanner.swift`，P2-视频）：照片曝光可瞬时调整，视频必须平滑过渡——smoothstep 缓动 + |ΔEV| 分档时长（0.3–2.0s 上限）+ retarget 从插值继续避免跳变。
- **ShotDurationAdvisor**（`Core/ShotDurationAdvisor.swift`）：构图变化量滑动窗口 → 静止 2 秒提示 readyToCut（信息饱和收镜），动起来重置。
- **VideoDirector**（`Core/VideoDirector.swift`）：聚合器——曝光缓动/切镜时机/变焦节奏（快/慢推/慢拉/保持）/稳定度建议（手持/上稳定器）。真机接入：AVCaptureMovieFileOutput 录制时每帧 direct()。
- 测试 189 → 201。


## E27 Pro 权益单一数据源 ✅

- **ProEntitlements**（`Core/ProEntitlements.swift`，P2-订阅）：付费墙/对照页/门控统一读这一处——免费风格数、批量上限（3/20）、作品库容量（100/1000）、双档权益对照表。StoreKit 购买接入在真机验收阶段完成。

## E28 LUT 解析管线 ✅

- **CubeLUT**（`Core/CubeLUT.swift`，P2-风格商店）：.cube 格式解析器（Adobe/Resolve 通用）——3D/1D、TITLE、注释、DOMAIN 容错，数据长度校验；渲染接 CIColorCube。

## E29 App Intents 骨架 ✅

- **ShotKitIntents**（`App/ShotKitIntents.swift`，P2-锁屏快捷拍）：`OpenCameraIntent`（openAppWhenRun）+ `ShotKitShortcuts` 三组短语，锁屏/聚焦搜索/快捷指令可用。真机接入点：启动 deep link 直达相机页。
- 测试 178 → 189。


## E24 机型分档 ✅

- **DeviceProfile/DeviceClass**（`Core/DeviceProfile.swift`，P0-②）：uname 机型字符串 → 三档（入门 A11- / 标准 A12-A15 / 旗舰 A16+），每档策略表：变焦档位（单摄/双摄/三摄含 5x）、HDR 默认、分析采样率、连拍容量。未知机型（模拟器）回退标准档。
- 真机接入：CameraSession 用 `DeviceProfile.profile(for: uname(...))` 初始化变焦档位与连拍容量；诊断页展示当前档。

## E25 手动曝光锁保留 ✅

- **ExposureLockPolicy**（`Core/ExposureLockPolicy.swift`，P0-④）：锁定后任何自动调整一律拒绝（即使自动构图开着）；开/关自动构图不清锁；只有显式解锁清除。
- 真机接入：CameraScreen 在 AE/AF 锁状态变化时调 lockExposure/unlockExposure，自动构图曝光调整前查 autoAdjustmentAllowed。

## E26 微笑/睁眼瞬间 ✅

- **ExpressionSignal**（`Core/ExpressionSignal.swift`，P1-③）：嘴角地标 → 微笑评分（上唇相对嘴角连线高度比）；眼睑地标 → 睁眼评分（开度/眼宽）。
- **MomentDetector** 扩展：`update` 增加 smile/eyeOpen 可选参数（默认 nil 向后兼容），表情融合「只加分不扣分」——中性 0.5 保持原质量，满分放大 1.3 倍（clamp 1.0），愁眉/闭眼不惩罚。
- 真机接入：VNDetectFaceLandmarks 提取地标 → smileScore/eyeOpenScore → 传入 update。
- 测试 156 → 178。


## E23 节流+跟踪门控 ✅

- **TrackingGate**（`Core/TrackingGate.swift`）：E13 的决策组合器——全量 Vision 检测每 N 帧跑一次（第 1、N+1、2N+1… 帧），中间帧用 BoxTracker 速度外推保持构图框平滑。
- 真机接入点：`CompositionAnalyzer.submit` 里 `gate.shouldRunDetection()` 为真时跑 Vision 并 `gate.update(...)`，为假时直接用 `gate.extrapolate()`；N 由 AnalysisThrottle.Policy.frameInterval 折算。
- 边界修复：`x % N == 1 % N`（N=1 时每帧都检测，而不是永远不检测——单测 testDetectionEveryFrame 抓到）。
- 吞吐基准：BoxTracker 1000 帧 × 3 框 `measure` 基准就位。
- 测试 149 → 156。


## E13 检测+跟踪混合 ✅

- **BoxTracker**（`Core/BoxTracker.swift`，对标美摄检测+跟踪混合策略）：全量 Vision 检测隔帧跑，中间帧用便宜的框匹配跟踪兜底。纯逻辑无 Vision 依赖，可模拟器完整单测。
- 贪心 IoU 匹配 + 稳定 ID + EMA 位置平滑 + 速度外推（限 extrapolateFrames 帧）+ 遮挡重匹配 + 超 maxDisappearFrames 删除。
- `AnalysisCapabilities.tracking` 位（1<<8）入 `all` 与 description；真机接入点：CompositionAnalyzer 检测节流时用跟踪外推保持构图平滑。
- 测试 140 → 149。


## E22 look 说明 + 验收预期值 ✅

- **look 说明**：风格选择条 chips 增加 subtitle 小字（「肤色讨喜，高光柔」等），单张编辑与批量页一致。
- **验收预期值**：README 验收清单从 checklist 改为「验收项 + 预期值」表格——每项都有量化判据（头顶留白 8-12%、裁切线不压关节等），真机验收不再靠主观感受。
- 当前：140 测试全绿。


## E21 App 图标 + 版本 1.0 ✅

- **图标**：`scripts/generate_icon.swift`（CoreGraphics 一次性工具）生成占位图标——黑底金色取景框四角 + 中心快门圆；`Assets.xcassets/AppIcon.appiconset` + project.yml 挂载 `ASSETCATALOG_COMPILER_APPICON_NAME: AppIcon`。上架前可替换正式设计。
- **版本**：MARKETING_VERSION 0.1.0 → 1.0.0。
- 当前：140 测试全绿。


## E20 隐私清单 + 新手引导 ✅

- **隐私清单**：`PrivacyInfo.xcprivacy`（iOS 17+ 上架硬性要求）——UserDefaults 访问声明（CA92.1：存储用户设置）、不收集数据、无跟踪。project.yml 显式挂入 resources。
- **新手引导**：首次启动取景器中央显示一次性引导（对准主体 → 大师自动构图 → 开始创作），@AppStorage 持久化已读标记。
- 当前：140 测试全绿。


## E19 取景教学 + 保存失败反馈 ✅

- **取景教学**：`MasterDirector.liveCoachText` 实时输出构图理由（与拍后点评同源），取景器提示栏在动作提示下方显示一行「为什么这样构图」——小白在拍前就理解大师逻辑。
- **保存反馈**：拍后回看/相册编辑保存失败时弹窗提示「请检查相册权限后重试」（此前静默失败）。
- 当前：140 测试全绿。


## E18 批量点评 + 耗时展示 + 统计清零 ✅

- **批量页点评**：批量网格每张卡片下方显示大师分 + 构图点评首条（与单张编辑页一致）。
- **处理耗时**：CameraSession 记录快门到保存完成的耗时（连拍队列逐张计时），自检页「拍摄测试」区展示。
- **统计清零**：自检页「使用统计」区加清零按钮（.id 强制刷新）。
- 当前：140 测试全绿。


## E16 成片分享 + E17 拍摄统计 ✅

- **E16**：拍后回看与相册编辑页加「分享」按钮（ShareLink 分享当前选中变体成片）。
- **E17**：`ShotStats`（UserDefaults 持久化）——总拍摄/各场景分布/HDR 次数/自动抓拍/批量张数；拍摄保存、瞬间捕捉、批量保存三处自动记录；自检页「使用统计」区展示，为真机验收与调优提供数据依据。
- 测试：`ShotStatsTests`（计数/持久化）、`StabilizerResetTests`（复位后直接采用新帧、丢失保持清零）。


## E12 能力位掩码 + E14 遮挡降级 + E15 参数表 ✅（对标美摄 AR Scene SDK）

- **E12**：`AnalysisCapabilities` OptionSet（脸/人体/姿态/显著性/地平线/文字/质量/分类 8 位）+ `SceneMode.requiredCapabilities` 按场景裁剪（人像不开地平线/分类、夜景留质量）——对标美摄 HUMAN_DETECTION_FEATURE_* 位掩码。auto 模式全开（它靠这些能力检测场景），手动模式按需裁剪。
- **E14**：`FaceOcclusionTracker`——face 框突变（IoU<0.08 且面积骤减）+ 持续异常 2 帧 → 遮挡窗口 1s，构图降级用人体/显著性；窗口内面积恢复基准 70% 连续 2 帧 → 提前解除（对标美摄 AI Face Occlusion）。
- **E15**：`SceneMode.parameterTable` 8 项参数一键可读，自检页新增「当前场景参数」区。
- 测试：`FaceOcclusionTrackerTests`（触发/正常运动不误报/稳定恢复/窗口过期）、`AnalysisCapabilitiesTests`（OptionSet 运算、场景裁剪、参数表完整性）。


## E11 算法性能测试补齐 ✅

- **问题**：只有 CropPlanner/评分有吞吐基准，其他算法模块无性能回归网。
- **方案**：`PerformanceTests` 扩展 6 个 measure 测试——Stabilizer（500 帧/轮）、GeometryFeatures（对称+引导线 200 轮）、HorizonLocator、GroupFraming、CompositionCoach、ExposureFusion（含真实 CI 渲染）。为真机性能对比提供模拟器基线。
- 当前：128 测试全绿。


## E10 作品库容量管理 ✅

- **问题**：作品库无界增长，长时间使用后存储压力。
- **方案**：`CompositionLibrary.maxRecords = 100`——超限自动删最旧（文件+记录），保留最新 100 张。
- 测试：`testCapacityLimitRemovesOldest`（105 次入库存后 count=100、目录文件数=201、保留记录全部可加载）。


## E9 连拍队列 ✅

- **问题**：拍摄渲染+保存约 1s，期间按快门被静默丢弃，连拍体验断裂。
- **方案**：`queuedCapture` 队列（只保留最新一次请求，不堆积）——拍摄中按快门入队，当前张保存完成后立即执行；`CaptureRequest` 增加 `useBracket` 字段随队列传递，`beginCapture` 抽出复用。
- 当前：121 测试全绿。


## E8 批量 look 条 + 自检页分享 ✅

- **批量 look 条**：批量编辑页加 5 种风格选择条，切换时用各结果存的构图上下文重渲染（generation 防旧任务覆盖），批量出片风格一致。
- **自检页分享**：诊断信息（机型/热态/耗时/策略/镜头/变焦/熔断/会话状态）拼成文本，工具栏 ShareLink 一键导出——真机验收时直接把自检结果贴给开发者。
- 当前：121 测试全绿。


## E7 CI + 覆盖率门禁 ✅

- **问题**：仓库已推 GitHub 但无自动化测试，推送无回归保护。
- **方案**：`.github/workflows/ci.yml`（push/PR 触发：xcodegen + xcodebuild test + 覆盖率报告）；`scripts/coverage.sh` 双指标——全 app 报告（当前 30.5%，UI 层由 UI 测试/真机验收保护）+ **算法层（Core/Vision/Director）80% 门槛**（当前 83.8%，1949/2325 行，单测真正保护的部分）。
- 验证：本机 `./scripts/coverage.sh 80` 通过。


## E5 一键保存全部变体 + E6 性能基准 ✅

- **E5**：拍后回看/相册编辑底部加「全部保存」——三变体渲染完成即可一键写入相册（含偏好学习信号），省三次点选。
- **E6**：`PerformanceTests`——CropPlanner 与 CompositionRules 各 200 次/measure（不设 baseline 避免 CI 波动），性能回归可观测。
- 当前：121 测试全绿（119 + 2 性能）。


## E4 AE/AF 锁定 ✅

- **问题**：逆光/背光场景曝光漂移，长按不能锁定曝光（系统相机标配）。
- **方案**：长按取景器 0.5s → 在最近对焦点（或画面中心）对焦/测光，0.35s 后锁定 focus/exposure mode；顶部金色「AE/AF 锁定 · 点按解锁」徽标；点按任意处恢复连续对焦测光。快门忙碌时按快门给轻触觉反馈（不静默吞）。
- 测试：AVFoundation 调用无单测，构建 + UI 冒烟回归保护（119 测试全绿）。


## E3 UI 冒烟测试 ✅

- **问题**：项目 0 个 UI 测试，启动崩溃/权限流回归没有任何自动保护。
- **方案**：新增 `ShotKitUITests` target + `CameraSmokeTests`——启动 App、中断式处理相机权限系统弹窗、断言任一相机状态页（加载中/权限说明/无相机占位）正常渲染。模拟器无相机，最终落到「没有找到可用相机」占位页——这本身验证了状态机与 UI 兜底。
- 当前：119 测试全绿（118 单测 + 1 UI 冒烟）。


## E1 构图教学点评 + E2 批量入库闭环 ✅

- **E1**：`CompositionCoach.explain` 把算法决策翻译成一句话点评——景别与主体占比、视线留白方向（yaw>0 看向右→右侧留白）、对称锁中线、引导线锚点、头部留白百分比、文字保护、画质保留比例。拍后回看与相册编辑页在变体条下方显示前 2 条（随选中变体变化）。
- **E2**：批量保存成功后原图入作品库（非破坏编辑闭环），随时可单张重构图。
- 测试：`CompositionCoachTests`（视线留白方向、对称、合影、头部留白+画质）。


## D1 导演全链路测试 ✅

- **问题**：MasterDirector 是构图决策核心，但一直只有间接测试（CropPlanner/评分单独测过，ingest 管线本身没测）。
- **方案**：`MasterDirectorTests` 8 个测试覆盖全链路——场景自动检测、裁切计划+评分、手动变焦压制自动变焦、裁切过小时变焦请求（异步等 ZoomAdvisor settle）、瞬间峰值触发捕捉、新鲜度门控、偏好学习驱动裁切大小。`MasterDirector` 加 `init(preferenceStore:)` 支持测试隔离。
- **顺带修正**：测试暴露 `PreferenceLearner.fillAdjustment` 语义反转——原 0.85（紧凑）会把主体占比调小（更宽松），已改为 1.15（紧凑）/0.85（留白）。
- 测试：`MasterDirectorTests`（8 个，含异步）。


## C6 前后镜头+闪光灯 + C7 真机自检页 ✅

- **C6**：`CameraPolicy` 纯函数（方向/镜像/闪光循环，可单测）——前置分析用 `.rightMirrored`（分析坐标系与镜像预览一致）、预览与成片水平镜像（自拍习惯）、闪光灯 auto→on→off 三态循环（无闪光设备恒 off）。`switchCamera` 重建 input 后更新变焦范围/诊断信息并重放 pending 控件；`PhotoProcessor.render` 加 `mirrored` 参数处理前置成片。
- **C7**：`DiagnosticsScreen` 自检页（取景器齿轮入口）——机型/热状态/Vision 耗时/当前节流策略；镜头类型/变焦范围/切换点/照片最大尺寸/闪光支持；HDR 建议/渲染熔断/会话状态；拍摄一张查看实际分辨率。
- 测试：`CameraPolicyTests`（镜像映射、闪光循环、无闪光恒 off、补光计支持）。


## C5 非破坏编辑 ✅

- **问题**：成片保存后构图数据丢失，换风格/换变体要重拍。
- **方案**：`CompositionLibrary`——保存成片时原图副本 + 缩略图写入 Documents/Compositions（index.json 索引）；作品库网格随时重开编辑页（重新静态分析 + 三变体 + 5 look，算法确定性无需存中间渲染）。
- 入口：拍后回看/相册编辑保存成功自动入库；取景器「作品」按钮打开作品库；支持删除。
- 测试：`CompositionLibraryTests`（增删读回环、时间倒序、磁盘持久化）。


## C3 横屏照片 + C4 风格 look ✅

- **C3**：`StaticPhotoAnalyzer.makeBuffer` 返回 `StaticBuffer`（buffer + orientation + upright 三件套）——横图直接缩放不旋转（.up/upright=false），竖图保持旋转路径（.right/upright=true）。
- **C4**：`LookPreset` 新增胶片（褪色暖调+暗角）与硬调（高反差黑白+强暗角）；`PhotoEditorScreen` 加 look 选择条（5 种风格），切换重渲染全部变体（generation 防旧任务覆盖）；首次分析默认用场景推荐 look。
- 测试：`LandscapePhotoTests`（横图 buffer 方向/尺寸/左右像素、analyze 宽高比）、`NewLookTests`（film/noir 渲染）。


## C1 相册批量 + C2 成片前后对比 ✅

- **C1 相册批量**：PHPicker 多选（不限张数）→ `BatchProcessor` 串行队列逐张静态分析 + 安全构图渲染（进度回调主线程、支持取消）→ 网格结果页「全部保存」一次写入相册。
- **C2 前后对比**：`BeforeAfterPreview` 组件——按住显示原图、松开显示成片，底部提示「按住对比原图」。拍后回看、相册编辑、批量网格三处共用。
- 测试：`BatchProcessorTests`（顺序、进度回调、取消）。


## B6 设备分级门控 + B3 渲染容错 ✅

- **B6**：`DeviceTier.supportsBracket`（实测处理耗时 EMA × 热状态）——serious/critical 热态永远禁用 HDR；fair 预算 0.20s；nominal 预算 0.30s。Director 每帧更新 `averageProcessing`，`shouldUseBracket` 双重门控。
- **B3**：`RenderHealth` 熔断器——连续 3 次渲染失败（30s 窗口）后打开熔断，后续拍照跳过裁切/调色直接存原图；成功一次复位。单次失败回退保存原图（对标美摄「渲染失败画原始输入」）。
- 测试：`DeviceTierTests`（热态×耗时预算矩阵）、`RenderHealthTests`（熔断触发/复位/窗口过期）。


## A19 相册照片一键大师构图 ✅

- **问题**：大师构图只在拍摄时可用，用户相册里的旧照片无法增值（美摄「编辑期智能构图」场景）。
- **方案**：
  - `StaticPhotoAnalyzer`：任意竖图 → 缩放 → 绕中心顺时针 90° → 渲染成 420f 横 buffer（与相机视频帧同构），复用 CompositionAnalyzer 全部管线（Vision 方向、亮度统计都不改）。
  - 相册入口（zoomRow「相册」按钮）→ PHPicker 选图 → `PhotoEditorScreen`：静态分析出大师分与场景模式，三种变体（安全/特写/留白）点选保存。
  - `VariantRendering`/`VariantStrip` 从 ReviewScreen 抽出共享，拍后回看与相册编辑同一套渲染管线。
- **测试**：`StaticPhotoAnalyzerTests`（旋转方向用左白右黑图验证 Y 平面、变体渲染比例、静态分析全流程）。
- **注意**：旋转方向由测试锁定（顺时针，顶部朝右）；buffer 尺寸随图片自适应（小图不放大）。

## A9 引导线/对称 + 黄金分割 ✅

- **问题**：建筑/街道缺构图约束；锚点只有三分和居中，缺黄金分割。
- **方案**：
  - **对称检测**：16×24 亮度粗网格（分析器采样循环顺手聚合，零额外请求），关于竖直中线做镜像差 → 对称分数。分数 > 0.72 判定对称场景：锚点锁中线，主体偏离中线扣分 + 提示「对称场景，往中间站一点」。
  - **引导线检测**：简化 Hough——粗网格中心差分梯度 > 0.10 的点按边缘法线方向投 8 个 bin，最高 bin = 主方向。输出斜率（y 向下：slope>0 向右下延伸 → 主体锚 0.382；slope<0 向右上延伸 → 锚 0.618）与强度（>0.35 才启用）。仅风景/街拍模式生效。
  - **黄金分割锚点**：视线留白 0.42/0.58 → 0.382/0.618；环境类默认 0.42 → 0.382；评分锚点候选集加入 0.382/0.618。
  - Stabilizer 对对称分数/斜率/强度做限幅平滑（斜率 snap 0.8 防抖）。
- **测试**：`GeometryFeaturesTests`（对称/非对称网格、右下/右上对角亮带检测）、`GoldenRatioTests`（默认黄金分割、引导线驱动锚点、对称优先级、弱引导线不动、评分扣分）。
- **注意**：Hough 只有 8 个方向 bin，斜率量化粗糙；对角线测试证实符号正确，真机需验证道路/栏杆场景的命中率。

## A16 文字区域保护 ✅

- **问题**：美摄把「切字」与「断头」并列为零容忍；招牌、字幕、路牌被裁切框切开是肉眼可见的低级错误。
- **方案**：
  - `VNRecognizeTextRequest`（fast 级，隔帧跑）识别文字框。
  - 裁切框若切到文字，按位移最小原则平移：候选 = 框顶/框底对齐字顶/字底（包含）或对齐字底/字顶（排除），零切字解即停。
  - 判定用「文字核心」内缩 0.001，避免浮点误差把贴边对齐误判为切字。
  - 仍避不开时 `clippedTextCount > 0` 扣分 + 提示「裁切会切断文字，换个角度」。
- **测试**：`TextProtectionTests`（平移避让、最小位移、框内文字不动、评分扣分）。

## A17 多构图方案 ✅

- **问题**：强制一种裁切，用户没有选择权——美摄「3-5 方案点选」是体验分水岭。
- **方案**：
  - `CropVariant`：安全构图（×1.0）/ 冲击力特写（×1.35）/ 环境留白（×0.65），同一主体占比倍率参数化。
  - 拍后回看页：主片自动保存，同时后台渲染两种变体供点选，选中即存相册。
  - `CapturedPhoto` 携带原片 + `RenderContext`（分析/模式/画幅/look/可见区），回看页复算变体。
- **测试**：`CropVariantTests`（三变体裁切面积单调关系）。

## A18 偏好学习 ✅

- **问题**：构图参数固定，无法「越用越懂用户审美」（美摄逻辑回归偏好学习）。
- **方案**：
  - `PreferenceLearner`：留白偏好 0...1（0=紧凑特写，1=环境留白），EMA 更新 + UserDefaults 持久化。
  - 信号：选特写 -0.15、选留白 +0.15、选安全 +0.05（轻微回归中性）。
  - 映射到主体占比倍率 0.85...1.15，导演每帧构图自动吸收。
- **测试**：`PreferenceLearnerTests`（信号方向、clamp、持久化、风格带）。

## A10 多帧曝光融合 ✅

- **问题**：逆光/夜景单帧只能保一头——要么脸黑要么天空死白。
- **方案**：
  - 触发：夜景暗部 >25% 或高光 >3%；普通模式需高光 >4% 且暗部 >30%（可预判，用户见「HDR 多帧」标识）。
  - 拍摄：`AVCapturePhotoBracketSettings` ±1EV 三连拍（HEVC、光学防抖开启），photo delegate 按序收集。
  - 对齐：`VNTranslationalImageRegistrationRequest` 平移配准（CI 与 Vision 坐标 y 轴相反，平移取反）。
  - 融合：**全系统滤镜、零自定义 kernel**——亮度灰度图（CIColorMatrix）→ 两条斜坡蒙版（高光换暗帧、阴影换亮帧）→ 高斯羽化 → CIBlendWithMask 两遍混合。
  - 关键坑（都栽过）：CIKernel 自定义核在模拟器上 CoreImage 内部 SIGSEGV；CIColorMatrix 在线性工作空间运算，sRGB 阈值要换算成线性值；矩阵输出必须 CIColorClamp，否则负 RGB/超 1 alpha 的非法预乘像素会让下游混合崩坏。
- **测试**：`ExposureFusionTests`（触发判定 + 三组纯色图验证：高光区换暗帧、阴影区换亮帧、中间调不动）。
- **注意**：三连拍约 1s，拍摄中锁快门；配准+融合在后台队列做。

## A8 多人构图 ✅

- **问题**：只取最大脸，合影时会把第二个人裁掉；远处路人也会污染构图。
- **方案**：
  - 收集全部人脸（Vision 本来就返回多张），面积 < 最大脸 12% 的视为路人排除。
  - 群体框 = 所有成员脸的并集，左右 +6% 呼吸、头顶 +5% 统一发顶、下巴下 +2%。
  - 群体目标占比 0.62（比单人 0.70 小），头顶留白 7%，水平居中。
  - 评分新增「合影铁律」：裁切框边缘 <1% 距离内有成员脸 = 严重扣分，提示「边缘的人快被切掉了，后退一点」。
- **测试**：`GroupFramingTests`（并集/padding、路人过滤、全员保留、景别）。

## A11 场景语义 ✅

- **问题**：自动模式只有「有没有人」这一个信号，拍食物/宠物/建筑都套同一套参数。
- **方案**：
  - `VNClassifyImageRequest`（ImageNet 1000 类，本机跑，约 2.5s 一次）。
  - 前 5 个标签按关键词集累计投票（food / pet / architecture / landscape），最高类 ≥0.35 才采信；宁可不分流，不分错模式。
  - 优先级：人脸/全身姿态 > 亮度 <0.22 夜景 > 标签 > 地平线/显著性。有人脸时标签永远不生效。
  - 新增两个隐式模式：美食（3:4、+0.2EV、3.0x、特写占比）与宠物（4:5、+0.2EV、2.8x），不出现在手动模式条里，由自动模式进入。
- **测试**：`SceneClassifierTests`（食物/宠物/建筑/风景标签、低置信度不采信、人脸优先于标签）。

## A13 性能自适应 ✅

- **问题**：隔帧节流是固定节奏，热状态和老机型没有被照顾。
- **方案**：`AnalysisThrottle` 策略表——热状态 × 实测平均耗时（EMA 0.2）共同决定：
  - 正常：0.12s / 姿态隔 2 帧 / 分类隔 20 帧
  - 正常但单帧 >0.15s（老机型）：自动降到 0.25s / 分类隔 40 帧
  - 发热 fair：0.2s；serious：0.3s 停分类；critical：0.5s / 姿态隔 4 帧 / 全停重活
  - 节流入口统一收进 Analyzer（CameraSession 的 0.12 硬编码已删）
- **测试**：`AnalysisThrottleTests`（四档热状态 + 自适应降频）。

## A14 陀螺仪水平 ✅

- **问题**：暗光下 VNDetectHorizon 检测不到，水平仪失效。
- **方案**：`MotionTiltProvider`（CMMotionManager 10Hz）提供设备 roll 兜底：
  - 画面倾斜角 = -roll（弧度→度）；正 = 向左倾，与视觉地平线约定一致
  - `HorizonFusion.pick`：视觉地平线优先，缺失时用陀螺仪；两者走同一条 Stabilizer/评分/水平仪管线
  - 测试宿主不启动 motion（权限/噪音），只验证纯函数
- **测试**：`MotionTiltTests`（角度换算、融合优先级）。
- **注意**：roll 符号映射（负号）需真机确认，若水平仪方向反了改 `angle(fromRoll:)` 一行。

## A15 决定性瞬间 ✅

- **问题**：快门时机全靠用户反应，表情/清晰度峰值转瞬即逝。
- **方案**：
  - `VNDetectFaceCaptureQualityRequest` 出人脸质量，与锐度取 min 得「瞬间质量」（没人脸时锐度 ×0.6 防风景误触）
  - `MomentDetector`：1.5s 滑动窗口峰值检测，质量 ≥ 0.72 且为窗口最高 → isPeak
  - UI：大师分旁 ⚡ 金色脉冲；无提示冲突时 hintBar 显示「最佳瞬间，现在！」
  - 「自动抓拍」开关（默认关）：峰值触发自动快门，冷却 2.5s 防连拍
- **测试**：`MomentDetectorTests`（低质量不触发、升降峰值、窗口过期、冷却、无人脸打折、默认关）。

## 真机验证点

- 预览、Vision 框、裁切框三者对齐（旋转/镜像）。
- yaw 留白方向是否符合直觉。
- 逆光时脸部提亮幅度与高光保留。
- 姿态在走路/蹲下/转身时的稳定性。
- 地平线检测在真实风景、城市、室内场景的命中率。
- 5 个 Vision 请求在旧机型上的帧率与发热。
- 多人合影：成员全保留、路人过滤是否符合直觉。
- 自动模式下的场景分流：拍食物/宠物/建筑是否进入对应模式。
