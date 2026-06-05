import 'package:postgres/postgres.dart';
import 'package:dotenv/dotenv.dart';

// Variable globale de connexion PostgreSQL
late Connection db;

Future<void> initDatabase() async {
  final env = DotEnv()..load();

  final host = env['DB_HOST'] ?? 'localhost';
  final port = int.parse(env['DB_PORT'] ?? '5432');
  final dbName = env['DB_NAME'] ?? 'coupon_app';
  final user = env['DB_USER'] ?? 'postgres';
  final password = env['DB_PASSWORD'] ?? '';

  db = await Connection.open(
    Endpoint(
      host: host,
      port: port,
      database: dbName,
      username: user,
      password: password,
    ),
    settings: ConnectionSettings(sslMode: SslMode.disable),
  );

  print('✅ Connecté à PostgreSQL : $host:$port/$dbName');
}
