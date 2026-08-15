"""
demo_backend.py — Endpoint SOLO para la DEMO UberDemoTracker y Rastreador Celular Web.

Este archivo es OPCIONAL y 100% AISLADO del backend principal (main.py).
Existe únicamente para que la demo del "GPS tipo celular" (desde la app o web móvil)
pueda registrar reportes en tiempo real con el campo `rumbo` y permitir la conexión
vía IP local o ngrok HTTPS.

🔴 ELIMINAR LATER: Cuando ya no necesites la demo y tengas el aparato GPS físico,
borra este archivo y la carpeta lib/demo/.
"""

import math
import socket
import traceback
from datetime import datetime
from typing import Optional

from fastapi import FastAPI, HTTPException, Query
from fastapi.middleware.cors import CORSMiddleware
from fastapi.responses import HTMLResponse
from pydantic import BaseModel
import psycopg2
from psycopg2.extras import RealDictCursor

import os
from dotenv import load_dotenv

load_dotenv()

app = FastAPI(title="GPS Tracker Demo API", version="1.0.0")

app.add_middleware(
    CORSMiddleware,
    allow_origins=["*"],
    allow_credentials=True,
    allow_methods=["*"],
    allow_headers=["*"],
)

DB_PARAMS = {
    "dbname": os.getenv("DB_NAME", "gps_tracker_db"),
    "user": os.getenv("DB_USER", "postgres"),
    "password": os.getenv("DB_PASSWORD", "admin"),
    "host": os.getenv("DB_HOST", "127.0.0.1"),
    "port": os.getenv("DB_PORT", "5432"),
}


def get_db_connection():
    return psycopg2.connect(**DB_PARAMS, cursor_factory=RealDictCursor)


def obtener_ip_local() -> str:
    s = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
    try:
        s.connect(("8.8.8.8", 80))
        ip = s.getsockname()[0]
    except Exception:
        ip = "127.0.0.1"
    finally:
        s.close()
    return ip


def preparar_tabla_db():
    try:
        conn = psycopg2.connect(**DB_PARAMS)
        cur = conn.cursor()
        cur.execute("ALTER TABLE public.reportes_gps ADD COLUMN IF NOT EXISTS rumbo float;")
        conn.commit()
        cur.close()
        conn.close()
    except Exception as e:
        print(f"[DEMO BD] Warning al verificar columna rumbo: {e}")


preparar_tabla_db()


def calcular_distancia_haversine(lat1: float, lon1: float, lat2: float, lon2: float) -> float:
    R = 6371.0
    dlat = math.radians(lat2 - lat1)
    dlon = math.radians(lon2 - lon1)
    a = (math.sin(dlat / 2) ** 2 +
         math.cos(math.radians(lat1)) * math.cos(math.radians(lat2)) * math.sin(dlon / 2) ** 2)
    c = 2 * math.atan2(math.sqrt(a), math.sqrt(1 - a))
    return R * c


class ReporteDemo(BaseModel):
    imei: str
    latitud: float
    longitud: float
    rumbo: Optional[float] = 0.0
    velocidad: Optional[float] = 0.0


@app.get("/")
def read_root():
    ip = obtener_ip_local()
    return {
        "status": "ok",
        "mensaje": "Servidor Demo GPS Celular en línea",
        "ip_local_pc": ip,
        "puerto": 8001,
        "url_celular_web": f"http://{ip}:8001/celular",
        "url_mapa_pc": "http://127.0.0.1:8001/mapa",
        "endpoint_api": f"http://{ip}:8001/api/reportes_gps",
    }


@app.get("/api/ip")
def obtener_info_ip():
    ip = obtener_ip_local()
    return {
        "ip_local": ip,
        "puerto": 8001,
        "api_base_url": f"http://{ip}:8001/api",
        "main_api_base_url": f"http://{ip}:8000/api",
        "url_celular": f"http://{ip}:8001/celular",
        "url_mapa": "http://127.0.0.1:8001/mapa",
    }


