"""Build dist/FoodAlert-<version>.zip with standard forward-slash paths.

Windows PowerShell's Compress-Archive writes backslash paths, which some unzip tools
put in the wrong place. Run: python make_zip.py
"""
import pathlib
import re
import zipfile

root = pathlib.Path(__file__).parent
addon = root / "FoodAlert"
version = re.search(r"## Version: (\S+)", (addon / "FoodAlert.toc").read_text()).group(1)
out = root / "dist" / f"FoodAlert-{version}.zip"
out.parent.mkdir(exist_ok=True)
with zipfile.ZipFile(out, "w", zipfile.ZIP_DEFLATED) as z:
    for f in sorted(addon.iterdir()):
        z.write(f, f"FoodAlert/{f.name}")
print(out)
