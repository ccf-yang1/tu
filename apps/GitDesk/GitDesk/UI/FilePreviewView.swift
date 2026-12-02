import SwiftUI
import UIKit
import UniformTypeIdentifiers

struct BinaryDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.data] }

    var data: Data

    init(data: Data) { self.data = data }

    init(configuration: ReadConfiguration) throws {
        data = configuration.file.regularFileContents ?? Data()
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}

struct FilePreviewView: View {
    @EnvironmentObject private var model: AppModel

    let repo: RepoSummary
    let entry: RepoEntry

    @State private var text: String?
    @State private var image: UIImage?
    @State private var payload: Data?
    @State private var loading = true
    @State private var error: String?
    @State private var exporting = false
    @State private var saving = false

    private var isImage: Bool { Fmt.isImage(path: entry.path) }
    private var isText: Bool { Fmt.isText(path: entry.path) }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 8) {
                    Pill(text: typeLabel)
                    Text("\(Fmt.bytes(entry.size)) · \(entry.path)")
                        .font(.system(size: 11.5))
                        .foregroundColor(DS.text3)
                        .lineLimit(1)
                        .truncationMode(.middle)
                    Spacer(minLength: 0)
                }

                content

                if isText || isImage {
                    Text("只读预览，v1 不支持在 App 内编辑文件")
                        .font(.system(size: 11.5))
                        .foregroundColor(DS.text3)
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 10)
            .padding(.bottom, 26)
        }
        .background(DS.bg.ignoresSafeArea())
        .navTitle(entry.name)
        .toolbar(.hidden, for: .tabBar)
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                Button {
                    save()
                } label: {
                    Image(systemName: "square.and.arrow.down")
                        .font(.system(size: 16, weight: .medium))
                }
                .disabled(saving)
            }
        }
        .task { await loadIfNeeded() }
        .fileExporter(isPresented: $exporting,
                      document: payload.map(BinaryDocument.init(data:)),
                      contentType: .data,
                      defaultFilename: entry.name) { result in
            switch result {
            case .success:
                model.show("已保存")
            case .failure(let err):
                model.show("保存失败：\(err.localizedDescription)")
            }
        }
    }

    private var typeLabel: String {
        let ext = (entry.path as NSString).pathExtension.uppercased()
        return ext.isEmpty ? "文件" : ext
    }

    @ViewBuilder
    private var content: some View {
        if loading {
            VStack(spacing: 10) {
                ProgressView().tint(DS.accent)
                Text("正在读取 \(Fmt.bytes(entry.size))…")
                    .font(.system(size: 12))
                    .foregroundColor(DS.text3)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 80)
        } else if let error {
            VStack(spacing: 10) {
                Image(systemName: "exclamationmark.triangle")
                    .font(.system(size: 22))
                    .foregroundColor(DS.warn)
                Text(error)
                    .font(.system(size: 12.5))
                    .foregroundColor(DS.text2)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                Button("重试") { Task { await load(force: true) } }
                    .buttonStyle(.plain)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundColor(DS.link)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 60)
        } else if let image {
            Image(uiImage: image)
                .resizable()
                .scaledToFit()
                .frame(maxWidth: .infinity)
                .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(DS.panel))
                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(DS.line, lineWidth: 1))
        } else if let text {
            Text(text)
                .font(.system(size: 12, design: .monospaced))
                .foregroundColor(Color(hex: 0xC9D1DB))
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(14)
                .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color(hex: 0x0D1117)))
                .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(DS.line, lineWidth: 1))
        } else {
            VStack(spacing: 10) {
                Image(systemName: "doc.zipper")
                    .font(.system(size: 26, weight: .light))
                    .foregroundColor(DS.text3)
                Text("这个类型没法预览")
                    .font(.system(size: 14, weight: .medium))
                    .foregroundColor(DS.text2)
                Text("下载后到「文件」里用别的 App 打开")
                    .font(.system(size: 12))
                    .foregroundColor(DS.text3)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 44)
            .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(DS.panel))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(DS.line, lineWidth: 1))
        }

        Button {
            save()
        } label: {
            HStack(spacing: 8) {
                if saving { ProgressView().tint(DS.link) }
                Text(saving ? "正在下载…" : "下载到「文件」")
            }
        }
        .buttonStyle(GhostButtonStyle())
        .disabled(saving)
        .padding(.top, 2)
    }

    @MainActor
    private func loadIfNeeded() async {
        guard payload == nil else { return }
        await load(force: false)
    }

    @MainActor
    private func load(force: Bool) async {
        if !force, payload != nil { return }
        guard Fmt.sizeLimitExceeded(entry.size) == false else {
            loading = false
            error = "文件超过 100 MB，GitHub 的接口读不了这么大的单个文件"
            return
        }
        loading = true
        error = nil
        do {
            let api = try model.api()
            let data = try await api.fileData(owner: repo.owner,
                                              repo: repo.name,
                                              path: entry.path,
                                              ref: repo.defaultBranch)
            payload = data
            if isImage {
                if let ui = UIImage(data: data), ui.size.width > 0 {
                    image = ui
                } else {
                    error = "图片格式不被系统支持"
                }
            } else if isText {
                let slice = data.prefix(300 * 1024)
                text = String(data: Data(slice), encoding: .utf8)
                    ?? "（这个文件不是 UTF-8 文本，无法预览）"
            }
        } catch {
            self.error = error.localizedDescription
        }
        loading = false
    }

    private func save() {
        if let payload {
            exporting = true
            return
        }
        saving = true
        Task {
            await load(force: true)
            saving = false
            if payload != nil { exporting = true }
        }
    }
}
