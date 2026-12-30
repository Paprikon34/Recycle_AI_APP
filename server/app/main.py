"""
Recycle AI – API server.

Veřejná část (pro každého bez přihlášení):
  GET    /                            – přesměruje na appku (/app/)
  GET    /app/                        – appka v prohlížeči
  GET    /test                        – jednoduchá testovací stránka
  GET    /api/v1/health               – je server živý, aktivní model a počet doučených ViT příkladů
  POST   /api/v1/recognize            – rozpoznání odpadu na fotce (volitelně parametr model=vit|yolo)
  GET    /api/v1/categories           – druhy odpadu
  GET    /api/v1/labels               – přesné trénovací štítky (LABELS) pro doučování ViT
  GET    /api/v1/places               – nejbližší místa pro danou kategorii
  POST   /api/v1/scans/place          – doplnění nejbližšího místa pomocí place_tokenu
  GET    /api/v1/history              – nepřihlášený vidí jen své fotky (scope="own"),
                                        přihlášený uživatel vidí vše od všech (scope="all")
  GET/PATCH/DELETE /api/v1/history/{id} + /image
                                      – nepřihlášený jen ke svým vlastním záznamům, přihlášený ke všem

Autentizace a správa (nastavení ukládání, výchozí model, doučování ViT a webový přehled /prehled):
  POST   /api/v1/auth/login           – přihlášení (cookie + token; max 5 chybných pokusů/h z jedné IP)
  POST   /api/v1/auth/logout          – odhlášení
  GET    /api/v1/auth/me              – stav přihlášení, ukládání fotek a výchozí model
  GET/PATCH /api/v1/admin/settings    – zapnutí/vypnutí ukládání fotek a výchozí model (vit|yolo)
  POST/DELETE /api/v1/admin/vit-examples/{id}
                                      – schválení/odebrání fotky pro okamžité doučování ViT (embeddingy)
  GET    /prehled, /history           – webový přehled (vyžaduje přihlášení)
"""

import asyncio
import ipaddress
import json
import os
import re
import secrets
from pathlib import Path
from typing import Dict, List, Optional

from fastapi import Depends, FastAPI, File, Form, HTTPException, Query, Request, Response, UploadFile
from fastapi.concurrency import run_in_threadpool
from fastapi.responses import FileResponse, HTMLResponse, JSONResponse, RedirectResponse
from fastapi.staticfiles import StaticFiles
from pydantic import BaseModel, Field

from .model import VALID_BACKENDS, NotWasteError, WasteModel
from .places import Places
from .storage import SESSION_TTL_DAYS, ScanStorage
from .waste_guide import (
    CATEGORIES,
    LABELS,
    NOT_WASTE_LABEL,
    NOT_WASTE_NAME,
    get_label,
    get_trainable_label_name,
    is_trainable_label,
)

API_VERSION = "0.6.0"
MAX_IMAGE_BYTES = 10 * 1024 * 1024  # 10 MB
SESSION_COOKIE = "recycle_session"
VISITOR_COOKIE = "recycle_visitor"
VISITOR_TTL_DAYS = 365
_VISITOR_RE = re.compile(r"^[A-Za-z0-9_-]{16,64}$")

app = FastAPI(title="Recycle AI API", version=API_VERSION)

model = WasteModel()  # načte se jednou při startu serveru
places = Places()
storage = ScanStorage()

# Výchozí administrátorský účet z proměnných prostředí (hashovaný v SQLite přes scrypt)
_admin_user = os.getenv("ADMIN_USERNAME", "").strip()
_admin_pass = os.getenv("ADMIN_PASSWORD", "")
if _admin_user and _admin_pass:
    storage.ensure_user(_admin_user, _admin_pass)


def _reload_vit_examples() -> int:
    rows = storage.list_vit_examples(model_name=model.vit_model_name)
    return model.set_vit_examples(rows)


_reload_vit_examples()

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


def _extract_token(request: Request) -> Optional[str]:
    auth = request.headers.get("authorization", "")
    if auth.lower().startswith("bearer "):
        tok = auth[7:].strip()
        if tok:
            return tok
    cookie_tok = request.cookies.get(SESSION_COOKIE)
    return cookie_tok.strip() if cookie_tok else None


