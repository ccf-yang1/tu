import SwiftUI
import UniformTypeIdentifiers

struct PickedFile: Identifiable {
    let id = UUID()
    /// App 沙盒里的副本。原始 URL 的安全作用域在挑选回调结束后就失效了，不能留到提交时再用。
    var stagedURL: URL
    var name: String
    var size: Int
}

struct UploadView: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.dismiss) private var dismiss

    let repo: RepoSummary
    let directory: String

    @State private var files: [PickedFile] = []
    @State private var targetDir: String
    @State private var message = ""
    @State private var importing = false
    @State private var uploading = false
    @State private var error: String?
    @State private var existing: [String: String] = [:]
    @State private var checking = false
    @State private var staging = false

    private static let maxBytes = 100 * 1024 * 1024

    /// 每次打开上传页清空一次，避免上次中断留下的副本堆积
    private static let stagingRoot: URL = {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("GitDeskUpload", isDirectory: true)
        try? FileManager.default.removeItem(at: dir)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }()

    static func clearStaging() {
        try? FileManager.default.removeItem(at: stagingRoot)
        try? FileManager.default.createDirectory(at: stagingRoot, withIntermediateDirectories: true)
    }

    init(repo: RepoSummary, directory: String) {
        self.repo = repo
        self.directory = directory
        _targetDir = State(initialValue: directory)
    }

    private var targetPrefix: String {
        targetDir.trimmingCharacters(in: CharacterSet(charactersIn: "/ "))
    }

    private func path(for file: PickedFile) -> String {
        targetPrefix.isEmpty ? file.name : "\(targetPrefix)/\(file.name)"
    }

    private var overwrites: [PickedFile] {
        files.filter { existing[path(for: $0)] != nil }
    }

    private var canSubmit: Bool {
        !files.isEmpty && !uploading && !checking && !staging
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    fileChips

                    Button {
                        importing = true
                    } label: {
                        Label("从「文件」里选", systemImage: "folder.badge.plus")
                            .font(.system(size: 14, weight: .medium))
                            .foregroundColor(DS.link)
                            .frame(maxWidth: .infinity)
                            .frame(height: 44)
                            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(DS.panel))
                            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .strokeBorder(DS.line, style: StrokeStyle(lineWidth: 1, dash: [5, 4])))
                    }
                    .buttonStyle(.plain)

                    Text("目标目录")
                        .font(.system(size: 12))
                        .foregroundColor(DS.text2)
                        .padding(.top, 4)

                    TextField("apps/MyApp", text: $targetDir)
                        .font(.system(size: 13, design: .monospaced))
                        .autocorrectionDisabled()
                        .textInputAutocapitalization(.never)
                        .padding(.horizontal, 14)
                        .frame(height: 46)
                        .background(RoundedRectangle(cornerRadius: DS.rM, style: .continuous).fill(DS.panel))
                        .overlay(RoundedRectangle(cornerRadius: DS.rM, style: .continuous).stroke(DS.line, lineWidth: 1))

                    if !files.isEmpty {
                        Text("文件名保持不变 · 写入 \(files.map { path(for: $0) }.joined(separator: " 与 "))")
                            .font(.system(size: 11.5))
                            .foregroundColor(DS.text3)
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    if !overwrites.isEmpty {
                        Banner(kind: .warn,
                               icon: "exclamationmark.triangle",
                               title: "将覆盖同名文件",
                               message: "\(overwrites.map(\.name).joined(separator: "、")) 已存在，提交后旧内容只能从历史里找回。")
                    }

                    if let error {
                        Banner(kind: .error, icon: "xmark.octagon", title: nil, message: error)
                    }

                    Text("提交说明")
                        .font(.system(size: 12))
                        .foregroundColor(DS.text2)
                        .padding(.top, 2)

                    TextField("upload: 文件名", text: $message)
                        .font(.system(size: 14))
                        .padding(.horizontal, 14)
                        .frame(height: 46)
                        .background(RoundedRectangle(cornerRadius: DS.rM, style: .continuous).fill(DS.panel))
                        .overlay(RoundedRectangle(cornerRadius: DS.rM, style: .continuous).stroke(DS.line, lineWidth: 1))

                    HStack(spacing: 6) {
                        Image(systemName: "arrow.triangle.branch")
                            .font(.system(size: 11))
                        Text("提交到 \(repo.defaultBranch) · 共 \(files.count) 个文件")
                            .font(.system(size: 12))
                    }
                    .foregroundColor(DS.text3)

                    if staging {
                        HStack(spacing: 8) {
                            ProgressView().tint(DS.accent).scaleEffect(0.85)
                            Text("正在读取文件…")
                                .font(.system(size: 12.5))
                                .foregroundColor(DS.text2)
                        }
                        .padding(.top, 4)
                    }

                    if uploading {
                        HStack(spacing: 8) {
                            ProgressView().tint(DS.accent).scaleEffect(0.85)
                            Text("正在提交…")
                                .font(.system(size: 12.5))
                                .foregroundColor(DS.text2)
                        }
                        .padding(.top, 4)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 12)
                .padding(.bottom, 30)
            }
            .background(DS.bg.ignoresSafeArea())
            .navTitle(files.isEmpty ? "上传" : "上传 \(files.count) 个文件")
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button {
                        dismiss()
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 15, weight: .semibold))
                    }
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("提交") { submit() }
                        .font(.system(size: 15, weight: .semibold))
                        .disabled(!canSubmit)
                }
            }
            .fileImporter(isPresented: $importing,
                          allowedContentTypes: [.item],
                          allowsMultipleSelection: true) { result in
                handleImport(result)
            }
        }
        .tint(DS.accent)
        .onDisappear { Self.clearStaging() }
    }

    private var fileChips: some View {
        Group {
            if files.isEmpty {
                VStack(spacing: 6) {
                    Image(systemName: "doc.badge.plus")
                        .font(.system(size: 22, weight: .light))
                        .foregroundColor(DS.text3)
                    Text("还没有选择文件")
                        .font(.system(size: 13))
                        .foregroundColor(DS.text2)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 30)
                .background(RoundedRectangle(cornerRadius: DS.rM, style: .continuous).fill(DS.panel))
                .overlay(RoundedRectangle(cornerRadius: DS.rM, style: .continuous).stroke(DS.line, lineWidth: 1))
            } else {
                VStack(spacing: 8) {
                    ForEach(files) { file in
                        HStack(spacing: 10) {
                            Image(systemName: Fmt.isImage(path: file.name) ? "photo" : "doc")
                                .font(.system(size: 14))
                                .foregroundColor(Fmt.isImage(path: file.name) ? Color(hex: 0x8FBF6A) : DS.text2)
                                .frame(width: 20)
                            VStack(alignment: .leading, spacing: 1) {
                                Text(file.name)
                                    .font(.system(size: 13.5))
                                    .foregroundColor(DS.text)
                                    .lineLimit(1)
                                    .truncationMode(.middle)
                                Text(Fmt.bytes(file.size))
                                    .font(.system(size: 11.5))
                                    .foregroundColor(DS.text3)
                            }
                            Spacer(minLength: 8)
                            Button {
                                try? FileManager.default.removeItem(at: file.stagedURL)
                                files.removeAll { $0.id == file.id }
                                refreshMessage()
                            } label: {
                                Image(systemName: "xmark.circle.fill")
                                    .font(.system(size: 15))
                                    .foregroundColor(DS.text3)
                            }
                            .buttonStyle(.plain)
                        }
                        .padding(.horizontal, 13)
                        .frame(height: 52)
                        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(DS.panel))
                        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(DS.line, lineWidth: 1))
                    }
                }
            }
        }
    }

    // MARK: - 选择文件

    private func handleImport(_ result: Result<[URL], Error>) {
        switch result {
        case .success(let urls):
            staging = true
            error = nil
            // iCloud 文件要先下载，不能在主线程同步读，否则整个界面卡住
            Task {
                let outcome = await Task.detached(priority: .userInitiated) { () -> ([PickedFile], [String]) in
                    var picked: [PickedFile] = []
                    var problems: [String] = []
                    for url in urls {
                        do {
                            picked.append(try UploadView.stage(url))
                        } catch {
                            problems.append(UploadView.describe(error, for: url))
                        }
                    }
                    return (picked, problems)
                }.value

                let (picked, problems) = outcome
                apply(picked: picked, problems: problems)
            }
        case .failure(let err):
            error = err.localizedDescription
        }
    }

    private func apply(picked: [PickedFile], problems: [String]) {
        staging = false
        // 重新挑选时旧副本一起清掉，避免 tmp 里越堆越多
        for old in files { try? FileManager.default.removeItem(at: old.stagedURL) }
        files = picked
        if !problems.isEmpty {
            error = problems.joined(separator: "\n")
        }
        refreshMessage()
        if !picked.isEmpty { Task { await checkExisting() } }
    }

    /// 把外部文件复制进沙盒。必须在这里做完——安全作用域离开回调就作废。
    private static func stage(_ url: URL) throws -> PickedFile {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }

        let base = stagingRoot.appendingPathComponent(UUID().uuidString)
        let destination = url.pathExtension.isEmpty
            ? base
            : base.appendingPathExtension(url.pathExtension)

        var coordError: NSError?
        var thrown: Error?
        var written = 0

        // NSFileCoordinator 会顺带触发 iCloud 文件下载，直接读 Data 则可能拿到 257
        NSFileCoordinator().coordinate(readingItemAt: url, options: [], error: &coordError) { readable in
            do {
                let values = try readable.resourceValues(forKeys: [.fileSizeKey])
                if let expected = values.fileSize, expected > maxBytes {
                    throw GitHubError.message("\(url.lastPathComponent) 超过 100 MB")
                }
                let data = try Data(contentsOf: readable)
                guard data.count <= maxBytes else {
                    throw GitHubError.message("\(url.lastPathComponent) 超过 100 MB")
                }
                try data.write(to: destination, options: [.atomic])
                written = data.count
            } catch {
                thrown = error
            }
        }

        if let thrown { throw thrown }
        if let coordError { throw coordError }
        guard written > 0 || FileManager.default.fileExists(atPath: destination.path) else {
            throw GitHubError.message("\(url.lastPathComponent) 读取后是空的")
        }

        return PickedFile(stagedURL: destination,
                          name: url.lastPathComponent,
                          size: written)
    }

    /// 把系统错误翻译成能看懂的一句话，而不是直接抛 NSFileReadNoPermissionError
    private static func describe(_ error: Error, for url: URL) -> String {
        let name = url.lastPathComponent
        if let gh = error as? GitHubError {
            return "\(name)：\(gh.localizedDescription)"
        }
        let ns = error as NSError
        switch ns.code {
        case NSFileReadNoPermissionError:
            return "\(name)：系统没给读权限。如果它在 iCloud 云盘里，先在「文件」里点开下载到本机再选。"
        case NSFileNoSuchFileError:
            return "\(name)：文件不存在或已被移走。"
        case NSFileReadUnknownError, NSFileReadCorruptFileError:
            return "\(name)：读取失败，文件可能还没下载完。"
        default:
            return "\(name)：\(error.localizedDescription)"
        }
    }

    private func refreshMessage() {
        guard !files.isEmpty else {
            message = ""
            existing = [:]
            return
        }
        if message.isEmpty || message.hasPrefix("upload:") {
            message = "upload: " + files.map(\.name).joined(separator: ", ")
        }
    }

    @MainActor
    private func checkExisting() async {
        guard !files.isEmpty else { return }
        checking = true
        defer { checking = false }
        do {
            let api = try model.api()
            var found: [String: String] = [:]
            for file in files {
                let p = path(for: file)
                if let sha = try? await api.fileSHA(owner: repo.owner,
                                                    repo: repo.name,
                                                    path: p,
                                                    ref: repo.defaultBranch) {
                    found[p] = sha
                }
            }
            existing = found
        } catch {
            // 检查失败不挡住提交，最多是多一次 409
        }
    }

    // MARK: - 提交

    private func submit() {
        guard canSubmit else { return }
        uploading = true
        error = nil
        Task {
            do {
                let api = try model.api()
                let hasCommits = (try? await api.hasCommits(owner: repo.owner, repo: repo.name)) ?? true
                let branch: String? = hasCommits ? repo.defaultBranch : nil
                var lastSHA = ""
                for (index, file) in files.enumerated() {
                    let data = try Data(contentsOf: file.stagedURL)
                    if data.count > Self.maxBytes {
                        throw GitHubError.message("\(file.name) 超过 100 MB")
                    }
                    let p = path(for: file)
                    let result = try await api.putFile(owner: repo.owner,
                                                       repo: repo.name,
                                                       path: p,
                                                       data: data,
                                                       message: message.isEmpty ? "upload: \(file.name)" : message,
                                                       branch: branch,
                                                       sha: existing[p])
                    lastSHA = result.commit.shortSHA
                    if index == 0, let tokenID = model.activeToken?.id {
                        model.markTokenUsed(tokenID)
                    }
                }
                await model.persist()
                Self.clearStaging()
                files.removeAll()
                uploading = false
                dismiss()
                model.show("已提交 \(lastSHA)")
            } catch {
                uploading = false
                self.error = error.localizedDescription
            }
        }
    }
}
