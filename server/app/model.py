"""
Obal kolem AI modelů pro rozpoznávání odpadu.

Zbytek serveru volá WasteModel.predict(bytes, backend=...) nebo predict_with_name(...)
a může za běhu přepínat mezi oběma lokálními modely bez restartu serveru:
  - vit  (výchozí) -> Vision Transformer SigLIP 2 (ViT-B-16-SigLIP2-384 přes open_clip).
                      Zero-shot rozpoznává všech 14 kategorií z waste_guide.py.
  - yolo           -> Ultralytics YOLO (models/waste.pt nebo yolo11n.pt).
"""

import io
import os
import threading
from dataclasses import dataclass
from pathlib import Path
from typing import Dict, List, Optional, Tuple

from PIL import Image, ImageOps

from .waste_guide import LABELS

# COCO třída -> náš label ve waste_guide.py (jen záložní převod pro předtrénovaný COCO YOLO).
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

# Obecné anglické popisy pro zero-shot klasifikaci modelem SigLIP 2 (ViT),
# namapované přímo na klíče v waste_guide.LABELS.
VIT_PROMPTS: List[Tuple[str, str]] = [
    ("plastic_bottle", "a photo of a plastic bottle or detergent jug"),
    ("plastic", "a photo of plastic packaging, plastic wrapper or plastic bag"),
    ("plastic", "a photo of a plastic container, plastic tub or plastic jar"),
    ("paper", "a photo of paper, newspaper or paper packaging"),
    ("cardboard", "a photo of a cardboard box, cardboard or paper roll tube"),
    ("glass", "a photo of a glass bottle, glass jar or drinking glass"),
    ("metal_can", "a photo of a metal can, aluminum can or metal packaging"),
    ("beverage_carton", "a photo of a beverage carton, milk carton or tetra pak"),
    ("food_waste", "a photo of fruit peels, vegetable scraps or organic plant waste"),
    ("textile", "a photo of clothes or textile fabric"),
    ("shoes", "a photo of shoes or footwear"),
    ("small_electronics", "a photo of electronics, electrical cable, charger or small appliance"),
    ("battery", "a photo of a battery"),
    ("light_bulb", "a photo of a light bulb or fluorescent lamp"),
    ("cooking_oil", "a photo of cooking oil in a bottle"),
    ("medicine", "a photo of medicine pills, blister pack or pharmaceuticals"),
    ("mirror", "a photo of a glass mirror"),
    ("ceramics", "a photo of ceramics or porcelain mug"),
    ("receipt", "a photo of a paper cash register receipt"),
    ("greasy_pizza_box", "a photo of a greasy stained pizza box"),
    ("trash", "a photo of mixed non-recyclable household trash or dirty greasy food wrapper"),
    ("trash", "a photo of cooked meal leftovers on a plate"),
]

VALID_BACKENDS = ("vit", "yolo")
DEFAULT_YOLO_MODEL = "yolo11n.pt"
TRAINED_YOLO_MODEL = Path(__file__).resolve().parents[1] / "models" / "waste.pt"
DEFAULT_VIT_MODEL = "ViT-B-16-SigLIP2-384"
DEFAULT_VIT_PRETRAINED = "webli"


def normalize_backend(raw: Optional[str], fallback: str = "vit") -> str:
    val = (raw or "").strip().lower()
    if val in ("vit", "siglip", "siglip2"):
        return "vit"
    if val == "yolo":
        return "yolo"
    return fallback


@dataclass
class Detection:
    label: str                      # klíč do waste_guide.py
    confidence: float               # 0.0 – 1.0
    raw_class: str                  # původní název třídy z modelu
    # Rámeček (x1, y1, x2, y2) v rozsahu 0–1 vůči šířce/výšce fotky; None u klasifikace.
    box: Optional[Tuple[float, float, float, float]] = None


