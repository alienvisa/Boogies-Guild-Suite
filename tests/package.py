"""Exercise the real BigWigs build in a temporary checkout."""

from contextlib import chdir
from pathlib import Path
import shutil
import subprocess
import tempfile
import unittest
from zipfile import ZipFile

from scripts.release import build_at_tag


ROOT = Path(__file__).resolve().parents[1]


class PackageTests(unittest.TestCase):
    def test_stable_install_zip_preserves_source(self):
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            for directory in ("BoogiesGuildSuite", "scripts", ".github", "tests"):
                shutil.copytree(ROOT / directory, root / directory)
            for name in (".pkgmeta", ".gitignore", "README.md"):
                shutil.copy2(ROOT / name, root)
            self.git(root, "init", "-q", "-b", "main")
            self.git(root, "remote", "add", "origin", "https://github.com/alienvisa/Boogies-Guild-Suite.git")
            self.git(root, "add", ".")
            self.git(root, "-c", "user.name=Package test", "-c", "user.email=test@example.invalid",
                     "commit", "-qm", "fix: package fixture")
            self.git(root, "tag", "v0.4.5")
            # A release cut from the commit an alpha was published from: BigWigs must not take
            # the alpha's tag for the ZIP.
            self.git(root, "tag", "v0.4.5-alpha.1")

            (root / "BoogiesGuildSuite/Future.lua").write_text("-- A later commit\n", encoding="utf-8")
            self.git(root, "add", ".")
            self.git(root, "-c", "user.name=Package test", "-c", "user.email=test@example.invalid",
                     "commit", "-qm", "feat: later commit")
            toc = root / "BoogiesGuildSuite/BoogiesGuildSuite.toc"
            original = toc.read_bytes()
            lua = root / "BoogiesGuildSuite/Version.lua"
            original_lua = lua.read_bytes()
            with chdir(root):
                package = build_at_tag("v0.4.5", root / ".release")
            self.assertEqual(package.archive.name, "BoogiesGuildSuite-v0.4.5.zip")
            self.assertEqual(package.interface, 16001)
            self.assertEqual(toc.read_bytes(), original)
            self.assertEqual(lua.read_bytes(), original_lua)
            tags = subprocess.run(["git", "tag"], cwd=root, check=True, capture_output=True, text=True)
            self.assertIn("v0.4.5-alpha.1", tags.stdout.split(), "only the packaging copy loses the tag")
            with ZipFile(package.archive) as archive:
                self.assertIn(b"## Version: 0.4.5", archive.read("BoogiesGuildSuite/BoogiesGuildSuite.toc"))
                self.assertIn(b'addon.STAMPED = "0.4.5"', archive.read("BoogiesGuildSuite/Version.lua"))
                self.assertNotIn("BoogiesGuildSuite/Future.lua", archive.namelist())
                self.assertNotIn("BoogiesGuildSuite/wowlua.json", archive.namelist())
                for name in archive.namelist():
                    self.assertTrue(name.startswith("BoogiesGuildSuite/"), name)
                    self.assertFalse(
                        {".github", "scripts", "tests", "README.md", "AGENTS.md"} & set(name.split("/")),
                        name,
                    )

    def git(self, root, *args):
        subprocess.run(["git", *args], cwd=root, check=True)


if __name__ == "__main__":
    unittest.main()
