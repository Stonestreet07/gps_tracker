from fastapi import FastAPI, HTTPException, Query, Request
from fastapi.middleware.cors import CORSMiddleware
import psycopg2
import math
from psycopg2.extras import RealDictCursor
from pydantic import BaseModel
from datetime import datetime, timedelta
from typing import Optional

app = FastAPI(
    title="GPS Tracker API",
    description="API REST para el sistema de rastreo vehicular",
    version="1.0.0"
)

import os
from dotenv import load_dotenv

load_dotenv()

# Configurar CORS para permitir que Flutter Web o apps móviles se conecten
app.add_middleware(
    CORSMiddleware,
    allow_origins=["*"],  # Permite cualquier origen (ideal para desarrollo)
    allow_credentials=True,
    allow_methods=["*"],  # Permite todos los métodos (GET, POST, etc.)
    allow_headers=["*"],  # Permite todos los headers
)

# Configuración de la Base de Datos (Soporta Supabase en la nube o PostgreSQL local)
DB_PARAMS = {
    "dbname": os.getenv("DB_NAME", "gps_tracker_db"),
    "user": os.getenv("DB_USER", "postgres"),
    "password": os.getenv("DB_PASSWORD", "admin"),
    "host": os.getenv("DB_HOST", "127.0.0.1"),
    "port": os.getenv("DB_PORT", "5432")
}

def get_db_connection():
    return psycopg2.connect(**DB_PARAMS, cursor_factory=RealDictCursor)

# Modelo para recibir reportes desde el celular por HTTP
class TelemetriaHTTP(BaseModel):
    imei: str
    latitud: float
    longitud: float
    velocidad: Optional[float] = 0.0
    ignicion: Optional[bool] = True

# --- ENDPOINTS ---

@app.get("/")
def read_root():
    return {"status": "ok", "mensaje": "API de GPS Tracker en línea"}

# 1. Registrar reporte por HTTP (Ideal para pruebas con celular / cURL / Postman)
@app.post("/api/telemetria")
def registrar_telemetria(data: TelemetriaHTTP):
    try:
        conn = get_db_connection()
        cursor = conn.cursor()

        # Verificar que el IMEI exista
        cursor.execute("SELECT imei FROM public.dispositivos_gps WHERE imei = %s;", (data.imei,))
        if not cursor.fetchone():
            cursor.close()
            conn.close()
            raise HTTPException(status_code=404, detail=f"El IMEI {data.imei} no está registrado en la BD.")

        # Insertar reporte en la tabla reportes_gps
        query = """
            INSERT INTO public.reportes_gps (gps_imei, latitud, longitud, velocidad, ignicion_encendida, fecha_hora_gps)
            VALUES (%s, %s, %s, %s, %s, %s)
            RETURNING id;
        """
        now = datetime.now()
        cursor.execute(query, (data.imei, data.latitud, data.longitud, data.velocidad, data.ignicion, now))
        reporte_id = cursor.fetchone()["id"]

        # Actualizar última conexión
        cursor.execute("UPDATE public.dispositivos_gps SET ultima_conexion = %s WHERE imei = %s;", (now, data.imei))

        conn.commit()
        cursor.close()
        conn.close()

        return {"status": "success", "reporte_id": reporte_id, "mensaje": "Reporte guardado correctamente"}
    except Exception as e:
        if isinstance(e, HTTPException):
            raise e
        raise HTTPException(status_code=500, detail=str(e))

# 2. Consultar la última ubicación de un IMEI
@app.get("/api/vehiculos/{imei}/ultima-ubicacion")
def obtener_ultima_ubicacion(imei: str):
    try:
        conn = get_db_connection()
        cursor = conn.cursor()

        query = """
            SELECT gps_imei, latitud, longitud, velocidad, ignicion_encendida, fecha_hora_gps, fecha_hora_servidor
            FROM public.reportes_gps
            WHERE gps_imei = %s
            ORDER BY fecha_hora_servidor DESC
            LIMIT 1;
        """
        cursor.execute(query, (imei,))
        resultado = cursor.fetchone()

        cursor.close()
        conn.close()

        if not resultado:
            raise HTTPException(status_code=404, detail="No se encontraron reportes para este IMEI")

        return resultado
    except Exception as e:
        if isinstance(e, HTTPException):
            raise e
        raise HTTPException(status_code=500, detail=str(e))

