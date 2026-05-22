import os
import re
import json
import base64
import hashlib
import hmac
import uuid
import httpx
import datetime
from typing import Dict, Any
from urllib.parse import urlparse, urlunparse
from fastapi import FastAPI, HTTPException, Header, Depends, UploadFile, File, Form, Request
from fastapi.responses import JSONResponse
from pydantic import BaseModel
import firebase_config
from firebase_admin import auth, firestore
from dotenv import load_dotenv

load_dotenv()

GEMINI_API_KEY = os.getenv("GEMINI_API_KEY", "")
GEMINI_MODEL = os.getenv("GEMINI_MODEL", "gemini-2.5-flash")
FIREBASE_API_KEY = os.getenv("FIREBASE_API_KEY", "")
DOKU_CLIENT_ID = os.getenv("DOKU_CLIENT_ID", "")
DOKU_SECRET_KEY = os.getenv("DOKU_SECRET_KEY", "")
DOKU_BASE_URL = os.getenv("DOKU_BASE_URL", "https://api-sandbox.doku.com")
DOKU_NOTIFY_URL = os.getenv("DOKU_NOTIFY_URL", "")

PLANS = {
    "monthly": {"name": "AgriGrow Premium Bulanan", "amount": 15000, "days": 30},
    "yearly":  {"name": "AgriGrow Premium Tahunan", "amount": 150000, "days": 365},
}

app = FastAPI(title="AgriGrow Backend API")

PROMPT = '''
Anda adalah seorang ahli botani, patologi tumbuhan, dan agronomi profesional dengan pengalaman bertahun-tahun.
Lakukan analisis mendalam dan sangat spesifik pada gambar daun atau tanaman ini.
Mohon identifikasi dan jelaskan dengan detail yang ekstensif:
1. Nama Tumbuhan/Daun: Sebutkan nama umum dan nama ilmiah (Latin) jika memungkinkan.
2. Kondisi (Diagnosis Visual): Apakah tanaman ini sehat, atau ada penyakit/hama? Sebutkan nama penyakit atau hamanya secara singkat dan langsung. Jika sehat, sebutkan "Sehat".
3. Deskripsi & Penyebab: Jelaskan secara detail apa penyakit/hama tersebut, karakteristiknya, dan mengapa tanaman bisa terjangkit.
4. Cara Penanganan: Berikan protokol penanganan yang sangat rinci, komprehensif, dan selangkah demi selangkah.
5. Zat Aktif: Sebutkan zat aktif spesifik beserta cara kerja zat tersebut yang direkomendasikan untuk kasus ini.
6. Rekomendasi Obat: Rekomendasikan 5 sampai 8 nama merek dagang obat/produk pertanian spesifik yang mudah ditemukan di toko pertanian.

Untuk setiap jawaban yang menggunakan beberapa langkah atau daftar, gunakan format daftar bernomor vertikal dengan satu nomor per baris di dalam teks respons.
Di dalam setiap field JSON yang berisi daftar langkah, pastikan output menggunakan garis baru setelah setiap nomor dan tidak memadatkan semua nomor dalam satu paragraf.
Contoh yang diinginkan untuk field "penanganan":
1. Langkah pertama
2. Langkah kedua
3. Langkah ketiga

Jangan membuat nomor seperti "1. langkah pertama 2. langkah kedua" dalam satu paragraf.
Jawaban HARUS sesuai dengan schema JSON yang diberikan.
'''

# ─── Models ────────────────────────────────────────────────────────────────────

class AuthVerifyResponse(BaseModel):
    uid: str
    email: str
    message: str

class ScanCheckResponse(BaseModel):
    allowed: bool
    scan_count: int
    is_premium: bool
    message: str

class EmailPasswordRequest(BaseModel):
    email: str
    password: str

class UpdateProfileRequest(BaseModel):
    display_name: str

class CreatePaymentRequest(BaseModel):
    plan: str  # "monthly" or "yearly"

class PlantCreateRequest(BaseModel):
    plant_type: str
    planting_date: datetime.date
    latitude: float
    longitude: float
    elevation: float
    farmer_name: str
    land_area_m2: float

class PlantUpdateRequest(BaseModel):
    plant_type: str | None = None
    planting_date: datetime.date | None = None
    latitude: float | None = None
    longitude: float | None = None
    elevation: float | None = None
    farmer_name: str | None = None
    land_area_m2: float | None = None

class PlantActivityRequest(BaseModel):
    date: datetime.date
    activity: str

# ─── Auth Helpers ──────────────────────────────────────────────────────────────

def get_current_user_uid(authorization: str = Header(None)):
    if not authorization or not authorization.startswith("Bearer "):
        raise HTTPException(status_code=401, detail="Invalid authorization header")
    token = authorization.split("Bearer ")[1]
    try:
        decoded_token = auth.verify_id_token(token)
        return decoded_token['uid']
    except Exception as e:
        raise HTTPException(status_code=401, detail=f"Invalid Firebase ID token: {str(e)}")

# ─── DOKU Helper ───────────────────────────────────────────────────────────────

def _doku_signature(request_id: str, request_timestamp: str, request_body: str) -> str:
    digest = base64.b64encode(
        hashlib.sha256(request_body.encode()).digest()
    ).decode()
    component = f"Client-Id:{DOKU_CLIENT_ID}\nRequest-Id:{request_id}\nRequest-Timestamp:{request_timestamp}\nRequest-Target:/checkout/v1/payment\nDigest:{digest}"
    signature = base64.b64encode(
        hmac.new(DOKU_SECRET_KEY.encode(), component.encode(), hashlib.sha256).digest()
    ).decode()
    return f"HMACSHA256={signature}"