def _extract_visitor_id(request: Request) -> Optional[str]:
    raw = request.headers.get("x-visitor-id") or request.cookies.get(VISITOR_COOKIE) or ""
    raw = raw.strip()
    return raw if _VISITOR_RE.match(raw) else None


def _ensure_visitor_id(request: Request, response: Response) -> str:
    vid = _extract_visitor_id(request)
    if not vid:
        vid = secrets.token_urlsafe(24)
    # Vždy nastavíme/obnovíme cookie pro webový prohlížeč
    response.set_cookie(
        key=VISITOR_COOKIE,
        value=vid,
        max_age=VISITOR_TTL_DAYS * 86400,
        httponly=True,
        secure=_is_https(request),
        samesite="lax",
        path="/",
    )
    return vid


def get_optional_user(request: Request) -> Optional[str]:
    return storage.get_session_user(_extract_token(request))


def require_user(request: Request) -> str:
    user = get_optional_user(request)
    if not user:
        raise HTTPException(status_code=401, detail="Pro tuto akci je vyžadováno přihlášení.")
    return user


def _can_access_scan(rec: dict, user: Optional[str], visitor_id: Optional[str]) -> bool:
    if user:
        return True
    rec_vid = rec.get("visitor_id")
    return bool(visitor_id and rec_vid and rec_vid == visitor_id)


def _is_https(request: Request) -> bool:
    proto = request.headers.get("x-forwarded-proto", request.url.scheme)
    return proto == "https"


def _login_client(request: Request) -> str:
    """Klíč pro omezení přihlášení: IPv4 adresa, u IPv6 celá síť /64 (tu má jeden uživatel)."""
    host = request.client.host if request.client else "unknown"
    try:
        ip = ipaddress.ip_address(host)
    except ValueError:
        return host
    if ip.version == 6:
        if ip.ipv4_mapped:
            return str(ip.ipv4_mapped)
        return str(ipaddress.ip_network((int(ip), 64), strict=False))
    return host


class CategoryOut(BaseModel):
    key: str
    name: str
    bin: str
    tip: str = ""
    color: str
    has_places: bool


class Detection(BaseModel):
    label: str
    name: str
    confidence: float
    box: Optional[List[float]] = None


class RecognitionResponse(BaseModel):
    label: str
    name: str
    confidence: float
    category: CategoryOut
    box: Optional[List[float]] = None
    detections: List[Detection]
    model: str
    scan_id: Optional[int] = None
    place_token: Optional[str] = None
    visitor_id: Optional[str] = None


class Place(BaseModel):
    id: str
    lat: float
    lon: float
    kind: str
    name: str
    address: str
    opening_hours: str
    distance_m: int


class PlacesResponse(BaseModel):
    category: str
    places: List[Place]
    source: str


class LabelOut(BaseModel):
    key: str
    name: str
    category_key: str
    category_name: str
    bin: str
    color: str


class VitApproveIn(BaseModel):
    label: str


class ScanRecordOut(BaseModel):
    id: int
    created_at: str
    image_url: str
    label: str
    name: str
    confidence: float
    model: str
    category: CategoryOut
    box: Optional[List[float]] = None
    detections: List[Detection]
    nearest_place: Optional[Place] = None
    user_category: Optional[CategoryOut] = None
    user_note: Optional[str] = None
    vit_approved: bool = False
    vit_label: Optional[str] = None
    vit_label_name: Optional[str] = None


class HistoryListResponse(BaseModel):
    items: List[ScanRecordOut]
    total: int
    counts: Dict[str, int]
    scope: str  # "all" pro přihlášeného, "own" pro běžného návštěvníka
    save_photos: Optional[bool] = None  # vrací se jen přihlášenému uživateli
    model_backend: Optional[str] = None  # vrací se jen přihlášenému uživateli
    vit_examples_count: Optional[int] = None  # vrací se jen přihlášenému uživateli


class ScanCreatePayload(BaseModel):
    label: str
    name: str
    confidence: float = Field(..., ge=0.0, le=1.0)
    model: str = ""
    category_key: str
    box: Optional[List[float]] = None
    detections: List[Detection] = Field(default_factory=list)
    nearest_place: Optional[Place] = None
    user_category: Optional[str] = None
    user_note: Optional[str] = None


