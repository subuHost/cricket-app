import 'package:cloud_firestore/cloud_firestore.dart';

import 'package:cricket_app/core/data/firestore_read.dart';

// ---------------------------------------------------------------------------
// Teams
// ---------------------------------------------------------------------------

class Team {
  Team({
    required this.id,
    required this.name,
    required this.shortName,
    this.city = '',
    required this.ownerId,
    List<String>? playerIds,
    this.captainId,
    this.viceCaptainId,
    this.keeperId,
    this.colorValue = 0xFF1E6F3E,
  }) : playerIds = playerIds ?? [];

  final String id;
  String name;
  String shortName;
  String city;
  final String ownerId;
  final List<String> playerIds;
  String? captainId;
  String? viceCaptainId;
  String? keeperId;
  int colorValue;

  Map<String, dynamic> toMap() => {
    'name': name,
    'nameLower': name.toLowerCase(),
    'shortName': shortName,
    'city': city,
    'ownerId': ownerId,
    'playerIds': playerIds,
    'captainId': captainId,
    'viceCaptainId': viceCaptainId,
    'keeperId': keeperId,
    'colorValue': colorValue,
  };

  static Team fromDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
    final m = doc.data() ?? {};
    return Team(
      id: doc.id,
      name: m['name'] as String? ?? '',
      shortName: m['shortName'] as String? ?? '',
      city: m['city'] as String? ?? '',
      ownerId: m['ownerId'] as String? ?? '',
      playerIds: readStrings(m['playerIds']),
      captainId: m['captainId'] as String?,
      viceCaptainId: m['viceCaptainId'] as String?,
      keeperId: m['keeperId'] as String?,
      colorValue: readInt(m['colorValue'], 0xFF1E6F3E),
    );
  }
}