def _doku_status_signature(request_id: str, request_timestamp: str, request_target: str) -> str:
    component = (
        f"Client-Id:{DOKU_CLIENT_ID}\n"
        f"Request-Id:{request_id}\n"
        f"Request-Timestamp:{request_timestamp}\n"
        f"Request-Target:{request_target}"
    )
    signature = base64.b64encode(
        hmac.new(DOKU_SECRET_KEY.encode(), component.encode(), hashlib.sha256).digest()
    ).decode()
    return f"HMACSHA256={signature}"


def _get_doku_notification_url() -> str:
    if not DOKU_NOTIFY_URL:
        raise ValueError("DOKU_NOTIFY_URL is not configured")

    parsed = urlparse(DOKU_NOTIFY_URL.strip())
    if parsed.path in ("", "/"):
        parsed = parsed._replace(path="/payment/notify")
        return urlunparse(parsed)
    return DOKU_NOTIFY_URL.strip()


def _normalize_gemini_json_output(text: str) -> str:
    cleaned = text.strip()

    if cleaned.startswith("```"):
        # Remove code fences like ```json ... ```
        fence_start = cleaned.find("\n")
        if fence_start != -1:
            cleaned = cleaned[fence_start + 1 :].rstrip("`\n ")

    first_brace = cleaned.find("{")
    last_brace = cleaned.rfind("}")
    if first_brace != -1 and last_brace != -1 and first_brace < last_brace:
        cleaned = cleaned[first_brace:last_brace + 1]

    # Escape raw newlines and carriage returns inside JSON strings
    string_pattern = re.compile(r'"(?:[^"\\]|\\.)*"', re.DOTALL)
    cleaned = string_pattern.sub(lambda m: m.group(0).replace("\n", "\\n").replace("\r", "\\r"), cleaned)

    # Remove trailing commas before object/array closes
    cleaned = re.sub(r',\s*(?=[}\]])', '', cleaned)

    return cleaned

