"""The release writes its version into the TOC and into Version.lua alike."""

from pathlib import Path
import unittest

from scripts.package_release import VERSION_LUA, stamp_lua


ROOT = Path(__file__).resolve().parents[1]


class StampTests(unittest.TestCase):
    def test_version_lua_gets_the_tag_without_its_v(self):
        source = (ROOT / VERSION_LUA).read_bytes()
        stamped = stamp_lua(source, "v1.5.0")
        self.assertIn(b'addon.STAMPED = "1.5.0"', stamped)
        self.assertNotIn(b"@project-version@", stamped)
        self.assertEqual(len(stamped.splitlines()), len(source.splitlines()))

    def test_crlf_lines_keep_their_ending(self):
        stamped = stamp_lua(b'x\r\naddon.STAMPED = "@project-version@"\r\ny\r\n', "v2.0.0")
        self.assertEqual(stamped, b'x\r\naddon.STAMPED = "2.0.0"\r\ny\r\n')

    def test_a_file_without_the_token_is_refused(self):
        with self.assertRaises(ValueError):
            stamp_lua(b'addon.STAMPED = "1.4.0"\n', "v1.5.0")


if __name__ == "__main__":
    unittest.main()