class ScanUpdateIn(BaseModel):
    user_note: Optional[str] = None
    user_category: Optional[str] = None
    nearest_place: Optional[Place] = None


class AttachPlaceIn(BaseModel):
    place_token: str
    nearest_place: Place


class LoginIn(BaseModel):
    username: str
    password: str


class AuthStatusOut(BaseModel):
    authenticated: bool
    username: Optional[str] = None
    save_photos: Optional[bool] = None
    model_backend: Optional[str] = None
    token: Optional[str] = None


class AdminSettingsIn(BaseModel):
    save_photos: Optional[bool] = None
    model_backend: Optional[str] = None


class AdminSettingsOut(BaseModel):
    save_photos: bool
    model_backend: str
    model: str


def _category(key: str) -> CategoryOut:
    c = CATEGORIES[key]
    return CategoryOut(
        key=key,
        name=c["name"],
        bin=c["bin"],
        tip=c["tip"],
        color=c["color"],
        has_places=bool(c["kinds"]),
    )


def _scan_out(rec: dict) -> ScanRecordOut:
    cat = (
        _category(rec["category_key"])
        if rec["category_key"] in CATEGORIES
        else CategoryOut(
            key=rec["category_key"],
            name=rec["category_name"],
            bin=rec["category_bin"],
            tip=rec["category_tip"],
            color=rec["category_color"],
            has_places=rec["has_places"],
        )
    )
    user_cat_key = rec.get("user_category")
    user_cat = _category(user_cat_key) if user_cat_key and user_cat_key in CATEGORIES else None
    nearest = Place(**rec["nearest_place"]) if rec.get("nearest_place") else None
    vit_lbl = rec.get("vit_label")
    vit_lbl_name = get_trainable_label_name(vit_lbl) if vit_lbl else None

    return ScanRecordOut(
        id=rec["id"],
        created_at=rec["created_at"],
        image_url=f"/api/v1/history/{rec['id']}/image",
        label=rec["label"],
        name=rec["name"],
        confidence=rec["confidence"],
        model=rec["model"],
        category=cat,
        box=rec.get("box"),
        detections=[Detection(**d) for d in rec.get("detections", [])],
        nearest_place=nearest,
        user_category=user_cat,
        user_note=rec.get("user_note"),
        vit_approved=bool(rec.get("vit_approved")),
        vit_label=vit_lbl,
        vit_label_name=vit_lbl_name,
    )


def _validate_image(image: UploadFile, data: bytes) -> None:
    if image.content_type not in ("image/jpeg", "image/png", "image/webp"):
        raise HTTPException(status_code=415, detail="Podporované formáty: JPEG, PNG, WEBP")
    if len(data) > MAX_IMAGE_BYTES:
        raise HTTPException(status_code=413, detail="Fotka je moc velká (max 10 MB)")


@app.get("/", include_in_schema=False)
def home():
    return RedirectResponse("/app/")


@app.get("/prehled", include_in_schema=False)
@app.get("/history", include_in_schema=False)
def history_page():
    """Webový přehled všech uložených fotek (vyžaduje přihlášení přes /api/v1/auth/login)."""
    return FileResponse(
        Path(__file__).parent / "static" / "history.html",
        headers={"Cache-Control": "no-store"},
    )


@app.get("/test", include_in_schema=False)
def test_page():
    """Testovací stránka pro vývoj: nahraj fotku v prohlížeči a uvidíš odpověď i mapu."""
    return FileResponse(Path(__file__).parent / "static" / "test.html")


@app.post("/api/v1/admin/apk-link")
def create_apk_download_link(_: str = Depends(require_user)):
    """Vrátí krátkodobý podepsaný odkaz ke stažení Android aplikace (jen pro přihlášeného admina)."""
    apk_path = storage.base_dir / "Recycle_AI.apk"
    if not apk_path.is_file():
        raise HTTPException(status_code=404, detail="Instalační balíček pro Android zatím není dostupný.")
    token = storage.make_download_token(ttl_seconds=120)
    return {"url": f"/download/recycle-ai.apk?dt={token}"}


