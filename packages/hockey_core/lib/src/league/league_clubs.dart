part of 'league.dart';

/// Who runs which club: joining, the Team Builder, naming the computer clubs and
/// the Start buttons.
///
/// A manager joins with [claimBuilt] (the Team Builder) or [claim] (older
/// leagues). [play] records that a manager is ready, and once everyone needed is,
/// the next thing starts. A new league also waits in its lobby until [_launch].
extension LeagueClubs on League {
  /// A manager takes over a club.
  Map<String, dynamic> claim(String teamId) {
    // Which clubs a person is offered is the server's business.
    if (!teams.any((t) => t.id == teamId)) {
      throw ArgumentError('There is no such club.');
    }
    if (managed.contains(teamId)) {
      throw ArgumentError('That club already has a manager.');
    }
    return _order({'type': 'claim', 'team': teamId});
  }

  /// The first club nobody manages yet, which the next manager builds.
  String? get freeClubId => teams
      .where((t) => !managed.contains(t.id))
      .map((t) => t.id)
      .firstOrNull;

  /// Why [city] and [mascot] cannot name [teamId], or null when they can. Every
  /// city, mascot, code and colour belongs to one club, so the club's own names
  /// do not count against it.
  String? builderProblem(String teamId, String city, String mascot) {
    final pick = mascotNamed(mascot);
    if (!cities.contains(city) || pick == null) {
      return 'Pick a city and a mascot from the lists.';
    }
    if (openClubs && !logoMascots.contains(pick.name)) {
      return 'The ${pick.name} have no mascot yet.';
    }
    for (final t in teams) {
      if (t.id == teamId) continue;
      if (t.city == city) return 'The $city name is already taken.';
      if (t.nickname == pick.name) return 'The ${pick.name} are already taken.';
      if (t.abbreviation == clubCode(city, pick)) {
        return 'The ${clubCode(city, pick)} code is already taken.';
      }
      if (t.color == pick.primary) return 'That colour is already taken.';
    }
    return null;
  }

  /// A manager takes the first free club, rebuilt as [city] and [mascot]. The
  /// first manager to name something keeps it.
  Map<String, dynamic> claimBuilt(String city, String mascot) {
    final teamId = freeClubId;
    if (teamId == null) throw ArgumentError('Every club already has a manager.');
    final problem = builderProblem(teamId, city, mascot);
    if (problem != null) throw ArgumentError(problem);
    return _order({
      'type': 'claim',
      'team': teamId,
      'city': city,
      'mascot': mascot,
    });
  }

  /// Every city and mascot, and which club holds it, for the Team Builder.
  Map<String, dynamic> builderOptions() {
    // The club the next manager takes gives up its names when it is built, so
    // they are still free to choose.
    final next = freeClubId;
    String? holderOf(bool Function(Team) test) => teams
        .where((t) => t.id != next && test(t))
        .firstOrNull
        ?.name;
    return {
      'cities': [
        for (final c in cities)
          {'name': c, 'takenBy': holderOf((t) => t.city == c)},
      ],
      'mascots': [
        for (final m in mascots)
          {
            'name': m.name,
            'icon': m.icon,
            'palette': paletteOf(m),
            'takenBy': holderOf((t) => t.nickname == m.name),
            // A mascot without a logo is shown, but cannot be chosen yet.
            'noLogo': openClubs && !logoMascots.contains(m.name),
          },
      ],
    };
  }

  /// Names the clubs nobody has built, from the mascots nobody picked. Each gets
  /// a city nobody has and a code nobody else has. Does nothing once every club
  /// has a name.
  void _nameBots() {
    final open = [
      for (final t in teams)
        if (!managed.contains(t.id) && t.nickname == openClubName) t,
    ];
    if (open.isEmpty) return;
    final picked = {
      for (final t in teams)
        if (t.nickname != openClubName) t.nickname,
    };
    final mascotsLeft = [
      for (final m in mascots)
        if (logoMascots.contains(m.name) && !picked.contains(m.name)) m,
    ];
    final citiesLeft = [
      for (final c in cities)
        if (!teams.any((t) => t.city == c)) c,
    ];
    final codes = {
      for (final t in teams)
        if (t.nickname != openClubName) t.abbreviation,
    };
    final rng = Rng.keyed(secret, 'bots');
    rng.shuffle(mascotsLeft);
    rng.shuffle(citiesLeft);
    for (final t in open) {
      if (mascotsLeft.isEmpty || citiesLeft.isEmpty) break;
      final m = mascotsLeft.removeLast();
      final city = citiesLeft.firstWhere(
        (c) => !codes.contains(clubCode(c, m)),
        orElse: () => citiesLeft.first,
      );
      citiesLeft.remove(city);
      final code = clubCode(city, m);
      codes.add(code);
      t
        ..city = city
        ..nickname = m.name
        ..abbreviation = code
        ..color = m.primary
        ..mascot = m.name;
    }
  }

