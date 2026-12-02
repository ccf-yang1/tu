import SwiftUI

struct ViewerScreen: View {
    @EnvironmentObject private var app: AppModel
    @Environment(\.dismiss) private var dismiss

    let photos: [PhotoRecord]

    @State private var selection: String
    @State private var showInfo = false
    @State private var showDeleteConfirm = false
    @State private var showCategories = false

    init(startID: String, photos: [PhotoRecord]) {
        self.photos = photos
        _selection = State(initialValue: startID)
    }

    private var current: PhotoRecord? {
        photos.first { $0.id == selection }
    }

    private var index: Int {
        (photos.firstIndex { $0.id == selection } ?? 0) + 1
    }

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            TabView(selection: $selection) {
                ForEach(photos) { p in
                    FullImageView(photo: p)
                        .tag(p.id)
                }
            }
            .tabViewStyle(.page(indexDisplayMode: .never))
            .ignoresSafeArea()

            VStack {
                topBar
                Spacer()
                bottomBar
            }
        }
        .statusBarHidden(true)
        .sheet(isPresented: $showInfo) {
            if let current { PhotoInfoSheet(photo: current) }
        }
        .confirmationDialog("删除这张照片？", isPresented: $showDeleteConfirm, titleVisibility: .visible) {
            Button("删除", role: .destructive) {
                Task {
                    await app.delete([selection])
                    dismiss()
                }
            }
            Button("取消", role: .cancel) {}
        } message: {
            Text("会移入加密回收站，保留 7 天。系统相册里的原图不受影响。")
        }
        .confirmationDialog("加入分类", isPresented: $showCategories, titleVisibility: .visible) {
            ForEach(app.categories) { c in
                Button(c.name) {
                    Task { await app.assign([selection], to: c.id) }
                }
            }
            if current?.categoryID != nil {
                Button("移出分类", role: .destructive) {
                    Task { await app.assign([selection], to: nil) }
                }
            }
            Button("取消", role: .cancel) {}
        }
    }

    // MARK: 顶栏

    private var topBar: some View {
        HStack {
            Button { dismiss() } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundColor(.white)
                    .frame(width: 36, height: 36)
                    .background(Color.white.opacity(0.12))
                    .clipShape(Circle())
            }

            Spacer()

            Text("\(index) / \(photos.count)")
                .font(.system(size: 14, weight: .medium))
                .foregroundColor(.white.opacity(0.9))

            Spacer()

            Menu {
                Button {
                    showInfo = true
                } label: { Label("信息", systemImage: "info.circle") }
                Button {
                    showCategories = true
                } label: { Label("加入分类", systemImage: "folder") }
            } label: {
                Image(systemName: "ellipsis")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundColor(.white)
                    .frame(width: 36, height: 36)
                    .background(Color.white.opacity(0.12))
                    .clipShape(Circle())
            }
        }
        .padding(.horizontal, 20)
        .padding(.top, 54)
        .padding(.bottom, 12)
        .background(
            LinearGradient(colors: [Color.black.opacity(0.72), .clear],
                           startPoint: .top, endPoint: .bottom)
                .ignoresSafeArea(edges: .top)
        )
    }

    // MARK: 底栏

    private var bottomBar: some View {
        VStack(spacing: 14) {
            if let p = current {
                HStack(spacing: 6) {
                    Text(p.originalName ?? "IMG_\(p.id.prefix(6)).HEIC")
                        .lineLimit(1)
                    Text("·")
                    Text(Fmt.bytes(p.byteSize))
                    Text("·")
                    Text(Fmt.dayTime(p.importedAt))
                }
                .font(.system(size: 11.5))
                .foregroundColor(.white.opacity(0.55))
            }

            HStack(spacing: 10) {
                toolButton("trash", label: "删除") { showDeleteConfirm = true }
                toolButton("info.circle", label: "信息") { showInfo = true }
                toolButton("folder", label: "分类") { showCategories = true }
                toolButton("rectangle.portrait.and.arrow.right", label: "关闭") { dismiss() }
            }
        }
        .padding(.horizontal, 20)
        .padding(.bottom, 34)
        .padding(.top, 12)
        .background(
            LinearGradient(colors: [.clear, Color.black.opacity(0.82)],
                           startPoint: .top, endPoint: .bottom)
                .ignoresSafeArea(edges: .bottom)
        )
    }

    private func toolButton(_ icon: String, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 5) {
                Image(systemName: icon).font(.system(size: 17, weight: .medium))
                Text(label).font(.system(size: 10))
            }
            .foregroundColor(.white)
            .frame(maxWidth: .infinity)
            .frame(height: 52)
            .background(Color.white.opacity(0.1))
            .clipShape(RoundedRectangle(cornerRadius: 13, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 13, style: .continuous)
                    .stroke(Color.white.opacity(0.14), lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
    }
}

// MARK: - 全屏图片

struct FullImageView: View {
    @EnvironmentObject private var app: AppModel
    let photo: PhotoRecord

    @State private var image: UIImage?
    @State private var zoom: CGFloat = 1
    @State private var baseZoom: CGFloat = 1

    var body: some View {
        GeometryReader { geo in
            ZStack {
                Color.black
                if let image {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFit()
                        .scaleEffect(zoom)
                        .frame(width: geo.size.width, height: geo.size.height)
                        .gesture(
                            MagnificationGesture()
                                .onChanged { v in zoom = max(1, min(4, baseZoom * v)) }
                                .onEnded { _ in baseZoom = zoom }
                        )
                        .onTapGesture(count: 2) {
                            withAnimation(.easeInOut(duration: 0.2)) {
                                zoom = zoom > 1 ? 1 : 2
                                baseZoom = zoom
                            }
                        }
                } else {
                    ProgressView().tint(.white)
                }
            }
        }
        .task(id: photo.id) {
            image = await app.fullImage(for: photo.id)
        }
    }
}

// MARK: - 信息

struct PhotoInfoSheet: View {
    let photo: PhotoRecord
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ZStack {
            PV.bg.ignoresSafeArea()
            VStack(spacing: 0) {
                PVNavBar(title: "信息", backTitle: "关闭", onBack: { dismiss() })

                VStack(spacing: 0) {
                    infoRow("原始文件", photo.originalName ?? "未知")
                    infoRow("尺寸", "\(photo.pixelWidth) × \(photo.pixelHeight)")
                    infoRow("大小", Fmt.bytes(photo.byteSize))
                    infoRow("导入时间", Fmt.dayTime(photo.importedAt))
                    infoRow("记录 ID", String(photo.id.prefix(8)))
                    Spacer()
                }
                .padding(.horizontal, 20)
            }
        }
        .presentationDetents([.medium])
    }

    private func infoRow(_ k: String, _ v: String) -> some View {
        HStack {
            Text(k).font(.system(size: 13.5)).foregroundColor(PV.fg2)
            Spacer()
            Text(v).font(.system(size: 13.5)).foregroundColor(PV.fg).lineLimit(1)
        }
        .padding(.vertical, 13)
        .overlay(alignment: .bottom) { PVDivider() }
    }
}
