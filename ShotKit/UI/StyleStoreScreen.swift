import SwiftUI

/// 风格商店（P2）：内置风格列表 + Pro 锁定态。
/// Pro 状态暂用 @AppStorage 模拟；StoreKit 接入后替换为真实购买状态。
struct StyleStoreScreen: View {
    @AppStorage("shotkit.isPro") private var isPro = false
    @State private var showPaywall = false

    var body: some View {
        List {
            Section {
                Text(isPro ? "Pro 已解锁 · 全部风格可用" : "免费版 · 解锁 Pro 使用全部风格")
                    .font(.system(size: 13))
                    .foregroundStyle(.secondary)
            }
            Section("内置风格") {
                ForEach(Array(LookPreset.allCases.enumerated()), id: \.element.id) { index, preset in
                    Button {
                        if !isPro && !ProEntitlements.isLookFree(index: index) {
                            showPaywall = true
                        }
                    } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(preset.title)
                                    .font(.system(size: 15, weight: .semibold))
                                Text(preset.subtitle)
                                    .font(.system(size: 12))
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            if isPro || ProEntitlements.isLookFree(index: index) {
                                Image(systemName: "checkmark.circle.fill")
                                    .foregroundStyle(.green)
                            } else {
                                Image(systemName: "lock.fill")
                                    .foregroundStyle(.orange)
                            }
                        }
                    }
                    .buttonStyle(.plain)
                }
            }
            Section {
                Button(isPro ? "已解锁 Pro（模拟）" : "升级 Pro") {
                    showPaywall = true
                }
                .font(.system(size: 15, weight: .semibold))
            }
        }
        .navigationTitle("风格商店")
        .sheet(isPresented: $showPaywall) {
            PaywallView()
        }
    }
}
