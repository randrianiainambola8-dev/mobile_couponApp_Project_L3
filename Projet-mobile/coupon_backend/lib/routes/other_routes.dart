import 'dart:convert';
import 'package:postgres/postgres.dart';
import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';
import '../db/database.dart';
import '../helpers.dart';

// ─── FAVORIS ────────────────────────────────────────────────
Router favorisRouter() {
  final router = Router();

  router.get('/', (Request req) async {
    final userId = getUserId(req);
    if (userId == null) return jsonError('Non autorisé', status: 401);
    try {
      final rows = await db.execute(
        Sql.named('''
          SELECT c.id, c.commercant_id, c.titre, c.description,
                 c.reduction, c.code_promo,
                 c.date_debut::text, c.date_fin::text, c.est_actif,
                 c.stock_total, c.stock_utilise,
                 com.nom_boutique, com.adresse, com.logo_url,
                 com.latitude, com.longitude,
                 cat.nom AS categorie_nom,
                 c.image_url
          FROM favoris f
          JOIN coupons c       ON f.coupon_id     = c.id
          JOIN commercants com ON c.commercant_id = com.id
          LEFT JOIN categories cat ON c.categorie_id = cat.id
          WHERE f.utilisateur_id = @u
          ORDER BY f.created_at DESC
        '''),
        parameters: {'u': userId},
      );
      return jsonOk(rows
          .map((r) => {
                'id': r[0],
                'commercant_id': r[1],
                'titre': r[2],
                'description': r[3],
                'reduction': r[4],
                'code_promo': r[5],
                'date_debut': r[6]?.toString(),
                'date_fin': r[7]?.toString(),
                'est_actif': r[8],
                'stock_total': r[9],
                'stock_utilise': r[10],
                'nom_boutique': r[11],
                'adresse': r[12],
                'logo_url': r[13],
                'latitude': r[14],
                'longitude': r[15],
                'categorie_nom': r[16],
                'image_url': r[17],
              })
          .toList());
    } catch (e) {
      print('Erreur GET /favoris: $e');
      return jsonError('Erreur serveur', status: 500);
    }
  });

  router.post('/', (Request req) async {
    final userId = getUserId(req);
    if (userId == null) return jsonError('Non autorisé', status: 401);
    try {
      final body = jsonDecode(await req.readAsString()) as Map;
      final couponId = body['coupon_id'] as int?;
      if (couponId == null) return jsonError('coupon_id requis');

      final existing = await db.execute(
        Sql.named(
            'SELECT id FROM favoris WHERE utilisateur_id=@u AND coupon_id=@c'),
        parameters: {'u': userId, 'c': couponId},
      );
      if (existing.isNotEmpty) {
        await db.execute(
          Sql.named(
              'DELETE FROM favoris WHERE utilisateur_id=@u AND coupon_id=@c'),
          parameters: {'u': userId, 'c': couponId},
        );
        return jsonOk({'message': 'Retiré des favoris', 'action': 'removed'});
      } else {
        await db.execute(
          Sql.named(
              'INSERT INTO favoris (utilisateur_id, coupon_id) VALUES (@u,@c)'),
          parameters: {'u': userId, 'c': couponId},
        );
        return jsonCreated(
            {'message': 'Ajouté aux favoris', 'action': 'added'});
      }
    } catch (e) {
      return jsonError('Erreur serveur', status: 500);
    }
  });

  return router;
}

// ─── HISTORIQUE ──────────────────────────────────────────────
Router mesCouponsRouter() {
  final router = Router();

  router.get('/', (Request req) async {
    final userId = getUserId(req);
    if (userId == null) return jsonError('Non autorisé', status: 401);
    try {
      final rows = await db.execute(
        Sql.named('''
          SELECT c.id, c.titre, c.description, c.reduction, c.code_promo,
                 c.date_debut::text, c.date_fin::text,
                 com.nom_boutique, u.date_utilisation::text
          FROM utilisations u
          JOIN coupons c       ON u.coupon_id     = c.id
          JOIN commercants com ON c.commercant_id = com.id
          WHERE u.utilisateur_id = @uid
          ORDER BY u.date_utilisation DESC
        '''),
        parameters: {'uid': userId},
      );
      return jsonOk(rows
          .map((r) => {
                'id': r[0],
                'titre': r[1],
                'description': r[2],
                'reduction': r[3],
                'code_promo': r[4],
                'date_debut': r[5]?.toString(),
                'date_fin': r[6]?.toString(),
                'nom_boutique': r[7],
                'date_utilisation': r[8]?.toString(),
                'commercant_id': 0,
                'est_actif': true,
                'latitude': null,
                'longitude': null,
                'categorie_nom': null,
              })
          .toList());
    } catch (e) {
      return jsonError('Erreur serveur', status: 500);
    }
  });

  return router;
}

