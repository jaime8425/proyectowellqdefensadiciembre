import 'dart:convert';
import 'package:http/http.dart' as http;

class ApiService {
  // 10.0.2.2 = host machine desde emulador Android. Cambia a la IP de tu PC si usas dispositivo físico.
  static const String baseUrl = 'http://192.168.100.20:4000';

  // -------------------------------------------------------------
  // 1) Registrar datos de salud (Perfil inicial)
  // -------------------------------------------------------------
  static Future<bool> sendHealthRegister(Map<String, dynamic> data) async {
    return _post('/api/health-register', data);
  }

  // -------------------------------------------------------------
  // 2) Enviar feedback del doctor (Encuesta NPS)
  // -------------------------------------------------------------
  static Future<bool> sendDoctorFeedback(Map<String, dynamic> data) async {
    return _post('/api/doctor-feedback', data);
  }

  // -------------------------------------------------------------
  // 3) Enviar sesión de ejercicio (Workouts)
  // -------------------------------------------------------------
  static Future<bool> sendWorkoutSession(Map<String, dynamic> data) async {
    return _post('/api/v1/workouts', data);
  }

  // -------------------------------------------------------------
  // 4) Enviar hábito completado
  // -------------------------------------------------------------
  static Future<bool> sendHabitCompletion(Map<String, dynamic> data) async {
    return _post('/api/v1/habits', data);
  }

  // -------------------------------------------------------------
  // 5) Enviar evento de calendario
  // -------------------------------------------------------------
  static Future<bool> sendCalendarEvent(Map<String, dynamic> data) async {
    return _post('/api/v1/calendar/events', data);
  }

  // -------------------------------------------------------------
  // 6) Enviar alerta médica (por ejemplo dolor alto)
  // -------------------------------------------------------------
  static Future<bool> sendMedicalAlert(Map<String, dynamic> data) async {
    return _post('/api/v1/alerts', data);
  }

  // -------------------------------------------------------------
  // 7) Logs de seguridad (Login / Logout)
  //    Se usa en signin.dart y settings_screen.dart:
  //    await ApiService.sendAuthLog(email, "LOGIN_SUCCESS");
  //    await ApiService.sendAuthLog(email, "LOGOUT");
  // -------------------------------------------------------------
  static Future<bool> sendAuthLog(String email, String action) async {
    final payload = <String, dynamic>{
      'email': email,
      'action': action,
      'timestamp': DateTime.now().toIso8601String(),
    };
    return _post('/api/v1/logs/auth', payload);
  }

  // -------------------------------------------------------------
  // 8) Eventos de usuario (Preferencias, acciones, etc.)
  // -------------------------------------------------------------
  static Future<bool> sendUserEvent(String type, String detail) async {
    final payload = <String, dynamic>{
      'type': type,
      'detail': detail,
      'timestamp': DateTime.now().toIso8601String(),
    };
    return _post('/api/v1/user-events', payload);
  }

  // -------------------------------------------------------------
  // 9) NUEVO: enviar resumen de Analytics por paciente
  //    Flutter lo llamará desde analytics_screen.dart
  // -------------------------------------------------------------
  static Future<bool> sendAnalytics(
      String patientId,
      Map<String, dynamic> data,
      ) async {
    final endpoint = '/api/pacientes/$patientId/analytics';
    return _post(endpoint, data);
  }

  // -------------------------------------------------------------
  // Método privado genérico para realizar el POST HTTP
  // -------------------------------------------------------------
  static Future<bool> _post(
      String endpoint,
      Map<String, dynamic> data,
      ) async {
    try {
      final url = Uri.parse('$baseUrl$endpoint');
      print('📤 Enviando a: $url');
      print('📦 Payload: $data');

      final res = await http.post(
        url,
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode(data),
      );

      if (res.statusCode >= 200 && res.statusCode < 300) {
        print('✅ Éxito ($endpoint): ${res.body}');
        return true;
      } else {
        print('❌ Error API ($endpoint): ${res.statusCode} - ${res.body}');
        return false;
      }
    } catch (e) {
      print('❌ Error de Conexión ($endpoint): $e');
      return false;
    }
  }
}