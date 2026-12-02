import SwiftUI

struct RepoDetailView: View {
    @EnvironmentObject private var model: AppModel

    let repo: RepoSummary
    let path: String

    @State private var entries: [RepoEntry] = []
    @State private var commit: CommitInfo?
    @State private var loading = true
    @State private var error: String?
    @State private var showUpload = false

    private var title: String {
        if path.isEmpty { return repo.name }
        return (path as NSString).lastPathComponent
    }

    private var folderName: String {
        path.isEmpty ? repo.name : (path as NSString).lastPathComponent
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                if path.isEmpty { header }
                breadcrumb
                content
                if let commit {
                    commitCard(commit)
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 10)
            .padding(.bottom, 30)
        }
        .background(DS.bg.ignoresSafeArea())
        .navTitle(title)
        .toolbar(.hidden, for: .tabBar)
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                Button {
                    showUpload = true
                } label: {
                    Image(systemName: "square.and.arrow.up")
                        .font(.system(size: 16, weight: .medium))
                }
                .disabled(model.activeToken == nil)
            }
        }
        .refreshable { await load() }
        .task { await load() }
        .sheet(isPresented: $showUpload) {
            UploadView(repo: repo, directory: path)
        }
        .onChange(of: showUpload) { presented in
            if !presented { Task { await load() } }
        }
    }

    // MARK: 头部

    private var header: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 10) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(repo.fullName)
                        .font(.system(size: 12.5))
                        .foregroundColor(DS.text3)
                    if let desc = repo.desc, !desc.isEmpty {
                        Text(desc)
                            .font(.system(size: 12.5))
                            .foregroundColor(DS.text2)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                Spacer(minLength: 0)
                if repo.isPrivate {
                    Pill(text: "私有", tint: Color(hex: 0xE0B64A), background: Color(hex: 0x241D09), border: Color(hex: 0x4A3C14))
                } else {
                    Pill(text: "公开")
                }
            }

            HStack(spacing: 8) {
                HStack(spacing: 6) {
                    Image(systemName: "arrow.triangle.branch")
                        .font(.system(size: 12))
                        .foregroundColor(DS.text2)
                    Text(repo.defaultBranch)
                        .font(.system(size: 13))
                        .foregroundColor(DS.text)
                }
                .padding(.horizontal, 12)
                .frame(height: 34)
                .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(DS.panel2))
                .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(DS.line, lineWidth: 1))

                HStack(spacing: 6) {
                    Image(systemName: "clock")
                        .font(.system(size: 12))
                        .foregroundColor(DS.text2)
                    Text(Fmt.relative(repo.pushedAt))
                        .font(.system(size: 13))
                        .foregroundColor(DS.text)
                }
                .padding(.horizontal, 12)
                .frame(height: 34)
                .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(DS.panel2))
                .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(DS.line, lineWidth: 1))

                Spacer(minLength: 0)
            }
        }
    }

    private var breadcrumb: some View {
        HStack(spacing: 4) {
            NavigationLink(value: RepoRoute(repo: repo, path: "")) {
                Text(repo.name)
                    .font(.system(size: 12.5, weight: path.isEmpty ? .semibold : .regular))
                    .foregroundColor(path.isEmpty ? DS.text : DS.text3)
            }
            .buttonStyle(.plain)
            .disabled(path.isEmpty)

            ForEach(Array(components.enumerated()), id: \.offset) { index, name in
                Image(systemName: "chevron.right")
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundColor(DS.text3)
                Text(name)
                    .font(.system(size: 12.5, weight: index == components.count - 1 ? .semibold : .regular))
                    .foregroundColor(index == components.count - 1 ? DS.text : DS.text3)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 2)
    }

    private var components: [String] {
        path.split(separator: "/").map(String.init)
    }

    // MARK: 内容

    @ViewBuilder
    private var content: some View {
        if loading && entries.isEmpty {
            VStack(spacing: 9) {
                ForEach(0..<4, id: \.self) { _ in
                    HStack(spacing: 12) {
                        SkeletonBlock(width: 18, height: 18, radius: 4)
                        SkeletonBlock(width: 150, height: 12)
                        Spacer()
                        SkeletonBlock(width: 40, height: 10)
                    }
                    .padding(.horizontal, 14)
                    .frame(height: 44)
                    .background(RoundedRectangle(cornerRadius: DS.rM, style: .continuous).fill(DS.panel))
                }
            }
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
                Button("重试") { Task { await load() } }
                    .buttonStyle(.plain)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundColor(DS.link)
            }
            .padding(24)
            .frame(maxWidth: .infinity)
            .background(RoundedRectangle(cornerRadius: DS.rM, style: .continuous).fill(DS.panel))
            .overlay(RoundedRectangle(cornerRadius: DS.rM, style: .continuous).stroke(DS.line, lineWidth: 1))
        } else if entries.isEmpty {
            VStack(spacing: 10) {
                Image(systemName: "folder")
                    .font(.system(size: 24, weight: .light))
                    .foregroundColor(DS.text3)
                Text("这个目录是空的")
                    .font(.system(size: 14))
                    .foregroundColor(DS.text2)
                Button("上传第一个文件") { showUpload = true }
                    .buttonStyle(.plain)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundColor(DS.link)
            }
            .padding(.vertical, 34)
            .frame(maxWidth: .infinity)
            .background(RoundedRectangle(cornerRadius: DS.rM, style: .continuous).fill(DS.panel))
            .overlay(RoundedRectangle(cornerRadius: DS.rM, style: .continuous).stroke(DS.line, lineWidth: 1))
        } else {
            GroupCard {
                ForEach(Array(entries.enumerated()), id: \.element.id) { index, entry in
                    if index > 0 { Hairline() }
                    row(entry)
                }
            }
        }
    }

    private func row(_ entry: RepoEntry) -> some View {
        Group {
            if entry.isDirectory {
                NavigationLink(value: RepoRoute(repo: repo, path: entry.path)) {
                    rowContent(entry)
                }
                .buttonStyle(.plain)
            } else {
                NavigationLink(value: FileRoute(repo: repo, entry: entry)) {
                    rowContent(entry)
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func rowContent(_ entry: RepoEntry) -> some View {
        HStack(spacing: 11) {
            Image(systemName: entry.isDirectory ? "folder" : iconName(entry.path))
                .font(.system(size: 15))
                .foregroundColor(entry.isDirectory ? Color(hex: 0x7BA7D8) : (Fmt.isImage(path: entry.path) ? Color(hex: 0x8FBF6A) : DS.text2))
                .frame(width: 20)
            Text(entry.name)
                .font(.system(size: 14))
                .foregroundColor(DS.text)
                .lineLimit(1)
                .truncationMode(.middle)
            Spacer(minLength: 8)
            Text(entry.isDirectory ? "—" : Fmt.bytes(entry.size))
                .font(.system(size: 11.5))
                .foregroundColor(DS.text3)
            Image(systemName: "chevron.right")
                .font(.system(size: 11, weight: .semibold))
                .foregroundColor(DS.text3)
        }
        .padding(.horizontal, 14)
        .frame(height: 48)
        .contentShape(Rectangle())
    }

    private func iconName(_ path: String) -> String {
        if Fmt.isImage(path: path) { return "photo" }
        return "doc"
    }

    private func commitCard(_ commit: CommitInfo) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: "clock")
                .font(.system(size: 14))
                .foregroundColor(DS.text3)
                .padding(.top, 1)
            VStack(alignment: .leading, spacing: 2) {
                Text(commit.firstLine)
                    .font(.system(size: 12.5))
                    .foregroundColor(DS.text2)
                    .lineLimit(2)
                Text("\(commit.author?.name ?? repo.owner) · \(Fmt.relative(commit.commit.author?.date)) · \(commit.shortSHA)")
                    .font(.system(size: 11.5))
                    .foregroundColor(DS.text3)
            }
            Spacer(minLength: 0)
        }
        .padding(13)
        .background(RoundedRectangle(cornerRadius: 13, style: .continuous).fill(DS.panel))
        .overlay(RoundedRectangle(cornerRadius: 13, style: .continuous).stroke(DS.line, lineWidth: 1))
    }

    // MARK: 加载

    @MainActor
    private func load() async {
        loading = true
        error = nil
        do {
            let api = try model.api()
            let list = try await api.contents(owner: repo.owner,
                                             repo: repo.name,
                                             path: path,
                                             ref: repo.defaultBranch)
            entries = list
            if let tokenID = model.activeToken?.id { model.markTokenUsed(tokenID) }
            commit = try? await api.latestCommit(owner: repo.owner,
                                                 repo: repo.name,
                                                 path: path,
                                                 branch: repo.defaultBranch)
        } catch {
            self.error = error.localizedDescription
        }
        loading = false
    }
}
