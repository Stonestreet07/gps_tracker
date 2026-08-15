"""
setup_supabase_db.py — Inicializador automático de base de datos Supabase para GPS Tracker.

Crea automáticamente las tablas `dispositivos_gps` y `reportes_gps` con todos sus campos
(incluyendo rumbo, velocidad, fecha_hora_gps, etc.) e índices de rendimiento en Supabase.
"""

import os
import psycopg2
from dotenv import load_dotenv

load_dotenv()

DB_PARAMS = {
    "dbname": os.getenv("DB_NAME", "postgres"),
    "user": os.getenv("DB_USER", "postgres"),
    "password": os.getenv("DB_PASSWORD"),
    "host": os.getenv("DB_HOST", "db.hxhszmqhisvtnshfaddl.supabase.co"),
    "port": os.getenv("DB_PORT", "5432"),
}


def inicializar_base_datos():
    if not DB_PARAMS["password"] or DB_PARAMS["password"] == "COPIA_AQUI_TU_CONTRASEÑA_DE_SUPABASE":
        print("❌ ERROR: Primero debes colocar tu contraseña de Supabase en el archivo .env")
        return False

    print(f"📡 Conectando a Supabase ({DB_PARAMS['host']})...")

    sql_schema = """
    -- 1. Tabla de Dispositivos GPS registrados
    CREATE TABLE IF NOT EXISTS public.dispositivos_gps (
        imei VARCHAR(50) PRIMARY KEY,
        nombre_alias VARCHAR(100),
        ultima_conexion TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP
    );

    -- 2. Tabla de Reportes de Geolocalización (Telemetría)
    CREATE TABLE IF NOT EXISTS public.reportes_gps (
        id BIGSERIAL PRIMARY KEY,
        gps_imei VARCHAR(50) NOT NULL REFERENCES public.dispositivos_gps(imei) ON DELETE CASCADE,
        latitud DOUBLE PRECISION NOT NULL,
        longitud DOUBLE PRECISION NOT NULL,
        velocidad DOUBLE PRECISION DEFAULT 0.0,
        ignicion_encendida BOOLEAN DEFAULT TRUE,
        rumbo DOUBLE PRECISION DEFAULT 0.0,
        fecha_hora_gps TIMESTAMP WITHOUT TIME ZONE NOT NULL,
        fecha_hora_servidor TIMESTAMP WITHOUT TIME ZONE DEFAULT CURRENT_TIMESTAMP
    );

    -- 3. Asegurar columna rumbo si la tabla existía previamente
    ALTER TABLE public.reportes_gps ADD COLUMN IF NOT EXISTS rumbo DOUBLE PRECISION DEFAULT 0.0;

    -- 4. Índices para acelerar las consultas de historial y fecha
    CREATE INDEX IF NOT EXISTS idx_reportes_imei_fecha ON public.reportes_gps(gps_imei, fecha_hora_gps);
    """

    try:
        conn = psycopg2.connect(**DB_PARAMS)
        cur = conn.cursor()
        cur.execute(sql_schema)
        conn.commit()
        print("✅ ¡BASE DE DATOS EN SUPABASE CONFIGURADA EXITOSAMENTE!")
        print("   - Tabla 'dispositivos_gps' lista.")
        print("   - Tabla 'reportes_gps' lista.")
        print("   - Índices de consulta optimizados.")
        cur.close()
        conn.close()
        return True
    except Exception as e:
        print(f"❌ Error al conectar o crear tablas en Supabase: {e}")
        return False


if __name__ == "__main__":
    inicializar_base_datos()