@app.get("/download/recycle-ai.apk", include_in_schema=False)
def download_apk(request: Request, dt: Optional[str] = None):
    """Stažení nativní Android aplikace (.apk) – jen pro přihlášeného admina."""
    if not get_optional_user(request) and not storage.verify_download_token(dt):
        raise HTTPException(status_code=401, detail="Pro stažení aplikace se musíš přihlásit jako admin.")
    apk_path = storage.base_dir / "Recycle_AI.apk"
    if not apk_path.is_file():
        raise HTTPException(status_code=404, detail="Instalační balíček pro Android zatím není dostupný.")
    return FileResponse(
        apk_path,
        media_type="application/vnd.android.package-archive",
        filename="Recycle_AI.apk",
        headers={"Cache-Control": "no-store"},
    )


@app.get("/api/v1/health")
def health():
    active = storage.get_model_backend(default=model.default_backend)
    return {
        "status": "ok",
        "version": API_VERSION,
        "model": model.model_name(active),
        "model_backend": active,
        "available_models": model.available_models(),
        "vit_examples_count": model.vit_examples_count,
        "places": len(places.places),
    }


# --- Autentizace a nastavení (jen pro přihlášené) ---


@app.post("/api/v1/auth/login", response_model=AuthStatusOut)
async def login(body: LoginIn, request: Request, response: Response):
    client = _login_client(request)
    wait_s = storage.reserve_login_attempt(client)
    if wait_s:
        raise HTTPException(
            status_code=429,
            detail=f"Příliš mnoho neúspěšných pokusů. Zkus to znovu za {(wait_s + 59) // 60} min.",
            headers={"Retry-After": str(wait_s)},
        )
    username = storage.authenticate_user(body.username, body.password)
    if not username:
        await asyncio.sleep(0.4)
        raise HTTPException(status_code=401, detail="Neplatné uživatelské jméno nebo heslo.")

    storage.clear_login_attempts(client)
    token = storage.create_session(username)
    response.set_cookie(
        key=SESSION_COOKIE,
        value=token,
        max_age=SESSION_TTL_DAYS * 86400,
        httponly=True,
        secure=_is_https(request),
        samesite="lax",
        path="/",
    )
    return AuthStatusOut(
        authenticated=True,
        username=username,
        save_photos=storage.get_save_photos(),
        model_backend=storage.get_model_backend(default=model.default_backend),
        token=token,
    )


@app.post("/api/v1/auth/logout")
def logout(request: Request, response: Response):
    storage.delete_session(_extract_token(request))
    response.delete_cookie(key=SESSION_COOKIE, path="/")
    return {"authenticated": False}


@app.get("/api/v1/auth/me", response_model=AuthStatusOut)
def auth_me(user: Optional[str] = Depends(get_optional_user)):
    if not user:
        return AuthStatusOut(authenticated=False)
    return AuthStatusOut(
        authenticated=True,
        username=user,
        save_photos=storage.get_save_photos(),
        model_backend=storage.get_model_backend(default=model.default_backend),
    )


@app.get("/api/v1/admin/settings", response_model=AdminSettingsOut)
def get_admin_settings(_: str = Depends(require_user)):
    active = storage.get_model_backend(default=model.default_backend)
    return AdminSettingsOut(
        save_photos=storage.get_save_photos(),
        model_backend=active,
        model=model.model_name(active),
    )


@app.patch("/api/v1/admin/settings", response_model=AdminSettingsOut)
def update_admin_settings(body: AdminSettingsIn, _: str = Depends(require_user)):
    save_photos = (
        storage.set_save_photos(body.save_photos)
        if body.save_photos is not None
        else storage.get_save_photos()
    )
    if body.model_backend is not None:
        raw = body.model_backend.strip().lower()
        if raw not in VALID_BACKENDS:
            raise HTTPException(status_code=400, detail="Neznámý model. Použij 'vit' nebo 'yolo'.")
        active = storage.set_model_backend(raw)
    else:
        active = storage.get_model_backend(default=model.default_backend)
    return AdminSettingsOut(
        save_photos=save_photos,
        model_backend=active,
        model=model.model_name(active),
    )


