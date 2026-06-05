import 'package:postgres/postgres.dart';

void main() async {
  final conn = await Connection.open(
    Endpoint(
      host: 'localhost',
      database: 'coupon_app',
      username: 'postgres',
      password: '1234',
    ),
    settings: const ConnectionSettings(sslMode: SslMode.disable),
  );

  try {
    await conn.execute('ALTER TABLE coupons ADD COLUMN image_url TEXT;');
    print('Column image_url added successfully.');
  } catch (e) {
    print('Error: $e');
  }

  await conn.close();
}
