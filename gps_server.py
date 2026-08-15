import os
import socket
import psycopg2
from datetime import datetime
from dotenv import load_dotenv

load_dotenv()

# Configuración de la base de datos (Supabase en la nube o local)
DB_PARAMS = {
    "dbname": os.getenv("DB_NAME", "gps_tracker_db"),
    "user": os.getenv("DB_USER", "postgres"),
    "password": os.getenv("DB_PASSWORD", "admin"),
    "host": os.getenv("DB_HOST", "127.0.0.1"),
    "port": os.getenv("DB_PORT", "5432")
}

# Configuración del servidor TCP
HOST = '0.0.0.0'  # Escucha en todas las interfaces de red locales
PORT = 5013       # Puerto asignado para los dispositivos GPS


def nmea_a_decimal(val_str: str) -> float:
    """Convierte el formato NMEA DDMM.MMMM / DDDMM.MMMM a grados decimales exactos."""
    val = float(val_str)
    grados = int(val // 100)
    minutos = val - (grados * 100)
    return grados + (minutos / 60.0)


def guardar_reporte(imei, lat, lon, velocidad, ignicion, fecha_gps):
    """Inserta los datos parseados directamente en PostgreSQL, auto-registra el IMEI si es nuevo,
    y actualiza la última conexión del dispositivo para marcarlo como online."""
    query_check = "SELECT imei FROM public.dispositivos_gps WHERE imei = %s;"
    query_insert_dev = "INSERT INTO public.dispositivos_gps (imei, ultima_conexion) VALUES (%s, %s);"
    query_insert = """
    INSERT INTO public.reportes_gps (gps_imei, latitud, longitud, velocidad, ignicion_encendida, fecha_hora_gps)
    VALUES (%s, %s, %s, %s, %s, %s);
    """
    query_update = """
    UPDATE public.dispositivos_gps
    SET ultima_conexion = %s
    WHERE imei = %s;
    """
    try:
        conn = psycopg2.connect(**DB_PARAMS)
        cur = conn.cursor()

        # 1. Auto-registrar IMEI si no existe
        cur.execute(query_check, (imei,))
        if not cur.fetchone():
            cur.execute(query_insert_dev, (imei, datetime.now()))

        # 2. Insertar reporte
        cur.execute(query_insert, (imei, lat, lon, velocidad, ignicion, fecha_gps))
        
        # 3. Actualizar última conexión
        cur.execute(query_update, (datetime.now(), imei))
        conn.commit()
        print(f"[BD] ¡Reporte TCP Coban guardado exitosamente para IMEI {imei}! ({lat:.5f}, {lon:.5f})")
        cur.close()
        conn.close()
    except Exception as e:
        print(f"[ERROR BD] No se pudo guardar en la base de datos: {e}")


def parsear_trama_coban(trama_texto):
    """
    Convierte la trama de texto cruda de un Coban en variables limpias.
    Ejemplo de trama esperada: ##,imei:863030041234567,A,260715,H,191657,A,0858.1234,N,07931.5678,W,65.50,1;
    """
    try:
        trama_limpia = trama_texto.replace("##,", "").replace(";", "").strip()
        partes = trama_limpia.split(',')

        # 1. Extraer IMEI
        imei = partes[0].replace("imei:", "").strip()

        # 2. Extraer Fecha y Hora
        fecha_str = partes[2].strip()  # DDMMYY
        hora_str = partes[4].strip()   # HHMMSS
        fecha_gps = datetime.strptime(f"{fecha_str} {hora_str}", "%d%m%y %H%M%S")

        # 3. Extraer Coordenadas NMEA (Conversión matemática exacta)
        lat_cruda = nmea_a_decimal(partes[6])
        lon_cruda = nmea_a_decimal(partes[8])

        # Dirección (Sur o Oeste = negativo)
        latitud = -lat_cruda if partes[7].upper() == 'S' else lat_cruda
        longitud = -lon_cruda if partes[9].upper() == 'W' else lon_cruda

        # 4. Velocidad (Convertir nudos a km/h) e Ignición
        velocidad_nudos = float(partes[10])
        velocidad_kmh = round(velocidad_nudos * 1.852, 2)
        ignicion = True if partes[11].strip() == '1' else False

        return imei, latitud, longitud, velocidad_kmh, ignicion, fecha_gps
    except Exception as e:
        print(f"[ERROR PARSEO] Estructura de trama inválida ({trama_texto.strip()}): {e}")
        return None


def iniciar_servidor_gps():
    with socket.socket(socket.AF_INET, socket.SOCK_STREAM) as server:
        server.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
        server.bind((HOST, PORT))
        server.listen()
        print("=" * 70)
        print(f"🚀 SERVIDOR TCP GPS COBAN EN LÍNEA (Puerto {PORT})")
        print(f"📡 Escuchando tramas crudas en {HOST}:{PORT}")
        print("=" * 70)

        while True:
            conn, addr = server.accept()
            print(f"[+] Conexión TCP establecida desde {addr}")

            with conn:
                while True:
                    data = conn.recv(1024)
                    if not data:
                        break

                    trama = data.decode('utf-8', errors='ignore')
                    print(f"─> Trama cruda recibida: {trama.strip()}")

                    datos_limpios = parsear_trama_coban(trama)
                    if datos_limpios:
                        imei, lat, lon, vel, ign, fecha = datos_limpios
                        guardar_reporte(imei, lat, lon, vel, ign, fecha)


if __name__ == "__main__":
    iniciar_servidor_gps()