# --- Veřejné API pro rozpoznávání a mapu ---


@app.post("/api/v1/recognize", response_model=RecognitionResponse)
async def recognize(
    request: Request,
    response: Response,
    image: UploadFile = File(...),
    model_form: Optional[str] = Form(None, alias="model"),
    force_form: Optional[str] = Form(None, alias="force"),
):
    data = await image.read(MAX_IMAGE_BYTES + 1)
    _validate_image(image, data)

    requested = (model_form or request.query_params.get("model") or "").strip().lower()
    if requested:
        if requested not in VALID_BACKENDS:
            raise HTTPException(status_code=400, detail="Neznámý model. Použij 'vit' nebo 'yolo'.")
        chosen_backend = requested
    else:
        chosen_backend = storage.get_model_backend(default=model.default_backend)

    raw_force = (force_form or request.query_params.get("force") or "").strip().lower()
    force_flag = raw_force in ("1", "true", "yes", "on")

    try:
        # Výpočet AI modelu mimo event loop, ať server mezitím odpovídá dál
        dets, used_model_name = await run_in_threadpool(
            model.predict_with_name, data, chosen_backend, force_flag
        )
    except NotWasteError as exc:
        return JSONResponse(
            status_code=422,
            content={"detail": exc.message, "code": "not_waste", "can_force": True},
        )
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
    cat = _category(cat_key)
    top_box = rnd(top.box)
    det_list = [
        Detection(
            label=d.label,
            name=get_label(d.label)[0],
            confidence=round(d.confidence, 3),
            box=rnd(d.box),
        )
        for d in dets[:10]
    ]

    visitor_id = _ensure_visitor_id(request, response)
    scan_id: Optional[int] = None
    place_token: Optional[str] = None

    if storage.get_save_photos():
        try:
            rec = await run_in_threadpool(
                storage.save_scan,
                image_bytes=data,
                label=top.label,
                name=name,
                confidence=round(top.confidence, 3),
                model=used_model_name,
                category_key=cat.key,
                category_name=cat.name,
                category_bin=cat.bin,
                category_tip=cat.tip,
                category_color=cat.color,
                has_places=cat.has_places,
                box=top_box,
                detections=[d.model_dump() for d in det_list],
                visitor_id=visitor_id,
            )
            scan_id = rec["id"]
            place_token = storage.make_place_token(scan_id)
        except Exception:
            pass

    return RecognitionResponse(
        label=top.label,
        name=name,
        confidence=round(top.confidence, 3),
        category=cat,
        box=top_box,
        detections=det_list,
        model=used_model_name,
        scan_id=scan_id,
        place_token=place_token,
        visitor_id=visitor_id,
    )


@app.post("/api/v1/scans/place")
def attach_place_with_token(body: AttachPlaceIn):
    """Dovolí appce doplnit navržené nejbližší místo k právě pořízenému skenu."""
    scan_id = storage.verify_place_token(body.place_token)
    if scan_id is None:
        raise HTTPException(status_code=403, detail="Neplatný nebo vypršelý token.")
    rec = storage.update_scan(
        scan_id,
        set_nearest_place=True,
        nearest_place=body.nearest_place.model_dump(),
    )
    if rec is None:
        raise HTTPException(status_code=404, detail="Záznam nebyl nalezen.")
    return {"ok": True}


@app.get("/api/v1/categories", response_model=List[CategoryOut])
def categories():
    return [_category(key) for key in CATEGORIES]


@app.get("/api/v1/labels", response_model=List[LabelOut])
def labels():
    out: List[LabelOut] = []
    for key, (name, cat_key) in LABELS.items():
        c = CATEGORIES[cat_key]
        out.append(
            LabelOut(
                key=key,
                name=name,
                category_key=cat_key,
                category_name=c["name"],
                bin=c["bin"],
                color=c["color"],
            )
        )
    out.append(
        LabelOut(
            key=NOT_WASTE_LABEL,
            name=NOT_WASTE_NAME,
            category_key=NOT_WASTE_LABEL,
            category_name="Zamítnout fotku",
            bin="Není odpad (neukládat)",
            color="#C62828",
        )
    )
    return out