PLANT_MASTER: Dict[str, Dict[str, Any]] = {
    'padi': {
        'label': 'Padi Sawah',
        'scientific_name': 'Oryza sativa',
        'elevation_min': 0,
        'elevation_max': 600,
        'season_preference': 'Musim Hujan',
        'productivity_kg_per_m2': 0.6,
        'yield_note': 'Estimasi ini adalah total potensi panen gabah kering setelah seluruh masa panen.',
        'phases': [
            {
                'name': 'Persemaian dan Vegetatif Awal',
                'start_day': 1,
                'end_day': 40,
                'instruction': 'Siapkan persemaian dengan benih unggul, jaga kelembapan tanah, dan lakukan pemupukan dasar sesuai kebutuhan tanah.',
            },
            {
                'name': 'Vegetatif Lanjut',
                'start_day': 41,
                'end_day': 70,
                'instruction': 'Pertahankan kedalaman air yang konsisten, kontrol gulma, dan berikan pupuk nitrogen tambahan saat tanaman memasuki fase aktif.',
            },
            {
                'name': 'Generatif dan Pembentukan Malai',
                'start_day': 71,
                'end_day': 95,
                'instruction': 'Pantau pembentukan malai dan pemanjangan batang, serta rawat dari hama wereng dan penyakit blas.',
            },
            {
                'name': 'Pematangan dan Panen',
                'start_day': 96,
                'end_day': 120,
                'instruction': 'Kurangi pasokan air sebelum panen, cek kadar air bulir, dan panen saat malai sudah kuning keemasan.',
            },
        ],
    },
    'jagung': {
        'label': 'Jagung',
        'scientific_name': 'Zea mays',
        'elevation_min': 0,
        'elevation_max': 800,
        'season_preference': 'Musim Kemarau',
        'productivity_kg_per_m2': 0.5,
        'yield_note': 'Estimasi ini adalah potensi total panen tongkol jagung setelah pengeringan.',
        'phases': [
            {
                'name': 'Perkecambahan dan Tanam',
                'start_day': 1,
                'end_day': 18,
                'instruction': 'Pastikan tanah gembur, bibit ditanam pada kedalaman ideal, dan jaga kelembapan awal untuk perkecambahan seragam.',
            },
            {
                'name': 'Vegetatif Cepat',
                'start_day': 19,
                'end_day': 45,
                'instruction': 'Berikan pemupukan nitrogen dan pertahankan drainase baik agar tanaman mampu membentuk batang dan daun yang kuat.',
            },
            {
                'name': 'Pembungaan dan Penyerbukan',
                'start_day': 46,
                'end_day': 70,
                'instruction': 'Pastikan tanaman menerima sinar matahari penuh, dan lindungi dari hujan deras saat massa serbuk sari jatuh.',
            },
            {
                'name': 'Pengisian Tongkol dan Panen',
                'start_day': 71,
                'end_day': 105,
                'instruction': 'Biarkan tongkol matang hingga kulit luarnya kering, cek lapisan hitam di dasar biji, dan panen saat kadar air turun.',
            },
        ],
    },
    'cabai': {
        'label': 'Cabai Merah Besar',
        'scientific_name': 'Capsicum annuum',
        'elevation_min': 0,
        'elevation_max': 1200,
        'season_preference': 'Musim Kemarau',
        'productivity_kg_per_m2': 1.1,
        'yield_note': 'Estimasi ini adalah potensi total panen cabai dari deret panen selama tanaman produktif.',
        'phases': [
            {
                'name': 'Persemaian dan Pindah Tanam',
                'start_day': 1,
                'end_day': 25,
                'instruction': 'Lakukan persemaian di polybag, tanam bibit saat akar sudah kuat, dan beri naungan ringan sampai adaptasi.',
            },
            {
                'name': 'Vegetatif dan Penjaringan',
                'start_day': 26,
                'end_day': 55,
                'instruction': 'Jaga kelembapan moderat, lakukan pemupukan berimbang, dan pisahkan tanaman jika terlalu rapat.',
            },
            {
                'name': 'Berbunga Baru Berbuah',
                'start_day': 56,
                'end_day': 95,
                'instruction': 'Pastikan tanaman tetap sehat selama pembentukan bunga, gunakan mulsa, dan kendalikan hama trips atau kutu putih.',
            },
            {
                'name': 'Panen dan Perawatan Lanjutan',
                'start_day': 96,
                'end_day': 140,
                'instruction': 'Panen buah matang secara berkala setiap 3-5 hari, terus rawat tanaman untuk produksi berikutnya.',
            },
        ],
    },
    'kentang': {
        'label': 'Kentang',
        'scientific_name': 'Solanum tuberosum',
        'elevation_min': 1000,
        'elevation_max': 2000,
        'season_preference': 'Musim Kemarau',
        'productivity_kg_per_m2': 1.75,
        'yield_note': 'Estimasi ini adalah potensi panen umbi dari seluruh luas lahan yang dimasukkan.',
        'phases': [
            {
                'name': 'Tunas dan Vegetatif Awal',
                'start_day': 1,
                'end_day': 25,
                'instruction': 'Jaga suhu sejuk dan drainase baik, serta biarkan mata tunas berkembang sebelum menimbun tanah.',
            },
            {
                'name': 'Pembentukan Akar dan Daun',
                'start_day': 26,
                'end_day': 50,
                'instruction': 'Pertegas alur irigasi, berikan nutrisi fosfor-potassium, dan lindungi dari kelembapan berlebih.',
            },
            {
                'name': 'Inisiasi Umbi',
                'start_day': 51,
                'end_day': 75,
                'instruction': 'Perkuat aliran udara di pangkalan tanaman, kurangi pasokan air sedikit demi sedikit, dan biarkan umbi mulai berkembang.',
            },
            {
                'name': 'Pengisian Umbi dan Panen',
                'start_day': 76,
                'end_day': 110,
                'instruction': 'Pantau proses pengisian umbi, biarkan daun mulai menguning sebelum panen untuk hasil umbi maksimal.',
            },
        ],
    },
    'bawang_merah': {
        'label': 'Bawang Merah',
        'scientific_name': 'Allium cepa',
        'elevation_min': 0,
        'elevation_max': 700,
        'season_preference': 'Musim Kemarau',
        'productivity_kg_per_m2': 0.8,
        'yield_note': 'Estimasi ini adalah potensi panen umbi bawang merah setelah masa pengeringan ringan.',
        'phases': [
            {
                'name': 'Penanaman dan Aklimatisasi',
                'start_day': 1,
                'end_day': 20,
                'instruction': 'Tanam benih atau umbi pada bedengan gembur, jaga jarak tanam, dan pastikan kelembapan tetap stabil.',
            },
            {
                'name': 'Vegetatif dan Pembentukan Batang',
                'start_day': 21,
                'end_day': 45,
                'instruction': 'Berikan pupuk nitrogen moderat, jaga pertumbuhan daun, dan rawat dari serangan thrips atau penyakit layu.',
            },
            {
                'name': 'Pembentukan Umbi',
                'start_day': 46,
                'end_day': 75,
                'instruction': 'Kurangi penyiraman pada malam hari, beri pupuk kalium, dan pastikan umbi mulai membesar sebelum panen.',
            },
            {
                'name': 'Pematangan dan Panen',
                'start_day': 76,
                'end_day': 110,
                'instruction': 'Biarkan daun menguning, angkat umbi dengan hati-hati, dan jemur singkat sebelum penyimpanan.',
            },
        ],
    },
    'tomat': {
        'label': 'Tomat',
        'scientific_name': 'Solanum lycopersicum',
        'elevation_min': 0,
        'elevation_max': 1200,
        'season_preference': 'Musim Kemarau',
        'productivity_kg_per_m2': 1.4,
        'yield_note': 'Estimasi ini adalah potensi panen buah tomat matang dari satu kali masa produksi.',
        'phases': [
            {
                'name': 'Persemaian dan Penanaman',
                'start_day': 1,
                'end_day': 25,
                'instruction': 'Mulai dari persemaian sehat, pindahkan ke lahan setelah dua daun sejati terbentuk, dan jaga kelembapan awal.',
            },
            {
                'name': 'Vegetatif dan Pemeliharaan',
                'start_day': 26,
                'end_day': 55,
                'instruction': 'Kembangkan tajuk dan akar dengan pupuk lengkap, serta jaga sirkulasi udara untuk mencegah penyakit jamur.',
            },
            {
                'name': 'Pembungaan dan Pembuahan',
                'start_day': 56,
                'end_day': 85,
                'instruction': 'Pastikan bunga terpolinasi, dan gunakan naungan ringan saat cuaca ekstrem agar buah tidak pecah.',
            },
            {
                'name': 'Panen dan Produktivitas',
                'start_day': 86,
                'end_day': 120,
                'instruction': 'Panen buah merah matang secara berkala, dan terus support tanaman agar masih menghasilkan buah berikutnya.',
            },
        ],
    },
}


