import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:cricket_app/core/models.dart';
import 'package:cricket_app/core/providers.dart';

final myTeamsProvider = StreamProvider.autoDispose<List<Team>>(
  (ref) => ref.watch(teamRepositoryProvider).myTeams(),
);
