"""
Recycle AI – API server.

Appka pošle fotku -> server ji předá AI modelu -> vrátí, co to je a kam to patří.

Endpointy (verze v1):
  GET  /api/v1/health      – je server živý? (appka si tím ověří spojení)
  POST /api/v1/recognize   – multipart formulář s polem "image" (JPEG/PNG)
                             vrací JSON, viz RecognitionResponse níže

Spuštění (ze složky server/):
  uvicorn app.main:app --reload --host 0.0.0.0 --port 8000
Dokumentace API v prohlížeči: http://localhost:8000/docs
"""

from typing import List

from fastapi import FastAPI, File, HTTPException, UploadFile
from fastapi.middleware.cors import CORSMiddleware
from pydantic import BaseModel

from .model import WasteModel
from .waste_guide import get_guide

API_VERSION = "0.1.0"
MAX_IMAGE_BYTES = 8 * 1024 * 1024  # 8 MB

app = FastAPI(title="Recycle AI API", version=API_VERSION)

# Povolí volání i z webové verze appky (Flutter web). Pro produkci zúžit na vlastní doménu.
app.add_middleware(
    CORSMiddleware,
    allow_origins=["*"],
    allow_methods=["GET", "POST"],
    allow_headers=["*"],
)

model = WasteModel()


class Alternative(BaseModel):
    label: str
    name: str
    confidence: float


class RecognitionResponse(BaseModel):
    label: str          # strojový název třídy, např. "battery"
    name: str           # česky, např. "Baterie"
    confidence: float   # 0.0 – 1.0
    bin: str            # kam to patří, např. "Sběrné místo / box na baterie"
    bin_color: str      # barva kontejneru pro UI (hex), např. "#FFC107"
    tip: str            # krátké vysvětlení / zajímavost
    is_uncommon: bool   # věc, kterou lidi často vyhazují špatně
    alternatives: List[Alternative]  # další možnosti, když si model není jistý


@app.get("/api/v1/health")
def health():
    return {"status": "ok", "version": API_VERSION, "model": model.name}


@app.post("/api/v1/recognize", response_model=RecognitionResponse)
async def recognize(image: UploadFile = File(...)):
    if image.content_type not in ("image/jpeg", "image/png", "image/webp"):
        raise HTTPException(status_code=415, detail="Podporované formáty: JPEG, PNG, WEBP")

    data = await image.read()
    if len(data) > MAX_IMAGE_BYTES:
        raise HTTPException(status_code=413, detail="Fotka je moc velká (max 8 MB)")

    predictions = model.predict(data)  # seřazeno od nejjistější
    if not predictions:
        raise HTTPException(status_code=422, detail="Na fotce se nepodařilo nic rozpoznat")

    top_label, top_conf = predictions[0]
    guide = get_guide(top_label)

    return RecognitionResponse(
        label=top_label,
        name=guide["name"],
        confidence=round(top_conf, 3),
        bin=guide["bin"],
        bin_color=guide["bin_color"],
        tip=guide["tip"],
        is_uncommon=guide["is_uncommon"],
        alternatives=[
            Alternative(label=lbl, name=get_guide(lbl)["name"], confidence=round(c, 3))
            for lbl, c in predictions[1:4]
        ],
    )
