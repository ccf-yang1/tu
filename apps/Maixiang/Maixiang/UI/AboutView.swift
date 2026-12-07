import SwiftUI

struct AboutView: View {
    @EnvironmentObject private var model: AppModel
    @State private var showFullDisclaimer = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                header
                boundary
                emergency
                sources
                privacy
                fullDisclaimer
                footer
            }
            .padding(.horizontal, DS.pad)
            .padding(.bottom, 30)
        }
        .background(DS.paper)
        .navigationTitle("关于")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
    }

    private var header: some View {
        VStack(spacing: 8) {
            ZStack {
                RoundedRectangle(cornerRadius: 17, style: .continuous)
                    .fill(DS.ink)
                    .frame(width: 64, height: 64)
                Image(systemName: "waveform.path.ecg")
                    .font(.system(size: 26, weight: .medium))
                    .foregroundStyle(DS.card)
            }
            Text("脉象大全")
                .font(.serifTitle(22))
                .foregroundStyle(DS.ink)
            Text("二十八脉 · 指感 · 主病 · 方药与食疗")
                .font(.system(size: 10))
                .foregroundStyle(DS.ink3)
            Text("v1.0 · 全离线 · 无账号")
                .font(.system(size: 9))
                .foregroundStyle(DS.ink3.opacity(0.8))
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 10)
    }

    private var boundary: some View {
        NoteBox(text: "本应用不是医疗器械，也不提供诊疗。所有内容仅作中医脉学知识科普；脉象必须四诊合参，由执业中医师面诊判断；所列方药含处方药，请勿自行抓服。", tone: .warning)
    }

    private var emergency: some View {
        VStack(alignment: .leading, spacing: 9) {
            SectionHead(title: "这些情况请立即就医")
            VStack(spacing: 0) {
                emergencyRow("胸痛", "胸痛压榨感、放射到左臂或下颌，持续不缓解")
                Divider().background(Color(hex: 0xEBCFC2))
                emergencyRow("晕厥", "突然黑蒙、意识丧失、跌倒")
                Divider().background(Color(hex: 0xEBCFC2))
                emergencyRow("喘促", "不能平卧、说话断续、口唇发紫")
                Divider().background(Color(hex: 0xEBCFC2))
                emergencyRow("出血", "呕血、咯血、便血、崩漏不止")
                Divider().background(Color(hex: 0xEBCFC2))
                emergencyRow("脉绝", "脉微欲绝、四肢厥冷、大汗、血压测不到")
            }
            .background(DS.dangerBg)
            .clipShape(RoundedRectangle(cornerRadius: DS.radiusS, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: DS.radiusS, style: .continuous)
                    .stroke(Color(hex: 0xEBCFC2), lineWidth: 1)
            )
            Text("以上任一情况，请拨打 120 或前往急诊，不要在家「再摸摸脉看看」。")
                .font(.system(size: 9))
                .foregroundStyle(DS.ink3)
        }
    }

    private func emergencyRow(_ tag: String, _ text: String) -> some View {
        HStack(alignment: .top, spacing: 9) {
            Text(tag)
                .font(.system(size: 9.5, weight: .semibold))
                .foregroundStyle(Color(hex: 0x8E3F2C))
                .frame(width: 30, alignment: .leading)
            Text(text)
                .font(.system(size: 10))
                .foregroundStyle(Color(hex: 0x8E3F2C))
                .lineSpacing(1.8)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 11)
        .padding(.vertical, 9)
    }

    private var sources: some View {
        VStack(alignment: .leading, spacing: 9) {
            SectionHead(title: "内容来源")
            VStack(spacing: 0) {
                sourceRow("教材", "《中医诊断学》新世纪第四版，脉象特征与主病")
                Divider().background(DS.lineSoft)
                sourceRow("古籍", "《脉经》《濒湖脉学》《素问·平人气象论》《素问·三部九候论》")
                Divider().background(DS.lineSoft)
                sourceRow("方剂", "《伤寒论》《金匮要略》及规划教材方剂学，仅列方名与组成，不列剂量")
                Divider().background(DS.lineSoft)
                sourceRow("整理", "交叉核对科普中国、中国医药信息查询平台等公开资料")
            }
            .card(padding: 0)
        }
    }

    private func sourceRow(_ key: String, _ value: String) -> some View {
        HStack(alignment: .top, spacing: 9) {
            Text(key)
                .font(.system(size: 9.5))
                .foregroundStyle(DS.ink3)
                .frame(width: 30, alignment: .leading)
            Text(value)
                .font(.system(size: 10))
                .foregroundStyle(DS.ink2)
                .lineSpacing(2)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
    }

    private var privacy: some View {
        VStack(alignment: .leading, spacing: 9) {
            SectionHead(title: "隐私")
            VStack(spacing: 0) {
                sourceRow("联网", "不需要网络，全部内容打包在 App 内")
                Divider().background(DS.lineSoft)
                sourceRow("账号", "无注册、无登录、无埋点")
                Divider().background(DS.lineSoft)
                sourceRow("记录", "收藏只存本机，卸载即清空")
            }
            .card(padding: 0)
        }
    }

    private var fullDisclaimer: some View {
        VStack(alignment: .leading, spacing: 8) {
            Button {
                withAnimation(.easeInOut(duration: 0.2)) {
                    showFullDisclaimer.toggle()
                }
            } label: {
                HStack {
                    Text("完整免责声明")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(DS.ink)
                    Spacer()
                    Image(systemName: showFullDisclaimer ? "chevron.up" : "chevron.down")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(DS.ink3)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 11)
                .background(DS.card)
                .clipShape(RoundedRectangle(cornerRadius: DS.radiusS, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: DS.radiusS, style: .continuous)
                        .stroke(DS.line, lineWidth: 1)
                )
            }
            .buttonStyle(.plain)

            if showFullDisclaimer {
                Text(model.disclaimerText + "\n\n脉象会随体质、季节、情绪、饮食变化，单次把脉不能作为诊断依据。本 App 不收集任何健康数据，也不提供在线问诊、处方流转或 AI 辨证。若发现内容有误，欢迎指出，下一版会标注修订记录。")
                    .font(.system(size: 9.5))
                    .foregroundStyle(DS.ink3)
                    .lineSpacing(2.5)
                    .padding(.horizontal, 2)
            }
        }
    }

    private var footer: some View {
        Text("内容仅供学习与参考 · 不作为医疗依据")
            .font(.system(size: 9))
            .foregroundStyle(DS.ink3.opacity(0.8))
            .frame(maxWidth: .infinity)
            .padding(.top, 6)
    }
}
