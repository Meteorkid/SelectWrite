#!/bin/bash
set -euo pipefail

# Build the feed from the exact Apple Silicon archive that will be distributed.
# No Launch Services registration is required on the build machine.
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"
VERSION="${1:?Usage: scripts/appcast.sh <version>}"
[[ "$VERSION" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || { echo "Expected a stable x.y.z version" >&2; exit 1; }
TAG="${TAG:-v$VERSION}"
ZIP="$ROOT/dist/SelectWrite-$VERSION.zip"
NOTES="$ROOT/docs/release-notes-$VERSION.md"
KEY="${SPARKLE_ED_KEY_FILE:-$HOME/Library/Application Support/SelectionTranslator/Sparkle/ed25519.key}"
SIGN="${SPARKLE_BIN:-/tmp/sparkle-tools/bin}/sign_update"
[[ -x "$SIGN" && -f "$ZIP" && -s "$NOTES" ]] || { echo "Check SPARKLE_BIN, archive and release notes." >&2; exit 1; }
SIGN_ARGS=(--account selectiontranslator)
if [[ -f "$KEY" ]]; then SIGN_ARGS=(--ed-key-file "$KEY"); fi
WORK="$(mktemp -d "${TMPDIR:-/tmp}/selectwrite-feed.XXXXXX")"
trap 'rm -rf "$WORK"' EXIT
ditto -x -k "$ZIP" "$WORK"
APP="$WORK/SelectionTranslator.app"
codesign --verify --deep --strict "$APP"
[[ "$(lipo -archs "$APP/Contents/MacOS/SelectionTranslator")" == "arm64" ]] || { echo "Unexpected architecture" >&2; exit 1; }
SIGNATURE="$("$SIGN" "${SIGN_ARGS[@]}" -p "$ZIP")"
"$SIGN" "${SIGN_ARGS[@]}" --verify "$ZIP" "$SIGNATURE"
python3 - "$WORK" "$VERSION" "$TAG" "$SIGNATURE" <<'PY'
from datetime import datetime, timezone
from email.utils import format_datetime
from pathlib import Path
import base64, plistlib, sys, xml.etree.ElementTree as ET

work, version, tag, sig = sys.argv[1:]
work = Path(work)
app = work / "SelectionTranslator.app/Contents/Info.plist"
meta = plistlib.loads(app.read_bytes())
if meta.get("CFBundleIdentifier") != "com.meteor.SelectionTranslator" or meta["CFBundleShortVersionString"] != version:
    raise SystemExit("Bundle identity or version mismatch")
build = meta["CFBundleVersion"]
base = "https://github.com/Meteorkid/SelectWrite/releases"
site_base = "https://www.imagentx.top/downloads/selectwrite"
feed_url = f"{site_base}/appcast.xml"
if meta.get("SUFeedURL") != feed_url:
    raise SystemExit("Unexpected update URL")
if len(base64.b64decode(sig,validate=True)) != 64:
    raise SystemExit("Invalid EdDSA signature format")
ns = "http://www.andymatuschak.org/xml-namespaces/sparkle"
ET.register_namespace("sparkle",ns)
def key(name):
    return f"{{{ns}}}{name}"
feed = ET.parse("appcast.xml")
channel = feed.find("channel")
channel.find("title").text = "SelectWrite"
for old in channel.findall("item"):
    if old.findtext(key("shortVersionString")) == version:
        channel.remove(old)
    elif int(old.findtext(key("version"))) >= int(build):
        raise SystemExit("Build number is not newer than the previous release")
item = ET.Element("item")
channel.insert(1,item)
ET.SubElement(item,"title").text = version
ET.SubElement(item,"pubDate").text = format_datetime(datetime.now(timezone.utc))
for field, value in (("version",build), ("shortVersionString",version),
                     ("minimumSystemVersion",meta["LSMinimumSystemVersion"]), ("hardwareRequirements","arm64"),
                     ("releaseNotesLink", f"{site_base}/SelectWrite-{version}.md")):
    ET.SubElement(item,key(field)).text = value
ET.SubElement(item,"link").text = f"{base}/tag/{tag}"
ET.SubElement(ET.SubElement(item,key("informationalUpdate")),key("belowVersion")).text = "8"
archive = Path(f"dist/SelectWrite-{version}.zip")
ET.SubElement(item, "enclosure", {"url":f"{site_base}/{archive.name}", "length":str(archive.stat().st_size),
                                 "type":"application/octet-stream", key("edSignature"):sig})
ET.indent(feed,space="    ")
xml = ET.tostring(feed.getroot(),encoding="unicode")
xml = xml.replace("github.com/Meteorkid/SelectionTranslator/releases/", "github.com/Meteorkid/SelectWrite/releases/")
(work / "appcast.xml").write_text('<?xml version="1.0" standalone="yes"?>\n' + xml + '\n')
PY
"$SIGN" "${SIGN_ARGS[@]}" "$WORK/appcast.xml" >/dev/null
"$SIGN" "${SIGN_ARGS[@]}" --verify "$WORK/appcast.xml"
cp "$WORK/appcast.xml" appcast.xml
cp appcast.xml dist/appcast.xml
cp "$NOTES" "dist/SelectWrite-$VERSION.md"
echo "Verified signed appcast and SelectWrite-$VERSION.zip"