@app.get("/api/dispositivos")
def obtener_dispositivos():
    """Devuelve el listado de todos los celulares / dispositivos GPS registrados."""
    try:
        conn = get_db_connection()
        cur = conn.cursor()
        cur.execute("SELECT imei, ultima_conexion FROM public.dispositivos_gps ORDER BY ultima_conexion DESC;")
        filas = cur.fetchall()
        cur.close()
        conn.close()

        lista = []
        for f in filas:
            lista.append({
                "imei": str(f["imei"]),
                "ultima_conexion": str(f["ultima_conexion"]) if f["ultima_conexion"] else None
            })
        return {"total": len(lista), "dispositivos": lista}
    except Exception as e:
        raise HTTPException(status_code=500, detail=str(e))


@app.post("/api/reportes_gps")
def registrar_reporte_demo(data: ReporteDemo):
    try:
        conn = get_db_connection()
        cur = conn.cursor()

        imei_clean = data.imei.strip() if data.imei else "DEMO_CELULAR_01"

        cur.execute("SELECT imei FROM public.dispositivos_gps WHERE imei = %s;", (imei_clean,))
        if not cur.fetchone():
            cur.execute(
                "INSERT INTO public.dispositivos_gps (imei, ultima_conexion) VALUES (%s, %s);",
                (imei_clean, datetime.now()),
            )

        now = datetime.now()
        cur.execute(
            """
            INSERT INTO public.reportes_gps
                (gps_imei, latitud, longitud, velocidad, ignicion_encendida, fecha_hora_gps, rumbo)
            VALUES (%s, %s, %s, %s, %s, %s, %s)
            RETURNING id;
            """,
            (imei_clean, data.latitud, data.longitud, data.velocidad, True, now, data.rumbo),
        )
        reporte_id = cur.fetchone()["id"]

        cur.execute(
            "UPDATE public.dispositivos_gps SET ultima_conexion = %s WHERE imei = %s;",
            (now, imei_clean),
        )

        conn.commit()
        cur.close()
        conn.close()

        return {
            "status": "success",
            "reporte_id": reporte_id,
            "mensaje": f"Reporte demo guardado para {imei_clean}",
            "coordenada": {"lat": data.latitud, "lon": data.longitud, "rumbo": data.rumbo},
        }
    except Exception as e:
        print("ERROR EN REPORTES_GPS: ", traceback.format_exc())
        raise HTTPException(status_code=500, detail=str(e))


@app.get("/api/vehiculos/{imei}/historial")
def obtener_historial_demo(
    imei: str,
    fecha: Optional[str] = Query(None, description="Formato: YYYY-MM-DD"),
    fecha_inicio: Optional[str] = Query(None, description="Formato: YYYY-MM-DD HH:MM:SS"),
    fecha_fin: Optional[str] = Query(None, description="Formato: YYYY-MM-DD HH:MM:SS"),
    limite: int = 5000
):
    """
    Obtiene el historial de puntos de un vehículo.
    Si no se especifica fecha, por defecto se filtran los puntos del día de HOY.
    """
    try:
        conn = get_db_connection()
        cur = conn.cursor()

        # Filtrado por fecha (Por defecto filtra únicamente HOY)
        if fecha and fecha.strip():
            inicio_dt = f"{fecha.strip()} 00:00:00"
            fin_dt = f"{fecha.strip()} 23:59:59"
        elif fecha_inicio and fecha_fin:
            inicio_dt = fecha_inicio.strip()
            fin_dt = fecha_fin.strip()
        else:
            hoy_str = datetime.now().strftime("%Y-%m-%d")
            inicio_dt = f"{hoy_str} 00:00:00"
            fin_dt = f"{hoy_str} 23:59:59"

        query = """
            SELECT latitud, longitud, velocidad, COALESCE(rumbo, 0.0) as rumbo, fecha_hora_gps
            FROM public.reportes_gps
            WHERE gps_imei = %s AND fecha_hora_gps BETWEEN %s AND %s
            ORDER BY fecha_hora_gps ASC
            LIMIT %s;
        """
        cur.execute(query, (imei, inicio_dt, fin_dt, limite))
        filas = cur.fetchall()

        cur.close()
        conn.close()

        if not filas:
            return {
                "imei": imei,
                "filtro_fecha": {
                    "inicio": inicio_dt,
                    "fin": fin_dt
                },
                "total_puntos": 0,
                "distancia_total_km": 0.0,
                "velocidad_maxima_kmh": 0.0,
                "puntos": [],
            }

        puntos = []
        distancia_total = 0.0
        vel_maxima = 0.0

        for f in filas:
            lat = float(f["latitud"])
            lon = float(f["longitud"])
            vel = float(f["velocidad"]) if f["velocidad"] is not None else 0.0
            rumbo = float(f["rumbo"]) if f["rumbo"] is not None else 0.0
            fecha = str(f["fecha_hora_gps"])

            if len(puntos) > 0:
                prev_lat = puntos[-1]["latitud"]
                prev_lon = puntos[-1]["longitud"]
                distancia_total += calcular_distancia_haversine(prev_lat, prev_lon, lat, lon)

            if vel > vel_maxima:
                vel_maxima = vel

            puntos.append({
                "latitud": lat,
                "longitud": lon,
                "velocidad": vel,
                "rumbo": rumbo,
                "fecha_hora": fecha,
            })

        return {
            "imei": imei,
            "filtro_fecha": {
                "inicio": inicio_dt,
                "fin": fin_dt
            },
            "total_puntos": len(puntos),
            "distancia_total_km": round(distancia_total, 3),
            "velocidad_maxima_kmh": round(vel_maxima, 2),
            "ultimo_punto": puntos[-1] if puntos else None,
            "puntos": puntos,
        }
    except Exception as e:
        raise HTTPException(status_code=500, detail=str(e))