def _determine_season(planting_date: datetime.date) -> str:
    if planting_date.month in {10, 11, 12, 1, 2, 3}:
        return 'Musim Hujan'
    return 'Musim Kemarau'


def _calculate_growth_adjustment(plant_type: str, elevation: float, season: str) -> int:
    plant = PLANT_MASTER.get(plant_type)
    if not plant:
        return 0

    adjustment = 0
    min_elev = plant['elevation_min']
    max_elev = plant['elevation_max']

    if elevation > max_elev:
        adjustment += int((elevation - max_elev) / 100 * 2) + 2
    elif elevation < min_elev:
        adjustment += int((min_elev - elevation) / 100 * 2) + 2

    if plant_type == 'padi' and season == 'Musim Kemarau':
        adjustment += 10
    if plant_type == 'jagung' and season == 'Musim Hujan':
        adjustment += 5
    if plant_type == 'cabai' and season == 'Musim Hujan':
        adjustment += 8
    if plant_type == 'kentang' and season == 'Musim Hujan':
        adjustment += 12
    if plant_type == 'bawang_merah' and season == 'Musim Hujan':
        adjustment += 6
    if plant_type == 'tomat' and season == 'Musim Hujan':
        adjustment += 7

    return adjustment


def _build_growth_phases(plant_type: str, planting_date: datetime.date, adjustment_days: int) -> list[Dict[str, Any]]:
    plant = PLANT_MASTER.get(plant_type)
    if not plant:
        return []

    phases = []
    for phase in plant['phases']:
        start_day = phase['start_day']
        end_day = phase['end_day']
        actual_end_day = end_day + adjustment_days if start_day > 1 else end_day
        start_date = planting_date + datetime.timedelta(days=start_day - 1)
        end_date = planting_date + datetime.timedelta(days=actual_end_day - 1)

        phases.append({
            'name': phase['name'],
            'start_day': start_day,
            'end_day': actual_end_day,
            'start_date': start_date.isoformat(),
            'end_date': end_date.isoformat(),
            'instruction': phase['instruction'],
        })

    return phases


def _estimate_yield(plant_type: str, land_area_m2: float) -> Dict[str, Any]:
    plant = PLANT_MASTER.get(plant_type, {})
    productivity = float(plant.get('productivity_kg_per_m2', 0.0))
    yield_kg = round(land_area_m2 * productivity, 2)
    yield_ton = round(yield_kg / 1000, 3)
    return {
        'productivity_kg_per_m2': productivity,
        'estimated_yield_kg': yield_kg,
        'estimated_yield_ton': yield_ton,
        'estimated_yield_summary': f'{yield_kg} kg ({yield_ton} ton)',
        'yield_note': plant.get('yield_note', ''),
    }


def _plant_is_completed(phases: list[Dict[str, Any]]) -> bool:
    if not phases:
        return False
    try:
        last_end = datetime.date.fromisoformat(phases[-1]['end_date'])
        return datetime.date.today() > last_end
    except Exception:
        return False




def _upgrade_user_to_premium(uid: str, plan: str, order_id: str):
    if plan not in PLANS:
        raise ValueError("Unknown plan for premium upgrade")
    days = PLANS[plan]["days"]
    subscription_end = datetime.datetime.now() + datetime.timedelta(days=days)
    firebase_config.db.collection("users").document(uid).set({
        "is_premium": True,
        "subscription_plan": plan,
        "subscription_end_date": subscription_end.isoformat(),
        "last_payment_order_id": order_id,
    }, merge=True)
    return subscription_end


async def _fetch_doku_order_status(order_id: str):
    request_id = str(uuid.uuid4())
    request_timestamp = datetime.datetime.utcnow().strftime("%Y-%m-%dT%H:%M:%SZ")
    request_target = f"/orders/v1/status/{order_id}"
    signature = _doku_status_signature(request_id, request_timestamp, request_target)

    headers = {
        "Client-Id": DOKU_CLIENT_ID,
        "Request-Id": request_id,
        "Request-Timestamp": request_timestamp,
        "Signature": signature,
        "Content-Type": "application/json",
    }

    async with httpx.AsyncClient() as client:
        resp = await client.get(f"{DOKU_BASE_URL}{request_target}", headers=headers, timeout=30.0)
        if resp.status_code != 200:
            print(f"DOKU status check error: {resp.status_code} - {resp.text}")
            return None
        return resp.json()


def _get_user_premium_status(uid: str):
    """Returns (is_premium, scan_count) from Firestore."""
    db = firebase_config.db
    user_doc = db.collection("users").document(uid).get()
    if not user_doc.exists:
        return False, 0
    data = user_doc.to_dict()
    
    # Check premium subscription
    is_premium = False
    sub_end_str = data.get("subscription_end_date")
    if sub_end_str:
        try:
            sub_end = datetime.datetime.fromisoformat(sub_end_str)
            is_premium = sub_end > datetime.datetime.now()
        except Exception:
            pass
    
    # Check weekly scan count
    scan_count = data.get("scan_count", 0)
    last_scan_str = data.get("last_scan_date")
    if last_scan_str:
        try:
            last_scan = datetime.datetime.fromisoformat(last_scan_str)
            current = datetime.datetime.now()
            start_of_week = current - datetime.timedelta(days=current.weekday())
            start_of_week = start_of_week.replace(hour=0, minute=0, second=0, microsecond=0)
            if last_scan < start_of_week:
                scan_count = 0
        except Exception:
            pass
    
    return is_premium, scan_count

