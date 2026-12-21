import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cricket_engine/cricket_engine.dart';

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
    List<Group>? groups,
    this.qualifiersPerGroup = 0,
    List<String>? knockoutSeeds,
  }) : teamIds = teamIds ?? [],
       groups = groups ?? [],
       knockoutSeeds = knockoutSeeds ?? [];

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

  /// Group stage (added in 1.4). Empty for a single league of all teams.
  List<Group> groups;

  /// Teams from each group (or from the league) that go to the knockouts;
  /// 0 means no knockouts.
  int qualifiersPerGroup;

  /// Knockout teams, best seed first, saved when the knockouts start.
  List<String> knockoutSeeds;

  /// The groups to show: the saved ones, or one league of every team.
  List<Group> get groupsOrLeague =>
      groups.isNotEmpty ? groups : [Group('', teamIds)];

  bool get hasKnockouts => knockoutSeeds.length >= 2;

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
    'groups': [for (final g in groups) g.toMap()],
    'qualifiersPerGroup': qualifiersPerGroup,
    'knockoutSeeds': knockoutSeeds,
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
      groups: [
        for (final g in (m['groups'] as List? ?? const []))
          if (g is Map) Group.fromMap(Map<String, dynamic>.from(g)),
      ],
      qualifiersPerGroup: readInt(m['qualifiersPerGroup'], 0),
      knockoutSeeds: readStrings(m['knockoutSeeds']),
    );
  }
}

/// A team's request to play in a tournament, in
/// `tournaments/{id}/entries/{teamId}`. The team's owner applies; the
/// organiser approves (which adds the team) or rejects. Added in 1.4.
class TournamentEntry {
  const TournamentEntry({
    required this.teamId,
    required this.teamName,
    this.shortName = '',
    required this.ownerId,
    this.status = applied,
  });

  static const applied = 'applied';
  static const approved = 'approved';
  static const rejected = 'rejected';

  final String teamId;
  final String teamName;
  final String shortName;
  final String ownerId;
  final String status;

  Map<String, dynamic> toMap() => {
    'teamId': teamId,
    'teamName': teamName,
    'shortName': shortName,
    'ownerId': ownerId,
    'status': status,
  };

  static TournamentEntry fromDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
    final m = doc.data() ?? {};
    return TournamentEntry(
      teamId: doc.id,
      teamName: m['teamName'] as String? ?? '',
      shortName: m['shortName'] as String? ?? '',
      ownerId: m['ownerId'] as String? ?? '',
      status: m['status'] as String? ?? applied,
    );
  }
}
