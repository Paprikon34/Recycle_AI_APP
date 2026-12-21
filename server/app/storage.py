"""
Ukládání nafocených obalů, uživatelských účtů, relací a nastavení aplikace.

Data se ukládají do SQLite databáze (storage/history.db) a optimalizovaných
JPEG obrázků (storage/uploads/). Cestu lze změnit proměnnou STORAGE_DIR.
"""

import hashlib
import hmac
import io
import json
import os
import secrets
import sqlite3
import threading
import time
import uuid
from datetime import datetime, timedelta, timezone
from pathlib import Path
from typing import Any, Dict, List, Optional, Tuple

from PIL import Image, ImageOps

DEFAULT_STORAGE_DIR = Path(__file__).resolve().parent.parent / "storage"
MAX_STORED_EDGE = 1280
JPEG_QUALITY = 82
SESSION_TTL_DAYS = 30
MAX_LOGIN_FAILURES = 5
LOGIN_WINDOW_S = 3600


def hash_password(password: str) -> str:
    salt = secrets.token_bytes(16)
    dk = hashlib.scrypt(password.encode("utf-8"), salt=salt, n=2**14, r=8, p=1, dklen=32)
    return f"scrypt${salt.hex()}${dk.hex()}"


def verify_password(password: str, stored_hash: str) -> bool:
    try:
        scheme, salt_hex, dk_hex = stored_hash.split("$", 2)
        if scheme != "scrypt":
            return False
        salt = bytes.fromhex(salt_hex)
        expected = bytes.fromhex(dk_hex)
    except Exception:
        return False
    actual = hashlib.scrypt(password.encode("utf-8"), salt=salt, n=2**14, r=8, p=1, dklen=len(expected))
    return hmac.compare_digest(actual, expected)


def _hash_token(token: str) -> str:
    return hashlib.sha256(token.encode("utf-8")).hexdigest()


