import 'dart:convert';
import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';

/// Sponsor and team logos, stored once in `logos/{id}`.
///
/// Matches and tournaments only keep the logo id, so the match document that
/// changes every ball stays small and viewers download each logo once.
class LogoRepository {
  LogoRepository(this._db, this._currentUid);

  final FirebaseFirestore _db;
  final String? Function() _currentUid;
  final _cache = <String, Future<Uint8List?>>{};

  CollectionReference<Map<String, dynamic>> get _logos =>
      _db.collection('logos');

  /// Saves a small PNG and returns its id.
  Future<String> save(Uint8List png) async {
    final doc = _logos.doc();
    await doc.set({
      'data': base64Encode(png),
      'ownerId': _currentUid()!,
      'createdAt': FieldValue.serverTimestamp(),
    });
    _cache[doc.id] = Future.value(png);
    return doc.id;
  }

  /// Loads a logo once per app run. Returns null for an empty or missing id.
  Future<Uint8List?> load(String id) {
    if (id.isEmpty) return Future.value(null);
    return _cache.putIfAbsent(id, () async {
      try {
        final snap = await _logos.doc(id).get();
        final data = snap.data()?['data'] as String?;
        return data == null ? null : base64Decode(data);
      } catch (_) {
        _cache.remove(id);
        return null;
      }
    });
  }
}