@app.post("/api/v1/admin/vit-examples/{scan_id}", response_model=ScanRecordOut)
async def approve_vit_example(
    scan_id: int,
    body: VitApproveIn,
    user: str = Depends(require_user),
):
    """Schválí nafocený obal pro okamžité doučení ViT (včetně speciálního 'not_waste')."""
    lbl = body.label.strip()
    if not is_trainable_label(lbl):
        raise HTTPException(status_code=400, detail=f"Neznámý trénovací štítek: {lbl}")
    rec = storage.get_scan(scan_id)
    if rec is None:
        raise HTTPException(status_code=404, detail="Záznam nebyl nalezen")
    img_path = storage.get_image_path(scan_id)
    if img_path is None:
        raise HTTPException(status_code=404, detail="Fotka nebyla nalezena")

    data = await run_in_threadpool(img_path.read_bytes)
    emb_bytes, dim = await run_in_threadpool(model.compute_vit_embedding, data)
    storage.upsert_vit_example(
        scan_id=scan_id,
        label=lbl,
        embedding=emb_bytes,
        dim=dim,
        model_name=model.vit_model_name,
        approved_by=user,
    )
    _reload_vit_examples()
    updated = storage.get_scan(scan_id)
    return _scan_out(updated)


@app.delete("/api/v1/admin/vit-examples/{scan_id}")
def remove_vit_example(
    scan_id: int,
    _: str = Depends(require_user),
):
    """Odebere fotku z paměti schválených příkladů pro doučování ViT."""
    storage.delete_vit_example(scan_id)
    count = _reload_vit_examples()
    return {"removed": True, "scan_id": scan_id, "vit_examples_count": count}


@app.get("/api/v1/places", response_model=PlacesResponse)
def nearest_places(
    category: str,
    lat: float = Query(..., ge=-90, le=90),
    lon: float = Query(..., ge=-180, le=180),
    limit: int = Query(5, ge=1, le=50),
    max_distance_m: int = Query(30_000, ge=0, le=200_000),
):
    if category not in CATEGORIES:
        raise HTTPException(status_code=404, detail=f"Neznámá kategorie: {category}")
    found = places.nearest(category, lat, lon, limit, max_distance_m=max_distance_m or None)
    return PlacesResponse(
        category=category,
        places=[Place(**{k: p[k] for k in Place.model_fields}) for p in found],
        source=places.source,
    )


# --- Přehled nafocených obalů (návštěvník = jen své, přihlášený = vše) ---


@app.get("/api/v1/history", response_model=HistoryListResponse)
def list_history(
    request: Request,
    category: Optional[str] = None,
    limit: int = Query(50, ge=1, le=200),
    offset: int = Query(0, ge=0),
    user: Optional[str] = Depends(get_optional_user),
):
    if category and category not in CATEGORIES:
        raise HTTPException(status_code=404, detail=f"Neznámá kategorie: {category}")

    if user:
        rows, total, counts = storage.list_scans(category=category, limit=limit, offset=offset)
        return HistoryListResponse(
            items=[_scan_out(r) for r in rows],
            total=total,
            counts=counts,
            scope="all",
            save_photos=storage.get_save_photos(),
            model_backend=storage.get_model_backend(default=model.default_backend),
            vit_examples_count=model.vit_examples_count,
        )

    visitor_id = _extract_visitor_id(request)
    rows, total, counts = storage.list_scans(
        category=category,
        visitor_id=visitor_id,
        only_visitor=True,
        limit=limit,
        offset=offset,
    )
    return HistoryListResponse(
        items=[_scan_out(r) for r in rows],
        total=total,
        counts=counts,
        scope="own",
    )


