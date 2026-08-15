# Plan de Implementación - App Flutter GPS Tracker

## Estructura principal (completada)
- [x] 1. Analizar backend FastAPI (`/flota/resumen`, `/vehiculos/{imei}/historial`)
- [x] 2. `pubspec.yaml` con dependencias (http, flutter_map, latlong2, intl)
- [x] 3. `lib/config/app_config.dart` (URL base configurable)
- [x] 4. Modelos: `lib/models/vehiculo.dart` y `lib/models/historial_ruta.dart`
- [x] 5. `lib/services/api_service.dart`
- [x] 6. `lib/screens/home_screen.dart`
- [x] 7. `lib/screens/map_screen.dart`
- [x] 8. `lib/main.dart`
- [x] 9. `flutter analyze` sin issues

## Demo UberDemoTracker (SOLO DEMO - aislada, eliminar luego)
- [x] 10. `lib/demo/uber_demo_tracker.dart` (servicio Fused Location en tiempo real)
- [x] 11. `lib/demo/demo_screen.dart` (UI para iniciar/detener y ver log)
- [x] 12. `demo_backend.py` (endpoint `/api/reportes_gps` con campo `rumbo`, auto-registra IMEI)
- [x] 13. `geolocator` agregado a pubspec.yaml
- [x] 14. Permisos de ubicación en AndroidManifest.xml

## Cómo se activa la demo (flujo completo)

1. **Levantar el backend demo** (en una terminal distinta al backend principal):
   ```
   uvicorn demo_backend:app --host 0.0.0.0 --port 8001 --reload
   ```
   (y dejar corriendo el principal en el puerto 8000 si quieres ver el vehículo en la flota)

2. **Ajustar la IP** en `lib/demo/demo_screen.dart`:
   - En un celular físico: IP local de la PC, p.ej. `http://192.168.1.50:8001/api`
   - En un emulador Android: `http://10.0.2.2:8001/api`

3. **Compilar la app** en un dispositivo físico o emulador:
   ```
   flutter run
   ```

4. **Activar el rastreo**: En la pantalla principal "Mi Flota", toca el
   **icono de teléfono (📱)** en la barra superior → se abre la pantalla
   "Demo UberDemoTracker" → presiona el botón verde **"Iniciar rastreo"**.

5. **Permisos**: La app pedirá permiso de ubicación. Acepta "Mientras se
   usa la app" y asegúrate de que el GPS esté encendido.

6. **Camina con el teléfono**: Verás los reportes en vivo en el log
   (lat, lon, rumbo, velocidad). El vehículo `DEMO_CELULAR_01` aparecerá
   en la flota y se moverá en el mapa en tiempo real.

## Para eliminar la demo después
- Borrar: carpeta `lib/demo/`, archivo `demo_backend.py`
- Quitar `geolocator` de `pubspec.yaml`
- Quitar permisos de ubicación de `AndroidManifest.xml`
- Quitar el import y el botón demo de `home_screen.dart` (marcados con "SOLO DEMO")
</content>