# ─── General Endpoints ─────────────────────────────────────────────────────────

@app.get("/")
def read_root():
    return {"status": "ok", "message": "AgriGrow Backend is running"}

# ─── Auth Endpoints ────────────────────────────────────────────────────────────

@app.post("/auth/register")
def register_user(req: EmailPasswordRequest):
    try:
        user = auth.create_user(email=req.email, password=req.password)
        return {"message": "User created successfully", "uid": user.uid}
    except Exception as e:
        raise HTTPException(status_code=400, detail=str(e))

@app.post("/auth/login")
async def login_user(req: EmailPasswordRequest):
    if not FIREBASE_API_KEY:
        raise HTTPException(status_code=500, detail="FIREBASE_API_KEY not configured")
    url = f"https://identitytoolkit.googleapis.com/v1/accounts:signInWithPassword?key={FIREBASE_API_KEY}"
    async with httpx.AsyncClient() as client:
        resp = await client.post(url, json={"email": req.email, "password": req.password, "returnSecureToken": True})
        data = resp.json()
        if "error" in data:
            raise HTTPException(status_code=400, detail=data["error"]["message"])
        return {"message": "Login successful", "idToken": data["idToken"], "email": data["email"], "uid": data["localId"]}

@app.post("/auth/verify", response_model=AuthVerifyResponse)
def verify_auth(uid: str = Depends(get_current_user_uid)):
    try:
        user_record = auth.get_user(uid)
        return AuthVerifyResponse(uid=uid, email=user_record.email or "", message="User authenticated successfully")
    except Exception as e:
        raise HTTPException(status_code=500, detail=f"Error fetching user: {str(e)}")

@app.post("/user/update-profile")
def update_profile(req: UpdateProfileRequest, uid: str = Depends(get_current_user_uid)):
    try:
        auth.update_user(uid, display_name=req.display_name)
        firebase_config.db.collection("users").document(uid).set({"display_name": req.display_name}, merge=True)
        return {"message": "Profil berhasil diperbarui"}
    except Exception as e:
        raise HTTPException(status_code=500, detail=f"Gagal memperbarui profil: {str(e)}")

# ─── User Status ───────────────────────────────────────────────────────────────

@app.get("/user/status")
def get_user_status(uid: str = Depends(get_current_user_uid)):
    try:
        is_premium, scan_count = _get_user_premium_status(uid)
        db = firebase_config.db
        user_data = db.collection("users").document(uid).get().to_dict() or {}
        user_record = auth.get_user(uid)
        return {
            "is_premium": is_premium,
            "scan_count": scan_count,
            "subscription_end_date": user_data.get("subscription_end_date"),
            "subscription_plan": user_data.get("subscription_plan"),
            "display_name": user_record.display_name or "",
            "email": user_record.email or "",
        }
    except Exception as e:
        raise HTTPException(status_code=500, detail=str(e))

# ─── Scan Endpoints ────────────────────────────────────────────────────────────

@app.post("/scan/check-limit", response_model=ScanCheckResponse)
def check_scan_limit(uid: str = Depends(get_current_user_uid)):
    try:
        is_premium, scan_count = _get_user_premium_status(uid)
        if is_premium:
            return ScanCheckResponse(allowed=True, scan_count=scan_count, is_premium=True, message="Premium user — unlimited scans")
        if scan_count >= 100:
            return ScanCheckResponse(allowed=False, scan_count=scan_count, is_premium=False, message="Weekly limit reached")
        return ScanCheckResponse(allowed=True, scan_count=scan_count, is_premium=False, message="Scan allowed")
    except Exception as e:
        raise HTTPException(status_code=500, detail=f"Database error: {str(e)}")

