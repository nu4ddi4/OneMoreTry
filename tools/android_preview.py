"""Build an update-compatible Android preview and optionally publish it."""
import argparse
import hashlib
import json
import os
import re
import subprocess
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
REPO = "nu4ddi4/OneMoreTry"
PACKAGE = "io.github.nu4ddi4.onemoretry.preview"
SIGNER = "50c64d196e9b8cd60e6d7bea23985379bd634aa09d38d19c48807cb80847979c"
OUT = ROOT / "build/android"


def output(*args):
    return subprocess.check_output(args, cwd=ROOT, text=True).strip()


def run(*args):
    subprocess.run(args, cwd=ROOT, check=True)


def verify(apk, version, code):
    run("zipalign", "-c", "-P", "16", "4", apk)
    certs = output("apksigner", "verify", "--print-certs", apk)
    if re.findall(r"Signer #\d+ certificate SHA-256 digest: ([0-9a-f]+)", certs) != [SIGNER]:
        raise SystemExit("APK certificate differs from preview 2")
    manifest = output("aapt", "dump", "badging", apk)
    for field in (f"name='{PACKAGE}'", f"versionName='{version}'", f"versionCode='{code}'",
                  "native-code: 'arm64-v8a'", "android.permission.REQUEST_INSTALL_PACKAGES",
                  "android.permission.VIBRATE", "android.permission.INTERNET"):
        if field not in manifest:
            raise SystemExit(f"Missing APK field: {field}")
    if "application-debuggable" in manifest:
        raise SystemExit("Refusing a debuggable APK")


def publish(apk, checksum, tag, head, digest):
    if output("git", "status", "--porcelain") or output("git", "rev-parse", "HEAD") != head:
        raise SystemExit("Publish from the clean source commit used to build the APK")
    remote = output("gh", "api", f"repos/{REPO}/commits/platform/android-preview", "--jq", ".sha")
    if remote != head:
        raise SystemExit("Push the source to platform/android-preview before publishing")
    before = json.loads(output("gh", "api", f"repos/{REPO}/releases?per_page=100"))
    if any(item["tag_name"] == tag for item in before):
        raise SystemExit("This preview already exists. Do not replace a release.")
    notes = ("Android 7.0+ · ARM64\n\n기존 앱 위에 설치하면 기록을 유지합니다. "
             "프리뷰 2부터 타이틀에서 새 버전을 자동으로 확인합니다. "
             "설치하려면 Android 확인 화면에서 승인해 주세요.")
    run("gh", "release", "create", tag, apk, checksum, "--repo", REPO, "--target", head,
        "--draft", "--prerelease", "--latest=false", "--title", f"One More Try! · {tag}", "--notes", notes)
    releases = json.loads(output("gh", "api", f"repos/{REPO}/releases?per_page=100"))
    release, = [r for r in releases if r["tag_name"] == tag]
    expected = {apk.name: "sha256:" + digest,
                checksum.name: "sha256:" + hashlib.sha256(checksum.read_bytes()).hexdigest()}
    assets = {a["name"]: a.get("digest") for a in release["assets"]}
    if not (release["draft"] and release["prerelease"] and
            release["target_commitish"] == head and assets == expected):
        raise SystemExit("Draft metadata mismatch. Check assets before publishing.")
    run("gh", "release", "edit", tag, "--repo", REPO, "--draft=false", "--prerelease", "--latest=false")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--publish", action="store_true")
    parser.add_argument("--key-dir", type=Path,
                        default=Path.home() / ".local/share/onemoretry/android-preview")
    args = parser.parse_args()
    head = output("git", "rev-parse", "HEAD")
    if args.publish and output("git", "status", "--porcelain"):
        raise SystemExit("Commit changes before building a public release")
    key = args.key_dir.resolve() / "onemoretry-preview.p12"
    password = key.with_name("store-password")
    if not key.is_file() or not password.is_file():
        raise SystemExit("Original Android preview key and password file are required")
    project = (ROOT / "project.godot").read_text(encoding="utf-8")
    preset = (ROOT / "export_presets.cfg").read_text(encoding="utf-8").split('[preset.2.options]')[1]
    version = re.search(r'^config/android_update_version="([^"]+)"$', project, re.M)[1]
    match = re.fullmatch(r"(\d+\.\d+\.\d+)-preview\.([1-9]\d*)", version)
    code = int(re.search(r"^version/code=(\d+)$", preset, re.M)[1])
    if not match or f'version/name="{version}"' not in preset or code <= 80102:
        raise SystemExit("Check Android version name, preview number and version code")
    OUT.mkdir(parents=True, exist_ok=True)
    apk = OUT / f"OneMoreTry-{match[1]}-Android-arm64-preview.{match[2]}.apk"
    with tempfile.TemporaryDirectory(dir=OUT) as work:
        unsigned = Path(work) / "unsigned.apk"
        aligned = Path(work) / "aligned.apk"
        signed = Path(work) / "signed.apk"
        godot = os.environ.get("GODOT", "godot")
        run(godot, "--headless", "--editor", "--import", "--quit")
        run(godot, "--headless", "--export-release", "Android Preview", unsigned)
        run("zipalign", "-P", "16", "-f", "4", unsigned, aligned)
        run("apksigner", "sign", "--ks", key, "--ks-key-alias", "onemoretry-preview",
            "--ks-pass", f"file:{password}", "--v4-signing-enabled", "false", "--out", signed, aligned)
        verify(signed, version, code)
        signed.replace(apk)
    digest = hashlib.sha256(apk.read_bytes()).hexdigest()
    checksum = apk.with_suffix(".apk.sha256")
    checksum.write_text(f"{digest}  {apk.name}\n", encoding="ascii")
    print(apk, digest)
    if args.publish:
        publish(apk, checksum, f"android-v{version}", head, digest)


if __name__ == "__main__":
    main()
