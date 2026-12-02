import SwiftUI
import UniformTypeIdentifiers

struct PickedFile: Identifiable {
    let id = UUID()
    var url: URL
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
        !files.isEmpty && !uploading && !checking && !targetPrefix.isEmpty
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
            .navTitle("上传 \(files.count) 个文件")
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
            var picked: [PickedFile] = []
            for url in urls {
                let scoped = url.startAccessingSecurityScopedResource()
                defer { if scoped { url.stopAccessingSecurityScopedResource() } }
                let size = (try? FileManager.default.attributesOfItem(atPath: url.path)[.size] as? Int) ?? 0
                if size > 100 * 1024 * 1024 {
                    error = "\(url.lastPathComponent) 超过 100 MB，GitHub 的接口传不了"
                    continue
                }
                picked.append(PickedFile(url: url, name: url.lastPathComponent, size: size))
            }
            files = picked
            error = nil
            refreshMessage()
            Task { await checkExisting() }
        case .failure(let err):
            error = err.localizedDescription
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
                    let scoped = file.url.startAccessingSecurityScopedResource()
                    defer { if scoped { file.url.stopAccessingSecurityScopedResource() } }
                    let data = try Data(contentsOf: file.url)
                    if data.count > 100 * 1024 * 1024 {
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