// ─── CATEGORIES ──────────────────────────────────────────────
Router categoriesRouter() {
  final router = Router();

  router.get('/', (Request req) async {
    try {
      final rows = await db.execute(
        Sql.named('SELECT id, nom, icone FROM categories ORDER BY id'),
      );
      return jsonOk(
          rows.map((r) => {'id': r[0], 'nom': r[1], 'icone': r[2]}).toList());
    } catch (e) {
      return jsonError('Erreur serveur', status: 500);
    }
  });

  return router;
}

// ─── NOTIFICATIONS ───────────────────────────────────────────
Router notificationsRouter() {
  final router = Router();

  // GET /api/notifications
  router.get('/', (Request req) async {
    final userId = getUserId(req);
    if (userId == null) return jsonError('Non autorisé', status: 401);
    try {
      final rows = await db.execute(
        Sql.named('''
          SELECT id, titre, message, type, lu, coupon_id, created_at::text
          FROM notifications
          WHERE utilisateur_id = @u
          ORDER BY created_at DESC
          LIMIT 50
        '''),
        parameters: {'u': userId},
      );
      return jsonOk(rows
          .map((r) => {
                'id': r[0],
                'titre': r[1],
                'message': r[2],
                'type': r[3],
                'lu': r[4],
                'coupon_id': r[5],
                'created_at': r[6]?.toString(),
              })
          .toList());
    } catch (e) {
      return jsonError('Erreur serveur', status: 500);
    }
  });

  // PUT /api/notifications/:id/lire
  router.put('/<id>/lire', (Request req, String id) async {
    final userId = getUserId(req);
    if (userId == null) return jsonError('Non autorisé', status: 401);
    try {
      await db.execute(
        Sql.named(
            'UPDATE notifications SET lu = true WHERE id = @id AND utilisateur_id = @u'),
        parameters: {'id': int.tryParse(id) ?? 0, 'u': userId},
      );
      return jsonOk({'message': 'Lu'});
    } catch (e) {
      return jsonError('Erreur serveur', status: 500);
    }
  });

  // PUT /api/notifications/tout-lire
  router.put('/tout-lire', (Request req) async {
    final userId = getUserId(req);
    if (userId == null) return jsonError('Non autorisé', status: 401);
    try {
      await db.execute(
        Sql.named(
            'UPDATE notifications SET lu = true WHERE utilisateur_id = @u'),
        parameters: {'u': userId},
      );
      return jsonOk(
          {'message': 'Toutes les notifications marquées comme lues'});
    } catch (e) {
      return jsonError('Erreur serveur', status: 500);
    }
  });

  return router;
}

// ─── COMMERÇANT ──────────────────────────────────────────────
Future<void> _logScan(int commercantId, int? userId, int? couponId,
    String resultat, String? token) async {
  try {
    await db.execute(
      Sql.named('''
        INSERT INTO scan_logs (commercant_id, utilisateur_id, coupon_id, resultat, token_utilise)
        VALUES (@com, @u, @c, @r, @t)
      '''),
      parameters: {
        'com': commercantId,
        'u': userId,
        'c': couponId,
        'r': resultat,
        't': token,
      },
    );
  } catch (e) {
    print('Erreur log scan: \$e');
  }
}

