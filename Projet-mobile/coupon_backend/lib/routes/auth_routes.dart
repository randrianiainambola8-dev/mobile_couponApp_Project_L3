import 'dart:convert';
import 'package:crypto/crypto.dart';
import 'package:postgres/postgres.dart';
import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';
import '../db/database.dart';
import '../helpers.dart';

Router authRouter() {
  final router = Router();

  // ── POST /api/auth/register ───────────────────────────
  router.post('/register', (Request req) async {
    try {
      final body = jsonDecode(await req.readAsString()) as Map;
      final nom = (body['nom'] ?? '').toString().trim();
      final prenom = (body['prenom'] ?? '').toString().trim();
      final email = (body['email'] ?? '').toString().trim().toLowerCase();
      final mdp = (body['mot_de_passe'] ?? '').toString();
      final role = (body['role'] ?? 'client').toString();

      if (nom.isEmpty || prenom.isEmpty || email.isEmpty || mdp.isEmpty)
        return jsonError('Tous les champs sont obligatoires');
      if (!email.contains('@')) return jsonError('Email invalide');
      if (mdp.length < 6) return jsonError('Minimum 6 caractères');
      if (role != 'client' && role != 'commercant')
        return jsonError('Rôle invalide');

      final existing = await db.execute(
        Sql.named('SELECT id FROM utilisateurs WHERE email = @e'),
        parameters: {'e': email},
      );
      if (existing.isNotEmpty)
        return jsonError('Cet email est déjà utilisé', status: 409);

      final hash = sha256.convert(utf8.encode(mdp)).toString();

      final res = await db.execute(
        Sql.named('''
          INSERT INTO utilisateurs (nom, prenom, email, mot_de_passe, role)
          VALUES (@n, @p, @e, @h, @r) RETURNING id
        '''),
        parameters: {'n': nom, 'p': prenom, 'e': email, 'h': hash, 'r': role},
      );
      final userId = res.first[0] as int;

      if (role == 'commercant') {
        await db.execute(
          Sql.named('''
            INSERT INTO commercants (utilisateur_id, nom_boutique)
            VALUES (@u, @n)
          '''),
          parameters: {'u': userId, 'n': 'Boutique de $prenom $nom'},
        );
      }

      return jsonCreated({
        'token': createToken(userId, role),
        'user': {
          'id': userId,
          'nom': nom,
          'prenom': prenom,
          'email': email,
          'role': role,
          'photo_url': null,
        },
      });
    } catch (e) {
      print('❌ Erreur register: $e');
      return jsonError('Erreur serveur', status: 500);
    }
  });

  // ── POST /api/auth/login ──────────────────────────────
  router.post('/login', (Request req) async {
    try {
      final body = jsonDecode(await req.readAsString()) as Map;
      final email = (body['email'] ?? '').toString().trim().toLowerCase();
      final mdp = (body['mot_de_passe'] ?? '').toString();

      if (email.isEmpty || mdp.isEmpty)
        return jsonError('Email et mot de passe requis');

      final hash = sha256.convert(utf8.encode(mdp)).toString();

      final rows = await db.execute(
        Sql.named('''
          SELECT id, nom, prenom, email, role, photo
          FROM utilisateurs
          WHERE email = @e AND mot_de_passe = @h
        '''),
        parameters: {'e': email, 'h': hash},
      );

      if (rows.isEmpty)
        return jsonError('Email ou mot de passe incorrect', status: 401);

      return jsonOk({
        'token': createToken(rows.first[0] as int, rows.first[4] as String),
        'user': {
          'id': rows.first[0],
          'nom': rows.first[1],
          'prenom': rows.first[2],
          'email': rows.first[3],
          'role': rows.first[4],
          'photo_url': rows.first[5],
        },
      });
    } catch (e) {
      print('❌ Erreur login: $e');
      return jsonError('Erreur serveur', status: 500);
    }
  });

  // ── GET /api/auth/me ──────────────────────────────────
  router.get('/me', (Request req) async {
    final userId = getUserId(req);
    if (userId == null) return jsonError('Non autorisé', status: 401);
    try {
      final rows = await db.execute(
        Sql.named('''
          SELECT id, nom, prenom, email, role, photo
          FROM utilisateurs WHERE id = @id
        '''),
        parameters: {'id': userId},
      );
      if (rows.isEmpty) return jsonError('Introuvable', status: 404);
      return jsonOk({
        'id': rows.first[0],
        'nom': rows.first[1],
        'prenom': rows.first[2],
        'email': rows.first[3],
        'role': rows.first[4],
        'photo_url': rows.first[5],
      });
    } catch (e) {
      print('❌ Erreur GET /me: $e');
      return jsonError('Erreur serveur', status: 500);
    }
  });

  // ── PUT /api/auth/profil ──────────────────────────────
  router.put('/profil', (Request req) async {
    final userId = getUserId(req);
    if (userId == null) return jsonError('Non autorisé', status: 401);
    try {
      final body = jsonDecode(await req.readAsString()) as Map;
      final nom = body['nom']?.toString().trim();
      final prenom = body['prenom']?.toString().trim();
      final photo = body['photo']?.toString().trim();

      // Ignorer les chaînes vides pour ne pas écraser avec ""
      await db.execute(
        Sql.named('''
          UPDATE utilisateurs SET
            nom    = CASE WHEN @nom    IS NOT NULL AND @nom    != '' 
                         THEN @nom    ELSE nom    END,
            prenom = CASE WHEN @prenom IS NOT NULL AND @prenom != '' 
                         THEN @prenom ELSE prenom END,
            photo  = CASE WHEN @photo  IS NOT NULL AND @photo  != '' 
                         THEN @photo  ELSE photo  END
          WHERE id = @id
        '''),
        parameters: {
          'nom': nom,
          'prenom': prenom,
          'photo': photo,
          'id': userId
        },
      );

      final rows = await db.execute(
        Sql.named('''
          SELECT id, nom, prenom, email, role, photo
          FROM utilisateurs WHERE id = @id
        '''),
        parameters: {'id': userId},
      );

      return jsonOk({
        'message': 'Profil mis à jour',
        'user': {
          'id': rows.first[0],
          'nom': rows.first[1],
          'prenom': rows.first[2],
          'email': rows.first[3],
          'role': rows.first[4],
          'photo_url': rows.first[5],
        },
      });
    } catch (e) {
      print('❌ Erreur PUT /auth/profil: $e');
      return jsonError('Erreur serveur', status: 500);
    }
  });

  return router;
}
