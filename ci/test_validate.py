import plistlib
import unittest
from io import BytesIO
from unittest.mock import patch
from zipfile import ZipFile, ZipInfo

from validate import validate_archive, validate_metadata
from pathlib import Path


class ReleaseValidation(unittest.TestCase):
    def setUp(self):
        self.metadata = dict(
            CFBundleIdentifier="id.paseban.ios",
            CFBundleDisplayName="Paseban",
            CFBundleExecutable="Paseban",
            CFBundlePackageType="APPL",
            CFBundleSupportedPlatforms=["iPhoneOS"],
            UIDeviceFamily=[1],
            MinimumOSVersion="17.0",
            CFBundleShortVersionString="0.1.0",
        )

    def check_package(self, *, extra=None, executable=True, name="Paseban-0.1.0.ipa"):
        data = BytesIO()
        with ZipFile(data, "w") as archive:
            archive.writestr("Payload/Paseban.app/Info.plist",
                             plistlib.dumps(self.metadata, fmt=plistlib.FMT_BINARY))
            binary = ZipInfo("Payload/Paseban.app/Paseban")
            binary.external_attr = (0o100755 if executable else 0o100644) << 16
            archive.writestr(binary, b"fixture")
            if extra:
                archive.writestr(extra, b"fixture")
        with patch("validate.ZipFile", return_value=ZipFile(data)):
            return validate_archive(Path(name))

    def test_valid_layout(self):
        self.assertEqual(self.check_package(), "0.1.0")

    def test_wrong_metadata(self):
        for field, value in [
            ("CFBundleIdentifier", "id.paseban.test"),
            ("CFBundleDisplayName", "Different"),
            ("CFBundleSupportedPlatforms", ["iPhoneSimulator"]),
            ("UIDeviceFamily", [1, 2]),
            ("MinimumOSVersion", "18.0"),
            ("CFBundleShortVersionString", "0.1.0\nextra=true"),
        ]:
            with self.subTest(field=field), self.assertRaises(ValueError):
                validate_metadata(plistlib.dumps({**self.metadata, field: value}))

    def test_bad_layout(self):
        for path in ["__MACOSX/extra", "Payload/Another.app/Info.plist",
                     "Payload/Paseban.app/../extra",
                     "Payload/Paseban.app/_CodeSignature/CodeResources",
                     "Payload/Paseban.app/embedded.mobileprovision"]:
            with self.subTest(path=path), self.assertRaises(ValueError):
                self.check_package(extra=path)

    def test_missing_executable_bit(self):
        with self.assertRaises(ValueError):
            self.check_package(executable=False)

    def test_version_mismatch(self):
        with self.assertRaises(ValueError):
            self.check_package(name="Paseban-0.9.0.ipa")


if __name__ == "__main__":
    unittest.main()
