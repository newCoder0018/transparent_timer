import 'dart:io';

class OverlayIpc {
  final InternetAddress host = InternetAddress.loopbackIPv4;
  final int port = 45678;

  Future<bool> animate() async {
    return sendCommand('ANIMATE');
  }

  Future<bool> sendCommand(String command) async {
    try {
      final socket = await Socket.connect(host, port, timeout: const Duration(seconds: 2));
      socket.writeln(command);
      await socket.flush();
      await socket.close();
      return true;
    } catch (_) {
      return false;
    }
  }
}
