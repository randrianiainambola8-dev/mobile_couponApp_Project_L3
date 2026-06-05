import 'dart:io';
import 'package:shelf/shelf.dart';
import 'package:shelf/shelf_io.dart' as io;
import 'package:shelf_router/shelf_router.dart';
import 'package:shelf_static/shelf_static.dart';
import 'lib/db/database.dart';
import 'lib/helpers.dart';
import 'lib/routes/auth_routes.dart';
import 'lib/routes/coupon_routes.dart';
import 'lib/routes/other_routes.dart';
import 'lib/routes/upload_routes.dart';

void main() async {
  await initDatabase();

  final uploadsDir = Directory('uploads');
  if (!uploadsDir.existsSync()) {
    uploadsDir.createSync(recursive: true);
    print('📁 Dossier uploads/ créé');
  }

  final app = Router();

  app.mount('/api/auth', authRouter());
  app.mount('/api/coupons', couponRouter());
  app.mount('/api/favoris', favorisRouter());
  app.mount('/api/mes-coupons', mesCouponsRouter());
  app.mount('/api/categories', categoriesRouter());
  app.mount('/api/commercant', commercantRouter());
  app.mount('/api/notifications', notificationsRouter());
  app.mount('/api/upload', uploadRouter());

  final staticHandler = createStaticHandler(
    'uploads',
    defaultDocument: null,
    serveFilesOutsidePath: false,
  );
  app.mount('/uploads/', staticHandler);

  app.get(
      '/api/ping',
      (Request req) =>
          jsonOk({'status': 'ok', 'message': 'Backend CouponApp v2 !'}));

  app.all(
      '/<ignored|.*>',
      (Request req) => jsonError('Route introuvable: ${req.method} /${req.url}',
          status: 404));

  final handler = Pipeline()
      .addMiddleware(corsMiddleware())
      .addMiddleware(logRequests())
      .addHandler(app.call);

  final port = int.parse(Platform.environment['PORT'] ?? '3000');
  await io.serve(handler, InternetAddress.anyIPv4, port);

  print('');
  print('╔══════════════════════════════════════════════╗');
  print('║    Backend CouponApp v2 sur port :$port    ║');
  print('╠══════════════════════════════════════════════╣');
  print('║  Test : http://localhost:$port/api/ping       ║');
  print('║  Images : http://localhost:$port/uploads/     ║');
  print('╚══════════════════════════════════════════════╝');
  print('');

  final interfaces = await NetworkInterface.list();
  for (final iface in interfaces) {
    for (final addr in iface.addresses) {
      if (addr.type == InternetAddressType.IPv4 && !addr.isLoopback) {
        print('📱 IP Flutter → "http://${addr.address}:$port/api"');
        print('🖼️  Images    → "http://${addr.address}:$port/uploads/"');
      }
    }
  }
  print('');
}