# Endpoint compatible directamente con Traccar Client
@app.post("/api/telemetria/traccar")
@app.get("/api/telemetria/traccar")
async def recibir_traccar(request: Request):
    try:
        # Obtener datos desde query params (GET) o form data (POST)
        params = dict(request.query_params)

        # Si no hay query params (POST con form data), intentamos leerlos
        if not params:
            try:
                content_type = request.headers.get("content-type", "")
                if "json" in content_type:
                    # Traccar también puede enviar JSON
                    raw = await request.json()
                    if isinstance(raw, dict):
                        params.update(raw)
                    elif isinstance(raw, list) and raw:
                        params.update(raw[0])
                else:
                    # Form data (application/x-www-form-urlencoded) o multipart
                    form_data = await request.form()
                    params = dict(form_data)
            except Exception:
                pass

        # También intentar leer del body en caso de que venga en JSON o xml
        if not params:
            try:
                body_raw = await request.body()
                body_text = body_raw.decode("utf-8") if body_raw else ""
                if "=" in body_text:
                    from urllib.parse import parse_qs
                    parsed = parse_qs(body_text)
                    for k, v in parsed.items():
                        params[k] = v[0] if v else None
            except Exception:
                pass

        imei = params.get("id") or params.get("imei")
        lat = params.get("lat") or params.get("latitude") or params.get("latitud")
        lon = params.get("lon") or params.get("longitude") or params.get("longitud")
        speed = params.get("speed") or params.get("velocidad") or 0.0

        # Si no hay IMEI o si las coordenadas están vacías/None
        if not imei or lat is None or lon is None or str(lat).strip() == "" or str(lon).strip() == "":
            return {"status": "ignored", "mensaje": "Paquete sin coordenadas válidas (ping o GPS buscando señal)"}

        # Convertir a flotantes de forma segura
        latitud = float(lat)
        longitud = float(lon)
        velocidad_kmh = round(float(speed) * 1.852, 2) if speed else 0.0

        conn = get_db_connection()
        cursor = conn.cursor()

        query = """
            INSERT INTO public.reportes_gps (gps_imei, latitud, longitud, velocidad, ignicion_encendida, fecha_hora_gps)
            VALUES (%s, %s, %s, %s, %s, %s)
            RETURNING id;
        """
        now = datetime.now()
        cursor.execute(query, (imei, latitud, longitud, velocidad_kmh, True, now))

        # Actualizar última conexión
        cursor.execute("UPDATE public.dispositivos_gps SET ultima_conexion = %s WHERE imei = %s;", (now, imei))

        conn.commit()
        cursor.close()
        conn.close()

        return {"status": "ok", "mensaje": "Coordenada guardada"}

    except Exception as e:
        # En caso de error inesperado, logueamos sin tumbar el servicio
        return {"status": "error", "detalle": str(e)}

def calcular_distancia_haversine(lat1: float, lon1: float, lat2: float, lon2: float) -> float:
    """Calcula la distancia entre dos puntos geográficos en km."""
    R = 6371.0  # Radio de la Tierra en kilómetros

    dlat = math.radians(lat2 - lat1)
    dlon = math.radians(lon2 - lon1)

    a = (math.sin(dlat / 2) ** 2 +
         math.cos(math.radians(lat1)) * math.cos(math.radians(lat2)) * math.sin(dlon / 2) ** 2)
    c = 2 * math.atan2(math.sqrt(a), math.sqrt(1 - a))

    return R * c

@app.get("/api/vehiculos/{imei}/historial")
def obtener_historial_ruta(
    imei: str,
    fecha_inicio: Optional[str] = Query(None, description="Formato: YYYY-MM-DD HH:MM:SS"),
    fecha_fin: Optional[str] = Query(None, description="Formato: YYYY-MM-DD HH:MM:SS"),
    limite: int = Query(500, ge=1, le=5000)
):
    try:
        conn = get_db_connection()
        cursor = conn.cursor()

        if not fecha_fin:
            fin_dt = datetime.now()
        else:
            fin_dt = datetime.strptime(fecha_fin, "%Y-%m-%d %H:%M:%S")

        if not fecha_inicio:
            inicio_dt = fin_dt - timedelta(days=1)
        else:
            inicio_dt = datetime.strptime(fecha_inicio, "%Y-%m-%d %H:%M:%S")

        query = """
            SELECT latitud, longitud, velocidad, ignicion_encendida, fecha_hora_gps
            FROM public.reportes_gps
            WHERE gps_imei = %s AND fecha_hora_gps BETWEEN %s AND %s
            ORDER BY fecha_hora_gps ASC
            LIMIT %s;
        """
        cursor.execute(query, (imei, inicio_dt, fin_dt, limite))
        filas = cursor.fetchall()

        cursor.close()
        conn.close()

        if not filas:
            return {
                "imei": imei,
                "total_puntos": 0,
                "distancia_total_km": 0.0,
                "velocidad_maxima_kmh": 0.0,
                "velocidad_promedio_kmh": 0.0,
                "puntos": []
            }

        puntos = []
        distancia_total = 0.0
        vel_maxima = 0.0
        suma_velocidades = 0.0

        for f in filas:
            if isinstance(f, dict):
                lat = float(f.get("latitud", 0))
                lon = float(f.get("longitud", 0))
                vel = float(f.get("velocidad", 0)) if f.get("velocidad") else 0.0
                ign = bool(f.get("ignicion_encendida", True))
                fecha = str(f.get("fecha_hora_gps"))
            else:
                lat = float(f[0])
                lon = float(f[1])
                vel = float(f[2]) if f[2] else 0.0
                ign = bool(f[3])
                fecha = str(f[4])

            # Calcular distancia con el punto anterior
            if len(puntos) > 0:
                prev_lat = puntos[-1]["latitud"]
                prev_lon = puntos[-1]["longitud"]
                distancia_total += calcular_distancia_haversine(prev_lat, prev_lon, lat, lon)

            if vel > vel_maxima:
                vel_maxima = vel

            suma_velocidades += vel

            puntos.append({
                "latitud": lat,
                "longitud": lon,
                "velocidad": vel,
                "ignicion": ign,
                "fecha_hora": fecha
            })

        vel_promedio = round(suma_velocidades / len(puntos), 2)

        return {
            "imei": imei,
            "periodo": {
                "inicio": inicio_dt.isoformat(),
                "fin": fin_dt.isoformat()
            },
            "total_puntos": len(puntos),
            "distancia_total_km": round(distancia_total, 3),
            "velocidad_maxima_kmh": round(vel_maxima, 2),
            "velocidad_promedio_kmh": vel_promedio,
            "puntos": puntos
        }

    except Exception as e:
        raise HTTPException(status_code=500, detail=f"Error en backend: {str(e)}")

