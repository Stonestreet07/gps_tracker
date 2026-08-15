import 'dart:async';
import 'dart:io';

/// Cliente TCP nativo para transmitir tramas crudas Coban directamente por Socket TCP (Puerto 5013).
class CobanTcpClient {
  Socket? _socket;
  bool _conectado = false;

  bool get estaConectado => _conectado;

  /// Conecta o envía la trama de texto cruda por TCP Socket.
  Future<bool> enviarTramaRaw({
    required String host,
    required int port,
    required String tramaRaw,
    Duration timeout = const Duration(seconds: 5),
  }) async {
    try {
      // Abrir una conexión TCP socket rápida
      final socket = await Socket.connect(
        host,
        port,
        timeout: timeout,
      );

      socket.write(tramaRaw);
      await socket.flush();
      await socket.close();

      return true;
    } catch (e) {
      return false;
    }
  }

  /// Conexión persistente mantenida
  Future<bool> conectar({
    required String host,
    required int port,
    Duration timeout = const Duration(seconds: 5),
  }) async {
    try {
      await desconectar();
      _socket = await Socket.connect(host, port, timeout: timeout);
      _conectado = true;
      return true;
    } catch (e) {
      _conectado = false;
      return false;
    }
  }

  /// Transmite la trama por la conexión persistente activa
  Future<bool> transmitirTrama(String tramaRaw) async {
    if (_socket == null || !_conectado) return false;
    try {
      _socket!.write(tramaRaw);
      await _socket!.flush();
      return true;
    } catch (e) {
      _conectado = false;
      return false;
    }
  }

  /// Cierra la conexión socket
  Future<void> desconectar() async {
    try {
      await _socket?.close();
      _socket?.destroy();
    } catch (_) {}
    _socket = null;
    _conectado = false;
  }
}
