import SwiftUI

struct AboutView: View {
    @Environment(\.dismiss) private var dismiss

    private let repoURL = URL(string: "https://github.com/Abatom/inferflux")!
    private let licenseURL = URL(string: "https://creativecommons.org/licenses/by-nc/4.0/")!

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 18) {
                    header

                    infoCard(
                        title: "来源与许可",
                        rows: [
                            ("原始项目", "InferFlux · Abatom"),
                            ("许可协议", "CC BY-NC 4.0"),
                            ("本 App", "非商业个人使用"),
                        ],
                        footer: "本 App 是对原项目 8 个可视化页面的原生重写，页面结构、计算模型与文案均来自原作者。按许可要求保留署名；不得用于商业用途。"
                    )

                    linkCard

                    infoCard(
                        title: "关于计算",
                        rows: [],
                        footer: "两个计算器的公式与参数预设逐条移植自原项目，同一组输入会得到与网页版完全一致的结果。所有模型都是一阶估算：未计入调度、采样、通信与内存碎片，结论用于看趋势和量级，不能直接当作采购依据。"
                    )

                    infoCard(
                        title: "隐私",
                        rows: [
                            ("网络", "不发起任何请求"),
                            ("数据", "参数只存在本机"),
                            ("统计", "无"),
                        ],
                        footer: nil
                    )

                    Text("Built natively with SwiftUI & SceneKit")
                        .font(.system(size: 10.5))
                        .foregroundStyle(DS.text3)
                        .padding(.top, 4)
                }
                .padding(.horizontal, 18)
                .padding(.vertical, 14)
            }
            .background(DS.bg.ignoresSafeArea())
            .navigationTitle("关于")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("完成") { dismiss() }
                        .fontWeight(.medium)
                }
            }
        }
        .preferredColorScheme(.dark)
    }

    private var header: some View {
        VStack(spacing: 10) {
            ZStack {
                RoundedRectangle(cornerRadius: 21, style: .continuous)
                    .fill(
                        LinearGradient(colors: [DS.accent.opacity(0.30), DS.cyan.opacity(0.12)],
                                       startPoint: .topLeading, endPoint: .bottomTrailing)
                    )
                RoundedRectangle(cornerRadius: 21, style: .continuous)
                    .strokeBorder(DS.accent.opacity(0.30), lineWidth: 1)
                Image(systemName: "waveform.path.ecg.rectangle")
                    .font(.system(size: 34, weight: .medium))
                    .foregroundStyle(DS.text)
            }
            .frame(width: 84, height: 84)

            Text("InferFlux")
                .font(.system(size: 22, weight: .bold))
                .foregroundStyle(DS.text)

            Text("推理系统可视化 · 原生版 1.0")
                .font(.system(size: 12))
                .foregroundStyle(DS.text3)
        }
        .padding(.top, 8)
    }

    private func infoCard(title: String, rows: [(String, String)], footer: String?) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(title)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(DS.text3)
                .textCase(.uppercase)
                .tracking(0.6)
                .padding(.bottom, 10)

            VStack(spacing: 0) {
                ForEach(Array(rows.enumerated()), id: \.offset) { index, row in
                    HStack {
                        Text(row.0)
                            .font(.system(size: 13))
                            .foregroundStyle(DS.text2)
                        Spacer()
                        Text(row.1)
                            .font(.system(size: 13, weight: .medium))
                            .foregroundStyle(DS.text)
                    }
                    .padding(.vertical, 8)

                    if index < rows.count - 1 {
                        Rectangle().fill(DS.line).frame(height: 0.7)
                    }
                }
            }

            if let footer {
                Text(footer)
                    .font(.system(size: 11.5))
                    .foregroundStyle(DS.text3)
                    .lineSpacing(3)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, rows.isEmpty ? 0 : 10)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card(padding: 14)
    }

    private var linkCard: some View {
        VStack(spacing: 0) {
            Link(destination: repoURL) {
                linkRow("GitHub 原项目", "github.com/Abatom/inferflux")
            }
            Rectangle().fill(DS.line).frame(height: 0.7)
            Link(destination: licenseURL) {
                linkRow("许可协议全文", "CC BY-NC 4.0")
            }
            Rectangle().fill(DS.line).frame(height: 0.7)
            Link(destination: URL(string: "https://github.com/sgl-project/sglang")!) {
                linkRow("参考实现", "SGLang")
            }
        }
        .card(padding: 0)
    }

    private func linkRow(_ title: String, _ detail: String) -> some View {
        HStack(spacing: 10) {
            Text(title)
                .font(.system(size: 13))
                .foregroundStyle(DS.text)
            Spacer()
            Text(detail)
                .font(.system(size: 11.5))
                .foregroundStyle(DS.text3)
                .lineLimit(1)
            Image(systemName: "arrow.up.right")
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(DS.accent)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 13)
        .contentShape(Rectangle())
    }
}