Future<void> _createNotification(int userId, String titre, String message,
    String type, int? couponId) async {
  try {
    await db.execute(
      Sql.named('''
        INSERT INTO notifications (utilisateur_id, titre, message, type, coupon_id)
        VALUES (@u, @titre, @msg, @type, @c)
      '''),
      parameters: {
        'u': userId,
        'titre': titre,
        'msg': message,
        'type': type,
        'c': couponId,
      },
    );

    // Simulate FCM Push Notification
    print('🔔 [FCM PUSH] To User \$userId -> \$titre : \$message');
  } catch (e) {
    print('Erreur creation notif: \$e');
  }
}

Router commercantRouter() {
  final router = Router();

  // POST /api/commercant/scan
  router.post('/scan', (Request req) async {
    final userId = getUserId(req);
    if (userId == null) return jsonError('Non autorisé', status: 401);

    int? commercantId;
    try {
      final comRows = await db.execute(
        Sql.named('SELECT id FROM commercants WHERE utilisateur_id = @u'),
        parameters: {'u': userId},
      );
      if (comRows.isEmpty) return jsonError('Non commerçant', status: 403);
      commercantId = comRows.first[0] as int;

      final body = jsonDecode(await req.readAsString()) as Map;
      final token = body['token']?.toString();
      final couponIdFromApp =
          body['coupon_id']?.toString(); // Optionally passed for manual entry

      if (token == null && couponIdFromApp == null) {
        return jsonError('Token ou code requis', status: 400);
      }

      // Check token
      final tokenRows = await db.execute(
        Sql.named('''
          SELECT t.id, t.coupon_id, t.utilisateur_id, t.expires_at, t.used,
                 c.commercant_id, c.date_fin, c.est_actif, c.code_promo,
                 u.nom, u.prenom, u.email, u.photo,
                 com.nom_boutique
          FROM qr_tokens t
          JOIN coupons c ON t.coupon_id = c.id
          JOIN utilisateurs u ON t.utilisateur_id = u.id
          JOIN commercants com ON c.commercant_id = com.id
          WHERE t.token = @token
        '''),
        parameters: {
          'token': token ?? couponIdFromApp
        }, // manual entry might send token as code
      );

      if (tokenRows.isEmpty) {
        // Log frauduleux
        await _logScan(commercantId, null, null, 'frauduleux', token);
        return jsonError('Coupon frauduleux détecté', status: 400);
      }

      final r = tokenRows.first;
      final tId = r[0] as int;
      final couponId = r[1] as int;
      final clientUserId = r[2] as int;
      final expiresAt = r[3] as DateTime;
      final used = r[4] as bool;
      final cCommercantId = r[5] as int;
      final dateFin = r[6] as DateTime;
      final estActif = r[7] as bool;
      final codePromo = r[8] as String;
      final clientNom = "\${r[10]} \${r[9]}".trim();
      final clientEmail = r[11] as String;
      final clientPhoto = r[12]?.toString();
      final nomBoutique = r[13] as String;

      final userDetails = {
        'nom': clientNom,
        'email': clientEmail,
        'photo': clientPhoto,
      };

      final couponDetails = {
        'id': couponId,
        'code_promo': codePromo,
        'date_fin': dateFin.toIso8601String(),
        'nom_boutique': nomBoutique,
      };

      if (cCommercantId != commercantId) {
        await _logScan(
            commercantId, clientUserId, couponId, 'invalide_commercant', token);
        return jsonError("Ce coupon n'appartient pas a votre commerce",
            status: 403);
      }

      if (used) {
        await _logScan(
            commercantId, clientUserId, couponId, 'deja_utilise', token);
        return jsonOk({
          'statut': 'deja_utilise',
          'utilisateur': userDetails,
          'coupon': couponDetails,
          'message': 'Coupon déjà utilisé',
        });
      }

      if (DateTime.now().isAfter(expiresAt) ||
          DateTime.now().isAfter(dateFin) ||
          !estActif) {
        await _logScan(commercantId, clientUserId, couponId, 'expire', token);
        return jsonOk({
          'statut': 'expire',
          'utilisateur': userDetails,
          'coupon': couponDetails,
          'message': 'Coupon expiré',
        });
      }

      // Valid coupon
      return jsonOk({
        'statut': 'valide',
        'utilisateur': userDetails,
        'coupon': couponDetails,
        'token_id':
            tId, // Send token id back to be marked as used upon validation
        'message': 'Coupon valide',
      });
    } catch (e) {
      print('❌ Erreur POST /commercant/scan: \$e');
      return jsonError('Erreur serveur', status: 500);
    }
  });

  // POST /api/commercant/valider_scan
  router.post('/valider_scan', (Request req) async {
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
      final tokenId = int.tryParse(body['token_id']?.toString() ?? '');

      if (tokenId == null) return jsonError('token_id requis', status: 400);

      // Verify token
      final tokenRows = await db.execute(
        Sql.named(
            'SELECT coupon_id, utilisateur_id, used FROM qr_tokens WHERE id=@id'),
        parameters: {'id': tokenId},
      );

      if (tokenRows.isEmpty || tokenRows.first[2] == true) {
        return jsonError('Token invalide ou déjà utilisé', status: 400);
      }

      final couponId = tokenRows.first[0] as int;
      final clientUserId = tokenRows.first[1] as int;

      // Mark token as used
      await db.execute(
        Sql.named('UPDATE qr_tokens SET used = TRUE WHERE id=@id'),
        parameters: {'id': tokenId},
      );

      // Add to utilisations table
      await db.execute(
        Sql.named(
            'INSERT INTO utilisations (utilisateur_id, coupon_id) VALUES (@u,@c)'),
        parameters: {'u': clientUserId, 'c': couponId},
      );

      // Update coupon stock_utilise
      await db.execute(
        Sql.named(
            'UPDATE coupons SET stock_utilise=COALESCE(stock_utilise,0)+1 WHERE id=@id'),
        parameters: {'id': couponId},
      );

      // Log successful scan
      await _logScan(commercantId, clientUserId, couponId, 'valide', null);

      // Create notification for merchant
      await _createNotification(userId, 'Coupon utilisé',
          'Un utilisateur a validé le coupon #\$couponId', 'info', couponId);

      // Create notification for user
      await _createNotification(
          clientUserId,
          'Coupon validé',
          'Votre coupon a bien été validé par le commerçant.',
          'success',
          couponId);

      return jsonOk({'message': 'Coupon validé et marqué comme utilisé !'});
    } catch (e) {
      print('❌ Erreur POST /commercant/valider_scan: \$e');
      return jsonError('Erreur serveur', status: 500);
    }
  });

  // GET /api/commercant/coupons
  router.get('/coupons', (Request req) async {
    final userId = getUserId(req);
    if (userId == null) return jsonError('Non autorisé', status: 401);
    try {
      final comRows = await db.execute(
        Sql.named('SELECT id FROM commercants WHERE utilisateur_id = @u'),
        parameters: {'u': userId},
      );
      if (comRows.isEmpty) return jsonError('Non commerçant', status: 403);
      final commercantId = comRows.first[0] as int;

      final rows = await db.execute(
        Sql.named('''
          SELECT c.id, c.commercant_id, c.titre, c.description,
                 c.reduction, c.code_promo,
                 c.date_debut::text, c.date_fin::text, c.est_actif,
                 c.stock_total, c.stock_utilise, c.vues,
                 cat.nom AS categorie_nom
          FROM coupons c
          LEFT JOIN categories cat ON c.categorie_id = cat.id
          WHERE c.commercant_id = @com
          ORDER BY c.created_at DESC
        '''),
        parameters: {'com': commercantId},
      );
      return jsonOk(rows
          .map((r) => {
                'id': r[0],
                'commercant_id': r[1],
                'titre': r[2],
                'description': r[3],
                'reduction': r[4],
                'code_promo': r[5],
                'date_debut': r[6]?.toString(),
                'date_fin': r[7]?.toString(),
                'est_actif': r[8],
                'stock_total': r[9],
                'stock_utilise': r[10],
                'vues': r[11],
                'categorie_nom': r[12],
                'nom_boutique': null,
                'adresse': null,
                'latitude': null,
                'longitude': null,
              })
          .toList());
    } catch (e) {
      print('Erreur GET /commercant/coupons: $e');
      return jsonError('Erreur serveur', status: 500);
    }
  });

  // GET /api/commercant/stats
  router.get('/stats', (Request req) async {
    final userId = getUserId(req);
    if (userId == null) return jsonError('Non autorisé', status: 401);
    try {
      final comRows = await db.execute(
        Sql.named('SELECT id FROM commercants WHERE utilisateur_id = @u'),
        parameters: {'u': userId},
      );
      if (comRows.isEmpty) return jsonError('Non commerçant', status: 403);
      final commercantId = comRows.first[0] as int;

      final total = await db.execute(
        Sql.named('SELECT COUNT(*) FROM coupons WHERE commercant_id = @c'),
        parameters: {'c': commercantId},
      );
      final actifs = await db.execute(
        Sql.named('''
          SELECT COUNT(*) FROM coupons
          WHERE commercant_id = @c AND est_actif = true AND date_fin >= CURRENT_DATE
        '''),
        parameters: {'c': commercantId},
      );
      final utilisations = await db.execute(
        Sql.named('''
          SELECT COUNT(*) FROM utilisations u
          JOIN coupons c ON u.coupon_id = c.id
          WHERE c.commercant_id = @c
        '''),
        parameters: {'c': commercantId},
      );
      final vues = await db.execute(
        Sql.named('''
          SELECT COALESCE(SUM(c.vues), 0) FROM coupons c
          WHERE c.commercant_id = @c
        '''),
        parameters: {'c': commercantId},
      );

      // Utilisations des 7 derniers jours (pour graphique)
      final graphique = await db.execute(
        Sql.named('''
          SELECT u.date_utilisation::date::text as jour, COUNT(*) as total
          FROM utilisations u
          JOIN coupons c ON u.coupon_id = c.id
          WHERE c.commercant_id = @c
            AND u.date_utilisation >= CURRENT_DATE - INTERVAL '7 days'
          GROUP BY jour ORDER BY jour ASC
        '''),
        parameters: {'c': commercantId},
      );

      return jsonOk({
        'total_coupons': total.first[0],
        'coupons_actifs': actifs.first[0],
        'total_utilisations': utilisations.first[0],
        'total_vues': vues.first[0],
        'graphique_7j': graphique
            .map((r) => {
                  'jour': r[0],
                  'total': r[1],
                })
            .toList(),
      });
    } catch (e) {
      print('Erreur /commercant/stats: $e');
      return jsonError('Erreur serveur', status: 500);
    }
  });

  // ── GET /api/commercant/profil ────────────────────────
  router.get('/profil', (Request req) async {
    final userId = getUserId(req);
    if (userId == null) return jsonError('Non autorisé', status: 401);
    try {
      final rows = await db.execute(
        Sql.named('''
        SELECT nom_boutique, adresse, telephone, logo_url,
               description, latitude, longitude
        FROM commercants
        WHERE utilisateur_id = @uid
      '''),
        parameters: {'uid': userId},
      );
      if (rows.isEmpty) return jsonError('Commerçant introuvable', status: 404);
      final r = rows.first;
      return jsonOk({
        'nom_boutique': r[0],
        'adresse': r[1],
        'telephone': r[2],
        'logo_url': r[3],
        'description': r[4],
        'latitude': r[5],
        'longitude': r[6],
      });
    } catch (e) {
      print('❌ GET /commercant/profil: $e');
      return jsonError('Erreur serveur: $e', status: 500);
    }
  });