@app.post("/scan/analyze")
async def analyze_scan(
    file: UploadFile = File(...),
    uid: str = Depends(get_current_user_uid)
):
    if not GEMINI_API_KEY:
        raise HTTPException(status_code=500, detail="GEMINI_API_KEY is not set on the backend")

    is_premium, scan_count = _get_user_premium_status(uid)

    if not is_premium and scan_count >= 100:
        raise HTTPException(status_code=403, detail="Free plan weekly limit exceeded")

    # Call Gemini
    try:
        contents = await file.read()
        base64_image = base64.b64encode(contents).decode('utf-8')

        mime_type = file.content_type or "image/jpeg"
        if mime_type == "application/octet-stream" or not mime_type.startswith("image/"):
            filename = file.filename or "image.jpg"
            ext = filename.lower().rsplit(".", 1)[-1] if "." in filename else "jpg"
            mime_map = {"jpg": "image/jpeg", "jpeg": "image/jpeg", "png": "image/png", "webp": "image/webp"}
            mime_type = mime_map.get(ext, "image/jpeg")

        url = f"https://generativelanguage.googleapis.com/v1beta/models/{GEMINI_MODEL}:generateContent?key={GEMINI_API_KEY}"
        payload = {
            "contents": [{"parts": [{"text": PROMPT}, {"inline_data": {"mime_type": mime_type, "data": base64_image}}]}],
            "generationConfig": {
                "temperature": 0.2,
                "maxOutputTokens": 2500,
                "responseMimeType": "application/json",
                "responseSchema": {
                    "type": "OBJECT",
                    "properties": {
                        "nama_tumbuhan": {"type": "STRING"},
                        "kondisi": {"type": "STRING"},
                        "deskripsi_penyebab": {"type": "STRING"},
                        "penanganan": {"type": "STRING"},
                        "zat_aktif": {"type": "STRING"},
                        "rekomendasi_obat": {"type": "ARRAY", "items": {"type": "STRING"}}
                    },
                    "required": ["nama_tumbuhan", "kondisi", "deskripsi_penyebab", "penanganan", "zat_aktif", "rekomendasi_obat"]
                }
            }
        }

        async with httpx.AsyncClient() as client:
            resp = await client.post(url, headers={"Content-Type": "application/json"}, json=payload, timeout=60.0)
            if resp.status_code != 200:
                print(f"Gemini API error: {resp.status_code} - {resp.text}")
                raise HTTPException(status_code=resp.status_code, detail=f"Gemini API error: {resp.text}")
            resp_data = resp.json()
            candidates = resp_data.get("candidates", [])
            if not candidates:
                raise HTTPException(status_code=500, detail="No candidates returned from Gemini")
            text = candidates[0].get("content", {}).get("parts", [])[0].get("text", "")
            if not text:
                raise HTTPException(status_code=500, detail="No text extracted from Gemini response")

            try:
                json_result = json.loads(text)
            except json.JSONDecodeError as decode_error:
                cleaned_text = _normalize_gemini_json_output(text)
                try:
                    json_result = json.loads(cleaned_text)
                except json.JSONDecodeError:
                    print("Gemini output could not be decoded as JSON:\n", text)
                    print("Cleaned Gemini JSON text:\n", cleaned_text)
                    raise HTTPException(
                        status_code=500,
                        detail=(
                            f"Gemini invalid JSON output. Original error: {decode_error.msg} "
                            f"at line {decode_error.lineno} column {decode_error.colno}"
                        )
                    )

    except HTTPException:
        raise
    except Exception as e:
        print(f"Gemini processing exception: {type(e).__name__}: {str(e)}")
        raise HTTPException(status_code=500, detail=f"Gemini processing error: {str(e)}")

    # Increment scan count for all successful scans so usage is recorded.
    current_date = datetime.datetime.now()
    firebase_config.db.collection("users").document(uid).set(
        {"scan_count": scan_count + 1, "last_scan_date": current_date.isoformat()},
        merge=True
    )

    return json_result

@app.post("/plants/{plant_id}/activity_logs")
async def add_activity_log(plant_id: str, req: PlantActivityRequest, uid: str = Depends(get_current_user_uid)):
    plant_ref = firebase_config.db.collection('users').document(uid).collection('plants').document(plant_id)
    if not plant_ref.get().exists:
        raise HTTPException(status_code=404, detail='Plant not found')

    activity_doc = {
        'entry_date': datetime.datetime.combine(req.date, datetime.time.min),
        'activity': req.activity.strip(),
        'created_at': datetime.datetime.now(),
    }

    try:
        log_ref = plant_ref.collection('activity_logs').document()
        log_ref.set(activity_doc)
        return {'id': log_ref.id, **activity_doc}
    except Exception as e:
        raise HTTPException(status_code=500, detail=f'Failed to save activity log: {str(e)}')

@app.post("/plants")
def create_plant_schedule(req: PlantCreateRequest, uid: str = Depends(get_current_user_uid)):
    plant_type = req.plant_type.lower().strip()
    if plant_type not in PLANT_MASTER:
        raise HTTPException(status_code=400, detail="Unsupported plant type")
    if not req.farmer_name.strip():
        raise HTTPException(status_code=400, detail="Nama petani/kelompok tani wajib diisi")
    if req.land_area_m2 <= 0:
        raise HTTPException(status_code=400, detail="Luas lahan harus lebih besar dari 0")

    season = _determine_season(req.planting_date)
    adjustment_days = _calculate_growth_adjustment(plant_type, req.elevation, season)
    phases = _build_growth_phases(plant_type, req.planting_date, adjustment_days)
    yield_info = _estimate_yield(plant_type, req.land_area_m2)
    status = 'completed' if _plant_is_completed(phases) else 'active'
    completed_at = datetime.datetime.now() if status == 'completed' else None

    plant_doc = {
        'plant_type': plant_type,
        'label': PLANT_MASTER[plant_type]['label'],
        'scientific_name': PLANT_MASTER[plant_type]['scientific_name'],
        'farmer_name': req.farmer_name.strip(),
        'land_area_m2': req.land_area_m2,
        'productivity_kg_per_m2': yield_info['productivity_kg_per_m2'],
        'estimated_yield_kg': yield_info['estimated_yield_kg'],
        'estimated_yield_ton': yield_info['estimated_yield_ton'],
        'estimated_yield_summary': yield_info['estimated_yield_summary'],
        'yield_note': yield_info['yield_note'],
        'planted_at': datetime.datetime.combine(req.planting_date, datetime.time.min),
        'latitude': req.latitude,
        'longitude': req.longitude,
        'elevation': req.elevation,
        'season': season,
        'elevation_adjustment_days': adjustment_days,
        'phases': phases,
        'status': status,
        'completed_at': completed_at,
        'created_at': datetime.datetime.now(),
    }

    try:
        doc_ref = firebase_config.db.collection('users').document(uid).collection('plants').document()
        doc_ref.set(plant_doc)
        return {'id': doc_ref.id, **plant_doc}
    except Exception as e:
        raise HTTPException(status_code=500, detail=f'Failed to save plant schedule: {str(e)}')

