"""
Obal kolem YOLO modelu (Ultralytics).

Zbytek serveru volá jen WasteModel.predict(bytes) -> List[Detection].
Model se dá vyměnit (jiná velikost YOLO, vlastní dotrénovaný) bez změny appky i API.

Jaký model se použije (proměnná prostředí MODEL_PATH, viz .env.example):
  - nic nenastaveno  -> models/waste.pt, pokud je v repozitáři; jinak yolo11n.pt
                        (předtrénovaný na COCO, stáhne se sám při 1. spuštění).
  - models/waste.pt  -> náš vlastní model dotrénovaný na odpad. Názvy jeho tříd musí
                        odpovídat klíčům ve waste_guide.py (např. "plastic", "glass").

Funguje s detekčním modelem (yolo11n.pt, vrací rámečky) i klasifikačním
(yolo11n-cls.pt, vrací jen třídu pro celou fotku).
"""

import io
import os
from dataclasses import dataclass
from pathlib import Path
from typing import Dict, List, Optional, Tuple

from PIL import Image, ImageOps

from .waste_guide import LABELS

# COCO třída -> náš label ve waste_guide.py. Jen věci, kde je převod jednoznačný;
# ostatní COCO třídy (člověk, auto, kniha…) ignorujeme. Je to jen náhrada, než
# dotrénujeme vlastní model (training/README.md).
COCO_TO_WASTE: Dict[str, str] = {
    "bottle": "plastic_bottle",
    "wine glass": "glass",
    "cup": "ceramics",
    "banana": "food_waste",
    "apple": "food_waste",
    "orange": "food_waste",
    "broccoli": "food_waste",
    "carrot": "food_waste",
    "cell phone": "small_electronics",
    "remote": "small_electronics",
    "mouse": "small_electronics",
    "keyboard": "small_electronics",
    "laptop": "small_electronics",
    "hair drier": "small_electronics",
}

DEFAULT_MODEL = "yolo11n.pt"
TRAINED_MODEL = Path(__file__).resolve().parents[1] / "models" / "waste.pt"


@dataclass
class Detection:
    label: str                      # klíč do waste_guide.py
    confidence: float               # 0.0 – 1.0
    raw_class: str                  # původní název třídy z modelu
    # Rámeček (x1, y1, x2, y2) v rozsahu 0–1 vůči šířce/výšce fotky; None u klasifikace.
    box: Optional[Tuple[float, float, float, float]] = None


class WasteModel:
    def __init__(self, model_path: Optional[str] = None, conf: float = 0.25) -> None:
        from ultralytics import YOLO  # import až tady, ať jde zbytek serveru načíst i bez torch

        default_path = str(TRAINED_MODEL) if TRAINED_MODEL.is_file() else DEFAULT_MODEL
        self.path = model_path or os.getenv("MODEL_PATH") or default_path
        self.conf = conf
        self.yolo = YOLO(self.path)
        self.task = self.yolo.task  # "detect" | "classify" | ...
        self.class_names: Dict[int, str] = self.yolo.names
        # Předtrénovaný COCO model potřebuje převod tříd, vlastní model má rovnou naše labely.
        self.uses_coco = "coco" in str(self.yolo.overrides.get("data", "")).lower() or (
            os.path.basename(self.path).startswith("yolo") and len(self.class_names) == 80
        )
        self.name = f"{os.path.basename(self.path)} ({self.task})"

    def _map(self, raw: str) -> Optional[str]:
        if self.uses_coco:
            return COCO_TO_WASTE.get(raw)
        return raw if raw in LABELS else None  # třída, kterou nemáme ve waste_guide.py

    def predict(self, image_bytes: bytes) -> List[Detection]:
        """Vrátí detekce seřazené od nejjistější. Prázdný seznam = nic nepoznal."""
        img = Image.open(io.BytesIO(image_bytes))
        img = ImageOps.exif_transpose(img).convert("RGB")  # fotky z mobilu mají otočení v EXIF
        w, h = img.size

        result = self.yolo.predict(img, conf=self.conf, verbose=False)[0]
        out: List[Detection] = []

        if result.boxes is not None and len(result.boxes):
            for xyxy, conf, cls in zip(
                result.boxes.xyxy.tolist(),
                result.boxes.conf.tolist(),
                result.boxes.cls.tolist(),
            ):
                raw = self.class_names[int(cls)]
                label = self._map(raw)
                if label is None:
                    continue
                x1, y1, x2, y2 = xyxy
                out.append(Detection(label, float(conf), raw, (x1 / w, y1 / h, x2 / w, y2 / h)))
        elif result.probs is not None:
            probs = result.probs
            for idx in probs.top5:
                c = float(probs.data[idx])
                raw = self.class_names[int(idx)]
                label = self._map(raw)
                if label is None or c < 0.01:
                    continue
                out.append(Detection(label, c, raw))

        out.sort(key=lambda d: d.confidence, reverse=True)
        return out
