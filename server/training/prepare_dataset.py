"""
Připraví fotky na trénování: rozdělí je na trénovací (80 %) a ověřovací (20 %) část.

Vstup: složka, kde je pro každý druh odpadu podsložka s fotkami, např.
  fotky/
    battery/        IMG_001.jpg, IMG_002.jpg, …
    receipt/        …
    plastic_bottle/ …
Názvy podsložek = labely z server/app/waste_guide.py (LABELS). Názvy z veřejných
datasetů (např. "biological", "brown-glass", "clothes") se převedou podle ALIASES.
Víc zdrojů (náš vlastní + veřejný dataset) můžeš dát najednou: --src fotky --src kaggle

Výstup: dataset/train/<label>/…, dataset/val/<label>/… (formát, který chce YOLO).

Spuštění (ze složky server/):
  .venv/bin/python training/prepare_dataset.py --src training/fotky --out training/dataset
"""

import argparse
import random
import shutil
import sys
from collections import Counter
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent.parent))
from app.waste_guide import LABELS  # noqa: E402

# Názvy tříd z veřejných datasetů -> naše labely
ALIASES = {
    "biological": "food_waste",
    "brown-glass": "glass",
    "green-glass": "glass",
    "white-glass": "glass",
    "clothes": "textile",
    "metal": "metal_can",
    "batteries": "battery",
}

IMAGE_EXT = {".jpg", ".jpeg", ".png", ".webp", ".bmp"}
MIN_PER_CLASS = 50  # méně fotek = model se to nenaučí spolehlivě


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("--src", action="append", required=True, help="složka s podsložkami podle druhu (jde opakovat)")
    ap.add_argument("--out", default="training/dataset")
    ap.add_argument("--val", type=float, default=0.2, help="podíl fotek na ověřování")
    ap.add_argument("--seed", type=int, default=42)
    args = ap.parse_args()

    files = {}  # label -> [cesty]
    skipped = Counter()
    for src in args.src:
        src = Path(src)
        if not src.is_dir():
            raise SystemExit(f"Složka {src} neexistuje.")
        for d in sorted(p for p in src.iterdir() if p.is_dir()):
            label = ALIASES.get(d.name, d.name)
            imgs = [f for f in d.rglob("*") if f.suffix.lower() in IMAGE_EXT]
            if label not in LABELS:
                skipped[d.name] += len(imgs)
                continue
            files.setdefault(label, []).extend(imgs)

    for name, n in skipped.items():
        print(f"PŘESKAKUJI složku '{name}' ({n} fotek): není v LABELS ve waste_guide.py ani v ALIASES")
    if len(files) < 2:
        raise SystemExit("Potřebuju aspoň 2 druhy odpadu (2 podsložky se známými názvy).")

    out = Path(args.out)
    if out.exists():
        shutil.rmtree(out)
    rng = random.Random(args.seed)
    print(f"\n{'label':20} {'train':>6} {'val':>5}")
    for label, imgs in sorted(files.items()):
        rng.shuffle(imgs)
        n_val = max(1, round(len(imgs) * args.val))
        for part, chunk in (("val", imgs[:n_val]), ("train", imgs[n_val:])):
            dst = out / part / label
            dst.mkdir(parents=True, exist_ok=True)
            for i, f in enumerate(chunk):
                shutil.copy2(f, dst / f"{i:05d}{f.suffix.lower()}")
        warn = "  <- málo fotek!" if len(imgs) < MIN_PER_CLASS else ""
        print(f"{label:20} {len(imgs) - n_val:>6} {n_val:>5}{warn}")
    print(f"\nHotovo: {out}")


if __name__ == "__main__":
    main()