@app.post("/api/v1/history", response_model=ScanRecordOut, status_code=201)
async def create_history_entry(
    request: Request,
    response: Response,
    image: UploadFile = File(...),
    payload: str = Form(...),
    _: str = Depends(require_user),
):
    data = await image.read(MAX_IMAGE_BYTES + 1)
    _validate_image(image, data)

    try:
        parsed = ScanCreatePayload.model_validate(json.loads(payload))
    except Exception as exc:
        raise HTTPException(status_code=400, detail=f"Neplatná data záznamu: {exc}")

    if parsed.category_key not in CATEGORIES:
        raise HTTPException(status_code=400, detail=f"Neznámá kategorie: {parsed.category_key}")
    if parsed.user_category and parsed.user_category not in CATEGORIES:
        raise HTTPException(
            status_code=400, detail=f"Neznámá navržená kategorie: {parsed.user_category}"
        )

    visitor_id = _ensure_visitor_id(request, response)
    cat = _category(parsed.category_key)
    try:
        rec = await run_in_threadpool(
            storage.save_scan,
            image_bytes=data,
            label=parsed.label,
            name=parsed.name,
            confidence=round(parsed.confidence, 3),
            model=parsed.model or model.name,
            category_key=cat.key,
            category_name=cat.name,
            category_bin=cat.bin,
            category_tip=cat.tip,
            category_color=cat.color,
            has_places=cat.has_places,
            box=parsed.box,
            detections=[d.model_dump() for d in parsed.detections],
            nearest_place=parsed.nearest_place.model_dump() if parsed.nearest_place else None,
            user_category=parsed.user_category,
            user_note=parsed.user_note,
            visitor_id=visitor_id,
        )
    except Exception:
        raise HTTPException(status_code=400, detail="Fotku se nepodařilo uložit")

    return _scan_out(rec)


@app.get("/api/v1/history/{scan_id}", response_model=ScanRecordOut)
def get_history_entry(
    scan_id: int,
    request: Request,
    user: Optional[str] = Depends(get_optional_user),
):
    rec = storage.get_scan(scan_id)
    if rec is None or not _can_access_scan(rec, user, _extract_visitor_id(request)):
        raise HTTPException(status_code=404, detail="Záznam nebyl nalezen")
    return _scan_out(rec)


@app.patch("/api/v1/history/{scan_id}", response_model=ScanRecordOut)
def update_history_entry(
    scan_id: int,
    body: ScanUpdateIn,
    request: Request,
    user: Optional[str] = Depends(get_optional_user),
):
    existing = storage.get_scan(scan_id)
    if existing is None or not _can_access_scan(existing, user, _extract_visitor_id(request)):
        raise HTTPException(status_code=404, detail="Záznam nebyl nalezen")

    fields = body.model_fields_set
    if "user_category" in fields and body.user_category and body.user_category not in CATEGORIES:
        raise HTTPException(
            status_code=400, detail=f"Neznámá navržená kategorie: {body.user_category}"
        )

    rec = storage.update_scan(
        scan_id,
        set_note="user_note" in fields,
        user_note=body.user_note,
        set_user_category="user_category" in fields,
        user_category=body.user_category,
        set_nearest_place="nearest_place" in fields,
        nearest_place=body.nearest_place.model_dump() if body.nearest_place else None,
    )
    if rec is None:
        raise HTTPException(status_code=404, detail="Záznam nebyl nalezen")
    return _scan_out(rec)


@app.delete("/api/v1/history/{scan_id}")
def delete_history_entry(
    scan_id: int,
    request: Request,
    user: Optional[str] = Depends(get_optional_user),
):
    existing = storage.get_scan(scan_id)
    if existing is None or not _can_access_scan(existing, user, _extract_visitor_id(request)):
        raise HTTPException(status_code=404, detail="Záznam nebyl nalezen")
    storage.delete_scan(scan_id)
    _reload_vit_examples()
    return {"deleted": True, "id": scan_id}


@app.get("/api/v1/history/{scan_id}/image")
def get_history_image(
    scan_id: int,
    request: Request,
    user: Optional[str] = Depends(get_optional_user),
):
    rec = storage.get_scan(scan_id)
    if rec is None or not _can_access_scan(rec, user, _extract_visitor_id(request)):
        raise HTTPException(status_code=404, detail="Fotka nebyla nalezena")
    path = storage.get_image_path(scan_id)
    if path is None:
        raise HTTPException(status_code=404, detail="Fotka nebyla nalezena")
    return FileResponse(
        path,
        media_type="image/jpeg",
        headers={"Cache-Control": "private, max-age=3600"},
    )
