import SwiftUI

/// 付费墙（P2）：ProEntitlements.tiers 双档对照 + 模拟购买。
/// StoreKit 接入点：将「模拟购买」替换为 StoreKit 2 的 Product.purchase()，
/// 权益解锁状态以 StoreKit 交易为准。
struct PaywallView: View {
    @Environment(\.dismiss) private var dismiss
    @AppStorage("shotkit.isPro") private var isPro = false

    var body: some View {
        NavigationStack {
            VStack(spacing: 20) {
                Text("ShotKit Pro")
                    .font(.system(size: 28, weight: .bold))
                    .padding(.top, 28)

                HStack(alignment: .top, spacing: 12) {
                    ForEach(ProEntitlements.tiers) { tier in
                        tierCard(tier)
                    }
                }
                .padding(.horizontal, 16)

                Button {
                    // StoreKit 接入点：Product.purchase() 成功后再置 true
                    isPro = true
                    dismiss()
                } label: {
                    Text("模拟购买 · 解锁 Pro")
                        .font(.system(size: 16, weight: .semibold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                        .background(Color.accentGold, in: RoundedRectangle(cornerRadius: 12))
                        .foregroundStyle(.black)
                }
                .padding(.horizontal, 16)

                Button("恢复购买（StoreKit 接入后生效）") { }
                    .font(.system(size: 13))
                    .foregroundStyle(.secondary)

                Spacer()
            }
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("关闭") { dismiss() }
                }
            }
        }
        .presentationDetents([.medium])
    }

    private func tierCard(_ tier: ProEntitlements.Tier) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(tier.name)
                .font(.system(size: 16, weight: .bold))
            ForEach(tier.features, id: \.self) { feature in
                HStack(alignment: .top, spacing: 4) {
                    Image(systemName: "checkmark")
                        .font(.system(size: 10, weight: .bold))
                        .padding(.top, 3)
                    Text(feature)
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(Color.black.opacity(0.06), in: RoundedRectangle(cornerRadius: 12))
    }
}
