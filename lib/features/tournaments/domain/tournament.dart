import 'package:cloud_firestore/cloud_firestore.dart';

import 'package:cricket_app/core/data/firestore_read.dart';

// ---------------------------------------------------------------------------
// Tournaments
// ---------------------------------------------------------------------------

class Tournament {
  Tournament({
    required this.id,
    required this.name,
    this.city = '',
    required this.ownerId,
    List<String>? teamIds,
    this.overs = 10,
    this.playersPerSide = 11,
    this.startDate,
    this.sponsorName = '',
    this.sponsorText = '',
    this.sponsorLogoId = '',
  }) : teamIds = teamIds ?? [];

  final String id;
  String name;
  String city;
  final String ownerId;
  final List<String> teamIds;
  int overs;
  int playersPerSide;
  DateTime? startDate;
  String sponsorName;
  String sponsorText;
  String sponsorLogoId;

  Map<String, dynamic> toMap() => {
    'name': name,
    'city': city,
    'ownerId': ownerId,
    'teamIds': teamIds,
    'overs': overs,
    'playersPerSide': playersPerSide,
    'startDate': startDate == null ? null : Timestamp.fromDate(startDate!),
    'sponsorName': sponsorName,
    'sponsorText': sponsorText,
    'sponsorLogoId': sponsorLogoId,
  };

  static Tournament fromDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
    final m = doc.data() ?? {};
    return Tournament(
      id: doc.id,
      name: m['name'] as String? ?? '',
      city: m['city'] as String? ?? '',
      ownerId: m['ownerId'] as String? ?? '',
      teamIds: readStrings(m['teamIds']),
      overs: readInt(m['overs'], 10),
      playersPerSide: readInt(m['playersPerSide'], 11),
      startDate: (m['startDate'] as Timestamp?)?.toDate(),
      sponsorName: m['sponsorName'] as String? ?? '',
      sponsorText: m['sponsorText'] as String? ?? '',
      sponsorLogoId: m['sponsorLogoId'] as String? ?? '',
    );
  }
}
