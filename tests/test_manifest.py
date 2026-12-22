import json
import unittest
from pathlib import Path

ADDON = Path(__file__).parents[1] / "BoogiesGuildSuite"


class ManifestTest(unittest.TestCase):
    def test_wowlua_loads_what_the_toc_loads(self):
        """The wowlua tests run the files players run, in the same order."""
        lines = (ADDON / "BoogiesGuildSuite.toc").read_text(encoding="utf-8").splitlines()
        toc = [line.strip().replace("\\", "/") for line in lines if line.strip() and not line.startswith("#")]
        manifest = json.loads((ADDON / "wowlua.json").read_text(encoding="utf-8"))
        self.assertEqual(manifest["build"]["load-order"], toc)


if __name__ == "__main__":
    unittest.main()
