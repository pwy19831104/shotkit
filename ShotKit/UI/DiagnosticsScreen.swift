import SwiftUI
import UIKit

/// 真机自检页：设备/相机/运行时指标一览 + 拍摄测试。
/// 模拟器可构建（相机信息显示占位），真机用于验收。
struct DiagnosticsScreen: View {
    @ObservedObject var camera: CameraSession
    @ObservedObject var director: MasterDirector
    let onClose: () -> Void

    @State private var statsRefresh = 0

    var body: some View {
        NavigationStack {
            List {
                Section("设备") {
                    row("机型", "\(UIDevice.current.model) · iOS \(UIDevice.current.systemVersion)")
                    row("机型档位", camera.deviceProfile.deviceClass.description)
                    row("变焦档策略", camera.deviceProfile.zoomStops.map { String(format: "%.1fx", $0) }.joined(separator: " / "))
                    row("策略表", "HDR \(camera.deviceProfile.bracketDefault ? "默认开" : "默认关") · 采样 \(String(format: "%.2fs", camera.deviceProfile.analysisInterval)) · 连拍 \(camera.deviceProfile.burstCapacity) 张")
                    row("热状态", thermalText)
                    row("Vision 平均耗时", String(format: "%.0f ms", director.averageProcessing * 1000))
                    row("分析策略", policyText)
                }
                Section("风格商店") {
                    NavigationLink("风格与订阅") {
                        StyleStoreScreen()
                    }
                }
                Section("相机") {
                    row("镜头", camera.position == .back ? "后置" : "前置")
                    row("设备类型", camera.deviceType)
                    row("变焦范围", String(format: "%.1fx – %.1fx", camera.minZoom, camera.maxZoom))
                    row("镜头切换点", switchOverText)
                    row("照片最大尺寸", camera.photoMaxDimension)
                    row("闪光灯", camera.hasFlash ? "支持" : "无")
                    row("补光灯", camera.hasTorch ? "支持" : "无")
                    row("HDR 多帧", director.shouldUseBracket ? "建议开启" : "关闭")
                    row("渲染熔断", camera.isRenderBroken ? "已熔断" : "正常")
                    row("会话状态", "\(camera.lifecycleState)")
                }
                Section("当前场景参数") {
                    ForEach(director.effectiveMode.parameterTable, id: \.0) { entry in
                        row(entry.0, entry.1)
                    }
                }
                Section("使用统计") {
                    row("总拍摄", "\(ShotStats.shared.totalShots)")
                    row("HDR 多帧", "\(ShotStats.shared.hdrShots)")
                    row("自动抓拍", "\(ShotStats.shared.momentCaptures)")
                    row("批量处理", "\(ShotStats.shared.batchImages) 张")
                    ForEach(ShotStats.shared.modeCounts(), id: \.mode.rawValue) { item in
                        row("场景 · \(item.mode.title)", "\(item.count)")
                    }
                    Button("清零统计") {
                        ShotStats.shared.reset()
                        statsRefresh += 1
                    }
                    .font(.system(size: 13))
                    .foregroundStyle(.red)
                }
                .id(statsRefresh)
                Section("最近拍摄指标") {
                    if let metrics = ShotStats.shared.lastMetrics {
                        Text(metrics.summary)
                            .font(.system(size: 12))
                            .foregroundStyle(.secondary)
                    } else {
                        Text("暂无——拍摄后自动记录")
                            .font(.system(size: 12))
                            .foregroundStyle(.secondary)
                    }
                }
                Section("拍摄测试") {
                    Button("拍摄一张查看分辨率") {
                        camera.capture(plan: nil,
                                       aspect: .fourFive,
                                       look: .natural,
                                       analysis: nil,
                                       mode: .auto,
                                       visible: CGRect(x: 0, y: 0, width: 1, height: 1))
                    }
                    if let processing = camera.lastProcessingTime {
                        row("最近处理耗时", "\(Int(processing * 1000)) ms")
                    }
                    if let photo = camera.lastCapture {
                        row("成片尺寸", "\(Int(photo.image.size.width))×\(Int(photo.image.size.height))")
                        row("原图尺寸", "\(Int(photo.original.size.width))×\(Int(photo.original.size.height))")
                    }
                    if let error = camera.lastError {
                        row("最近错误", error)
                    }
                }
            }
            .navigationTitle("真机自检")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    HStack(spacing: 14) {
                        ShareLink(item: shareText) {
                            Image(systemName: "square.and.arrow.up")
                        }
                        Button("关闭") { onClose() }
                    }
                }
            }
        }
        .preferredColorScheme(.dark)
    }

    private func row(_ title: String, _ value: String) -> some View {
        HStack {
            Text(title).foregroundStyle(.secondary)
            Spacer(minLength: 8)
            Text(value)
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .font(.system(size: 13))
    }

    private var thermalText: String {
        switch ProcessInfo.processInfo.thermalState {
        case .nominal: return "正常"
        case .fair: return "微热"
        case .serious: return "发热"
        case .critical: return "严重"
        @unknown default: return "未知"
        }
    }

    private var policyText: String {
        let policy = AnalysisThrottle.policy(thermal: ProcessInfo.processInfo.thermalState,
                                             averageProcessing: director.averageProcessing)
        return "间隔 \(String(format: "%.0f", policy.frameInterval * 1000))ms · 姿态/\(policy.poseStride)帧 · 分类/\(policy.classifyStride)帧"
    }

    private var shareText: String {
        """
        ShotKit 真机自检
        机型: \(UIDevice.current.model) · iOS \(UIDevice.current.systemVersion)
        热状态: \(thermalText)
        Vision 平均耗时: \(String(format: "%.0f", director.averageProcessing * 1000)) ms
        分析策略: \(policyText)
        镜头: \(camera.position == .back ? "后置" : "前置")
        设备类型: \(camera.deviceType)
        变焦范围: \(String(format: "%.1fx – %.1fx", camera.minZoom, camera.maxZoom))
        镜头切换点: \(switchOverText)
        照片最大尺寸: \(camera.photoMaxDimension)
        闪光灯: \(camera.hasFlash ? "支持" : "无")
        补光灯: \(camera.hasTorch ? "支持" : "无")
        HDR 多帧: \(director.shouldUseBracket ? "建议开启" : "关闭")
        渲染熔断: \(camera.isRenderBroken ? "已熔断" : "正常")
        会话状态: \(camera.lifecycleState)
        """
    }

    private var switchOverText: String {
        camera.switchOverZooms.isEmpty
            ? "—"
            : camera.switchOverZooms.map { String(format: "%.1fx", $0) }.joined(separator: ", ")
    }
}