class WasteModel:
    """Spravuje oba modely (ViT i YOLO); výchozí načte při startu, druhý líně při prvním použití."""

    def __init__(
        self,
        model_path: Optional[str] = None,
        conf: float = 0.25,
        backend: Optional[str] = None,
    ) -> None:
        self._lock = threading.Lock()
        self.yolo_path = model_path or os.getenv("MODEL_PATH") or (
            str(TRAINED_YOLO_MODEL) if TRAINED_YOLO_MODEL.is_file() else DEFAULT_YOLO_MODEL
        )
        self.yolo_conf = conf
        self.vit_model_name = os.getenv("VIT_MODEL_NAME", DEFAULT_VIT_MODEL).strip()
        self.vit_pretrained = os.getenv("VIT_PRETRAINED", DEFAULT_VIT_PRETRAINED).strip()

        self.default_backend = normalize_backend(backend or os.getenv("MODEL_BACKEND"), fallback="vit")

        # ViT stav (líně načítaný, pokud není výchozí)
        self._vit_ready = False
        self._torch = None
        self._clip_model = None
        self._preprocess = None
        self._prompt_labels: List[str] = []
        self._text_feats = None
        self._logit_scale = 1.0

        # YOLO stav (líně načítaný, pokud není výchozí)
        self._yolo_ready = False
        self._yolo = None
        self._yolo_class_names: Dict[int, str] = {}
        self._yolo_uses_coco = False
        self._yolo_task = "classify"

        # Načteme výchozí model hned při startu serveru
        self._ensure_backend(self.default_backend)

    def model_name(self, backend: Optional[str] = None) -> str:
        chosen = normalize_backend(backend, fallback=self.default_backend)
        if chosen == "vit":
            return f"ViT ({self.vit_model_name})"
        return f"YOLO ({os.path.basename(self.yolo_path)})"

    @property
    def name(self) -> str:
        return self.model_name(self.default_backend)

    def available_models(self) -> List[Dict[str, str]]:
        return [
            {
                "key": "vit",
                "label": "ViT (SigLIP 2)",
                "name": self.model_name("vit"),
                "description": "14 kategorií, vyšší přesnost (~1 s)",
            },
            {
                "key": "yolo",
                "label": "YOLO (waste.pt)",
                "name": self.model_name("yolo"),
                "description": "6 základních kategorií, nejrychlejší (~0,1 s)",
            },
        ]

    def _ensure_backend(self, backend: str) -> None:
        if backend == "vit" and self._vit_ready:
            return
        if backend == "yolo" and self._yolo_ready:
            return
        with self._lock:
            if backend == "vit" and not self._vit_ready:
                self._init_vit()
            elif backend == "yolo" and not self._yolo_ready:
                self._init_yolo()

    def _init_vit(self) -> None:
        import open_clip
        import torch

        threads = int(os.getenv("TORCH_THREADS", "4"))
        if threads > 0:
            torch.set_num_threads(threads)

        self._torch = torch
        self._clip_model, _, self._preprocess = open_clip.create_model_and_transforms(
            self.vit_model_name,
            pretrained=self.vit_pretrained,
        )
        self._clip_model.eval()
        tokenizer = open_clip.get_tokenizer(self.vit_model_name)

        self._prompt_labels = [lbl for lbl, _ in VIT_PROMPTS if lbl in LABELS]
        texts = [txt for lbl, txt in VIT_PROMPTS if lbl in LABELS]
        with torch.inference_mode():
            tokens = tokenizer(texts)
            feats = self._clip_model.encode_text(tokens)
            self._text_feats = feats / feats.norm(dim=-1, keepdim=True)
            self._logit_scale = float(self._clip_model.logit_scale.exp().item())
        self._vit_ready = True

    def _init_yolo(self) -> None:
        from ultralytics import YOLO  # import až tady, ať jde zbytek serveru načíst i bez YOLO

        self._yolo = YOLO(self.yolo_path)
        self._yolo_task = self._yolo.task
        self._yolo_class_names = self._yolo.names
        self._yolo_uses_coco = "coco" in str(self._yolo.overrides.get("data", "")).lower() or (
            os.path.basename(self.yolo_path).startswith("yolo") and len(self._yolo_class_names) == 80
        )
        self._yolo_ready = True

    def _map_yolo(self, raw: str) -> Optional[str]:
        if self._yolo_uses_coco:
            return COCO_TO_WASTE.get(raw)
        return raw if raw in LABELS else None

    def predict(self, image_bytes: bytes, backend: Optional[str] = None) -> List[Detection]:
        """Vrátí detekce seřazené od nejjistější. Prázdný seznam = nic nepoznal."""
        dets, _ = self.predict_with_name(image_bytes, backend=backend)
        return dets

    def predict_with_name(
        self,
        image_bytes: bytes,
        backend: Optional[str] = None,
    ) -> Tuple[List[Detection], str]:
        chosen = normalize_backend(backend, fallback=self.default_backend)
        self._ensure_backend(chosen)

        img = Image.open(io.BytesIO(image_bytes))
        img = ImageOps.exif_transpose(img).convert("RGB")  # fotky z mobilu mají otočení v EXIF

        if chosen == "vit":
            return self._predict_vit(img), self.model_name("vit")
        return self._predict_yolo(img), self.model_name("yolo")

    def _predict_vit(self, img: Image.Image) -> List[Detection]:
        torch = self._torch
        with torch.inference_mode():
            img_in = self._preprocess(img).unsqueeze(0)
            img_feat = self._clip_model.encode_image(img_in)
            img_feat = img_feat / img_feat.norm(dim=-1, keepdim=True)
            logits = ((img_feat @ self._text_feats.T) * self._logit_scale)[0].tolist()

        # Sloučení více promptů téhož labelu přes maximum, poté softmax pro čitelná % v UI.
        best_logit: Dict[str, float] = {}
        for label, score in zip(self._prompt_labels, logits):
            if label not in best_logit or score > best_logit[label]:
                best_logit[label] = score

        labels = list(best_logit.keys())
        vals = torch.tensor([best_logit[k] for k in labels], dtype=torch.float32)
        probs = torch.softmax(vals, dim=0).tolist()

        out = [
            Detection(label=lbl, confidence=float(p), raw_class=lbl)
            for lbl, p in zip(labels, probs)
            if p >= 0.01
        ]
        out.sort(key=lambda d: d.confidence, reverse=True)
        return out

    def _predict_yolo(self, img: Image.Image) -> List[Detection]:
        w, h = img.size
        result = self._yolo.predict(img, conf=self.yolo_conf, verbose=False)[0]
        out: List[Detection] = []

        if result.boxes is not None and len(result.boxes):
            for xyxy, conf, cls in zip(
                result.boxes.xyxy.tolist(),
                result.boxes.conf.tolist(),
                result.boxes.cls.tolist(),
            ):
                raw = self._yolo_class_names[int(cls)]
                label = self._map_yolo(raw)
                if label is None:
                    continue
                x1, y1, x2, y2 = xyxy
                out.append(Detection(label, float(conf), raw, (x1 / w, y1 / h, x2 / w, y2 / h)))
        elif result.probs is not None:
            probs = result.probs
            for idx in probs.top5:
                c = float(probs.data[idx])
                raw = self._yolo_class_names[int(idx)]
                label = self._map_yolo(raw)
                if label is None or c < 0.01:
                    continue
                out.append(Detection(label, c, raw))

        out.sort(key=lambda d: d.confidence, reverse=True)
        return out
