#!/usr/bin/env python3
"""Generate Chinese GitHub Release notes from Conventional Commits.

Usage:
    python3 scripts/release_notes.py --tag v1.0.0 --assets-dir dist --output release_notes.md

The script is intentionally dependency-free so it can run on GitHub-hosted runners.
"""

from __future__ import annotations

import argparse
import datetime as _dt
import re
import subprocess
from pathlib import Path
from typing import Iterable


RECORD_SEP = "\x1e"
FIELD_SEP = "\x1f"
VERSION_RE = re.compile(r"^v?\d+\.\d+\.\d+(?:[+-][0-9A-Za-z.-]+)?$")


def git(*args: str) -> str:
    # 不能用 str.strip()：\x1e / \x1f 在 Python 中被视为空白，会剥掉 git log
    # 自定义格式的首尾分隔符，导致区间内最早/最晚一条记录被误判为字段不完整。
    raw = subprocess.check_output(["git", *args], text=True, encoding="utf-8")
    return raw.rstrip("\n")


def short_sha(sha: str) -> str:
    return sha[:7]


def classify(subject: str) -> str:
    value = subject.lower()
    if re.match(r"^feat(?:\([^)]*\))?!?:", value):
        return "features"
    if re.match(r"^fix(?:\([^)]*\))?!?:", value):
        return "fixes"
    return "other"


def previous_tag_for(tag: str, explicit: str | None) -> str | None:
    if explicit:
        return explicit
    raw = git("tag", "--sort=-v:refname")
    tags = [line for line in raw.splitlines() if line and line != tag and VERSION_RE.match(line)]
    return tags[0] if tags else None


def commit_records(previous: str | None) -> list[dict[str, str]]:
    range_arg = f"{previous}..HEAD" if previous else "HEAD"
    fmt = f"%H{FIELD_SEP}%h{FIELD_SEP}%s{FIELD_SEP}%b{RECORD_SEP}"
    raw = git("log", f"--format={fmt}", "--no-merges", range_arg)
    records: list[dict[str, str]] = []
    for chunk in raw.split(RECORD_SEP):
        chunk = chunk.strip("\n")
        if not chunk:
            continue
        parts = chunk.split(FIELD_SEP, 3)
        if len(parts) < 4:
            continue
        sha, abbrev, subject, body = parts
        records.append(
            {
                "sha": sha.strip(),
                "abbrev": abbrev.strip() or short_sha(sha.strip()),
                "subject": subject.strip(),
                "body": body.strip(),
            }
        )
    return records


def human_size(num_bytes: int) -> str:
    size = float(num_bytes)
    for unit in ("B", "KB", "MB", "GB"):
        if size < 1024 or unit == "GB":
            return f"{size:.0f} {unit}" if unit == "B" else f"{size:.1f} {unit}"
        size /= 1024
    return f"{size:.1f} GB"


def sha256_of(path: Path) -> str:
    import hashlib

    digest = hashlib.sha256()
    with path.open("rb") as handle:
        for block in iter(lambda: handle.read(1024 * 1024), b""):
            digest.update(block)
    return digest.hexdigest()


def render_commits(records: Iterable[dict[str, str]]) -> list[str]:
    lines: list[str] = []
    for record in records:
        lines.append(f"- {record['subject']}（`{record['abbrev']}`）")
        body_lines = [line.strip() for line in record["body"].splitlines() if line.strip()]
        for line in body_lines[:4]:
            # 提交正文通常本身以 "- " 开头，统一去掉避免 Markdown 出现 "- - "。
            lines.append(f"  - {line[2:].strip() if line.startswith('- ') else line}")
        if len(body_lines) > 4:
            lines.append(f"  - …另有 {len(body_lines) - 4} 行提交说明")
    return lines or ["- 本次区间内没有新增提交（可能是为同一 commit 重建产物）。"]


PLATFORM_LABELS = {"windows": "Windows", "macos": "macOS", "android": "Android"}


def load_meta(assets_dir: Path) -> list[dict[str, str]]:
    result: list[dict[str, str]] = []
    for meta in sorted(assets_dir.glob("*.meta")):
        data = {"platform": meta.stem}
        for line in meta.read_text(encoding="utf-8").splitlines():
            if "=" in line:
                key, value = line.split("=", 1)
                key = key.strip()
                value = value.strip()
                # 同一平台可能产出多个附件（如 macOS 的 x64 / arm64 两个 dmg），
                # 重复的 asset= 行累积而不是互相覆盖。
                if key == "asset" and data.get("asset"):
                    data["asset"] = f"{data['asset']} / {value}"
                else:
                    data[key] = value
        result.append(data)
    return result


