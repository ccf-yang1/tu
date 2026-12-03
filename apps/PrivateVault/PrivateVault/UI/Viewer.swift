import SwiftUI
import UIKit

struct ViewerScreen: View {
    @EnvironmentObject private var app: AppModel
    @Environment(\.dismiss) private var dismiss

    let photos: [PhotoRecord]

    @State private var selection: String
    /// 控制层（顶栏 / 底栏）是否可见。单击切换。
    @State private var showChrome = true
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

            PhotoPager(
                photos: photos,
                selection: $selection,
                onSingleTap: { toggleChrome() },
                loader: { id in await app.fullImage(for: id) }
            )
            .ignoresSafeArea()

            VStack(spacing: 0) {
                topBar
                Spacer(minLength: 0)
                bottomBar
            }
            .opacity(showChrome ? 1 : 0)
            .allowsHitTesting(showChrome)
        }
        .background(Color.black.ignoresSafeArea())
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

    private func toggleChrome() {
        // 弹窗还开着时，单击先让它们自己处理，别顺手把控制层也切了
        guard !showInfo, !showDeleteConfirm, !showCategories else { return }
        withAnimation(.easeInOut(duration: 0.18)) {
            showChrome.toggle()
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

// MARK: - 分页容器

/// 用 UIKit 做分页，是因为 SwiftUI 的 TabView 没法协调「放大后平移」和「左右翻页」
/// 这两套单指手势：放大时拖动会误触发翻页。这里让外层管翻页、内层管缩放，明确分权：
/// 放大时外层 isScrollEnabled = false，缩回 1 倍再把翻页交还。
struct PhotoPager: UIViewRepresentable {
    let photos: [PhotoRecord]
    @Binding var selection: String
    let onSingleTap: () -> Void
    let loader: @MainActor (String) async -> UIImage?

    func makeUIView(context: Context) -> PagerScrollView {
        let view = PagerScrollView()
        view.setup(photos: photos, startID: selection, loader: loader, onSingleTap: onSingleTap)
        view.onPageChanged = makePageHandler()
        return view
    }

    func updateUIView(_ view: PagerScrollView, context: Context) {
        view.loader = loader
        view.onSingleTap = onSingleTap
        view.onPageChanged = makePageHandler()
        view.update(photos: photos, selection: selection)
    }

    private func makePageHandler() -> (Int) -> Void {
        { index in
            guard index >= 0, index < photos.count else { return }
            let id = photos[index].id
            DispatchQueue.main.async {
                if selection != id { selection = id }
            }
        }
    }
}

final class PagerScrollView: UIScrollView, UIScrollViewDelegate {

    private var photos: [PhotoRecord] = []
    private var pages: [Int: ZoomPageView] = [:]
    private var currentIndex = 0
    private var didSetup = false
    private var lastWidth: CGFloat = 0

    var onPageChanged: ((Int) -> Void)?
    var onSingleTap: (() -> Void)?
    var loader: (@MainActor (String) async -> UIImage?)?

    override init(frame: CGRect) {
        super.init(frame: frame)
        isPagingEnabled = true
        bounces = true
        showsHorizontalScrollIndicator = false
        showsVerticalScrollIndicator = false
        contentInsetAdjustmentBehavior = .never
        backgroundColor = .clear
        // 单击必须立刻识别，不能被滚动视图的 150ms 延迟吞掉
        delaysContentTouches = false
        canCancelContentTouches = true
        decelerationRate = .fast
        delegate = self
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func setup(photos: [PhotoRecord],
               startID: String,
               loader: @escaping @MainActor (String) async -> UIImage?,
               onSingleTap: @escaping () -> Void) {
        self.photos = photos
        self.loader = loader
        self.onSingleTap = onSingleTap
        currentIndex = photos.firstIndex { $0.id == startID } ?? 0
        didSetup = false
        setNeedsLayout()
    }

    func update(photos: [PhotoRecord], selection: String) {
        if photos.map(\.id) != self.photos.map(\.id) {
            self.photos = photos
            if currentIndex >= photos.count { currentIndex = max(0, photos.count - 1) }
            let stale = pages.keys.filter { $0 >= photos.count }
            for index in stale {
                pages.removeValue(forKey: index)?.removeFromSuperview()
            }
            setNeedsLayout()
        }
        guard let target = photos.firstIndex(where: { $0.id == selection }),
              target != currentIndex else { return }
        currentIndex = target
        isScrollEnabled = true
        if bounds.width > 0 {
            setContentOffset(CGPoint(x: CGFloat(target) * bounds.width, y: 0), animated: false)
        }
        loadAroundCurrent()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let width = bounds.width
        let height = bounds.height
        guard width > 0, height > 0, !photos.isEmpty else { return }

        let target = CGSize(width: width * CGFloat(photos.count), height: height)
        if contentSize != target { contentSize = target }

        for (index, page) in pages {
            let frame = CGRect(x: CGFloat(index) * width, y: 0, width: width, height: height)
            if page.frame != frame { page.frame = frame }
        }

        if !didSetup || lastWidth != width {
            didSetup = true
            lastWidth = width
            let x = CGFloat(currentIndex) * width
            if abs(contentOffset.x - x) > 0.5 {
                setContentOffset(CGPoint(x: x, y: 0), animated: false)
            }
        }

        loadAroundCurrent()
    }

    func scrollViewDidScroll(_ scrollView: UIScrollView) {
        guard bounds.width > 0, !photos.isEmpty else { return }
        let raw = contentOffset.x / bounds.width
        let index = min(max(Int(raw.rounded()), 0), photos.count - 1)
        guard index != currentIndex else { return }

        // 离开的页把缩放还原，回来时是原尺寸
        pages[currentIndex]?.resetZoom()
        currentIndex = index
        isScrollEnabled = true
        onPageChanged?(index)
        loadAroundCurrent()
    }

    // MARK: 页管理

    private func page(at index: Int) -> ZoomPageView {
        if let existing = pages[index] { return existing }
        let page = ZoomPageView(frame: CGRect(x: CGFloat(index) * bounds.width,
                                             y: 0,
                                             width: bounds.width,
                                             height: bounds.height))
        page.backgroundColor = .clear
        addSubview(page)
        pages[index] = page
        return page
    }

    private func loadAroundCurrent() {
        guard !photos.isEmpty, bounds.width > 0 else { return }
        let lower = max(0, currentIndex - 1)
        let upper = min(photos.count - 1, currentIndex + 1)

        for index in lower...upper {
            let page = page(at: index)
            page.onSingleTap = { [weak self] in self?.onSingleTap?() }
            page.onZoomChanged = { [weak self] zoomed in
                guard let self, self.currentIndex == index else { return }
                // 放大时关掉翻页，让单指拖动只平移图片
                self.isScrollEnabled = !zoomed
            }

            if page.image == nil && !page.loading && !page.attempted {
                page.loading = true
                let id = photos[index].id
                let loader = self.loader
                Task { @MainActor in
                    if let loader {
                        let image = await loader(id)
                        page.setImage(image)
                    }
                    page.loading = false
                    page.attempted = true
                }
            }
        }

        // 只保留当前页 ±1，其余释放掉，避免整库解密
        let victims = pages.keys.filter { $0 < lower - 1 || $0 > upper + 1 }
        for index in victims {
            pages[index]?.removeFromSuperview()
            pages.removeValue(forKey: index)
        }
    }
}

// MARK: - 单页缩放

final class ZoomPageView: UIScrollView, UIScrollViewDelegate {

    private let imageView = UIImageView()
    private let spinner = UIActivityIndicatorView(style: .medium)

    var onSingleTap: (() -> Void)?
    var onZoomChanged: ((Bool) -> Void)?
    var loading = false
    /// 已经尝试加载过（避免失败时每次布局都重试）
    var attempted = false
    var image: UIImage? { imageView.image }

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .clear
        contentInsetAdjustmentBehavior = .never
        showsHorizontalScrollIndicator = false
        showsVerticalScrollIndicator = false
        minimumZoomScale = 1
        maximumZoomScale = 4
        bouncesZoom = true
        decelerationRate = .fast
        delegate = self

        imageView.contentMode = .scaleAspectFit
        imageView.frame = bounds
        imageView.isUserInteractionEnabled = false
        addSubview(imageView)
        delaysContentTouches = false

        spinner.color = .white
        spinner.hidesWhenStopped = true
        spinner.startAnimating()
        addSubview(spinner)

        let doubleTap = UITapGestureRecognizer(target: self, action: #selector(handleDoubleTap(_:)))
        doubleTap.numberOfTapsRequired = 2
        addGestureRecognizer(doubleTap)

        let singleTap = UITapGestureRecognizer(target: self, action: #selector(handleSingleTap))
        singleTap.require(toFail: doubleTap)
        addGestureRecognizer(singleTap)

        // 原尺寸时不接管拖动，交给外层翻页
        panGestureRecognizer.isEnabled = false
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func layoutSubviews() {
        super.layoutSubviews()
        spinner.center = CGPoint(x: contentOffset.x + bounds.width / 2,
                                 y: contentOffset.y + bounds.height / 2)
        guard bounds.width > 0, bounds.height > 0 else { return }
        if imageView.image != nil, zoomScale <= 1.001, contentSize != bounds.size {
            imageView.frame = CGRect(origin: .zero, size: bounds.size)
            contentSize = bounds.size
            centerImage()
        }
    }

    func viewForZooming(in scrollView: UIScrollView) -> UIView? { imageView }

    func setImage(_ image: UIImage?) {
        imageView.image = image
        guard image != nil else {
            spinner.startAnimating()
            return
        }
        spinner.stopAnimating()
        imageView.frame = CGRect(origin: .zero, size: bounds.size)
        contentSize = bounds.size
        zoomScale = 1
        centerImage()
        panGestureRecognizer.isEnabled = false
    }

    func resetZoom() {
        guard zoomScale > 1.001 else { return }
        setZoomScale(1, animated: false)
        centerImage()
        panGestureRecognizer.isEnabled = false
        onZoomChanged?(false)
    }

    func clear() {
        imageView.image = nil
        zoomScale = 1
        contentSize = .zero
        loading = false
        attempted = false
        spinner.startAnimating()
    }

    private func centerImage() {
        guard bounds.width > 0, bounds.height > 0 else { return }
        let offsetX = max((bounds.width - contentSize.width) / 2, 0)
        let offsetY = max((bounds.height - contentSize.height) / 2, 0)
        imageView.center = CGPoint(x: contentSize.width / 2 + offsetX,
                                   y: contentSize.height / 2 + offsetY)
    }

    func scrollViewDidZoom(_ scrollView: UIScrollView) {
        centerImage()
        spinner.center = CGPoint(x: contentOffset.x + bounds.width / 2,
                                 y: contentOffset.y + bounds.height / 2)
        let zoomed = zoomScale > 1.001
        panGestureRecognizer.isEnabled = zoomed
        onZoomChanged?(zoomed)
    }

    func scrollViewDidScroll(_ scrollView: UIScrollView) {
        spinner.center = CGPoint(x: contentOffset.x + bounds.width / 2,
                                 y: contentOffset.y + bounds.height / 2)
    }

    @objc private func handleSingleTap() {
        onSingleTap?()
    }

    @objc private func handleDoubleTap(_ gesture: UITapGestureRecognizer) {
        guard imageView.image != nil, bounds.width > 0 else { return }
        if zoomScale > 1.001 {
            setZoomScale(1, animated: true)
            return
        }
        // 以双击点为中心放大
        let point = gesture.location(in: self)
        let scale: CGFloat = 2.5
        let size = CGSize(width: bounds.width / scale, height: bounds.height / scale)
        let rect = CGRect(x: point.x - size.width / 2,
                          y: point.y - size.height / 2,
                          width: size.width,
                          height: size.height)
        zoom(to: rect, animated: true)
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
