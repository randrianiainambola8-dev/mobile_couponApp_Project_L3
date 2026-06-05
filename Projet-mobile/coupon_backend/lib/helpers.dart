import 'dart:convert';
import 'package:dart_jsonwebtoken/dart_jsonwebtoken.dart';
import 'package:dotenv/dotenv.dart';
import 'package:shelf/shelf.dart';

// Clé JWT lue depuis .env
String get jwtSecret {
  final env = DotEnv()..load();
  return env['JWT_SECRET'] ?? 'couponapp_secret_2024';
}

// ─── Créer un token JWT ──────────────────────────────────────
String createToken(int userId, String role) {
  final jwt = JWT({'user_id': userId, 'role': role});
  return jwt.sign(SecretKey(jwtSecret), expiresIn: const Duration(days: 30));
}

// ─── Vérifier un token ───────────────────────────────────────
Map<String, dynamic>? verifyToken(String token) {
  try {
    final jwt = JWT.verify(token, SecretKey(jwtSecret));
    return Map<String, dynamic>.from(jwt.payload as Map);
  } catch (_) {
    return null;
  }
}

// ─── Extraire userId depuis la requête ───────────────────────
int? getUserId(Request request) {
  final auth = request.headers['authorization'] ?? '';
  if (!auth.startsWith('Bearer ')) return null;
  final payload = verifyToken(auth.substring(7));
  final value = payload?['user_id'];
  if (value is int) return value;
  if (value is String) return int.tryParse(value);
  return null;
}

// ─── Extraire le rôle depuis la requête ──────────────────────
String? getUserRole(Request request) {
  final auth = request.headers['authorization'] ?? '';
  if (!auth.startsWith('Bearer ')) return null;
  final payload = verifyToken(auth.substring(7));
  return payload?['role']?.toString();
}

// ─── Headers CORS ────────────────────────────────────────────
Map<String, String> get corsHeaders => {
      'Content-Type': 'application/json; charset=utf-8',
      'Access-Control-Allow-Origin': '*',
      'Access-Control-Allow-Headers': 'Content-Type, Authorization',
      'Access-Control-Allow-Methods': 'GET, POST, PUT, DELETE, OPTIONS',
    };

// ─── Réponses JSON ───────────────────────────────────────────
Response jsonOk(dynamic data) =>
    Response(200, body: jsonEncode(data), headers: corsHeaders);

Response jsonCreated(dynamic data) =>
    Response(201, body: jsonEncode(data), headers: corsHeaders);

Response jsonError(String message, {int status = 400}) => Response(status,
    body: jsonEncode({'error': message}), headers: corsHeaders);

// ─── Middleware CORS ─────────────────────────────────────────
Middleware corsMiddleware() {
  return (Handler handler) {
    return (Request request) async {
      if (request.method == 'OPTIONS') {
        return Response.ok('', headers: corsHeaders);
      }
      final response = await handler(request);
      return response.change(headers: {...response.headers, ...corsHeaders});
    };
  };
}
