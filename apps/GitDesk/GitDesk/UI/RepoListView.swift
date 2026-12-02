import SwiftUI

struct RepoRoute: Hashable {
    var repo: RepoSummary
    var path: String
}

struct FileRoute: Hashable {
    var repo: RepoSummary
    var entry: RepoEntry
}

enum RepoFilter: String, CaseIterable, Identifiable {
    case all = "全部"
    case privateOnly = "私有"
    case publicOnly = "公开"

    var id: String { rawValue }
}

struct RepoListView: View {
    @EnvironmentObject private var model: AppModel

    @State private var query = ""
    @State private var filter: RepoFilter = .all
    @State private var showAccount = false
    @State private var showNewRepo = false

    private var filtered: [RepoSummary] {
        model.repos.filter { repo in
            let matchFilter: Bool
            switch filter {
            case .all: matchFilter = true
            case .privateOnly: matchFilter = repo.isPrivate
            case .publicOnly: matchFilter = !repo.isPrivate
            }
            guard matchFilter else { return false }
            let q = query.trimmingCharacters(in: .whitespaces)
            if q.isEmpty { return true }
            return repo.name.localizedCaseInsensitiveContains(q)
                || repo.fullName.localizedCaseInsensitiveContains(q)
                || (repo.desc?.localizedCaseInsensitiveContains(q) ?? false)
        }
    }

    private var showSkeleton: Bool {
        model.isLoadingRepos && !model.hasLoadedRepos
    }

    private var showError: Bool {
        model.repoError != nil && model.repos.isEmpty && !model.isLoadingRepos
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 12) {
                SearchField(text: $query, placeholder: "搜索仓库名或描述")

                HStack(spacing: 7) {
                    FilterChip(title: "全部 \(model.repos.count)", selected: filter == .all) { filter = .all }
                    FilterChip(title: "私有 \(model.repos.filter(\.isPrivate).count)", selected: filter == .privateOnly) { filter = .privateOnly }
                    FilterChip(title: "公开 \(model.repos.filter { !$0.isPrivate }.count)", selected: filter == .publicOnly) { filter = .publicOnly }
                    Spacer(minLength: 0)
                }

                if showSkeleton {
                    skeletonList
                } else if showError {
                    errorCard
                } else if model.repos.isEmpty {
                    EmptyState(icon: "book.closed",
                               title: "这个账号还没有仓库",
                               message: "新建一个，或者从另一个账号找找。当前账号：\(model.activeAccount?.login ?? "—")",
                               actionTitle: "新建仓库") {
                        showNewRepo = true
                    }
                    .frame(height: 420)
                } else if filtered.isEmpty {
                    noMatchCard
                } else {
                    LazyVStack(spacing: 9) {
                        ForEach(filtered) { repo in
                            NavigationLink(value: RepoRoute(repo: repo, path: "")) {
                                RepoCard(repo: repo)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    if model.repos.count >= 100 {
                        Text("只显示最近推送的 100 个仓库")
                            .font(.system(size: 11.5))
                            .foregroundColor(DS.text3)
                            .padding(.top, 6)
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 10)
            .padding(.bottom, 28)
        }
        .background(DS.bg.ignoresSafeArea())
        .navTitle("仓库")
        .toolbar {
            ToolbarItem(placement: .navigationBarLeading) {
                Button {
                    showAccount = true
                } label: {
                    AvatarView(login: model.activeAccount?.login ?? "?", size: 30)
                        .overlay(alignment: .bottomTrailing) {
                            Circle()
                                .fill(DS.accent)
                                .frame(width: 9, height: 9)
                                .overlay(Circle().stroke(DS.bg, lineWidth: 2))
                                .offset(x: 1, y: 1)
                        }
                }
            }
            ToolbarItem(placement: .navigationBarTrailing) {
                Button {
                    showNewRepo = true
                } label: {
                    Image(systemName: "plus")
                        .font(.system(size: 17, weight: .medium))
                }
            }
        }
        .refreshable {
            await model.loadRepos(force: true)
        }
        .task {
            await model.loadRepos()
        }
        .sheet(isPresented: $showAccount) {
            AccountSheet()
        }
        .sheet(isPresented: $showNewRepo) {
            NewRepoView()
        }
        .navigationDestination(for: RepoRoute.self) { route in
            RepoDetailView(repo: route.repo, path: route.path)
        }
        .navigationDestination(for: FileRoute.self) { route in
            FilePreviewView(repo: route.repo, entry: route.entry)
        }
    }

    private var skeletonList: some View {
        VStack(spacing: 9) {
            ForEach(0..<3, id: \.self) { _ in SkeletonRepoRow() }
            HStack(spacing: 8) {
                ProgressView().tint(DS.accent).scaleEffect(0.8)
                Text("正在拉取仓库列表")
                    .font(.system(size: 12))
                    .foregroundColor(DS.text3)
            }
            .padding(.top, 10)
        }
    }

    private var errorCard: some View {
        VStack(spacing: 12) {
            Image(systemName: "wifi.slash")
                .font(.system(size: 24, weight: .light))
                .foregroundColor(DS.danger)
                .frame(width: 56, height: 56)
                .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Color(hex: 0x2A1413)))
                .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(Color(hex: 0x4A2422), lineWidth: 1))

            Text(errorTitle)
                .font(.system(size: 16, weight: .semibold))
                .foregroundColor(DS.text)

            Text(model.repoError ?? "")
                .font(.system(size: 12.5))
                .foregroundColor(DS.text2)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 12)

            Button {
                Task { await model.loadRepos(force: true) }
            } label: {
                Label("重试", systemImage: "arrow.clockwise")
            }
            .buttonStyle(PrimaryButtonStyle())
            .padding(.top, 4)

            if !model.repos.isEmpty {
                Button("查看缓存的仓库（\(model.repos.count)）") {
                    model.repoError = nil
                }
                .buttonStyle(.plain)
                .font(.system(size: 13))
                .foregroundColor(DS.link)
            }
        }
        .padding(22)
        .frame(maxWidth: .infinity)
        .background(RoundedRectangle(cornerRadius: DS.rM, style: .continuous).fill(DS.panel))
        .overlay(RoundedRectangle(cornerRadius: DS.rM, style: .continuous).stroke(DS.line, lineWidth: 1))
        .padding(.top, 6)
    }

    private var errorTitle: String {
        let message = model.repoError ?? ""
        if message.contains("401") { return "令牌失效了" }
        if message.contains("403") { return "被 GitHub 挡下了" }
        if message.contains("联网") || message.contains("超时") || message.contains("连不上") { return "连不上 GitHub" }
        return "没能加载仓库"
    }

    private var noMatchCard: some View {
        VStack(spacing: 10) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 22, weight: .light))
                .foregroundColor(DS.text3)
                .padding(.top, 30)
            Text("没有匹配「\(query)」的仓库")
                .font(.system(size: 14))
                .foregroundColor(DS.text2)
            Button("清除搜索") { query = "" }
                .buttonStyle(.plain)
                .font(.system(size: 13))
                .foregroundColor(DS.link)
                .padding(.bottom, 30)
        }
        .frame(maxWidth: .infinity)
    }
}