  /// A manager asks to start the next round now (or, between seasons, the
  /// next step). It starts at once when every manager with a game in it has
  /// asked; between seasons every manager must. If no manager has a game in a
  /// round, anyone may start it.
  Map<String, dynamic> play(String teamId, String key) {
    if (!managed.contains(teamId)) {
      throw ArgumentError('Only a manager can start games.');
    }
    if (phase == SeasonPhase.draft && (draft?.started ?? false)) {
      throw ArgumentError('The draft is under way.');
    }
    if (key != roundKey || (currentRound?.opened ?? false)) {
      throw ArgumentError('That round has already started.');
    }
    final playing = playingManagers();
    if (playing.isNotEmpty && !playing.contains(teamId)) {
      throw ArgumentError(
          'Only the managers with a game in this round can start it.');
    }
    if (ready.contains(teamId)) {
      throw ArgumentError('You are already waiting to start.');
    }
    if (phase == SeasonPhase.finalCuts &&
        payroll(team(teamId)) > config.salaryCap) {
      throw ArgumentError('Get under the salary cap first, or let the '
          'deadline cut players for you.');
    }
    return _order({'type': 'play', 'team': teamId});
  }

  /// Once every manager who must ask has asked, what comes next starts at the
  /// next [advanceTo], even at this same instant.
  void _startIfAllReady() {
    if (ready.isEmpty || !ready.containsAll(playingManagers())) return;
    final round = currentRound;
    if (round == null) {
      _nextSeasonStart = worldMs;
    } else {
      round.startMs = worldMs;
    }
  }

  /// A manager leaves the game, and the computer runs their club from now on,
  /// the way it runs every club nobody manages. Only the server's owner can
  /// order this (server/bin/remove_account.dart).
  Map<String, dynamic> leave(String teamId) {
    if (!managed.contains(teamId)) {
      throw ArgumentError('Nobody manages that club.');
    }
    return _order({'type': 'leave', 'team': teamId});
  }

  /// The work of [leave], as it is replayed from a stored command.
  void _handToComputer(Team t) {
    managed.remove(t.id);
    ready.remove(t.id);
    // Trade talks with the club are off, and a manager who was in them hears so.
    for (final o in [...tradeOffers]) {
      if (o.fromId != t.id && o.toId != t.id) continue;
      tradeOffers.remove(o);
      final other = o.fromId == t.id ? o.toId : o.fromId;
      if (managed.contains(other)) {
        _post(
            worldMs,
            'The ${t.name} have no manager now, so your trade talks with them '
            'are off.',
            other,
            'trades');
      }
    }
    // What only a manager uses goes: the computer decides for itself.
    bids.remove(t.id);
    reviews.remove(t.id);
    t.tonight = null;
    t.operations
      ..focus.clear()
      ..priorities.clear();
    // Empty jobs are filled, and the lines picked, as computer clubs do.
    _computerHires(t);
    _reline(t);
    _post(worldMs,
        'The ${t.name} have no manager now. The computer runs them from here on.');
    // Anything that was only waiting for this manager can go ahead.
    _startIfAllReady();
  }

  /// The managers who must all ask before what comes next starts: those with a
  /// game in the coming round, or, between seasons, all of them.
  Set<String> playingManagers() => phase.betweenSeasons
      ? {...managed}
      : {
          for (final f in currentRound!.games)
            for (final id in [f.homeId, f.awayId])
              if (managed.contains(id)) id
        };

  /// Every manager has pressed Start league. The clubs nobody built take their
  /// names, and the countdown to the starting draft begins.
  void _launch() {
    launched = true;
    ready.clear();
    _nameBots();
    _nextSeasonStart = worldMs + config.firstRoundDelayMinutes * minute;
    _post(
        worldMs,
        'The league has started. The computer clubs have picked their names, '
        'and the starting draft is next.',
        null,
        'draft');
  }
}