// ── PUT /api/commercant/profil ────────────────────────
  router.put('/profil', (Request req) async {
    final userId = getUserId(req);
    if (userId == null) return jsonError('Non autorisé', status: 401);
    try {
      final body = jsonDecode(await req.readAsString()) as Map;

      final nomBoutique = body['nom_boutique']?.toString().trim();
      final adresse = body['adresse']?.toString().trim();
      final telephone = body['telephone']?.toString().trim();
      final logoUrl = body['logo_url']?.toString().trim();
      final description = body['description']?.toString().trim();

      // Latitude / longitude : accepte String ou num
      double? latitude;
      double? longitude;
      final latRaw = body['latitude'];
      final lngRaw = body['longitude'];
      if (latRaw != null) latitude = double.tryParse(latRaw.toString());
      if (lngRaw != null) longitude = double.tryParse(lngRaw.toString());

      await db.execute(
        Sql.named('''
        UPDATE commercants SET
          nom_boutique = COALESCE(
            NULLIF(@nom,  ''), nom_boutique),
          adresse      = COALESCE(
            NULLIF(@adr,  ''), adresse),
          telephone    = COALESCE(
            NULLIF(@tel,  ''), telephone),
          logo_url     = COALESCE(
            NULLIF(@logo, ''), logo_url),
          description  = COALESCE(
            NULLIF(@desc, ''), description),
          latitude     = COALESCE(@lat,  latitude),
          longitude    = COALESCE(@lng,  longitude)
        WHERE utilisateur_id = @uid
      '''),
        parameters: {
          'nom': nomBoutique,
          'adr': adresse,
          'tel': telephone,
          'logo': logoUrl,
          'desc': description,
          'lat': latitude,
          'lng': longitude,
          'uid': userId,
        },
      );

      final rows = await db.execute(
        Sql.named('''
        SELECT nom_boutique, adresse, telephone, logo_url,
               description, latitude, longitude
        FROM commercants WHERE utilisateur_id = @uid
      '''),
        parameters: {'uid': userId},
      );

      if (rows.isEmpty) return jsonError('Commerçant introuvable', status: 404);
      final r = rows.first;

      return jsonOk({
        'message': 'Profil boutique mis à jour',
        'commercant': {
          'nom_boutique': r[0],
          'adresse': r[1],
          'telephone': r[2],
          'logo_url': r[3],
          'description': r[4],
          'latitude': r[5],
          'longitude': r[6],
        },
      });
    } catch (e) {
      print('❌ PUT /commercant/profil: $e');
      return jsonError('Erreur serveur: $e', status: 500);
    }
  });
  // GET /api/commercant/horaires
  router.get('/horaires', (Request req) async {
    final userId = getUserId(req);
    if (userId == null) return jsonError('Non autorisé', status: 401);
    try {
      final comRows = await db.execute(
        Sql.named('SELECT id FROM commercants WHERE utilisateur_id = @u'),
        parameters: {'u': userId},
      );
      if (comRows.isEmpty) return jsonError('Non commerçant', status: 403);
      final commercantId = comRows.first[0] as int;

      final rows = await db.execute(
        Sql.named('''
          SELECT jour, heure_ouv::text, heure_ferm::text, ferme
          FROM horaires WHERE commercant_id = @c ORDER BY jour
        '''),
        parameters: {'c': commercantId},
      );
      return jsonOk(rows
          .map((r) => {
                'jour': r[0],
                'heure_ouv': r[1],
                'heure_ferm': r[2],
                'ferme': r[3],
              })
          .toList());
    } catch (e) {
      return jsonError('Erreur serveur', status: 500);
    }
  });

  // PUT /api/commercant/horaires
  router.put('/horaires', (Request req) async {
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
      final horaires = body['horaires'] as List? ?? [];

      for (final h in horaires) {
        await db.execute(
          Sql.named('''
            INSERT INTO horaires (commercant_id, jour, heure_ouv, heure_ferm, ferme)
            VALUES (@c, @j, @ouv, @ferm, @ferme)
            ON CONFLICT (commercant_id, jour) DO UPDATE SET
              heure_ouv  = EXCLUDED.heure_ouv,
              heure_ferm = EXCLUDED.heure_ferm,
              ferme      = EXCLUDED.ferme
          '''),
          parameters: {
            'c': commercantId,
            'j': h['jour'] as int,
            'ouv': h['heure_ouv']?.toString(),
            'ferm': h['heure_ferm']?.toString(),
            'ferme': h['ferme'] as bool? ?? false,
          },
        );
      }
      return jsonOk({'message': 'Horaires mis à jour'});
    } catch (e) {
      print('Erreur PUT /commercant/horaires: $e');
      return jsonError('Erreur serveur', status: 500);
    }
  });

  return router;
}
