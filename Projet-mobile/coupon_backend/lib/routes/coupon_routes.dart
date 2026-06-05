import 'dart:convert';
import 'package:crypto/crypto.dart';
import 'package:postgres/postgres.dart';
import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';
import 'package:dotenv/dotenv.dart';
import '../db/database.dart';
import '../helpers.dart';

Router couponRouter() {
  final router = Router();

  // GET /api/coupons  ou  GET /api/coupons/
  router.get('/', (Request req) async {
    try {
      final p = req.url.queryParameters;
      final categorieId = p['categorie_id'];
      final minReduc = double.tryParse(p['min_reduction'] ?? '');
      final search = p['search'];

      print('📥 GET /coupons categorie=$categorieId search=$search');

      String sql = '''
        SELECT c.id, c.commercant_id, c.categorie_id,
               c.titre, c.description, c.reduction,
               c.code_promo, c.date_debut::text, c.date_fin::text,
               c.est_actif,
               COALESCE(c.stock_total, NULL)   as stock_total,
               COALESCE(c.stock_utilise, 0)    as stock_utilise,
               COALESCE(c.vues, 0)             as vues,
               com.nom_boutique, com.adresse,
               com.latitude, com.longitude,
               cat.nom AS categorie_nom,
               c.image_url,
               u.photo AS logo_url
        FROM coupons c
        JOIN commercants com ON c.commercant_id = com.id
        JOIN utilisateurs u ON com.utilisateur_id = u.id
        LEFT JOIN categories cat ON c.categorie_id = cat.id
        WHERE c.est_actif = true
          AND c.date_fin >= CURRENT_DATE
      ''';

      final params = <String, dynamic>{};

      if (categorieId != null && categorieId.isNotEmpty) {
        sql += ' AND c.categorie_id = @cat';
        params['cat'] = int.tryParse(categorieId);
      }
      if (minReduc != null) {
        sql += ' AND c.reduction >= @minR';
        params['minR'] = minReduc;
      }
      if (search != null && search.isNotEmpty) {
        sql +=
            ' AND (LOWER(c.titre) LIKE @s OR LOWER(com.nom_boutique) LIKE @s)';
        params['s'] = '%${search.toLowerCase()}%';
      }

      sql += ' ORDER BY c.created_at DESC';

      final rows = await db.execute(Sql.named(sql), parameters: params);
      print('✅ GET /coupons → ${rows.length} résultats');
      return jsonOk(rows.map(_rowToMap).toList());
    } catch (e) {
      print('❌ Erreur GET /coupons: $e');
      return jsonError('Erreur serveur: $e', status: 500);
    }
  });

  // GET /api/coupons/proches
  router.get('/proches', (Request req) async {
    try {
      final p = req.url.queryParameters;
      final lat = double.tryParse(p['lat'] ?? '');
      final lng = double.tryParse(p['lng'] ?? '');
      final rayon = double.tryParse(p['rayon'] ?? '5') ?? 5.0;

      if (lat == null || lng == null) {
        return jsonError('lat et lng requis');
      }

      final rows = await db.execute(
        Sql.named('''
          SELECT c.id, c.commercant_id, c.categorie_id,
                 c.titre, c.description, c.reduction,
                 c.code_promo, c.date_debut::text, c.date_fin::text,
                 c.est_actif,
                 COALESCE(c.stock_total, NULL) as stock_total,
                 COALESCE(c.stock_utilise, 0) as stock_utilise,
                 COALESCE(c.vues, 0) as vues,
                 com.nom_boutique, com.adresse,
                 com.latitude, com.longitude,
                 cat.nom AS categorie_nom,
                 c.image_url,
                 u.photo AS logo_url,
                 (6371 * acos(LEAST(1.0,
                   cos(radians(@lat)) * cos(radians(com.latitude::float))
                   * cos(radians(com.longitude::float) - radians(@lng))
                   + sin(radians(@lat)) * sin(radians(com.latitude::float))
                 ))) AS distance_km
          FROM coupons c
          JOIN commercants com ON c.commercant_id = com.id
          JOIN utilisateurs u ON com.utilisateur_id = u.id
          LEFT JOIN categories cat ON c.categorie_id = cat.id
          WHERE c.est_actif = true
            AND c.date_fin >= CURRENT_DATE
            AND com.latitude IS NOT NULL
            AND com.longitude IS NOT NULL
          ORDER BY distance_km ASC
        '''),
        parameters: {'lat': lat, 'lng': lng},
      );

      final result = rows
          .where((r) {
            final dist = r[20];
            if (dist == null) return false;
            return (dist as num).toDouble() <= rayon;
          })
          .map(_rowToMap)
          .toList();

      return jsonOk(result);
    } catch (e) {
      print('❌ Erreur GET /coupons/proches: $e');
      return jsonError('Erreur serveur', status: 500);
    }
  });

  // GET /api/coupons/:id
  router.get('/<id>', (Request req, String id) async {
    try {
      final userId = getUserId(req);
      final couponId = int.tryParse(id) ?? 0;

      final rows = await db.execute(
        Sql.named('''
          SELECT c.id, c.commercant_id, c.categorie_id,
                 c.titre, c.description, c.reduction,
                 c.code_promo, c.date_debut::text, c.date_fin::text,
                 c.est_actif,
                 COALESCE(c.stock_total, NULL) as stock_total,
                 COALESCE(c.stock_utilise, 0) as stock_utilise,
                 COALESCE(c.vues, 0) as vues,
                 com.nom_boutique, com.adresse,
                 com.latitude, com.longitude,
                 cat.nom AS categorie_nom,
                 c.image_url,
                 u.photo AS logo_url
          FROM coupons c
          JOIN commercants com ON c.commercant_id = com.id
          JOIN utilisateurs u ON com.utilisateur_id = u.id
          LEFT JOIN categories cat ON c.categorie_id = cat.id
          WHERE c.id = @id
        '''),
        parameters: {'id': couponId},
      );

      if (rows.isEmpty) return jsonError('Coupon introuvable', status: 404);

      // Enregistre la vue (Optional, or rely on POST /:id/view)
      try {
        if (userId != null) {
          await db.execute(
            Sql.named(
                'INSERT INTO coupon_views (coupon_id, utilisateur_id) VALUES (@c, @u)'),
            parameters: {'c': couponId, 'u': userId},
          );
        }
        await db.execute(
          Sql.named(
              'UPDATE coupons SET vues = COALESCE(vues,0)+1 WHERE id=@id'),
          parameters: {'id': couponId},
        );
      } catch (_) {} // Silencieux si table pas encore créée

      return jsonOk(_rowToMap(rows.first));
    } catch (e) {
      print('❌ Erreur GET /coupons/$id: $e');
      return jsonError('Erreur serveur', status: 500);
    }
  });

  // POST /api/coupons
  router.post('/', (Request req) async {
    final userId = getUserId(req);
    if (userId == null) return jsonError('Non autorisé', status: 401);

    try {
      final comRows = await db.execute(
        Sql.named('SELECT id FROM commercants WHERE utilisateur_id = @u'),
        parameters: {'u': userId},
      );
      if (comRows.isEmpty) return jsonError('Non commerçant', status: 403);
      final commercantId = comRows.first[0] as int;

      final body = jsonDecode(await req.readAsString()) as Map;
      final titre = (body['titre'] ?? '').toString().trim();
      final description = (body['description'] ?? '').toString().trim();
      final reduction = (body['reduction'] as num?)?.toDouble() ?? 0;
      final codePromo =
          (body['code_promo'] ?? '').toString().trim().toUpperCase();
      final dateDebut = (body['date_debut'] ?? '').toString().split('T').first;
      final dateFin = (body['date_fin'] ?? '').toString().split('T').first;
      final categorieId = body['categorie_id'] as int?;
      final stockTotal = body['stock_total'] as int?;
      final imageUrl = body['image_url']?.toString();

      print('📥 POST /coupons: titre=$titre code=$codePromo');

      if (titre.isEmpty || codePromo.isEmpty || description.isEmpty) {
        return jsonError('Titre, description et code promo sont requis');
      }
      if (reduction <= 0 || reduction > 100) {
        return jsonError('Réduction entre 1 et 100%');
      }

      final res = await db.execute(
        Sql.named('''
          INSERT INTO coupons
            (commercant_id, categorie_id, titre, description,
             reduction, code_promo, date_debut, date_fin, stock_total, image_url)
          VALUES (@com, @cat, @titre, @desc, @red, @code,
                  @debut::date, @fin::date, @stock, @img)
          RETURNING id
        '''),
        parameters: {
          'com': commercantId,
          'cat': categorieId,
          'titre': titre,
          'desc': description,
          'red': reduction,
          'code': codePromo,
          'debut': dateDebut,
          'fin': dateFin,
          'stock': stockTotal,
          'img': imageUrl,
        },
      );

      print('✅ Coupon créé id=${res.first[0]}');
      return jsonCreated({'id': res.first[0], 'message': 'Coupon créé !'});
    } catch (e) {
      print('❌ Erreur POST /coupons: $e');
      return jsonError('Code promo déjà utilisé ou données invalides',
          status: 500);
    }
  });

  // PUT /api/coupons/:id
  router.put('/<id>', (Request req, String id) async {
    final userId = getUserId(req);
    if (userId == null) return jsonError('Non autorisé', status: 401);
    try {
      final body = jsonDecode(await req.readAsString()) as Map;
      await db.execute(
        Sql.named('''
          UPDATE coupons SET
            titre       = COALESCE(@titre, titre),
            description = COALESCE(@desc,  description),
            reduction   = COALESCE(@red,   reduction),
            date_fin    = COALESCE(@fin::date, date_fin),
            est_actif   = COALESCE(@actif, est_actif),
            stock_total = COALESCE(@stock, stock_total),
            image_url   = COALESCE(@img,   image_url)
          WHERE id = @id
        '''),
        parameters: {
          'titre': body['titre']?.toString(),
          'desc': body['description']?.toString(),
          'red': (body['reduction'] as num?)?.toDouble(),
          'fin': body['date_fin']?.toString().split('T').first,
          'actif': body['est_actif'] as bool?,
          'stock': body['stock_total'] as int?,
          'img': body['image_url']?.toString(),
          'id': int.tryParse(id) ?? 0,
        },
      );
      return jsonOk({'message': 'Coupon mis à jour'});
    } catch (e) {
      return jsonError('Erreur serveur', status: 500);
    }
  });

  // DELETE /api/coupons/:id
  router.delete('/<id>', (Request req, String id) async {
    final userId = getUserId(req);
    if (userId == null) return jsonError('Non autorisé', status: 401);
    try {
      await db.execute(
        Sql.named('DELETE FROM coupons WHERE id = @id'),
        parameters: {'id': int.tryParse(id) ?? 0},
      );
      return jsonOk({'message': 'Coupon supprimé'});
    } catch (e) {
      return jsonError('Erreur serveur', status: 500);
    }
  });

  // POST /api/coupons/:id/view
  router.post('/<id>/view', (Request req, String id) async {
    final userId = getUserId(req);
    if (userId == null) return jsonError('Non autorisé', status: 401);
    try {
      final couponId = int.tryParse(id) ?? 0;
      await db.execute(
        Sql.named(
            'INSERT INTO coupon_views (coupon_id, utilisateur_id) VALUES (@c, @u)'),
        parameters: {'c': couponId, 'u': userId},
      );
      await db.execute(
        Sql.named('UPDATE coupons SET vues = COALESCE(vues,0)+1 WHERE id=@id'),
        parameters: {'id': couponId},
      );
      return jsonOk({'message': 'Vue enregistrée !'});
    } catch (e) {
      return jsonError('Erreur serveur', status: 500);
    }
  });

  // POST /api/coupons/:id/utiliser
  router.post('/<id>/utiliser', (Request req, String id) async {
    final userId = getUserId(req);
    if (userId == null) return jsonError('Non autorisé', status: 401);
    try {
      final couponId = int.tryParse(id) ?? 0;
      final rows = await db.execute(
        Sql.named(
            'SELECT stock_total, stock_utilise FROM coupons WHERE id=@id'),
        parameters: {'id': couponId},
      );
      if (rows.isNotEmpty) {
        final st = rows.first[0] as int?;
        final su = rows.first[1] as int? ?? 0;
        if (st != null && su >= st) {
          return jsonError('Stock épuisé', status: 409);
        }
      }
      await db.execute(
        Sql.named(
            'INSERT INTO utilisations (utilisateur_id, coupon_id) VALUES (@u,@c)'),
        parameters: {'u': userId, 'c': couponId},
      );
      await db.execute(
        Sql.named(
            'UPDATE coupons SET stock_utilise=COALESCE(stock_utilise,0)+1 WHERE id=@id'),
        parameters: {'id': couponId},
      );
      return jsonOk({'message': 'Coupon utilisé !'});
    } catch (e) {
      return jsonError('Erreur serveur', status: 500);
    }
  });

  // GET /api/coupons/:id/token
  router.get('/<id>/token', (Request req, String id) async {
    final userId = getUserId(req);
    if (userId == null) return jsonError('Non autorisé', status: 401);
    try {
      final couponId = int.tryParse(id) ?? 0;

      // Check if coupon exists and is active
      final rows = await db.execute(
        Sql.named('SELECT id, est_actif, date_fin FROM coupons WHERE id=@id'),
        parameters: {'id': couponId},
      );
      if (rows.isEmpty) return jsonError('Coupon introuvable', status: 404);

      // Generate HMAC
      final env = DotEnv(includePlatformEnvironment: true)..load();
      final secret = env['JWT_SECRET'] ?? 'default_secret_key';
      final now = DateTime.now();
      final rawToken = '\$couponId\$userId\${now.toIso8601String()}';
      final hmac = Hmac(sha256, utf8.encode(secret));
      final digest = hmac.convert(utf8.encode(rawToken));
      final token = digest.toString();

      // Expires in 24 hours
      final expiresAt = now.add(Duration(hours: 24));

      await db.execute(
        Sql.named('''
          INSERT INTO qr_tokens (coupon_id, utilisateur_id, token, expires_at) 
          VALUES (@c, @u, @t, @e)
        '''),
        parameters: {
          'c': couponId,
          'u': userId,
          't': token,
          'e': expiresAt,
        },
      );

      return jsonOk(
          {'token': token, 'expires_at': expiresAt.toIso8601String()});
    } catch (e) {
      print('❌ Erreur GET /coupons/\$id/token: \$e');
      return jsonError('Erreur serveur', status: 500);
    }
  });

  // GET /api/coupons/:id/analytics
  router.get('/<id>/analytics', (Request req, String id) async {
    final userId = getUserId(req);
    if (userId == null) return jsonError('Non autorisé', status: 401);
    try {
      final couponId = int.tryParse(id) ?? 0;
      final stats = await db.execute(
        Sql.named(
            'SELECT COALESCE(vues,0), stock_total, COALESCE(stock_utilise,0) FROM coupons WHERE id=@id'),
        parameters: {'id': couponId},
      );
      final parJour = await db.execute(
        Sql.named('''
          SELECT date_utilisation::date::text, COUNT(*)
          FROM utilisations WHERE coupon_id=@id
            AND date_utilisation >= CURRENT_DATE - INTERVAL '7 days'
          GROUP BY 1 ORDER BY 1
        '''),
        parameters: {'id': couponId},
      );
      final viewDetails = await db.execute(
        Sql.named('''
          SELECT u.id, u.nom, u.prenom, u.photo, v.viewed_at::text
          FROM coupon_views v
          JOIN utilisateurs u ON v.utilisateur_id = u.id
          WHERE v.coupon_id = @id
          ORDER BY v.viewed_at DESC
        '''),
        parameters: {'id': couponId},
      );
      final s = stats.isEmpty ? null : stats.first;
      return jsonOk({
        'vues_total': s?[0] ?? 0,
        'stock_total': s?[1],
        'stock_utilise': s?[2] ?? 0,
        'graphique_7j':
            parJour.map((r) => {'jour': r[0], 'total': r[1]}).toList(),
        'view_details': viewDetails
            .map((r) => {
                  'user_id': r[0],
                  'nom': r[1],
                  'prenom': r[2],
                  'photo': r[3],
                  'viewed_at': r[4],
                })
            .toList(),
      });
    } catch (e) {
      return jsonError('Erreur serveur', status: 500);
    }
  });

  return router;
}

Map<String, dynamic> _rowToMap(dynamic row) => {
      'id': row[0],
      'commercant_id': row[1],
      'categorie_id': row[2],
      'titre': row[3],
      'description': row[4],
      'reduction': row[5],
      'code_promo': row[6],
      'date_debut': row[7]?.toString(),
      'date_fin': row[8]?.toString(),
      'est_actif': row[9],
      'stock_total': row[10],
      'stock_utilise': row[11],
      'vues': row[12],
      'nom_boutique': row[13],
      'adresse': row[14],
      'latitude': row[15],
      'longitude': row[16],
      'categorie_nom': row[17],
      'image_url': row[18],
      'logo_url': row[19],
    };
