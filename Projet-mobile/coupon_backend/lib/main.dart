import 'dart:io';
import 'package:shelf/shelf.dart';
import 'package:shelf/shelf_io.dart' as io;
import 'package:shelf_router/shelf_router.dart';

void main() async {
  final app = Router();

  // Route GET /
  app.get('/', (Request request) {
    return Response.ok('Backend Dart fonctionne 🚀');
  });

  // Route GET /hello
  app.get('/hello/<name>', (Request request, String name) {
    return Response.ok('Bonjour $name 👋');
  });

  // Middleware (logs)
  final handler = Pipeline().addMiddleware(logRequests()).addHandler(app);

  final server = await io.serve(handler, InternetAddress.anyIPv4, 8080);

  print('Serveur lancé sur http://${server.address.host}:${server.port}');
}