// MARK: - 仓库卡片

struct RepoCard: View {
    var repo: RepoSummary

    private var initial: String {
        String(repo.name.prefix(1)).uppercased()
    }

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .fill(LinearGradient(colors: [Color(hex: 0x22304A), Color(hex: 0x182031)],
                                     startPoint: .topLeading, endPoint: .bottomTrailing))
                .overlay(RoundedRectangle(cornerRadius: 11, style: .continuous).stroke(Color(hex: 0x2C3A52), lineWidth: 1))
                .overlay(
                    Text(initial)
                        .font(.system(size: 15, weight: .bold))
                        .foregroundColor(Color(hex: 0xCFE6FF))
                )
                .frame(width: 38, height: 38)

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(repo.name)
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundColor(DS.text)
                        .lineLimit(1)
                    if repo.isPrivate {
                        Pill(text: "私有", tint: Color(hex: 0xE0B64A), background: Color(hex: 0x241D09), border: Color(hex: 0x4A3C14))
                    } else {
                        Pill(text: "公开")
                    }
                    Spacer(minLength: 0)
                }

                if let desc = repo.desc, !desc.isEmpty {
                    Text(desc)
                        .font(.system(size: 12.5))
                        .foregroundColor(DS.text2)
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.top, 1)
                }

                HStack(spacing: 10) {
                    if let language = repo.language {
                        HStack(spacing: 4) {
                            Circle().fill(languageColor(language)).frame(width: 7, height: 7)
                            Text(language)
                        }
                        .font(.system(size: 11.5))
                        .foregroundColor(DS.text3)
                    } else {
                        HStack(spacing: 4) {
                            Circle().fill(DS.text3).frame(width: 7, height: 7)
                            Text("无语言")
                        }
                        .font(.system(size: 11.5))
                        .foregroundColor(DS.text3)
                    }
                    Text(Fmt.relative(repo.pushedAt))
                        .font(.system(size: 11.5))
                        .foregroundColor(DS.text3)
                }
                .padding(.top, 3)
            }

            Image(systemName: "chevron.right")
                .font(.system(size: 12, weight: .semibold))
                .foregroundColor(DS.text3)
                .padding(.top, 10)
        }
        .padding(14)
        .background(RoundedRectangle(cornerRadius: DS.rM, style: .continuous).fill(DS.panel))
        .overlay(RoundedRectangle(cornerRadius: DS.rM, style: .continuous).stroke(DS.line, lineWidth: 1))
        .contentShape(Rectangle())
    }

    private func languageColor(_ language: String) -> Color {
        switch language.lowercased() {
        case "swift": return Color(hex: 0xF05138)
        case "shell": return Color(hex: 0x89E051)
        case "typescript": return Color(hex: 0x3178C6)
        case "javascript": return Color(hex: 0xF1E05A)
        case "python": return Color(hex: 0x3572A5)
        case "go": return Color(hex: 0x00ADD8)
        case "c": return Color(hex: 0x555555)
        case "html": return Color(hex: 0xE34C26)
        case "css": return Color(hex: 0x563D7C)
        default: return DS.text3
        }
    }
}
