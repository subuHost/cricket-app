import 'package:cloud_firestore/cloud_firestore.dart';

/// Small helpers to read loosely typed Firestore maps safely.
int readInt(Object? v, [int fallback = 0]) => (v as num?)?.toInt() ?? fallback;

List<String> readStrings(Object? v) =>
    (v as List?)?.map((e) => e as String).toList() ?? <String>[];

Map<String, dynamic> readMap(Object? v) =>
    v == null ? <String, dynamic>{} : Map<String, dynamic>.from(v as Map);

/// Typed document snapshot used by every model's `fromDoc`.
typedef Doc = DocumentSnapshot<Map<String, dynamic>>;