@app.patch('/plants/{plant_id}')
def update_plant_schedule(plant_id: str, req: PlantUpdateRequest, uid: str = Depends(get_current_user_uid)):
    plant_ref = firebase_config.db.collection('users').document(uid).collection('plants').document(plant_id)
    plant_doc = plant_ref.get()
    if not plant_doc.exists:
        raise HTTPException(status_code=404, detail='Plant not found')

    current_data = plant_doc.to_dict() or {}
    updated_fields: Dict[str, Any] = {}

    if req.plant_type is not None:
        plant_type = req.plant_type.lower().strip()
        if plant_type not in PLANT_MASTER:
            raise HTTPException(status_code=400, detail='Unsupported plant type')
        updated_fields['plant_type'] = plant_type
        updated_fields['label'] = PLANT_MASTER[plant_type]['label']
        updated_fields['scientific_name'] = PLANT_MASTER[plant_type]['scientific_name']
    else:
        plant_type = current_data.get('plant_type')

    if req.farmer_name is not None:
        if not req.farmer_name.strip():
            raise HTTPException(status_code=400, detail='Nama petani/kelompok tani wajib diisi')
        updated_fields['farmer_name'] = req.farmer_name.strip()

    if req.land_area_m2 is not None:
        if req.land_area_m2 <= 0:
            raise HTTPException(status_code=400, detail='Luas lahan harus lebih besar dari 0')
        updated_fields['land_area_m2'] = req.land_area_m2

    if req.latitude is not None:
        updated_fields['latitude'] = req.latitude
    if req.longitude is not None:
        updated_fields['longitude'] = req.longitude
    if req.elevation is not None:
        updated_fields['elevation'] = req.elevation

    if req.planting_date is not None:
        updated_fields['planted_at'] = datetime.datetime.combine(req.planting_date, datetime.time.min)

    # Recalculate phases and yield if any core input changed
    if any(field in updated_fields for field in ['plant_type', 'planted_at', 'elevation', 'land_area_m2']):
        effective_plant_type = plant_type
        effective_date = (updated_fields.get('planted_at') or current_data.get('planted_at'))
        effective_elevation = updated_fields.get('elevation', current_data.get('elevation', 0.0))
        effective_land_area = updated_fields.get('land_area_m2', current_data.get('land_area_m2', 0.0))

        if isinstance(effective_date, datetime.datetime):
            effective_date = effective_date.date()
        elif isinstance(effective_date, str):
            effective_date = datetime.date.fromisoformat(effective_date)

        season = _determine_season(effective_date)
        adjustment_days = _calculate_growth_adjustment(effective_plant_type, float(effective_elevation), season)
        phases = _build_growth_phases(effective_plant_type, effective_date, adjustment_days)
        yield_info = _estimate_yield(effective_plant_type, float(effective_land_area))

        updated_fields.update({
            'season': season,
            'elevation_adjustment_days': adjustment_days,
            'phases': phases,
            'productivity_kg_per_m2': yield_info['productivity_kg_per_m2'],
            'estimated_yield_kg': yield_info['estimated_yield_kg'],
            'estimated_yield_ton': yield_info['estimated_yield_ton'],
            'estimated_yield_summary': yield_info['estimated_yield_summary'],
            'yield_note': yield_info['yield_note'],
        })

        updated_fields['status'] = 'completed' if _plant_is_completed(phases) else 'active'
        if updated_fields['status'] == 'completed':
            updated_fields['completed_at'] = datetime.datetime.now()
        else:
            updated_fields['completed_at'] = None

    updated_fields['updated_at'] = datetime.datetime.now()

    try:
        plant_ref.set(updated_fields, merge=True)
        return {'id': plant_id, **updated_fields}
    except Exception as e:
        raise HTTPException(status_code=500, detail=f'Failed to update plant schedule: {str(e)}')

@app.delete('/plants/{plant_id}')
def delete_plant_schedule(plant_id: str, uid: str = Depends(get_current_user_uid)):
    plant_ref = firebase_config.db.collection('users').document(uid).collection('plants').document(plant_id)
    if not plant_ref.get().exists:
        raise HTTPException(status_code=404, detail='Plant not found')

    try:
        for collection in plant_ref.collections():
            for doc in collection.stream():
                doc.reference.delete()
        plant_ref.delete()
        return {'success': True, 'message': 'Plant entry deleted'}
    except Exception as e:
        raise HTTPException(status_code=500, detail=f'Failed to delete plant schedule: {str(e)}')

# ─── Payment Endpoints (DOKU) ──────────────────────────────────────────────────

