#!/usr/bin/env python3
"""提交、推送、等待 GitHub Actions 构建、下载 ipa。

    python3 push_build.py --repo owner/name --token-file ~/.gh_token \
        --dir /workspace/MyApp --wait --out dist

设计约束：
  · token 只从文件读，通过环境变量交给 git 的 askpass，不写进 .git/config、不出现在命令行
  · 只认「本次 commit 的 sha」对应的 run，避免并发时拿错构建
  · 失败自动拉 --log-failed 的关键行，成功自动下载并校验产物
"""
from __future__ import annotations

import argparse
import json
import os
import shutil
import subprocess
import sys
import tempfile
import time
from pathlib import Path

SKILL_DIR = Path(__file__).resolve().parent.parent

# 被管道接走时保持输出顺序（不然子进程日志会跑到前面）
try:
    sys.stdout.reconfigure(line_buffering=True)
except Exception:  # noqa: BLE001
    pass


def run(cmd: list[str], *, env: dict | None = None, cwd: str | None = None,
        check: bool = True, capture: bool = True) -> subprocess.CompletedProcess:
    return subprocess.run(
        cmd, cwd=cwd, env=env, text=True, check=check,
        stdout=subprocess.PIPE if capture else None,
        stderr=subprocess.STDOUT if capture else None,
    )


def die(msg: str) -> None:
    print(f"\n✗ {msg}", file=sys.stderr)
    sys.exit(1)


def load_token(path: Path) -> str:
    if not path.exists():
        die(f"token 文件不存在：{path}\n  创建：umask 077; printf '%s' 'ghp_xxx' > {path}")
    mode = path.stat().st_mode & 0o777
    if mode & 0o077:
        print(f"⚠️  {path} 权限是 {oct(mode)[2:]}，建议 chmod 600")
    token = path.read_text().strip()
    if not token:
        die("token 文件是空的")
    return token


def gh_env(token: str) -> dict:
    env = os.environ.copy()
    env["GH_TOKEN"] = token
    env["GITHUB_TOKEN"] = token
    env["GH_PROMPT_DISABLED"] = "1"
    env["GIT_TERMINAL_PROMPT"] = "0"
    return env


def gh(args: list[str], token: str, check: bool = True) -> str:
    proc = run(["gh", *args], env=gh_env(token), check=False)
    if check and proc.returncode != 0:
        die(f"gh {' '.join(args)} 失败：\n{proc.stdout.strip()[:1500]}")
    return proc.stdout.strip()


def make_askpass(token: str) -> str:
    """生成临时 askpass 脚本，token 通过环境变量传入，不落盘明文。"""
    fd, path = tempfile.mkstemp(prefix="pv-askpass-", suffix=".sh")
    with os.fdopen(fd, "w") as f:
        f.write(
            "#!/bin/sh\n"
            'case "$1" in\n'
            '  *sername*) printf "%s" "x-access-token" ;;\n'
            '  *) printf "%s" "$PV_GIT_TOKEN" ;;\n'
            "esac\n"
        )
    os.chmod(path, 0o700)
    return path


def git(args: list[str], cwd: Path, *, token: str | None = None, check: bool = True) -> str:
    env = os.environ.copy()
    env["GIT_TERMINAL_PROMPT"] = "0"
    if token:
        askpass = make_askpass(token)
        env["GIT_ASKPASS"] = askpass
        env["PV_GIT_TOKEN"] = token
    try:
        proc = run(["git", *args], cwd=str(cwd), env=env, check=False)
    finally:
        if token:
            try:
                os.unlink(env["GIT_ASKPASS"])
            except OSError:
                pass
    if check and proc.returncode != 0:
        die(f"git {' '.join(args)} 失败：\n{proc.stdout.strip()[:1500]}")
    return proc.stdout.strip()


def ensure_repo_ready(dest: Path, token: str, repo: str, branch: str) -> None:
    if not (dest / ".git").exists():
        git(["init", "-q", "-b", branch], dest)
    if not git(["remote"], dest).split():
        git(["remote", "add", "origin", f"https://github.com/{repo}.git"], dest)
    # 提交前确认仓库可访问，避免推半天才发现没权限
    owner, name = repo.split("/")
    out = gh(["api", f"repos/{owner}/{name}", "--jq", ".full_name"], token, check=False)
    if not out:
        die(f"无法访问仓库 {repo}：token 无权限或仓库不存在")


def commit_if_needed(dest: Path, message: str) -> bool:
    git(["add", "-A"], dest)
    staged = git(["diff", "--cached", "--name-only"], dest)
    if not staged:
        print("没有新改动，跳过 commit")
        return False
    git(["-c", "user.name=ios-pipeline", "-c", "user.email=pipeline@local",
         "commit", "-q", "-m", message], dest)
    print(f"已提交 {len(staged.splitlines())} 个文件")
    return True


