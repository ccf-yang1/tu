import SwiftUI

struct HomeView: View {
    @EnvironmentObject private var model: AppModel
    @State private var showAbout = false

    private var readyCount: Int { Feature.all.filter { $0.status == .ready }.count }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 26) {
                header

                if !model.recents.isEmpty {
                    recentStrip
                }

                ForEach(Feature.Group.allCases, id: \.self) { group in
                    let items = Feature.all.filter { $0.group == group }
                    if !items.isEmpty {
                        section(group.rawValue, items: items)
                    }
                }

                footer
            }
            .padding(.horizontal, 18)
            .padding(.top, 4)
            .padding(.bottom, 28)
        }
        .background(DS.bg.ignoresSafeArea())
        .navigationTitle("InferFlux")
        .navigationBarTitleDisplayMode(.large)
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                Button {
                    showAbout = true
                } label: {
                    Image(systemName: "info.circle")
                        .font(.system(size: 16, weight: .regular))
                        .foregroundStyle(DS.text2)
                }
            }
        }
        .sheet(isPresented: $showAbout) {
            AboutView()
        }
    }

    // MARK: 头部

    private var header: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("把 LLM 推理系统拆开看")
                .font(.system(size: 19, weight: .semibold))
                .foregroundStyle(DS.text)
            Text("每个页面都是可交互的：拖动参数，实时看吞吐、延迟和瓶颈怎么变。全部离线运行。")
                .font(.system(size: 13))
                .foregroundStyle(DS.text2)
                .lineSpacing(3)
                .fixedSize(horizontal: false, vertical: true)

            HStack(spacing: 8) {
                TagChip(text: "\(readyCount) 个可用", accent: true)
                TagChip(text: "\(Feature.all.count - readyCount) 个开发中")
                TagChip(text: "离线")
            }
            .padding(.top, 4)
        }
    }

    // MARK: 最近打开

    private var recentStrip: some View {
        VStack(alignment: .leading, spacing: 9) {
            Text("最近打开")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(DS.text3)
                .textCase(.uppercase)
                .tracking(0.6)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 10) {
                    ForEach(model.recents.compactMap { id in Feature.all.first { $0.id == id } }) { f in
                        NavigationLink(value: f.id) {
                            HStack(spacing: 8) {
                                Image(systemName: f.symbol)
                                    .font(.system(size: 13, weight: .medium))
                                    .foregroundStyle(Color(hex: f.tint))
                                Text(f.title)
                                    .font(.system(size: 12.5, weight: .medium))
                                    .foregroundStyle(DS.text)
                                    .lineLimit(1)
                            }
                            .padding(.horizontal, 12)
                            .padding(.vertical, 9)
                            .background(
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .fill(DS.panel2)
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .strokeBorder(DS.line, lineWidth: 1)
                            )
                        }
                        .buttonStyle(PressableButtonStyle())
                    }
                }
                .padding(.horizontal, 1)
            }
        }
    }

    // MARK: 分组

    private func section(_ title: String, items: [Feature]) -> some View {
        VStack(alignment: .leading, spacing: 11) {
            HStack(spacing: 8) {
                Text(title)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(DS.text3)
                    .textCase(.uppercase)
                    .tracking(0.8)
                Rectangle()
                    .fill(DS.line)
                    .frame(height: 1)
            }

            VStack(spacing: 11) {
                ForEach(items) { f in
                    FeatureCard(feature: f)
                }
            }
        }
    }

    private var footer: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text("基于 Abatom 的开源项目 InferFlux 重写")
                .font(.system(size: 11))
                .foregroundStyle(DS.text3)
            Text("CC BY-NC 4.0 · 仅供个人非商业使用")
                .font(.system(size: 11))
                .foregroundStyle(DS.text3)
        }
        .padding(.top, 8)
    }
}

// MARK: - 卡片

struct FeatureCard: View {
    let feature: Feature
    @EnvironmentObject private var model: AppModel

    private var tint: Color { Color(hex: feature.tint) }
    private var available: Bool { feature.status == .ready }

    var body: some View {
        if available {
            NavigationLink(value: feature.id) {
                content
            }
            .buttonStyle(PressableButtonStyle())
            .simultaneousGesture(TapGesture().onEnded { model.markOpened(feature.id) })
        } else {
            content
                .opacity(0.52)
        }
    }

    private var content: some View {
        HStack(alignment: .top, spacing: 13) {
            ZStack {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(
                        LinearGradient(colors: [tint.opacity(0.26), tint.opacity(0.07)],
                                       startPoint: .topLeading, endPoint: .bottomTrailing)
                    )
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(tint.opacity(0.32), lineWidth: 1)
                Image(systemName: feature.symbol)
                    .font(.system(size: 19, weight: .medium))
                    .foregroundStyle(tint)
            }
            .frame(width: 46, height: 46)

            VStack(alignment: .leading, spacing: 6) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(feature.title)
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(DS.text)
                    Spacer(minLength: 4)
                    if !available {
                        Text("开发中")
                            .font(.system(size: 10, weight: .medium))
                            .foregroundStyle(DS.text3)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 2)
                            .background(
                                RoundedRectangle(cornerRadius: 5, style: .continuous)
                                    .fill(DS.panel2)
                            )
                    } else {
                        Image(systemName: "chevron.right")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(DS.text3)
                    }
                }

                Text(feature.subtitle)
                    .font(.system(size: 12.5))
                    .foregroundStyle(DS.text2)
                    .lineSpacing(2.5)
                    .fixedSize(horizontal: false, vertical: true)
                    .multilineTextAlignment(.leading)

                HStack(spacing: 6) {
                    ForEach(feature.tags, id: \.self) { tag in
                        TagChip(text: tag, accent: tag == feature.tags.first && available)
                    }
                }
                .padding(.top, 1)
            }
        }
        .card(padding: 14)
    }
}
