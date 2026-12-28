"""Check the actual device package before publishing it."""
import plistlib
import sys
from zipfile import ZipFile


def verify(path):
    prefix = "Payload/MoneyApp.app/"
    with ZipFile(path) as archive:
        files = set(archive.namelist())
        if archive.testzip() or any(not f.startswith("Payload/") or ".." in f.split("/") for f in files):
            raise ValueError("Corrupt or unexpected archive layout")
        if not archive.getinfo(prefix + "ko.lproj/Localizable.strings").file_size:
            raise ValueError("Missing Korean strings")
        if not archive.getinfo(prefix + "MerchantPrompt.txt").file_size:
            raise ValueError("Missing classification prompt")
        info = plistlib.loads(archive.read(prefix + "Info.plist"))
        executable = prefix + info["CFBundleExecutable"]
        if archive.getinfo(executable).file_size == 0:
            raise ValueError("Empty executable")
        if info.get("CFBundleSupportedPlatforms") != ["iPhoneOS"]:
            raise ValueError("Expected an iPhoneOS device build")
        if set(info["UIDeviceFamily"]) != {1, 2}:
            raise ValueError("Expected iPhone and iPad support")
        if prefix + "embedded.mobileprovision" in files or prefix + "_CodeSignature/CodeResources" in files:
            raise ValueError("Unexpected signing material")
        print("Verified unsigned iPhone + iPad IPA:", info["CFBundleIdentifier"], "minimum iOS", info["MinimumOSVersion"])


if __name__ == "__main__":
    verify(sys.argv[1])