def push(dest: Path, token: str, repo: str, branch: str) -> str:
    git(["push", "--quiet", f"https://github.com/{repo}.git", f"HEAD:{branch}"], dest, token=token)
    sha = git(["rev-parse", "HEAD"], dest)
    print(f"已推送 {sha[:8]} → {repo}@{branch}")
    return sha


def find_run(repo: str, token: str, sha: str, workflow: str) -> dict | None:
    out = gh([
        "api",
        f"repos/{repo}/actions/workflows/{workflow}/runs?head_sha={sha}&per_page=10",
        "--jq", ".workflow_runs",
    ], token, check=False)
    if not out:
        return None
    try:
        runs = json.loads(out)
    except json.JSONDecodeError:
        return None
    return runs[0] if runs else None


def wait_for_run(repo: str, token: str, sha: str, workflow: str,
                 timeout: int, appear: int = 120) -> dict:
    print("等待 workflow 启动……", end="", flush=True)
    deadline = time.time() + appear
    found = None
    while time.time() < deadline:
        found = find_run(repo, token, sha, workflow)
        if found:
            break
        print(".", end="", flush=True)
        time.sleep(5)
    if not found:
        print()
        die(
            "没等到对应的 run。检查：\n"
            "  · 分支是否是 main / workflow 是否监听该分支\n"
            "  · .github/workflows 下的文件名是否与 --workflow 一致\n"
            "  · 用 gh workflow run 手动触发一次"
        )
    print(f" 已启动（run {found['id']}）")

    started = time.time()
    last = None
    while True:
        run_ = find_run(repo, token, sha, workflow) or found
        status, conclusion = run_["status"], run_.get("conclusion")
        if status != last:
            print(f"  状态：{status}" + (f" / {conclusion}" if conclusion else ""))
            last = status
        if status == "completed":
            return run_
        if time.time() - started > timeout:
            die(f"超时（{timeout}s）。去 Actions 页面看：{run_.get('html_url')}")
        time.sleep(10)


def tail_failed_log(repo: str, token: str, run_id: int) -> None:
    print("\n──── 失败步骤日志（末尾 60 行）────")
    out = gh(["run", "view", str(run_id), "--repo", repo, "--log-failed"], token, check=False)
    if not out:
        print("（拿不到日志，去网页看）")
        return
    lines = [l for l in out.splitlines() if l.strip()]
    for line in lines[-60:]:
        print("  " + line[:300])


def download(repo: str, token: str, run_id: int, out_dir: Path) -> list[Path]:
    # gh 解压时不会覆盖同名文件，先清掉上一次的产物目录
    if out_dir.exists():
        shutil.rmtree(out_dir, ignore_errors=True)
    out_dir.mkdir(parents=True, exist_ok=True)
    proc = run(["gh", "run", "download", str(run_id), "--repo", repo, "-D", str(out_dir)],
               env=gh_env(token), check=False)
    if proc.returncode != 0:
        die(f"下载 artifact 失败：\n{proc.stdout.strip()[:800]}")
    ipas = sorted(out_dir.rglob("*.ipa"))
    if not ipas:
        die(f"{out_dir} 里没有 .ipa，检查 workflow 的 upload-artifact 步骤")
    return ipas


PROBE_YML = """name: Probe
on:
  workflow_dispatch:
jobs:
  probe:
    runs-on: macos-15
    steps:
      - run: xcodebuild -version
      - run: echo "runner ok"
"""


def probe(dest: Path, token: str, repo: str, branch: str, timeout: int) -> None:
    wf = dest / ".github" / "workflows" / "probe.yml"
    wf.parent.mkdir(parents=True, exist_ok=True)
    wf.write_text(PROBE_YML)
    print("已写入 probe.yml（只验证 runner 能否启动）")
    commit_if_needed(dest, "chore: add runner probe")
    push(dest, token, repo, branch)
    gh(["workflow", "run", "probe.yml", "--repo", repo, "--ref", branch], token)
    print("已触发 probe")
    sha = git(["rev-parse", "HEAD"], dest)
    run_ = wait_for_run(repo, token, sha, "probe.yml", timeout=timeout, appear=180)
    if run_.get("conclusion") == "success":
        print("✅ runner 可用（macos-15）")
    else:
        tail_failed_log(repo, token, run_["id"])
        die("probe 失败：换 runner 或检查账号配额")


def git_toplevel(start: Path) -> Path:
    out = git(["rev-parse", "--show-toplevel"], start, check=False)
    return Path(out) if out else start


