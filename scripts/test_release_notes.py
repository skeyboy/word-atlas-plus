#!/usr/bin/env python3
"""End-to-end self-check for scripts/release_notes.py.

Only the Python standard library is used. The generator is exercised as a
black box through ``subprocess`` so its global git calls stay isolated.
"""

from __future__ import annotations

import hashlib
import os
import re
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parent.parent
GENERATOR = REPO_ROOT / "scripts" / "release_notes.py"

# The v0.0.1 tag sits on the baseline commit (not on feat/fix) so those two
# commits are inside the v0.0.1..HEAD range under test.
BASELINE_SUBJECT = "chore: seed repository"
FEAT_SUBJECT = "feat(ci): add release notes test"
FIX_SUBJECT = "fix(ci): repair classifier"
DOCS_SUBJECT = "docs: update release guide"

H_FEATURES = "## 本版新增内容（feat）"
H_FIXES = "## 问题修复（fix）"
H_OTHER = "## 其他变更（chore / docs / refactor / test / ci）"
H_BUILD = "## 构建与签名说明"
H_CHECKSUMS = "## 产物校验"
H_ASSETS = "## 附件清单"


def git(cwd: Path, *args: str) -> None:
    subprocess.run(
        ["git", *args],
        cwd=cwd,
        check=True,
        capture_output=True,
        encoding="utf-8",
        errors="replace",
    )


class ReleaseNotesTest(unittest.TestCase):
    def setUp(self) -> None:
        self.tmp = tempfile.TemporaryDirectory(prefix="release-notes-test-")
        self.root = Path(self.tmp.name)

        git(self.root, "init", "-q")
        git(self.root, "config", "user.name", "Release Notes Test")
        git(self.root, "config", "user.email", "release-notes@example.invalid")

        self._commit(BASELINE_SUBJECT)
        git(self.root, "tag", "v0.0.1")
        # feat 提交故意不带 body：它是区间内最早一条，曾因 git() 用 strip()
        # 剥掉 \x1e /\x1f 而被静默丢弃；保留无 body 以锁住该回归。
        self._commit(FEAT_SUBJECT, body=False)
        self._commit(FIX_SUBJECT)
        self._commit(DOCS_SUBJECT, body=False)

        dist = self.root / "dist"
        dist.mkdir()
        (dist / "fake.apk").write_bytes(b"fake apk payload\n")
        (dist / "fake.exe").write_bytes(b"fake exe payload\n")
        (dist / "fake-x64.dmg").write_bytes(b"fake dmg x64 payload\n")
        (dist / "fake-arm64.dmg").write_bytes(b"fake dmg arm64 payload\n")
        (dist / "android.meta").write_text(
            "platform=android\n"
            "mode=release\n"
            "signing=debug\n"
            "asset=fake.apk\n",
            encoding="utf-8",
        )
        (dist / "windows.meta").write_text(
            "platform=windows\n"
            "mode=release\n"
            "signing=unsigned\n"
            "asset=fake.exe\n",
            encoding="utf-8",
        )
        # macOS 一次产出两个 dmg：重复的 asset= 行必须累积而不是互相覆盖。
        (dist / "macos.meta").write_text(
            "platform=macos\n"
            "mode=release\n"
            "signing=unsigned\n"
            "asset=fake-x64.dmg\n"
            "asset=fake-arm64.dmg\n",
            encoding="utf-8",
        )

        self.output = self.root / "notes.md"
        env = dict(os.environ)
        env["PYTHONIOENCODING"] = "utf-8"
        result = subprocess.run(
            [
                sys.executable,
                str(GENERATOR),
                "--tag",
                "v0.0.2",
                "--previous-tag",
                "v0.0.1",
                "--assets-dir",
                str(dist),
                "--output",
                str(self.output),
            ],
            cwd=self.root,
            capture_output=True,
            encoding="utf-8",
            errors="replace",
            env=env,
        )
        self.assertEqual(
            result.returncode,
            0,
            msg=f"release_notes.py failed\nstdout:\n{result.stdout}\nstderr:\n{result.stderr}",
        )
        self.notes = self.output.read_text(encoding="utf-8")

    def tearDown(self) -> None:
        self.tmp.cleanup()

    def _commit(self, subject: str, body: bool = True) -> None:
        with (self.root / "commits.txt").open("a", encoding="utf-8") as handle:
            handle.write(subject + "\n")
        git(self.root, "add", "commits.txt")
        args = ["commit", "-q", "-m", subject]
        if body:
            args += ["-m", "fixture body"]
        git(self.root, *args)

    def _section(self, start_header: str, end_header: str) -> str:
        start = self.notes.index(start_header)
        end = self.notes.index(end_header, start)
        return self.notes[start:end]

    def test_header_and_compare_range(self) -> None:
        self.assertIn("# Word Atlas Plus v0.0.2", self.notes)
        # Strip inline-code backticks: the meaningful contract is the range text.
        self.assertIn("对比范围：v0.0.1..HEAD", self.notes.replace("`", ""))

    def test_three_category_headers_present_and_ordered(self) -> None:
        for header in (H_FEATURES, H_FIXES, H_OTHER):
            self.assertIn(header, self.notes)
        self.assertLess(self.notes.index(H_FEATURES), self.notes.index(H_FIXES))
        self.assertLess(self.notes.index(H_FIXES), self.notes.index(H_OTHER))

    def test_feat_commit_goes_to_features(self) -> None:
        self.assertIn(FEAT_SUBJECT, self._section(H_FEATURES, H_FIXES))
        self.assertNotIn(FEAT_SUBJECT, self._section(H_FIXES, H_OTHER))

    def test_fix_commit_goes_to_fixes(self) -> None:
        self.assertIn(FIX_SUBJECT, self._section(H_FIXES, H_OTHER))
        self.assertNotIn(FIX_SUBJECT, self._section(H_FEATURES, H_FIXES))

    def test_docs_commit_goes_to_other(self) -> None:
        self.assertIn(DOCS_SUBJECT, self._section(H_OTHER, H_BUILD))

    def test_previous_tag_commit_is_excluded(self) -> None:
        self.assertNotIn(BASELINE_SUBJECT, self.notes)

    def test_build_and_signing_table(self) -> None:
        table = self._section(H_BUILD, H_CHECKSUMS)
        self.assertIn("| Android | release | debug | `fake.apk` |", table)
        self.assertIn("| Windows | release | unsigned | `fake.exe` |", table)
        # 多产物平台：两个 dmg 都要出现在同一行，不能只剩最后一个。
        self.assertIn("| macOS | release | unsigned | `fake-x64.dmg / fake-arm64.dmg` |", table)

    def test_asset_table_contains_files_and_sha256(self) -> None:
        assets = self.notes[self.notes.index(H_ASSETS) :]
        self.assertIn("| 文件 | 大小 | SHA256 |", assets)
        rows = re.findall(
            r"^\| `([^`]+)` \| [^|]+ \| `([0-9a-f]{64})` \|$",
            assets,
            flags=re.MULTILINE,
        )
        expected = {}
        for name in ("fake.apk", "fake.exe", "fake-x64.dmg", "fake-arm64.dmg"):
            expected[name] = hashlib.sha256((self.root / "dist" / name).read_bytes()).hexdigest()
        self.assertEqual(dict(rows), expected)


if __name__ == "__main__":
    unittest.main()