@app.get("/celular", response_class=HTMLResponse)
def pagina_rastreador_celular():
    ip = obtener_ip_local()
    html_content = f"""<!DOCTYPE html>
<html lang="es">
<head>
    <meta charset="UTF-8">
    <meta name="viewport" content="width=device-width, initial-scale=1.0">
    <title>GPS Celular Tracker - Transmisor Uber</title>
    <style>
        * {{ box-sizing: border-box; margin: 0; padding: 0; font-family: -apple-system, BlinkMacSystemFont, 'Segoe UI', Roboto, sans-serif; }}
        body {{ background: #0f172a; color: #f8fafc; padding: 20px; text-align: center; }}
        .card {{ background: #1e293b; border-radius: 16px; padding: 24px; max-width: 480px; margin: 0 auto; box-shadow: 0 10px 25px rgba(0,0,0,0.5); border: 1px solid #334155; }}
        h1 {{ font-size: 1.5rem; color: #38bdf8; margin-bottom: 8px; }}
        p {{ color: #94a3b8; font-size: 0.9rem; margin-bottom: 20px; }}
        .badge {{ background: #0284c7; color: white; padding: 4px 12px; border-radius: 20px; font-weight: bold; display: inline-block; margin-bottom: 15px; font-size: 0.85rem; }}
        .field {{ text-align: left; margin-bottom: 16px; }}
        label {{ display: block; font-size: 0.8rem; text-transform: uppercase; color: #64748b; font-weight: bold; margin-bottom: 6px; }}
        input {{ width: 100%; padding: 12px; border-radius: 8px; border: 1px solid #475569; background: #0f172a; color: #fff; font-size: 1rem; }}
        .btn {{ width: 100%; padding: 16px; border: none; border-radius: 12px; font-size: 1.1rem; font-weight: bold; cursor: pointer; transition: all 0.2s; margin-top: 10px; }}
        .btn-start {{ background: #22c55e; color: #052e16; }}
        .btn-start:hover {{ background: #16a34a; }}
        .btn-stop {{ background: #ef4444; color: #450a0a; }}
        .btn-stop:hover {{ background: #dc2626; }}
        .stats {{ display: grid; grid-template-columns: 1fr 1fr; gap: 10px; margin-top: 20px; }}
        .stat-box {{ background: #0f172a; padding: 12px; border-radius: 8px; border: 1px solid #334155; }}
        .stat-val {{ font-size: 1.1rem; font-weight: bold; color: #38bdf8; }}
        .stat-lbl {{ font-size: 0.75rem; color: #64748b; text-transform: uppercase; }}
        #log {{ margin-top: 20px; background: #090d16; border-radius: 8px; padding: 12px; height: 180px; overflow-y: auto; text-align: left; font-family: monospace; font-size: 0.8rem; color: #4ade80; border: 1px solid #1e293b; }}
        .log-item {{ margin-bottom: 4px; border-bottom: 1px dashed #1e293b; padding-bottom: 2px; }}
    </style>
</head>
<body>
    <div class="card">
        <span class="badge">Rastreador GPS Celular</span>
        <h1>Transmisor Uber Demo</h1>
        <p>Envía tu posición real en tiempo real al mapa de la PC.</p>
        
        <div class="field">
            <label for="imei">Identificador / Nombre del Celular</label>
            <input type="text" id="imei" value="DEMO_CELULAR_01">
        </div>

        <button id="btnAction" class="btn btn-start" onclick="toggleRastreo()">▶ Iniciar Rastreo GPS</button>

        <div class="stats">
            <div class="stat-box">
                <div id="valLatLon" class="stat-val">-- , --</div>
                <div class="stat-lbl">Lat, Lon</div>
            </div>
            <div class="stat-box">
                <div id="valVel" class="stat-val">0.0 km/h</div>
                <div class="stat-lbl">Velocidad</div>
            </div>
            <div class="stat-box">
                <div id="valRumbo" class="stat-val">0°</div>
                <div class="stat-lbl">Rumbo</div>
            </div>
            <div class="stat-box">
                <div id="valEnviados" class="stat-val">0</div>
                <div class="stat-lbl">Reportes Enviados</div>
            </div>
        </div>

        <div id="log">
            <div class="log-item">Esperando para iniciar transmisor...</div>
        </div>
    </div>

    <script>
        let watchId = null;
        let countEnviados = 0;
        const apiHost = window.location.origin + "/api/reportes_gps";

        function addLog(msg) {{
            const logEl = document.getElementById("log");
            const time = new Date().toLocaleTimeString();
            const div = document.createElement("div");
            div.className = "log-item";
            div.innerText = `[${{time}}] ${{msg}}`;
            logEl.appendChild(div);
            logEl.scrollTop = logEl.scrollHeight;
        }}

        function toggleRastreo() {{
            if (watchId !== null) {{
                detenerRastreo();
            }} else {{
                iniciarRastreo();
            }}
        }}

        function iniciarRastreo() {{
            if (!navigator.geolocation) {{
                alert("Tu navegador no soporta Geolocalización GPS.");
                return;
            }}

            const btn = document.getElementById("btnAction");
            btn.innerText = "■ Detener Rastreo GPS";
            btn.className = "btn btn-stop";

            addLog("Iniciando GPS de alta precisión (bestForNavigation)...");

            watchId = navigator.geolocation.watchPosition(
                pos => procesarPosicion(pos),
                err => addLog("ERROR GPS: " + err.message),
                {{
                    enableHighAccuracy: true,
                    maximumAge: 0,
                    timeout: 10000
                }}
            );
        }}

        function detenerRastreo() {{
            if (watchId !== null) {{
                navigator.geolocation.clearWatch(watchId);
                watchId = null;
            }}
            const btn = document.getElementById("btnAction");
            btn.innerText = "▶ Iniciar Rastreo GPS";
            btn.className = "btn btn-start";
            addLog("Rastreo detenido.");
        }}

        async function procesarPosicion(pos) {{
            const lat = pos.coords.latitude;
            const lon = pos.coords.longitude;
            const velKmh = (pos.coords.speed || 0) * 3.6;
            const rumbo = pos.coords.heading || 0.0;
            const imei = document.getElementById("imei").value.trim() || "DEMO_CELULAR_01";

            document.getElementById("valLatLon").innerText = `${{lat.toFixed(5)}}, ${{lon.toFixed(5)}}`;
            document.getElementById("valVel").innerText = `${{velKmh.toFixed(1)}} km/h`;
            document.getElementById("valRumbo").innerText = `${{rumbo.toFixed(0)}}°`;

            const payload = {{
                imei: imei,
                latitud: lat,
                longitud: lon,
                velocidad: velKmh,
                rumbo: rumbo
            }};

            try {{
                const resp = await fetch(apiHost, {{
                    method: "POST",
                    headers: {{ "Content-Type": "application/json" }},
                    body: JSON.stringify(payload)
                }});
                const res = await resp.json();
                if (resp.ok) {{
                    countEnviados++;
                    document.getElementById("valEnviados").innerText = countEnviados;
                    addLog(`📡 Enviado a '${{imei}}' #${{countEnviados}}: lat=${{lat.toFixed(5)}}, lon=${{lon.toFixed(5)}}`);
                }} else {{
                    addLog(`Error backend ${{resp.status}}: ${{res.detail || JSON.stringify(res)}}`);
                }}
            }} catch (e) {{
                addLog(`Error de conexión: ${{e.message}}`);
            }}
        }}
    </script>
</body>
</html>
"""
    return html_content


