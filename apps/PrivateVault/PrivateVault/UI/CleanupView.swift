import SwiftUI
import UIKit

// MARK: - 待清理列表

struct CleanupRoot: View {
    @EnvironmentObject private var app: AppModel
    @Environment(\.dismiss) private var dismiss

    var onOpenBatch: (String) -> Void
    var embedded: Bool = false

    @State private var showConfirmAll = false

    private var batches: [ImportBatch] { app.index?.pendingBatches ?? [] }
    private var totalCount: Int { app.pendingCleanupCount }

    var body: some View {
        ZStack {
            PV.bg.ignoresSafeArea()
            VStack(spacing: 0) {
                if embedded {
                    PVHeader(title: "待清理", subtitle: "导入后原图仍需你手动删除") {
                        if !batches.isEmpty { confirmAllAction }
                    }
                } else {
                    PVNavBar(title: "待清理", backTitle: "相册", onBack: { dismiss() }) {
                        if !batches.isEmpty { confirmAllAction }
                    }
                }

                if batches.isEmpty {
                    PVEmptyState(icon: "checkmark.circle",
                                 title: "没有待清理的原图",
                                 message: "导入照片后，这里会列出还需要你去系统相册删除的那几批。")
                } else {
                    ScrollView {
                        VStack(spacing: 12) {
                            PVCard {
                                HStack(alignment: .firstTextBaseline) {
                                    Text("\(totalCount) 张原图待删除")
                                        .font(.system(size: 15, weight: .semibold))
                                        .foregroundColor(PV.fg)
                                    Spacer()
                                    Text("\(batches.count) 个批次")
                                        .font(.system(size: 11))
                                        .foregroundColor(PV.redText)
                                }
                                .padding(.bottom, 4)
                                Text("导入后原图仍在系统相册中，仍会同步到 iCloud。请对照缩略图逐一删除。")
                                    .font(.system(size: 11.5))
                                    .foregroundColor(PV.fg3)
                                    .lineSpacing(2)
                                    .fixedSize(horizontal: false, vertical: true)
                            }

                            // 多批时不必一个个点进去：确认全部已删除，一次清空列表
                            PVButton(title: "全部标记为已删除", icon: "checkmark.circle", style: .soft) {
                                showConfirmAll = true
                            }

                            ForEach(batches) { batch in
                                Button {
                                    onOpenBatch(batch.id)
                                } label: {
                                    PVCard {
                                        HStack(alignment: .center, spacing: 12) {
                                            ZStack {
                                                RoundedRectangle(cornerRadius: 9, style: .continuous)
                                                    .fill(PV.redSoft).frame(width: 30, height: 30)
                                                Image(systemName: "exclamationmark.triangle.fill")
                                                    .font(.system(size: 13))
                                                    .foregroundColor(PV.redText)
                                            }
                                            VStack(alignment: .leading, spacing: 2) {
                                                Text(Fmt.dayTime(batch.createdAt))
                                                    .font(.system(size: 14.5))
                                                    .foregroundColor(PV.fg)
                                                Text("\(batch.count) 张 · 未确认")
                                                    .font(.system(size: 11.5))
                                                    .foregroundColor(PV.fg3)
                                            }
                                            Spacer(minLength: 4)
                                            ThumbStrip(ids: previewIDs(batch))
                                            PVChevron()
                                        }
                                    }
                                }
                                .buttonStyle(.plain)
                            }

                            PVCallout(kind: .info,
                                      text: "App 没有「删除相册」权限，不会自动删除任何原图。确认后只把这一批移出本列表。")
                                .padding(.top, 2)
                        }
                        .padding(.horizontal, 20)
                        .padding(.bottom, 24)
                    }
                }
            }
        }
        .confirmationDialog("全部标记为已删除？", isPresented: $showConfirmAll, titleVisibility: .visible) {
            Button("全部确认（\(batches.count) 个批次 · \(totalCount) 张）", role: .destructive) {
                Task { await app.confirmAllCleanup() }
            }
            Button("取消", role: .cancel) {}
        } message: {
            Text("请确认系统相册里对应的原图都已经删掉。这里只清空待清理列表，不会删除 App 里的照片。")
        }
    }

    private var confirmAllAction: some View {
        Button { showConfirmAll = true } label: {
            Text("全部确认")
                .font(.system(size: 13, weight: .semibold))
                .foregroundColor(PV.gold)
                .padding(.horizontal, 12)
                .frame(height: 32)
                .background(PV.goldSoft)
                .clipShape(Capsule())
        }
        .buttonStyle(.plain)
    }

    private func previewIDs(_ batch: ImportBatch) -> [String] {
        (app.index?.photos(inBatch: batch.id) ?? []).prefix(3).map(\.id)
    }
}

// MARK: - 缩略图条

struct ThumbStrip: View {
    let ids: [String]
    @EnvironmentObject private var app: AppModel
    @State private var images: [UIImage] = []

