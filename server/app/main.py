"""
Recycle AI – API server.

Appka pošle fotku -> YOLO pozná, co to je -> appka si řekne o nejbližší místa, kam to vyhodit.

Endpointy (verze v1):
  GET  /api/v1/health                 – je server živý?
  POST /api/v1/recognize              – multipart s polem "image" (JPEG/PNG/WEBP)
                                        -> co to je + kategorie (viz RecognitionResponse)
  GET  /api/v1/categories             – druhy odpadu (pro filtr na mapě)
  GET  /api/v1/places?category=plast&lat=49.83&lon=18.28&limit=5
                                      -> nejbližší místa pro danou kategorii
  GET  /                              – přesměruje na appku (/app/)
  GET  /app/                          – appka v prohlížeči (hotová verze v server/web/,
                                        po `flutter build web` se použije čerstvá z app/build/web/)
  GET  /test                          – jednoduchá testovací stránka (jen pro vývoj)

Spuštění (ze složky server/):
  .venv/bin/uvicorn app.main:app --host 0.0.0.0 --port 8000
Dokumentace API v prohlížeči: http://localhost:8000/docs
"""

from pathlib import Path
from typing import List, Optional

from fastapi import FastAPI, File, HTTPException, Query, UploadFile
from fastapi.concurrency import run_in_threadpool
from fastapi.responses import FileResponse, HTMLResponse, RedirectResponse
from fastapi.staticfiles import StaticFiles
from pydantic import BaseModel

from .model import WasteModel
from .places import Places
from .waste_guide import CATEGORIES, get_label

API_VERSION = "0.3.0"
MAX_IMAGE_BYTES = 10 * 1024 * 1024  # 10 MB

app = FastAPI(title="Recycle AI API", version=API_VERSION)

model = WasteModel()  # načte se jednou při startu serveru
places = Places()

# Náhled appky v prohlížeči (jen pro vývoj na počítači; na mobilu běží appka nativně)
# Appka v prohlížeči. Čerstvě sestavená (vývojář: flutter build web) má přednost,
# jinak hotová verze přibalená v server/web/ (kvůli ní nikdo nepotřebuje Flutter).
WEB_FRESH = Path(__file__).resolve().parents[2] / "app" / "build" / "web"
WEB_BUNDLED = Path(__file__).resolve().parents[1] / "web"
WEB_PREVIEW = WEB_FRESH if WEB_FRESH.is_dir() else WEB_BUNDLED


class _AppPreview(StaticFiles):
    """Servíruje appku. Když chybí, řekne, co spustit
    (appku jde sestavit i za běhu serveru, pak stačí obnovit stránku)."""

    async def __call__(self, scope, receive, send):
        if not WEB_PREVIEW.is_dir():
            msg = ("<h1>Appka ještě není sestavená</h1><p>V novém okně terminálu spusť ve složce "
                   "projektu:</p><pre>cd app\nflutter build web --base-href /app/</pre>"
                   "<p>Až se objeví <b>✓ Built build/web</b>, obnov tuhle stránku.</p>")
            await HTMLResponse(msg, status_code=404)(scope, receive, send)
            return
        await super().__call__(scope, receive, send)


app.mount("/app", _AppPreview(directory=WEB_PREVIEW, html=True, check_dir=False),
          name="app-preview")


class CategoryOut(BaseModel):
    key: str        # např. "plast" – appka s ním volá /api/v1/places
    name: str       # např. "Plast"
    bin: str        # např. "Žlutý kontejner"
    color: str      # hex barva pro UI
    has_places: bool  # False = nehledá se na mapě (směsný odpad patří do popelnice doma)


class Detection(BaseModel):
    label: str
    name: str
    confidence: float
    # [x1, y1, x2, y2] v rozsahu 0–1 vůči fotce; null u klasifikačního modelu
    box: Optional[List[float]] = None


class RecognitionResponse(BaseModel):
    label: str
    name: str
    confidence: float
    category: CategoryOut
    box: Optional[List[float]] = None
    detections: List[Detection]
    model: str


class Place(BaseModel):
    id: str
    lat: float
    lon: float
    kind: str           # container / centre (sběrný dvůr) / pharmacy
    name: str
    address: str
    opening_hours: str
    distance_m: int


class PlacesResponse(BaseModel):
    category: str
    places: List[Place]
    source: str         # povinné uvedení zdroje (OpenStreetMap)


def _category(key: str) -> CategoryOut:
    c = CATEGORIES[key]
    return CategoryOut(key=key, name=c["name"], bin=c["bin"], color=c["color"],
                       has_places=bool(c["kinds"]))


@app.get("/", include_in_schema=False)
def home():
    return RedirectResponse("/app/")


@app.get("/test", include_in_schema=False)
def test_page():
    """Testovací stránka pro vývoj: nahraj fotku v prohlížeči a uvidíš odpověď i mapu."""
    return FileResponse(Path(__file__).parent / "static" / "test.html")


@app.get("/api/v1/health")
def health():
    return {"status": "ok", "version": API_VERSION, "model": model.name,
            "places": len(places.places)}


@app.post("/api/v1/recognize", response_model=RecognitionResponse)
async def recognize(image: UploadFile = File(...)):
    if image.content_type not in ("image/jpeg", "image/png", "image/webp"):
        raise HTTPException(status_code=415, detail="Podporované formáty: JPEG, PNG, WEBP")

    data = await image.read()
    if len(data) > MAX_IMAGE_BYTES:
        raise HTTPException(status_code=413, detail="Fotka je moc velká (max 10 MB)")

    try:
        # YOLO je blokující výpočet -> mimo event loop, ať server mezitím odpovídá dál
        dets = await run_in_threadpool(model.predict, data)
    except Exception:
        raise HTTPException(status_code=400, detail="Fotku se nepodařilo zpracovat")

    dets = [d for d in dets if get_label(d.label)]
    if not dets:
        raise HTTPException(
            status_code=422,
            detail="Na fotce jsem nic nepoznal. Zkus předmět vyfotit zblízka na jednolitém pozadí.",
        )

    top = dets[0]
    name, cat_key = get_label(top.label)
    rnd = lambda b: [round(v, 4) for v in b] if b else None  # noqa: E731

    return RecognitionResponse(
        label=top.label,
        name=name,
        confidence=round(top.confidence, 3),
        category=_category(cat_key),
        box=rnd(top.box),
        detections=[
            Detection(label=d.label, name=get_label(d.label)[0],
                      confidence=round(d.confidence, 3), box=rnd(d.box))
            for d in dets[:10]
        ],
        model=model.name,
    )


@app.get("/api/v1/categories", response_model=List[CategoryOut])
def categories():
    return [_category(key) for key in CATEGORIES]


@app.get("/api/v1/places", response_model=PlacesResponse)
def nearest_places(
    category: str,
    lat: float = Query(..., ge=-90, le=90),
    lon: float = Query(..., ge=-180, le=180),
    limit: int = Query(5, ge=1, le=50),
):
    if category not in CATEGORIES:
        raise HTTPException(status_code=404, detail=f"Neznámá kategorie: {category}")
    found = places.nearest(category, lat, lon, limit)
    return PlacesResponse(
        category=category,
        places=[Place(**{k: p[k] for k in Place.model_fields}) for p in found],
        source=places.source,
    )