@app.get("/mapa", response_class=HTMLResponse)
def mapa_monitoreo_pc():
    """
    Mapa web interactivo con selector de fecha y de dispositivos.
    Permite filtrar por el día de HOY o seleccionar cualquier fecha pasada.
    """
    html_content = """<!DOCTYPE html>
<html lang="es">
<head>
    <meta charset="UTF-8">
    <meta name="viewport" content="width=device-width, initial-scale=1.0">
    <title>Monitoreo GPS en Vivo - PC Dashboard</title>
    <link rel="stylesheet" href="https://unpkg.com/leaflet@1.9.4/dist/leaflet.css" />
    <style>
        * { box-sizing: border-box; margin: 0; padding: 0; font-family: -apple-system, BlinkMacSystemFont, 'Segoe UI', Roboto, sans-serif; }
        html, body, #map { width: 100%; height: 100%; }
        
        .floating-panel {
            position: absolute;
            top: 20px;
            left: 20px;
            z-index: 1000;
            background: rgba(15, 23, 42, 0.92);
            backdrop-filter: blur(10px);
            color: #f8fafc;
            padding: 18px 24px;
            border-radius: 16px;
            box-shadow: 0 10px 30px rgba(0,0,0,0.5);
            border: 1px solid #334155;
            min-width: 350px;
        }

        .title-row { display: flex; align-items: center; justify-content: space-between; margin-bottom: 12px; }
        .title-row h2 { font-size: 1.1rem; color: #38bdf8; }
        .live-dot { width: 10px; height: 10px; background: #22c55e; border-radius: 50%; box-shadow: 0 0 10px #22c55e; animation: pulse 1.5s infinite; }
        @keyframes pulse { 0% { transform: scale(0.95); opacity: 0.8; } 50% { transform: scale(1.2); opacity: 1; } 100% { transform: scale(0.95); opacity: 0.8; } }

        .lbl-field { font-size: 0.75rem; color: #64748b; text-transform: uppercase; display: block; margin-top: 8px; margin-bottom: 4px; font-weight: bold; }
        .select-box { width: 100%; padding: 8px 12px; border-radius: 8px; background: #1e293b; color: #fff; border: 1px solid #475569; font-size: 0.9rem; }

        .date-container { display: flex; gap: 6px; align-items: center; }

        .metrics-grid { display: grid; grid-template-columns: 1fr 1fr; gap: 10px; margin-top: 12px; }
        .metric-card { background: #1e293b; padding: 10px; border-radius: 10px; border: 1px solid #475569; text-align: center; }
        .metric-val { font-size: 1.1rem; font-weight: bold; color: #38bdf8; }
        .metric-lbl { font-size: 0.7rem; color: #94a3b8; text-transform: uppercase; margin-top: 2px; }

        .custom-car-icon {
            display: flex;
            align-items: center;
            justify-content: center;
            background: #2563eb;
            color: white;
            border-radius: 50%;
            border: 3px solid #ffffff;
            box-shadow: 0 4px 12px rgba(0,0,0,0.4);
            transition: transform 0.3s ease;
        }
    </style>
</head>
<body>
    <div id="map"></div>

    <div class="floating-panel">
        <div class="title-row">
            <h2>📱 Monitoreo Multi-Celular</h2>
            <div class="live-dot" title="Recibiendo en tiempo real"></div>
        </div>
        
        <label class="lbl-field">Dispositivo:</label>
        <select id="selectImei" class="select-box" onchange="cambiarDispositivo()">
            <option value="DEMO_CELULAR_01">DEMO_CELULAR_01</option>
        </select>

        <label class="lbl-field">Fecha del Recorrido:</label>
        <div class="date-container">
            <input type="date" id="inputFecha" class="select-box" style="flex: 1;" onchange="cambiarFecha()">
            <button onclick="setFechaHoy()" style="background: #0284c7; color: white; border: none; padding: 8px 12px; border-radius: 8px; cursor: pointer; font-size: 0.8rem; font-weight: bold;">Hoy</button>
        </div>

        <div style="font-size: 0.8rem; color: #94a3b8; margin-top: 8px;" id="txtUltimaConexion">Cargando posición...</div>

        <div class="metrics-grid">
            <div class="metric-card">
                <div id="metricDistancia" class="metric-val">0.00 km</div>
                <div class="metric-lbl">Distancia Recorrida</div>
            </div>
            <div class="metric-card">
                <div id="metricVelocidad" class="metric-val">0.0 km/h</div>
                <div class="metric-lbl">Velocidad Actual</div>
            </div>
            <div class="metric-card">
                <div id="metricPuntos" class="metric-val">0</div>
                <div class="metric-lbl">Puntos Registrados</div>
            </div>
            <div class="metric-card">
                <div id="metricMaxVel" class="metric-val">0.0 km/h</div>
                <div class="metric-lbl">Velocidad Máxima</div>
            </div>
        </div>
    </div>

    <script src="https://unpkg.com/leaflet@1.9.4/dist/leaflet.js"></script>
    <script>
        const map = L.map('map').setView([8.8537, -79.7547], 16);

        L.tileLayer('https://tile.openstreetmap.org/{z}/{x}/{y}.png', {
            maxZoom: 19,
            attribution: '&copy; OpenStreetMap'
        }).addTo(map);

        let polyline = L.polyline([], { color: '#2563eb', weight: 5, opacity: 0.95 }).addTo(map);
        let polylineShadow = L.polyline([], { color: '#000000', weight: 8, opacity: 0.3 }).addTo(map);

        let carMarker = null;
        let startMarker = null;
        let centradoInicial = false;
        let currentImei = "DEMO_CELULAR_01";
        
        // Por defecto: HOY
        let fechaSeleccionada = new Date().toISOString().split('T')[0];
        document.getElementById('inputFecha').value = fechaSeleccionada;

        function crearIconoVehiculo(rumbo) {
            return L.divIcon({
                className: 'custom-car-icon-container',
                html: `<div class="custom-car-icon" style="width:36px; height:36px; transform: rotate(${rumbo}deg);">
                        <svg width="20" height="20" viewBox="0 0 24 24" fill="currentColor">
                            <path d="M12 2L4.5 20.29l.71.71L12 18l6.79 3 .71-.71z"/>
                        </svg>
                       </div>`,
                iconSize: [36, 36],
                iconAnchor: [18, 18]
            });
        }

        async function cargarListaDispositivos() {
            try {
                const resp = await fetch("/api/dispositivos");
                if (!resp.ok) return;
                const data = await resp.json();
                const sel = document.getElementById("selectImei");
                const valPrevio = sel.value;

                sel.innerHTML = "";
                data.dispositivos.forEach(d => {
                    const opt = document.createElement("option");
                    opt.value = d.imei;
                    opt.innerText = `${d.imei} (${d.ultima_conexion ? d.ultima_conexion.substring(11, 19) : 'Sin fecha'})`;
                    if (d.imei === valPrevio) opt.selected = true;
                    sel.appendChild(opt);
                });

                if (sel.value) currentImei = sel.value;
            } catch (e) {
                console.error(e);
            }
        }

        function cambiarDispositivo() {
            const sel = document.getElementById("selectImei");
            currentImei = sel.value;
            reiniciarCapaMapa();
            actualizarMapa();
        }

        function cambiarFecha() {
            fechaSeleccionada = document.getElementById('inputFecha').value;
            reiniciarCapaMapa();
            actualizarMapa();
        }

        function setFechaHoy() {
            fechaSeleccionada = new Date().toISOString().split('T')[0];
            document.getElementById('inputFecha').value = fechaSeleccionada;
            cambiarFecha();
        }

        function reiniciarCapaMapa() {
            centradoInicial = false;
            if (startMarker) { map.removeLayer(startMarker); startMarker = null; }
            if (carMarker) { map.removeLayer(carMarker); carMarker = null; }
            polyline.setLatLngs([]);
            polylineShadow.setLatLngs([]);
        }

        async function actualizarMapa() {
            if (!currentImei) return;
            try {
                let url = `/api/vehiculos/${currentImei}/historial`;
                if (fechaSeleccionada) {
                    url += `?fecha=${fechaSeleccionada}`;
                }

                const resp = await fetch(url);
                if (!resp.ok) return;
                const data = await resp.json();

                if (!data.puntos || data.puntos.length === 0) {
                    document.getElementById('txtUltimaConexion').innerText = `Sin posiciones el día ${fechaSeleccionada}`;
                    document.getElementById('metricDistancia').innerText = "0.00 km";
                    document.getElementById('metricVelocidad').innerText = "0.0 km/h";
                    document.getElementById('metricPuntos').innerText = "0";
                    document.getElementById('metricMaxVel').innerText = "0.0 km/h";
                    reiniciarCapaMapa();
                    return;
                }

                const latLngs = data.puntos.map(p => [p.latitud, p.longitud]);

                polylineShadow.setLatLngs(latLngs);
                polyline.setLatLngs(latLngs);

                const ultimo = data.puntos[data.puntos.length - 1];
                const latLngUltimo = [ultimo.latitud, ultimo.longitud];

                if (!startMarker && latLngs.length > 0) {
                    startMarker = L.circleMarker(latLngs[0], {
                        radius: 8, fillColor: '#22c55e', color: '#ffffff', weight: 2, fillOpacity: 1
                    }).addTo(map).bindPopup("<b>Inicio del recorrido</b>");
                }

                if (!carMarker) {
                    carMarker = L.marker(latLngUltimo, { icon: crearIconoVehiculo(ultimo.rumbo) }).addTo(map);
                } else {
                    carMarker.setLatLng(latLngUltimo);
                    carMarker.setIcon(crearIconoVehiculo(ultimo.rumbo));
                }

                if (!centradoInicial) {
                    map.setView(latLngUltimo, 16);
                    centradoInicial = true;
                }

                document.getElementById('metricDistancia').innerText = `${data.distancia_total_km.toFixed(2)} km`;
                document.getElementById('metricVelocidad').innerText = `${ultimo.velocidad.toFixed(1)} km/h`;
                document.getElementById('metricPuntos').innerText = data.total_puntos;
                document.getElementById('metricMaxVel').innerText = `${data.velocidad_maxima_kmh.toFixed(1)} km/h`;
                document.getElementById('txtUltimaConexion').innerText = `Día ${fechaSeleccionada} • Última: ${ultimo.fecha_hora.substring(11, 19)}`;

            } catch (e) {
                console.error("Error al actualizar mapa:", e);
            }
        }

        cargarListaDispositivos();
        setInterval(cargarListaDispositivos, 5000);
        setInterval(actualizarMapa, 2000);
        actualizarMapa();
    </script>
</body>
</html>
"""
    return html_content


if __name__ == "__main__":
    import uvicorn

    ip = obtener_ip_local()
    print("=" * 70)
    print(f"🚀 SERVIDOR DEMO GPS CELULAR (AISLADO - FILTRADO POR FECHA Y MULTI DISPOSITIVO)")
    print(f"📡 IP Local de tu PC: http://{ip}:8001")
    print(f"📱 Transmisor en tu CELULAR: http://{ip}:8001/celular (o ngrok)")
    print(f"🗺️  MONITOR DE MAPA EN TU PC: http://127.0.0.1:8001/mapa")
    print("=" * 70)

    uvicorn.run(app, host="0.0.0.0", port=8001)
