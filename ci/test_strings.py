import json
from pathlib import Path
import re
import unittest


class Translations(unittest.TestCase):
    def test_catalogs(self):
        for name in ["Localizable", "InfoPlist"]:
            catalog = json.loads(Path(f"Paseban/Resources/{name}.xcstrings").read_text())
            self.assertEqual(catalog["sourceLanguage"], "en")
            self.assertTrue(catalog["strings"])
            for key, entry in catalog["strings"].items():
                for code in ["en", "id", "jv"]:
                    unit = entry["localizations"][code]["stringUnit"]
                    self.assertEqual(unit["state"], "translated")
                    self.assertTrue(unit["value"].strip(), key)
                    self.assertEqual(sorted(re.findall("%(?:lld|@)", key)),
                                     sorted(re.findall("%(?:lld|@)", unit["value"])), key)