@app.get("/api/flota/resumen")
def obtener_resumen_flota():
    try:
        conn = get_db_connection()
        cursor = conn.cursor()

        query = """
            SELECT 
                d.imei, 
                d.ultima_conexion,
                r.latitud, 
                r.longitud, 
                r.velocidad, 
                r.ignicion_encendida,
                r.fecha_hora_gps,
                COALESCE(r.rumbo, 0.0) as rumbo
            FROM public.dispositivos_gps d
            LEFT JOIN LATERAL (
                SELECT latitud, longitud, velocidad, ignicion_encendida, fecha_hora_gps, 
                       CASE WHEN EXISTS (
                           SELECT 1 FROM information_schema.columns 
                           WHERE table_name='reportes_gps' AND column_name='rumbo'
                       ) THEN rumbo ELSE 0.0 END as rumbo
                FROM public.reportes_gps
                WHERE gps_imei = d.imei
                ORDER BY fecha_hora_gps DESC
                LIMIT 1
            ) r ON TRUE;
        """
        cursor.execute(query)
        filas = cursor.fetchall()

        cursor.close()
        conn.close()

        flota = []
        ahora = datetime.now()

        for f in filas:
            if isinstance(f, dict):
                imei = f.get("imei")
                ultima_conexion = f.get("ultima_conexion")
                lat = f.get("latitud")
                lon = f.get("longitud")
                vel = f.get("velocidad")
                ign = f.get("ignicion_encendida")
                fecha_gps = f.get("fecha_hora_gps")
                rumbo = f.get("rumbo", 0.0)
            else:
                imei, ultima_conexion, lat, lon, vel, ign, fecha_gps, rumbo = f[0], f[1], f[2], f[3], f[4], f[5], f[6], f[7] if len(f) > 7 else 0.0

            str_conexion = str(ultima_conexion) if ultima_conexion else None
            online = False

            umbral_online = 1800

            if isinstance(ultima_conexion, datetime):
                online = (ahora - ultima_conexion).total_seconds() <= umbral_online
            elif isinstance(ultima_conexion, str) and ultima_conexion.strip():
                try:
                    dt = datetime.fromisoformat(ultima_conexion.replace("Z", ""))
                    online = (ahora - dt).total_seconds() <= umbral_online
                except Exception:
                    online = False

            flota.append({
                "imei": str(imei),
                "online": online,
                "ultima_conexion": str_conexion,
                "ultima_ubicacion": {
                    "latitud": float(lat) if lat is not None and str(lat).replace('.','',1).replace('-','',1).isdigit() else lat,
                    "longitud": float(lon) if lon is not None and str(lon).replace('.','',1).replace('-','',1).isdigit() else lon,
                    "velocidad": float(vel) if vel is not None else 0.0,
                    "ignicion": bool(ign) if ign is not None else False,
                    "rumbo": float(rumbo) if rumbo is not None else 0.0,
                    "fecha_hora_gps": str(fecha_gps) if fecha_gps else None
                } if lat is not None else None
            })

        return {"total_dispositivos": len(flota), "vehiculos": flota}

    except Exception as e:
        raise HTTPException(status_code=500, detail=f"Error en backend: {str(e)}")


if __name__ == "__main__":
    import uvicorn
    import socket

    def _get_local_ip():
        s = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
        try:
            s.connect(("8.8.8.8", 80))
            ip = s.getsockname()[0]
        except Exception:
            ip = "127.0.0.1"
        finally:
            s.close()
        return ip

    local_ip = _get_local_ip()
    print("=" * 70)
    print(f"🚀 SERVIDOR BACKEND PRINCIPAL GPS (0.0.0.0:8000)")
    print(f"📡 Acceso Local/Wi-Fi: http://{local_ip}:8000/api")
    print("=" * 70)
    uvicorn.run(app, host="0.0.0.0", port=8000)