@app.post("/payment/create")
async def create_payment(req: CreatePaymentRequest, uid: str = Depends(get_current_user_uid)):
    plan = req.plan.lower()
    if plan not in PLANS:
        raise HTTPException(status_code=400, detail="Invalid plan. Use 'monthly' or 'yearly'.")

    plan_info = PLANS[plan]
    order_id = f"AGRIGROW-{uid[:8].upper()}-{uuid.uuid4().hex[:8].upper()}"
    request_id = str(uuid.uuid4())
    request_timestamp = datetime.datetime.utcnow().strftime("%Y-%m-%dT%H:%M:%SZ")

    user_record = auth.get_user(uid)
    user_email = user_record.email or "user@agrigrow.com"

    notification_url = _get_doku_notification_url()
    body = {
        "order": {
            "invoice_number": order_id,
            "line_items": [{"name": plan_info["name"], "price": plan_info["amount"], "quantity": 1}],
            "amount": plan_info["amount"],
            "currency": "IDR",
            "callback_url": "agrigrow://payment-success",
            "auto_redirect": True
        },
        "payment": {
            "payment_due_date": 60
        },
        "customer": {
            "id": uid,
            "email": user_email,
            "name": user_email.split("@")[0]
        },
        "notification_urls": [{"url": notification_url, "type": "json"}]
    }

    body_str = json.dumps(body, separators=(',', ':'))
    signature = _doku_signature(request_id, request_timestamp, body_str)

    headers = {
        "Client-Id": DOKU_CLIENT_ID,
        "Request-Id": request_id,
        "Request-Timestamp": request_timestamp,
        "Signature": signature,
        "Content-Type": "application/json"
    }

    try:
        async with httpx.AsyncClient() as client:
            resp = await client.post(f"{DOKU_BASE_URL}/checkout/v1/payment", headers=headers, content=body_str, timeout=30.0)
            data = resp.json()
            if resp.status_code != 200:
                print(f"DOKU API error: {resp.status_code} - {resp.text}")
                raise HTTPException(status_code=resp.status_code, detail=f"DOKU error: {data}")

        payment_url = data.get("response", {}).get("payment", {}).get("url") or data.get("payment", {}).get("url", "")
        
        # Store pending order in Firestore
        firebase_config.db.collection("orders").document(order_id).set({
            "uid": uid,
            "plan": plan,
            "amount": plan_info["amount"],
            "status": "pending",
            "created_at": datetime.datetime.now().isoformat()
        })

        return {"order_id": order_id, "payment_url": payment_url, "amount": plan_info["amount"], "plan": plan}

    except HTTPException:
        raise
    except Exception as e:
        raise HTTPException(status_code=500, detail=f"Payment creation error: {str(e)}")

@app.post("/payment/notify")
async def payment_notify(request: Request):
    """Webhook called by DOKU after payment is completed."""
    try:
        body = await request.json()
        print(f"DOKU Notification received: {body}")

        # Extract order info from notification
        order_info = body.get("order", {})
        invoice_number = order_info.get("invoice_number", "")
        status = body.get("transaction", {}).get("status", "").upper()

        order_ref = firebase_config.db.collection("orders").document(invoice_number)
        order_doc = order_ref.get()
        if not order_doc.exists:
            return JSONResponse({"status": "error", "reason": "Order not found"})

        if status == "SUCCESS":
            order_data = order_doc.to_dict()
            uid = order_data["uid"]
            plan = order_data["plan"]
            subscription_end = _upgrade_user_to_premium(uid, plan, invoice_number)
            order_ref.update({"status": "paid", "paid_at": datetime.datetime.now().isoformat()})
            print(f"✅ User {uid} upgraded to Premium ({plan}) until {subscription_end.isoformat()}")
            return JSONResponse({"status": "ok"})

        if status in {"FAILED", "EXPIRED", "TIMEOUT", "REFUNDED"}:
            order_ref.update({"status": status.lower(), "updated_at": datetime.datetime.now().isoformat()})
            return JSONResponse({"status": "ignored", "reason": f"Final non-success status: {status}"})

        return JSONResponse({"status": "ignored", "reason": f"Non-final status: {status}"})

    except Exception as e:
        print(f"Notification error: {str(e)}")
        return JSONResponse({"status": "error", "message": str(e)}, status_code=500)

@app.get("/payment/verify/{order_id}")
async def verify_payment(order_id: str, uid: str = Depends(get_current_user_uid)):
    """Flutter polls this after returning from payment page to check if payment succeeded."""
    try:
        order_ref = firebase_config.db.collection("orders").document(order_id)
        order_doc = order_ref.get()
        if not order_doc.exists:
            raise HTTPException(status_code=404, detail="Order not found")
        order_data = order_doc.to_dict()
        if order_data.get("uid") != uid:
            raise HTTPException(status_code=403, detail="Forbidden")

        current_status = order_data.get("status")
        if current_status == "paid":
            is_premium, _ = _get_user_premium_status(uid)
            return {"order_id": order_id, "status": "paid", "is_premium": is_premium}

        doku_response = await _fetch_doku_order_status(order_id)
        if doku_response is None:
            is_premium, _ = _get_user_premium_status(uid)
            return {"order_id": order_id, "status": current_status or "pending", "is_premium": is_premium}

        transaction_status = doku_response.get("transaction", {}).get("status", "").upper()
        if transaction_status == "SUCCESS":
            plan = order_data["plan"]
            _upgrade_user_to_premium(uid, plan, order_id)
            order_ref.update({"status": "paid", "paid_at": datetime.datetime.now().isoformat()})
            return {"order_id": order_id, "status": "paid", "is_premium": True}

        if transaction_status in {"FAILED", "EXPIRED", "TIMEOUT", "REFUNDED"}:
            order_ref.update({"status": transaction_status.lower(), "updated_at": datetime.datetime.now().isoformat()})
            return {"order_id": order_id, "status": transaction_status.lower(), "is_premium": False}

        is_premium, _ = _get_user_premium_status(uid)
        return {"order_id": order_id, "status": current_status or "pending", "is_premium": is_premium, "doku_status": transaction_status}
    except HTTPException:
        raise
    except Exception as e:
        raise HTTPException(status_code=500, detail=str(e))
