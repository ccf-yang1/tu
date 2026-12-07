import SwiftUI

/// 首启免责弹层：不可下滑关闭，必须点“我知道了”。
struct DisclaimerView: View {
    @EnvironmentObject private var model: AppModel

    var body: some View {
        ZStack {
            DS.paper.ignoresSafeArea()
            VStack(spacing: 0) {
                Spacer(minLength: 20)

                ZStack {
                    Circle()
                        .fill(DS.ink)
                        .frame(width: 62, height: 62)
                    Image(systemName: "waveform.path.ecg")
                        .font(.system(size: 24, weight: .medium))
                        .foregroundStyle(DS.card)
                }
                .padding(.bottom, 18)

                Text("先说清楚")
                    .font(.serifTitle(26))
                    .foregroundStyle(DS.ink)
                Text("脉象大全 · 中医脉学知识手册")
                    .font(.system(size: 11))
                    .foregroundStyle(DS.ink3)
                    .padding(.top, 5)

                VStack(alignment: .leading, spacing: 12) {
                    point("book.closed", "这不是诊断工具", "所有内容只作中医科普，不能替代医师面诊。脉象必须四诊合参。")
                    point("pills", "方药不要自己抓", "所列方剂含处方药，只写方名与组成，不写剂量，请勿照方自行服用。")
                    point("cross.case", "这些情况直接就医", "胸痛、晕厥、大出血、喘促、脉微欲绝，请立即拨打 120。")
                }
                .padding(.horizontal, 22)
                .padding(.top, 24)

                Spacer(minLength: 16)

                Text(model.disclaimerText)
                    .font(.system(size: 9.5))
                    .foregroundStyle(DS.ink3)
                    .lineSpacing(2.5)
                    .padding(.horizontal, 24)
                    .padding(.bottom, 18)

                Button {
                    model.acceptDisclaimer()
                } label: {
                    Text("我知道了")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(Color(hex: 0xFBF7EC))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 13)
                        .background(DS.ink)
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
                .padding(.horizontal, 22)

                Text("继续即表示你理解并接受以上边界")
                    .font(.system(size: 9))
                    .foregroundStyle(DS.ink3)
                    .padding(.top, 10)
                    .padding(.bottom, 24)
            }
        }
        .interactiveDismissDisabled()
    }

    private func point(_ icon: String, _ title: String, _ body: String) -> some View {
        HStack(alignment: .top, spacing: 11) {
            Image(systemName: icon)
                .font(.system(size: 13))
                .foregroundStyle(DS.cinnabar)
                .frame(width: 20, height: 20)
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundStyle(DS.ink)
                Text(body)
                    .font(.system(size: 10.5))
                    .foregroundStyle(DS.ink2)
                    .lineSpacing(2)
            }
        }
    }
}
