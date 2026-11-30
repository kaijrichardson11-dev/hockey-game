part of 'league.dart';

/// Inbox messages, the weekly newsletter and update notices.
///
/// Every message goes through [_post]: to one club when given its id, and otherwise
/// to everyone.
extension LeagueNews on League {
  void _publishNewsletter(int week, int timeMs) {
    final stories = newsletter(
      teams: teams,
      marks: _weekMarks,
      teamMarks: _weekPoints,
      prospects: [for (final p in prospects) (p.player, p.club)],
    );
    news.insert(
        0,
        NewsItem(timeMs, 'Weekly newsletter: week $week', null, null,
            stories));
    _trimNews(null);
    _markWeek();
  }

  void _markWeek() {
    for (final t in teams) {
      _weekPoints[t.id] = t.record.points;
      for (final p in t.roster) {
        _weekMarks[p.id] = WeekMark.of(p.season);
      }
    }
  }

  /// Puts the changes of every update not yet announced into each manager's
  /// inbox. Each update is announced once.
  void announceUpdates() {
    for (final u in gameUpdates) {
      if (u.id <= announcedUpdate) continue;
      news.insert(0, NewsItem(worldMs, u.title, null, null, u.changes));
    }
    announcedUpdate = latestGameUpdate;
    _trimNews(null);
  }

  void _post(int timeMs, String text, [String? teamId, String? link]) {
    news.insert(0, NewsItem(timeMs, text, teamId, link));
    _trimNews(teamId);
  }

  void _trimNews(String? teamId) {
    // Each inbox is trimmed on its own, so a busy league cannot crowd one out.
    // League trade reports have a shelf of their own, so a busy trade market
    // cannot push the newsletter out of the league news.
    var kept = 0;
    var trades = 0;
    news.removeWhere((n) {
      if (n.teamId != teamId) return false;
      if (teamId == null && n.link == 'trades') {
        return ++trades > _tradeNewsKept;
      }
      return ++kept > _newsPerClub;
    });
  }
}
