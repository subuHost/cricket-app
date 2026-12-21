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
    List<String>? admins,
    this.recruiting = false,
    this.locality = '',
    this.geohash5 = '',
  }) : playerIds = playerIds ?? [],
       admins = admins ?? [];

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

  /// People (user ids) who can manage the team besides its owner. Added in
  /// Step 14; older teams have only `ownerId`, which always counts as admin.
  final List<String> admins;

  /// The team is looking for players (shown in the finder, Step 16).
  bool recruiting;

  /// Area name and its 5-character geohash, like on player profiles.
  String locality;
  String geohash5;

  bool isAdmin(String? uid) =>
      uid != null && (uid == ownerId || admins.contains(uid));

  /// Admins as saved: the owner first, then the others, no repeats.
  List<String> get adminIds => {ownerId, ...admins}.toList();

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
    'admins': adminIds,
    'recruiting': recruiting,
    'locality': locality,
    'geohash5': geohash5,
  };

  static Team fromDoc(DocumentSnapshot<Map<String, dynamic>> doc) =>
      fromMap(doc.id, doc.data() ?? {});

  static Team fromMap(String id, Map<String, dynamic> m) {
    return Team(
      id: id,
      name: m['name'] as String? ?? '',
      shortName: m['shortName'] as String? ?? '',
      city: m['city'] as String? ?? '',
      ownerId: m['ownerId'] as String? ?? '',
      playerIds: readStrings(m['playerIds']),
      captainId: m['captainId'] as String?,
      viceCaptainId: m['viceCaptainId'] as String?,
      keeperId: m['keeperId'] as String?,
      colorValue: readInt(m['colorValue'], 0xFF1E6F3E),
      admins: readStrings(m['admins']),
      recruiting: m['recruiting'] == true,
      locality: m['locality'] as String? ?? '',
      geohash5: m['geohash5'] as String? ?? '',
    );
  }
}