    var body: some View {
        HStack(spacing: 4) {
            ForEach(Array(images.enumerated()), id: \.offset) { item in
                Image(uiImage: item.element)
                    .resizable()
                    .scaledToFill()
                    .frame(width: 32, height: 32)
                    .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
            }
        }
        .task(id: ids) {
            var out: [UIImage] = []
            for id in ids.prefix(3) {
                if let img = await app.thumbnail(for: id) { out.append(img) }
            }
            images = out
        }
    }
}

// MARK: - 批次详情

struct CleanupBatchView: View {
    @EnvironmentObject private var app: AppModel
    let batchID: String
    @Environment(\.dismiss) private var dismiss

    private var batch: ImportBatch? {
        app.index?.batches.first { $0.id == batchID }
    }

    private var photos: [PhotoRecord] {
        app.index?.photos(inBatch: batchID) ?? []
    }

    var body: some View {
        ZStack {
            PV.bg.ignoresSafeArea()
            VStack(spacing: 0) {
                PVNavBar(title: batch.map { Fmt.dayTime($0.createdAt) } ?? "批次",
                         backTitle: "待清理", onBack: { dismiss() })

                ScrollView {
                    VStack(alignment: .leading, spacing: 14) {
                        Text("这 \(photos.count) 张原图还在系统相册里。请打开相册，对照下面的图删除它们。")
                            .font(.system(size: 12.5))
                            .foregroundColor(PV.fg2)
                            .lineSpacing(3)
                            .padding(.top, 4)

                        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 2), count: 3),
                                  spacing: 2) {
                            ForEach(photos) { p in
                                PhotoCell(photo: p)
                            }
                        }
                        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))

                        PVCallout(kind: .info,
                                  text: "删除后请回来点「已全部删除」，这样首页横幅才会消失。")
                    }
                    .padding(.horizontal, 20)
                    .padding(.bottom, 20)
                }

                VStack(spacing: 9) {
                    PVButton(title: "打开系统相册", icon: "photo.on.rectangle", style: .soft) {
                        openPhotos()
                    }
                    PVButton(title: "已全部删除") {
                        Task {
                            await app.confirmCleanup(batchID: batchID)
                            dismiss()
                        }
                    }
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 26)
            }
        }
    }

    private func openPhotos() {
        if let url = URL(string: "photos-redirect://") {
            UIApplication.shared.open(url)
        }
    }
}

// MARK: - 导入完成

struct ImportResultView: View {
    let report: ImportReport
    let onClose: () -> Void

    private var batch: ImportBatch { report.batch }

    var body: some View {
        ZStack {
            PV.bg.ignoresSafeArea()
            VStack(spacing: 0) {
                Spacer(minLength: 30)

                ZStack {
                    Circle()
                        .fill(report.failed > 0 ? PV.goldSoft : PV.greenSoft)
                        .frame(width: 74, height: 74)
                    Circle()
                        .stroke((report.failed > 0 ? PV.gold : PV.green).opacity(0.32), lineWidth: 1)
                        .frame(width: 74, height: 74)
                    Image(systemName: "checkmark")
                        .font(.system(size: 32, weight: .semibold))
                        .foregroundColor(report.failed > 0 ? PV.gold : PV.green)
                }
                .padding(.bottom, 16)

                Text("已安全存入 \(batch.count) 张")
                    .font(.system(size: 22, weight: .bold))
                    .foregroundColor(PV.fg)
                    .padding(.bottom, 6)

                Text("已加密 · 未上传 · 原图未改动")
                    .font(.system(size: 12.5))
                    .foregroundColor(PV.fg2)
                    .padding(.bottom, report.failed > 0 ? 12 : 24)

                if report.failed > 0 {
                    PVCallout(kind: .warn,
                              text: "另有 \(report.failed) 张没能导入。多数是原图还在 iCloud 里没下载完：先在「照片」中打开它们，再重新导入即可。")
                        .padding(.bottom, 12)
                }

                PVCallout(kind: .warn,
                          text: "相册里还有 \(batch.count) 张原图未删除。在删除之前，这些照片仍然会同步到 iCloud。")

                Spacer(minLength: 24)

                PVButton(title: "去相册删除") {
                    if let url = URL(string: "photos-redirect://") {
                        UIApplication.shared.open(url)
                    }
                    onClose()
                }
                .padding(.bottom, 9)

                PVButton(title: "稍后提醒", style: .ghost) {
                    onClose()
                }
                .padding(.bottom, 16)

                Text("这 \(batch.count) 张会进入「待清理」列表，直到你确认已删除。")
                    .font(.system(size: 11))
                    .foregroundColor(PV.fg3)
                    .multilineTextAlignment(.center)
                    .padding(.bottom, 24)
            }
            .padding(.horizontal, 24)
        }
    }
}
