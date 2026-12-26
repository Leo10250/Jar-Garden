"""Rebuild the checked-in Chinese fallback. See assets/ART_ASSET_MANIFEST.md."""

import hashlib
from pathlib import Path
import sys

from fontTools import subset
from fontTools.ttLib import TTFont
from fontTools.varLib.instancer import instantiateVariableFont

ROOT = Path(__file__).resolve().parents[1]
SOURCE_SHA256 = "a3041811a78c361b1de50f953c805e0244951c21c5bd412f7232ef0d899af0da"


def prepare(source: Path) -> None:
    if hashlib.sha256(source.read_bytes()).hexdigest() != SOURCE_SHA256:
        raise SystemExit("Use the Noto Sans SC revision in assets/ART_ASSET_MANIFEST.md.")

    text = (ROOT / "localization/zh_CN.po").read_text(encoding="utf-8")
    chars = {c for c in text if ord(c) > 127}
    # Include common names even when the characters aren't in the interface.
    chars.update(chr(i) for i in range(0x4E00, 0xA000) if chr(i).encode("gb2312", "ignore"))

    font = TTFont(source, recalcTimestamp=False)
    options = subset.Options()
    options.layout_features = []
    options.hinting = False
    options.name_IDs += [13, 14]  # License and license URL.
    subsetter = subset.Subsetter(options=options)
    subsetter.populate(text="".join(sorted(chars)))
    subsetter.subset(font)
    instantiateVariableFont(font, {"wght": 500}, inplace=True)
    missing = chars.difference(map(chr, font.getBestCmap()))
    if missing:
        raise SystemExit(f"Font lacks {sorted(missing)}")
    font.save(ROOT / "assets/fonts/NotoSansSC-JarGarden.ttf")


if __name__ == "__main__":
    if len(sys.argv) != 2:
        raise SystemExit("Usage: python tools/prepare_web_font.py path/to/NotoSansSC.ttf")
    prepare(Path(sys.argv[1]))