def build_notes(tag: str, previous: str | None, assets_dir: Path) -> str:
    records = commit_records(previous)
    features = [r for r in records if classify(r["subject"]) == "features"]
    fixes = [r for r in records if classify(r["subject"]) == "fixes"]
    others = [r for r in records if classify(r["subject"]) == "other"]

    lines: list[str] = [
        f"# Word Atlas Plus {tag}",
        "",
        f"发布日期：{_dt.date.today().isoformat()}",
        "",
        f"对比范围：`{previous}..HEAD`" if previous else "对比范围：首次发布（无上一版本 tag）",
        "",
        "## 本版新增内容（feat）",
        "",
        *render_commits(features),
        "",
        "## 问题修复（fix）",
        "",
        *render_commits(fixes),
        "",
        "## 其他变更（chore / docs / refactor / test / ci）",
        "",
        *render_commits(others),
        "",
        "## 构建与签名说明",
        "",
        "| 平台 | 构建模式 | 签名 | 附件 |",
        "| --- | --- | --- | --- |",
    ]

    metas = load_meta(assets_dir)
    if metas:
        for meta in metas:
            lines.append(
                "| {platform} | {mode} | {signing} | `{asset}` |".format(
                    platform=PLATFORM_LABELS.get(meta.get("platform", ""), meta.get("platform", "?")),
                    mode=meta.get("mode", "release"),
                    signing=meta.get("signing", "未标注"),
                    asset=meta.get("asset", "未标注"),
                )
            )
    else:
        lines.append("| 未找到构建元数据 | - | - | - |")

    lines.extend(
        [
            "",
            "> 说明：Windows 与 macOS 产物未做代码签名 / 公证；Android 未配置签名 secrets 时使用 debug 签名，仅供内测。",
            "> Windows 附件为 Inno Setup 安装包（向导默认中文、可更改安装目录、默认勾选创建桌面快捷方式）；",
            "> 未签名安装包首次运行会出现 SmartScreen 提示，需点「更多信息 → 仍要运行」。",
            "> macOS 分 `x64`（Intel）与 `arm64`（Apple Silicon）两个 dmg，拖入「应用程序」即可；",
            "> 未签名未公证，首次打开需右键 → 打开。",
            "> 若构建模式标记为 `debug-fallback`，表示 release AOT 在当前 runner 失败后自动改为 debug 构建。",
            "> CI 已执行静态分析、逐包测试与三平台构建；真机交互压测不在本流水线内。",
            "",
            "## 产物校验",
            "",
            "附件中的 `SHA256SUMS.txt` 由发布任务生成，可用 `sha256sum -c SHA256SUMS.txt` 校验。",
            "",
            "## 附件清单",
            "",
            "| 文件 | 大小 | SHA256 |",
            "| --- | ---: | --- |",
        ]
    )
    assets = sorted(
        path
        for path in assets_dir.iterdir()
        if path.is_file() and path.suffix in {".apk", ".exe", ".dmg"} and not path.name.endswith(".meta")
    )
    if assets:
        for path in assets:
            lines.append(f"| `{path.name}` | {human_size(path.stat().st_size)} | `{sha256_of(path)}` |")
    else:
        lines.append("| 未找到可发布产物 | - | - |")

    lines.extend(
        [
            "",
            "完整开发日志见仓库根目录 [CHANGELOG.md](CHANGELOG.md)。",
            "",
        ]
    )
    return "\n".join(lines)


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--tag", required=True, help="当前发布 tag，例如 v1.0.0")
    parser.add_argument("--previous-tag", help="上一版本 tag；省略时自动按版本号排序推断")
    parser.add_argument("--assets-dir", default="dist", help="包含发布附件的目录")
    parser.add_argument("--output", required=True, help="输出 Markdown 文件路径")
    args = parser.parse_args()

    root = Path(git("rev-parse", "--show-toplevel"))
    assets_dir = Path(args.assets_dir)
    if not assets_dir.is_absolute():
        assets_dir = root / assets_dir
    output = Path(args.output)
    if not output.is_absolute():
        output = root / output

    previous = previous_tag_for(args.tag, args.previous_tag)
    notes = build_notes(args.tag, previous, assets_dir)
    output.parent.mkdir(parents=True, exist_ok=True)
    output.write_text(notes, encoding="utf-8")
    print(f"Wrote {output} ({len(notes)} chars); previous_tag={previous or '(none)'}")


if __name__ == "__main__":
    main()
