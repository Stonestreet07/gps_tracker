import socket
import time
import random

# Nos conectamos a nuestro propio servidor local (gps_server.py)
SERVER_IP = '127.0.0.1'
PORT = 5013

# IMEI registrado en la base de datos
IMEI = '863030041234567'

# Coordenadas de inicio (Panamá, Aeropuerto de Tocumen aprox.)
LAT_INICIO = 8.85377458
LON_INICIO = -79.75470453

# Velocidad de la trama en nudos (el servidor la convierte a km/h)
VELOCIDAD_NUDOS = 45.0

# Intervalo entre tramas en segundos (mantiene el vehículo "online" < 5 min)
INTERVALO_SEGUNDOS = 20


def construir_trama(lat, lon, velocidad, ignicion):
    """Construye una trama en el formato Coban estándar."""
    # Formato de hora/fecha DDMMYY,HHMMSS
    ahora = time.localtime()
    fecha = time.strftime("%d%m%y", ahora)
    hora = time.strftime("%H%M%S", ahora)

    # Convertir grados decimales al formato Coban (DDMM.MMMM)
    lat_coban = f"{int(abs(lat)):02d}{abs(lat) % 1 * 60:07.4f}"
    lon_coban = f"{int(abs(lon)):03d}{abs(lon) % 1 * 60:07.4f}"

    lat_dir = 'S' if lat < 0 else 'N'
    lon_dir = 'W' if lon < 0 else 'E'

    # Trama Coban: ##,imei:...,A,DDMMYY,H,HHMMSS,A,LAT,DIR,LON,DIR,VEL,IGN;
    return (f"##,imei:{IMEI},A,{fecha},H,{hora},A,"
            f"{lat_coban},{lat_dir},{lon_coban},{lon_dir},"
            f"{velocidad},{1 if ignicion else 0};\n")


def simular_recorrido():
    """Envía tramas en bucle, moviendo ligeramente el vehículo."""
    print(f"[Simulador] Conectando a {SERVER_IP}:{PORT} (gps_server.py)...")

    lat = LAT_INICIO
    lon = LON_INICIO
    ignicion = True

    with socket.socket(socket.AF_INET, socket.SOCK_STREAM) as client:
        client.connect((SERVER_IP, PORT))
        print("[Simulador] Conectado. Enviando tramas en bucle...")
        print("[Simulador] Presiona Ctrl+C para detener.\n")

        try:
            while True:
                trama = construir_trama(lat, lon, VELOCIDAD_NUDOS, ignicion)
                client.sendall(trama.encode('utf-8'))
                print(f"[Simulador] Enviada -> lat={lat:.5f}, lon={lon:.5f}, "
                      f"vel={VELOCIDAD_NUDOS} nudos")

                # Simular un pequeño desplazamiento en la posición
                lat += random.uniform(-0.0005, 0.0005)
                lon += random.uniform(-0.0005, 0.0005)

                time.sleep(INTERVALO_SEGUNDOS)
        except KeyboardInterrupt:
            print("\n[Simulador] Detenido por el usuario.")


if __name__ == "__main__":
    simular_recorrido()