def detect_repo(root: Path) -> str | None:
    """从 origin 的 URL 猜 owner/name（支持 https 与 ssh 两种写法）。"""
    url = git(["remote", "get-url", "origin"], root, check=False)
    if not url:
        return None
    url = url.strip()
    if url.endswith(".git"):
        url = url[:-4]
    if url.startswith("git@"):
        tail = url.split(":", 1)[-1]
    elif "://" in url:
        tail = url.split("://", 1)[1].split("/", 1)[-1]
    else:
        tail = url
    parts = [p for p in tail.split("/") if p]
    if len(parts) >= 2:
        return "/".join(parts[-2:])
    return None


def main() -> None:
    ap = argparse.ArgumentParser(description="推送并等待 iOS 构建（支持单 App 仓库与 monorepo）")
    ap.add_argument("--repo", default=None, help="owner/name，留空则从 origin 推断")
    ap.add_argument("--token-file", required=True)
    ap.add_argument("--dir", default=".", help="仓库内任意目录（会自动找到 git 根）")
    ap.add_argument("--app", default=None, help="monorepo 里的 App 目录名，自动对应 build-<App>.yml")
    ap.add_argument("--branch", default="main")
    ap.add_argument("--workflow", default=None, help="默认 build-<App>.yml 或 build-ipa.yml")
    ap.add_argument("--message", default=None)
    ap.add_argument("--wait", action="store_true", help="等待构建完成后下载")
    ap.add_argument("--timeout", type=int, default=2400)
    ap.add_argument("--out", default=None, help="产物目录，默认 dist/<App>")
    ap.add_argument("--probe", action="store_true", help="只跑 runner 探针")
    ap.add_argument("--no-verify", action="store_true", help="跳过 ipa 校验")
    args = ap.parse_args()

    start = Path(args.dir).expanduser().resolve()
    if not start.is_dir():
        die(f"目录不存在：{start}")
    root = git_toplevel(start)

    repo = (args.repo or detect_repo(root) or "").strip().strip("/")
    if repo.count("/") != 1:
        die("无法确定仓库。用 --repo owner/name 指定，或先 git remote add origin ...")

    workflow = args.workflow or (f"build-{args.app}.yml" if args.app else "build-ipa.yml")
    out_dir = Path(args.out).expanduser().resolve() if args.out else (root / "dist" / (args.app or ""))

    token = load_token(Path(args.token_file).expanduser())
    who = gh(["api", "user", "--jq", ".login"], token, check=False)
    if not who:
        die("token 无效或已过期（GET /user 失败）")
    print(f"token 有效，账号：{who}")
    print(f"仓库：{repo}  workflow：{workflow}" + (f"  app：{args.app}" if args.app else ""))

    ensure_repo_ready(root, token, repo, args.branch)

    if args.workflow is None and not (root / ".github" / "workflows" / workflow).exists():
        print(f"⚠️  本地没有 .github/workflows/{workflow}（若远端已存在可忽略）")

    if args.probe:
        probe(root, token, repo, args.branch, args.timeout)
        return

    msg = args.message or (f"build({args.app}): update" if args.app else "build: update from ios-app-pipeline")
    commit_if_needed(root, msg)
    sha = push(root, token, repo, args.branch)

    if not args.wait:
        print("已推送。加 --wait 可以等构建完成并下载 ipa。")
        print(f"也可以去网页手动触发：Actions → {workflow} → Run workflow")
        return

    # 有些 workflow 只监听 workflow_dispatch（monorepo 默认如此），推完不会自动跑
    if find_run(repo, token, sha, workflow) is None:
        time.sleep(6)
    if find_run(repo, token, sha, workflow) is None:
        print("没有自动触发，手动 dispatch 一次……")
        gh(["workflow", "run", workflow, "--repo", repo, "--ref", args.branch], token)

    run_ = wait_for_run(repo, token, sha, workflow, timeout=args.timeout)
    if run_.get("conclusion") != "success":
        tail_failed_log(repo, token, run_["id"])
        die(f"构建失败：{run_.get('html_url')}")

    print(f"✅ 构建成功：{run_.get('html_url')}")
    ipas = download(repo, token, run_["id"], out_dir)
    for ipa in ipas:
        print(f"  产物：{ipa}  ({ipa.stat().st_size / 1024:.0f} KB)")

    if not args.no_verify:
        verifier = SKILL_DIR / "scripts" / "verify_ipa.py"
        for ipa in ipas:
            print()
            subprocess.run([sys.executable, str(verifier), str(ipa)], check=False)


if __name__ == "__main__":
    main()
