import 'dart:io';
import 'package:postgres/postgres.dart';

void main() async {
  print('Running DB Migration...');
  final conn = await Connection.open(
    Endpoint(
      host: 'localhost',
      port: 5432,
      database: 'coupon_app',
      username: 'postgres',
      password: '1234',
    ),
    settings: ConnectionSettings(sslMode: SslMode.disable),
  );

  try {
    await conn.execute('''
      CREATE TABLE IF NOT EXISTS qr_tokens (
        id SERIAL PRIMARY KEY,
        coupon_id INTEGER NOT NULL REFERENCES coupons(id) ON DELETE CASCADE,
        utilisateur_id INTEGER NOT NULL REFERENCES utilisateurs(id) ON DELETE CASCADE,
        token VARCHAR(255) NOT NULL UNIQUE,
        expires_at TIMESTAMP NOT NULL,
        used BOOLEAN NOT NULL DEFAULT FALSE,
        created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
      );
    ''');
    print('✅ Table qr_tokens created.');

    await conn.execute('''
      CREATE TABLE IF NOT EXISTS scan_logs (
        id SERIAL PRIMARY KEY,
        commercant_id INTEGER NOT NULL REFERENCES commercants(id) ON DELETE CASCADE,
        utilisateur_id INTEGER REFERENCES utilisateurs(id) ON DELETE SET NULL,
        coupon_id INTEGER REFERENCES coupons(id) ON DELETE SET NULL,
        resultat VARCHAR(50) NOT NULL, -- 'valide', 'deja_utilise', 'expire', 'frauduleux'
        token_utilise VARCHAR(255),
        created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
      );
    ''');
    print('✅ Table scan_logs created.');
  } catch (e) {
    print('❌ Migration Error: \$e');
  } finally {
    await conn.close();
  }
}
