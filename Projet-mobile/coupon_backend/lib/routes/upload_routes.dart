import 'dart:io';
import 'dart:typed_data';
import 'package:mime/mime.dart';
import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';
import '../helpers.dart';

Router uploadRouter() {
  final router = Router();

  /// POST /api/upload/image
  /// Reçoit une image en multipart/form-data et la sauvegarde dans uploads/
  /// Retourne { "url": "http://IP:3000/uploads/nom_fichier.jpg" }
  router.post('/image', (Request req) async {
    // Vérifier l'authentification
    final userId = getUserId(req);
    if (userId == null) return jsonError('Non autorisé', status: 401);

    try {
      final contentType = req.headers['content-type'] ?? '';

      if (!contentType.contains('multipart/form-data')) {
        return jsonError(
            'Content-Type multipart/form-data requis. Reçu : $contentType');
      }

      // Extraire le boundary du Content-Type
      // Ex: "multipart/form-data; boundary=----FormBoundary..."
      String? boundary;
      for (final part in contentType.split(';')) {
        final trimmed = part.trim();
        if (trimmed.startsWith('boundary=')) {
          boundary = trimmed.substring('boundary='.length).trim();
          // Supprimer les guillemets éventuels
          boundary = boundary.replaceAll('"', '');
          break;
        }
      }

      if (boundary == null || boundary.isEmpty) {
        return jsonError('Boundary multipart introuvable dans Content-Type');
      }

      // Lire tous les bytes du body
      final bodyBytes = <int>[];
      await for (final chunk in req.read()) {
        bodyBytes.addAll(chunk);
      }

      if (bodyBytes.isEmpty) {
        return jsonError('Corps de la requête vide');
      }

      // Parser le multipart avec le package mime
      final transformer = MimeMultipartTransformer(boundary);
      final bodyStream = Stream.fromIterable([Uint8List.fromList(bodyBytes)]);
      final parts = await transformer.bind(bodyStream).toList();

      if (parts.isEmpty) {
        return jsonError('Aucune partie multipart trouvée');
      }

      // Chercher la partie "file"
      MimeMultipart? filePart;
      for (final part in parts) {
        final disposition = part.headers['content-disposition'] ?? '';
        if (disposition.contains('name="file"') ||
            disposition.contains("name='file'")) {
          filePart = part;
          break;
        }
      }
      // Si pas trouvé avec name="file", prendre la première partie
      filePart ??= parts.first;

      // Lire les bytes du fichier
      final fileBytes = <int>[];
      await for (final chunk in filePart) {
        fileBytes.addAll(chunk);
      }

      if (fileBytes.isEmpty) {
        return jsonError('Fichier vide reçu');
      }

      // Déterminer l'extension selon le Content-Type de la partie
      final fileMimeType = filePart.headers['content-type'] ?? 'image/jpeg';
      String ext;
      if (fileMimeType.contains('png')) {
        ext = 'png';
      } else if (fileMimeType.contains('gif')) {
        ext = 'gif';
      } else if (fileMimeType.contains('webp')) {
        ext = 'webp';
      } else {
        ext = 'jpg';
      }

      // Créer le dossier uploads/ si absent
      final uploadsDir = Directory('uploads');
      if (!uploadsDir.existsSync()) {
        uploadsDir.createSync(recursive: true);
      }

      // Nom de fichier unique
      final timestamp = DateTime.now().millisecondsSinceEpoch;
      final fileName = 'user_${userId}_$timestamp.$ext';
      final filePath = '${uploadsDir.path}/$fileName';

      // Écrire le fichier sur disque
      await File(filePath).writeAsBytes(fileBytes);
      print('✅ Image sauvegardée : $filePath (${fileBytes.length} bytes)');

      // Construire l'URL publique à partir de l'IP détectée
      final host = req.headers['host'] ?? 'localhost:3000';
      // host = "192.168.137.218:3000" ou "localhost:3000"
      final scheme = 'http'; // Utilisez 'https' si vous avez un certificat SSL
      final publicUrl = '$scheme://$host/uploads/$fileName';

      return jsonOk({
        'url': publicUrl,
        'fileName': fileName,
        'size': fileBytes.length,
      });
    } catch (e, stack) {
      print('❌ Erreur upload image: $e');
      print(stack);
      return jsonError('Erreur serveur upload: $e', status: 500);
    }
  });

  return router;
}