class ScanStorage:
    def __init__(self, base_dir: Optional[Path] = None) -> None:
        env_dir = os.getenv("STORAGE_DIR")
        self.base_dir = Path(base_dir or env_dir or DEFAULT_STORAGE_DIR)
        self.uploads_dir = self.base_dir / "uploads"
        self.db_path = self.base_dir / "history.db"
        self.uploads_dir.mkdir(parents=True, exist_ok=True)
        self._lock = threading.Lock()
        self._init_db()
        self._signing_secret = self._load_or_create_secret()

    def _connect(self) -> sqlite3.Connection:
        conn = sqlite3.connect(self.db_path, check_same_thread=False)
        conn.row_factory = sqlite3.Row
        return conn

    def _init_db(self) -> None:
        with self._lock, self._connect() as conn:
            conn.execute(
                """
                CREATE TABLE IF NOT EXISTS scans (
                    id INTEGER PRIMARY KEY AUTOINCREMENT,
                    created_at TEXT NOT NULL,
                    image_filename TEXT NOT NULL,
                    label TEXT NOT NULL,
                    name TEXT NOT NULL,
                    confidence REAL NOT NULL,
                    model TEXT NOT NULL,
                    category_key TEXT NOT NULL,
                    category_name TEXT NOT NULL,
                    category_bin TEXT NOT NULL,
                    category_tip TEXT NOT NULL,
                    category_color TEXT NOT NULL,
                    has_places INTEGER NOT NULL,
                    box_json TEXT,
                    detections_json TEXT NOT NULL,
                    nearest_place_json TEXT,
                    user_category TEXT,
                    user_note TEXT,
                    visitor_id TEXT
                )
                """
            )
            # Migrace stávající tabulky bez sloupce visitor_id
            cols = {r["name"] for r in conn.execute("PRAGMA table_info(scans)").fetchall()}
            if "visitor_id" not in cols:
                conn.execute("ALTER TABLE scans ADD COLUMN visitor_id TEXT")
            conn.execute(
                "CREATE INDEX IF NOT EXISTS idx_scans_created_at ON scans (created_at DESC)"
            )
            conn.execute(
                "CREATE INDEX IF NOT EXISTS idx_scans_category_key ON scans (category_key)"
            )
            conn.execute(
                "CREATE INDEX IF NOT EXISTS idx_scans_visitor_id ON scans (visitor_id)"
            )
            conn.execute(
                """
                CREATE TABLE IF NOT EXISTS users (
                    username TEXT PRIMARY KEY,
                    password_hash TEXT NOT NULL,
                    created_at TEXT NOT NULL
                )
                """
            )
            conn.execute(
                """
                CREATE TABLE IF NOT EXISTS sessions (
                    token_hash TEXT PRIMARY KEY,
                    username TEXT NOT NULL,
                    created_at TEXT NOT NULL,
                    expires_at TEXT NOT NULL,
                    FOREIGN KEY (username) REFERENCES users(username) ON DELETE CASCADE
                )
                """
            )
            conn.execute(
                """
                CREATE TABLE IF NOT EXISTS app_settings (
                    key TEXT PRIMARY KEY,
                    value TEXT NOT NULL
                )
                """
            )
            conn.execute(
                "INSERT OR IGNORE INTO app_settings (key, value) VALUES ('save_photos', '1')"
            )
            conn.execute(
                """
                CREATE TABLE IF NOT EXISTS vit_examples (
                    scan_id INTEGER PRIMARY KEY,
                    label TEXT NOT NULL,
                    embedding BLOB NOT NULL,
                    dim INTEGER NOT NULL,
                    model_name TEXT NOT NULL,
                    approved_by TEXT NOT NULL,
                    approved_at TEXT NOT NULL
                )
                """
            )
            conn.execute(
                "CREATE TABLE IF NOT EXISTS login_failures (client TEXT NOT NULL, at REAL NOT NULL)"
            )

    def _load_or_create_secret(self) -> bytes:
        env_secret = os.getenv("SESSION_SECRET")
        if env_secret:
            return env_secret.encode("utf-8")
        secret_path = self.base_dir / ".signing_secret"
        if secret_path.is_file():
            return secret_path.read_bytes().strip()
        secret = secrets.token_hex(32).encode("utf-8")
        secret_path.write_bytes(secret)
        try:
            os.chmod(secret_path, 0o600)
        except OSError:
            pass
        return secret

    # --- Nastavení aplikace ---

    def get_save_photos(self) -> bool:
        with self._lock, self._connect() as conn:
            row = conn.execute(
                "SELECT value FROM app_settings WHERE key = 'save_photos'"
            ).fetchone()
        return (row["value"] if row else "1") == "1"

    def set_save_photos(self, enabled: bool) -> bool:
        with self._lock, self._connect() as conn:
            conn.execute(
                "INSERT INTO app_settings (key, value) VALUES ('save_photos', ?) "
                "ON CONFLICT(key) DO UPDATE SET value = excluded.value",
                ("1" if enabled else "0",),
            )
        return enabled

    def get_model_backend(self, default: str = "vit") -> str:
        with self._lock, self._connect() as conn:
            row = conn.execute(
                "SELECT value FROM app_settings WHERE key = 'model_backend'"
            ).fetchone()
        val = (row["value"] if row else default).strip().lower()
        return val if val in ("vit", "yolo") else default

    def set_model_backend(self, backend: str) -> str:
        clean = backend.strip().lower()
        if clean not in ("vit", "yolo"):
            raise ValueError(f"Neplatný model: {backend}")
        with self._lock, self._connect() as conn:
            conn.execute(
                "INSERT INTO app_settings (key, value) VALUES ('model_backend', ?) "
                "ON CONFLICT(key) DO UPDATE SET value = excluded.value",
                (clean,),
            )
        return clean

    # --- Uživatelé a relace ---

    def ensure_user(self, username: str, password: str) -> None:
        clean_user = username.strip()
        if not clean_user or not password:
            return
        now = datetime.now(timezone.utc).isoformat(timespec="seconds")
        with self._lock, self._connect() as conn:
            existing = conn.execute(
                "SELECT password_hash FROM users WHERE username = ?", (clean_user,)
            ).fetchone()
            if existing is None:
                conn.execute(
                    "INSERT INTO users (username, password_hash, created_at) VALUES (?, ?, ?)",
                    (clean_user, hash_password(password), now),
                )
            elif not verify_password(password, existing["password_hash"]):
                conn.execute(
                    "UPDATE users SET password_hash = ? WHERE username = ?",
                    (hash_password(password), clean_user),
                )

    def authenticate_user(self, username: str, password: str) -> Optional[str]:
        clean_user = username.strip()
        with self._lock, self._connect() as conn:
            row = conn.execute(
                "SELECT username, password_hash FROM users WHERE username = ?",
                (clean_user,),
            ).fetchone()
        if row is None or not verify_password(password, row["password_hash"]):
            return None
        return row["username"]

    def reserve_login_attempt(self, client: str, now: Optional[float] = None) -> int:
        """Započítá pokus o přihlášení. Vrátí 0, nebo počet sekund do dalšího povoleného pokusu.

        Pokus se počítá předem, aby limit nešel obejít souběžnými požadavky;
        úspěšné přihlášení ho smaže přes clear_login_attempts().
        """
        now = time.time() if now is None else now
        with self._lock, self._connect() as conn:
            conn.execute("DELETE FROM login_failures WHERE at <= ?", (now - LOGIN_WINDOW_S,))
            count, oldest = conn.execute(
                "SELECT COUNT(*), MIN(at) FROM login_failures WHERE client = ?", (client,)
            ).fetchone()
            if count >= MAX_LOGIN_FAILURES:
                return max(1, int(oldest + LOGIN_WINDOW_S - now) + 1)
            conn.execute("INSERT INTO login_failures (client, at) VALUES (?, ?)", (client, now))
        return 0

    def clear_login_attempts(self, client: str) -> None:
        with self._lock, self._connect() as conn:
            conn.execute("DELETE FROM login_failures WHERE client = ?", (client,))

    def create_session(self, username: str) -> str:
        token = secrets.token_urlsafe(32)
        now = datetime.now(timezone.utc)
        expires = now + timedelta(days=SESSION_TTL_DAYS)
        with self._lock, self._connect() as conn:
            conn.execute(
                "DELETE FROM sessions WHERE expires_at < ?",
                (now.isoformat(timespec="seconds"),),
            )
            conn.execute(
                "INSERT INTO sessions (token_hash, username, created_at, expires_at) VALUES (?, ?, ?, ?)",
                (
                    _hash_token(token),
                    username,
                    now.isoformat(timespec="seconds"),
                    expires.isoformat(timespec="seconds"),
                ),
            )
        return token

    def get_session_user(self, token: Optional[str]) -> Optional[str]:
        if not token:
            return None
        token_hash = _hash_token(token)
        now = datetime.now(timezone.utc).isoformat(timespec="seconds")
        with self._lock, self._connect() as conn:
            row = conn.execute(
                "SELECT username, expires_at FROM sessions WHERE token_hash = ?",
                (token_hash,),
            ).fetchone()
            if row is None:
                return None
            if row["expires_at"] < now:
                conn.execute("DELETE FROM sessions WHERE token_hash = ?", (token_hash,))
                return None
            return row["username"]

    def delete_session(self, token: Optional[str]) -> None:
        if not token:
            return
        with self._lock, self._connect() as conn:
            conn.execute("DELETE FROM sessions WHERE token_hash = ?", (_hash_token(token),))

    # --- Jednorázový podepsaný token pro doplnění nejbližšího místa k anonymnímu skenu ---

    def make_place_token(self, scan_id: int) -> str:
        exp = int((datetime.now(timezone.utc) + timedelta(minutes=15)).timestamp())
        msg = f"{scan_id}:{exp}".encode("ascii")
        sig = hmac.new(self._signing_secret, msg, hashlib.sha256).hexdigest()[:32]
        return f"{scan_id}.{exp}.{sig}"

    def verify_place_token(self, token: str) -> Optional[int]:
        try:
            sid_s, exp_s, sig = token.split(".", 2)
            scan_id = int(sid_s)
            exp = int(exp_s)
        except Exception:
            return None
        if exp < int(datetime.now(timezone.utc).timestamp()):
            return None
        msg = f"{scan_id}:{exp}".encode("ascii")
        expected = hmac.new(self._signing_secret, msg, hashlib.sha256).hexdigest()[:32]
        if not hmac.compare_digest(sig, expected):
            return None
        return scan_id

    def make_download_token(self, ttl_seconds: int = 120) -> str:
        exp = int((datetime.now(timezone.utc) + timedelta(seconds=ttl_seconds)).timestamp())
        msg = f"apk:{exp}".encode("ascii")
        sig = hmac.new(self._signing_secret, msg, hashlib.sha256).hexdigest()[:32]
        return f"{exp}.{sig}"

    def verify_download_token(self, token: Optional[str]) -> bool:
        if not token:
            return False
        try:
            exp_s, sig = token.split(".", 1)
            exp = int(exp_s)
        except Exception:
            return False
        if exp < int(datetime.now(timezone.utc).timestamp()):
            return False
        msg = f"apk:{exp}".encode("ascii")
        expected = hmac.new(self._signing_secret, msg, hashlib.sha256).hexdigest()[:32]
        return hmac.compare_digest(sig, expected)

    # --- Skeny a obrázky ---

    def _store_image(self, image_bytes: bytes) -> str:
        img = Image.open(io.BytesIO(image_bytes))
        img = ImageOps.exif_transpose(img).convert("RGB")
        if max(img.size) > MAX_STORED_EDGE:
            img.thumbnail((MAX_STORED_EDGE, MAX_STORED_EDGE), Image.Resampling.LANCZOS)

        stamp = datetime.now(timezone.utc).strftime("%Y%m%d_%H%M%S")
        filename = f"{stamp}_{uuid.uuid4().hex[:10]}.jpg"
        target = self.uploads_dir / filename
        img.save(target, format="JPEG", quality=JPEG_QUALITY, optimize=True)
        return filename

    def save_scan(
        self,
        *,
        image_bytes: bytes,
        label: str,
        name: str,
        confidence: float,
        model: str,
        category_key: str,
        category_name: str,
        category_bin: str,
        category_tip: str,
        category_color: str,
        has_places: bool,
        box: Optional[List[float]],
        detections: List[Dict[str, Any]],
        nearest_place: Optional[Dict[str, Any]] = None,
        user_category: Optional[str] = None,
        user_note: Optional[str] = None,
        visitor_id: Optional[str] = None,
    ) -> Dict[str, Any]:
        filename = self._store_image(image_bytes)
        created_at = datetime.now(timezone.utc).isoformat(timespec="seconds")
        clean_note = (user_note or "").strip()[:500] or None
        clean_user_cat = (user_category or "").strip() or None
        clean_visitor = (visitor_id or "").strip() or None

        try:
            with self._lock, self._connect() as conn:
                cur = conn.execute(
                    """
                    INSERT INTO scans (
                        created_at, image_filename, label, name, confidence, model,
                        category_key, category_name, category_bin, category_tip,
                        category_color, has_places, box_json, detections_json,
                        nearest_place_json, user_category, user_note, visitor_id
                    ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
                    """,
                    (
                        created_at,
                        filename,
                        label,
                        name,
                        confidence,
                        model,
                        category_key,
                        category_name,
                        category_bin,
                        category_tip,
                        category_color,
                        1 if has_places else 0,
                        json.dumps(box) if box is not None else None,
                        json.dumps(detections, ensure_ascii=False),
                        json.dumps(nearest_place, ensure_ascii=False)
                        if nearest_place is not None
                        else None,
                        clean_user_cat,
                        clean_note,
                        clean_visitor,
                    ),
                )
                scan_id = int(cur.lastrowid)
                row = conn.execute("SELECT * FROM scans WHERE id = ?", (scan_id,)).fetchone()
        except Exception:
            try:
                (self.uploads_dir / filename).unlink(missing_ok=True)
            except OSError:
                pass
            raise

        return self._row_to_dict(row)

    def update_scan(
        self,
        scan_id: int,
        *,
        set_note: bool = False,
        user_note: Optional[str] = None,
        set_user_category: bool = False,
        user_category: Optional[str] = None,
        set_nearest_place: bool = False,
        nearest_place: Optional[Dict[str, Any]] = None,
    ) -> Optional[Dict[str, Any]]:
        updates: List[str] = []
        params: List[Any] = []

        if set_note:
            updates.append("user_note = ?")
            params.append((user_note or "").strip()[:500] or None)
        if set_user_category:
            updates.append("user_category = ?")
            params.append((user_category or "").strip() or None)
        if set_nearest_place:
            updates.append("nearest_place_json = ?")
            params.append(
                json.dumps(nearest_place, ensure_ascii=False)
                if nearest_place is not None
                else None
            )

        with self._lock, self._connect() as conn:
            existing = conn.execute(
                """
                SELECT s.*, ve.label AS vit_label, ve.approved_at AS vit_approved_at
                FROM scans s
                LEFT JOIN vit_examples ve ON ve.scan_id = s.id
                WHERE s.id = ?
                """,
                (scan_id,),
            ).fetchone()
            if existing is None:
                return None
            if updates:
                params.append(scan_id)
                conn.execute(f"UPDATE scans SET {', '.join(updates)} WHERE id = ?", params)
                existing = conn.execute(
                    """
                    SELECT s.*, ve.label AS vit_label, ve.approved_at AS vit_approved_at
                    FROM scans s
                    LEFT JOIN vit_examples ve ON ve.scan_id = s.id
                    WHERE s.id = ?
                    """,
                    (scan_id,),
                ).fetchone()

        return self._row_to_dict(existing)

    def get_scan(self, scan_id: int) -> Optional[Dict[str, Any]]:
        with self._lock, self._connect() as conn:
            row = conn.execute(
                """
                SELECT s.*, ve.label AS vit_label, ve.approved_at AS vit_approved_at
                FROM scans s
                LEFT JOIN vit_examples ve ON ve.scan_id = s.id
                WHERE s.id = ?
                """,
                (scan_id,),
            ).fetchone()
        return self._row_to_dict(row) if row is not None else None

    def get_image_path(self, scan_id: int) -> Optional[Path]:
        with self._lock, self._connect() as conn:
            row = conn.execute(
                "SELECT image_filename FROM scans WHERE id = ?", (scan_id,)
            ).fetchone()
        if row is None:
            return None
        path = (self.uploads_dir / row["image_filename"]).resolve()
        if not path.is_relative_to(self.uploads_dir.resolve()) or not path.is_file():
            return None
        return path

    def list_scans(
        self,
        *,
        category: Optional[str] = None,
        visitor_id: Optional[str] = None,
        only_visitor: bool = False,
        limit: int = 50,
        offset: int = 0,
    ) -> Tuple[List[Dict[str, Any]], int, Dict[str, int]]:
        if only_visitor and not visitor_id:
            return [], 0, {}

        where_parts: List[str] = []
        params: List[Any] = []
        if only_visitor:
            where_parts.append("s.visitor_id = ?")
            params.append(visitor_id)
        if category:
            where_parts.append("s.category_key = ?")
            params.append(category)

        where_sql = f" WHERE {' AND '.join(where_parts)}" if where_parts else ""

        count_where = " WHERE visitor_id = ?" if only_visitor else ""
        count_params: List[Any] = [visitor_id] if only_visitor else []

        with self._lock, self._connect() as conn:
            rows = conn.execute(
                f"""
                SELECT s.*, ve.label AS vit_label, ve.approved_at AS vit_approved_at
                FROM scans s
                LEFT JOIN vit_examples ve ON ve.scan_id = s.id
                {where_sql}
                ORDER BY s.id DESC LIMIT ? OFFSET ?
                """,
                [*params, limit, offset],
            ).fetchall()
            total = int(
                conn.execute(
                    f"SELECT COUNT(*) FROM scans s{where_sql}",
                    params,
                ).fetchone()[0]
            )
            count_rows = conn.execute(
                f"SELECT category_key, COUNT(*) AS cnt FROM scans{count_where} GROUP BY category_key",
                count_params,
            ).fetchall()

        counts = {r["category_key"]: int(r["cnt"]) for r in count_rows}
        return [self._row_to_dict(r) for r in rows], total, counts

    def delete_scan(self, scan_id: int) -> bool:
        with self._lock, self._connect() as conn:
            row = conn.execute(
                "SELECT image_filename FROM scans WHERE id = ?", (scan_id,)
            ).fetchone()
            if row is None:
                return False
            conn.execute("DELETE FROM vit_examples WHERE scan_id = ?", (scan_id,))
            conn.execute("DELETE FROM scans WHERE id = ?", (scan_id,))
            filename = row["image_filename"]

        try:
            path = (self.uploads_dir / filename).resolve()
            if path.is_relative_to(self.uploads_dir.resolve()):
                path.unlink(missing_ok=True)
        except OSError:
            pass
        return True

    # --- Schválené příklady pro okamžité doučování ViT (embeddingy) ---

    def upsert_vit_example(
        self,
        *,
        scan_id: int,
        label: str,
        embedding: bytes,
        dim: int,
        model_name: str,
        approved_by: str,
    ) -> None:
        now = datetime.now(timezone.utc).isoformat(timespec="seconds")
        with self._lock, self._connect() as conn:
            conn.execute(
                """
                INSERT INTO vit_examples (scan_id, label, embedding, dim, model_name, approved_by, approved_at)
                VALUES (?, ?, ?, ?, ?, ?, ?)
                ON CONFLICT(scan_id) DO UPDATE SET
                    label = excluded.label,
                    embedding = excluded.embedding,
                    dim = excluded.dim,
                    model_name = excluded.model_name,
                    approved_by = excluded.approved_by,
                    approved_at = excluded.approved_at
                """,
                (scan_id, label, embedding, dim, model_name, approved_by, now),
            )

    def delete_vit_example(self, scan_id: int) -> bool:
        with self._lock, self._connect() as conn:
            cur = conn.execute("DELETE FROM vit_examples WHERE scan_id = ?", (scan_id,))
            return cur.rowcount > 0

    def list_vit_examples(self, model_name: Optional[str] = None) -> List[Tuple[int, str, bytes, int]]:
        with self._lock, self._connect() as conn:
            if model_name:
                rows = conn.execute(
                    "SELECT scan_id, label, embedding, dim FROM vit_examples WHERE model_name = ? ORDER BY scan_id ASC",
                    (model_name,),
                ).fetchall()
            else:
                rows = conn.execute(
                    "SELECT scan_id, label, embedding, dim FROM vit_examples ORDER BY scan_id ASC"
                ).fetchall()
        return [(int(r["scan_id"]), str(r["label"]), bytes(r["embedding"]), int(r["dim"])) for r in rows]

    def count_vit_examples(self, model_name: Optional[str] = None) -> int:
        with self._lock, self._connect() as conn:
            if model_name:
                return int(
                    conn.execute(
                        "SELECT COUNT(*) FROM vit_examples WHERE model_name = ?",
                        (model_name,),
                    ).fetchone()[0]
                )
            return int(conn.execute("SELECT COUNT(*) FROM vit_examples").fetchone()[0])

    def count(self) -> int:
        with self._lock, self._connect() as conn:
            return int(conn.execute("SELECT COUNT(*) FROM scans").fetchone()[0])

    @staticmethod
    def _row_to_dict(row: sqlite3.Row) -> Dict[str, Any]:
        keys = set(row.keys())
        vit_label = row["vit_label"] if "vit_label" in keys else None
        vit_approved_at = row["vit_approved_at"] if "vit_approved_at" in keys else None
        return {
            "id": int(row["id"]),
            "created_at": row["created_at"],
            "image_filename": row["image_filename"],
            "label": row["label"],
            "name": row["name"],
            "confidence": float(row["confidence"]),
            "model": row["model"],
            "category_key": row["category_key"],
            "category_name": row["category_name"],
            "category_bin": row["category_bin"],
            "category_tip": row["category_tip"],
            "category_color": row["category_color"],
            "has_places": bool(row["has_places"]),
            "box": json.loads(row["box_json"]) if row["box_json"] else None,
            "detections": json.loads(row["detections_json"]),
            "nearest_place": (
                json.loads(row["nearest_place_json"]) if row["nearest_place_json"] else None
            ),
            "user_category": row["user_category"],
            "user_note": row["user_note"],
            "visitor_id": row["visitor_id"],
            "vit_approved": bool(vit_label),
            "vit_label": vit_label,
            "vit_approved_at": vit_approved_at,
        }
