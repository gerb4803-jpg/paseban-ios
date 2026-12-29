"""Check an archived Paseban.app or the packaged IPA before release."""
import plistlib
import re
import sys
from pathlib import Path, PurePosixPath
from zipfile import ZipFile


def require(condition, reason):
    if not condition:
        raise ValueError(reason)


def validate_metadata(data):
    info = plistlib.loads(data)
    expected = {
        "CFBundleIdentifier": "id.paseban.ios",
        "CFBundleDisplayName": "Paseban",
        "CFBundleExecutable": "Paseban",
        "CFBundlePackageType": "APPL",
        "CFBundleSupportedPlatforms": ["iPhoneOS"],
        "UIDeviceFamily": [1],
        "MinimumOSVersion": "17.0",
    }
    for key, value in expected.items():
        require(info.get(key) == value, f"Expected {key} to be {value!r}")
    version = info["CFBundleShortVersionString"]
    require(re.fullmatch(r"[0-9]+\.[0-9]+\.[0-9]+", version), "Invalid version")
    return version


def validate_app(path):
    require(path.name == "Paseban.app", "Wrong app name")
    require((path / "Paseban").stat().st_size > 0, "Empty app binary")
    for item in path.rglob("*"):
        require(item.name not in ("_CodeSignature", "embedded.mobileprovision"),
                "Signature or provisioning profile found")
    return validate_metadata((path / "Info.plist").read_bytes())


def validate_archive(path):
    prefix = "Payload/Paseban.app/"
    with ZipFile(path) as ipa:
        names = ipa.namelist()
        require(len(names) == len(set(names)), "Duplicate archive entries")
        for name in names:
            require(name == "Payload/" or name.startswith(prefix), "Bad payload root")
            parts = PurePosixPath(name).parts
            require(not {"..", "_CodeSignature", "embedded.mobileprovision"}.intersection(parts),
                    "Invalid IPA entry")
        binary = ipa.getinfo(prefix + "Paseban")
        require(binary.file_size and (binary.external_attr >> 16) & 0o111,
                "IPA is missing an executable binary")
        version = validate_metadata(ipa.read(prefix + "Info.plist"))
        require(path.name == f"Paseban-{version}.ipa", "Wrong IPA filename")
        return version


if __name__ == "__main__":
    target = Path(sys.argv[1])
    print(validate_app(target) if target.is_dir() else validate_archive(target))
