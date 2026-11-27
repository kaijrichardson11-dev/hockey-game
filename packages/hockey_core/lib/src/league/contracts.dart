/// What players are paid and what they will accept. Server only: how low a
/// player will really go is secret.
library;

import 'dart:math' as math;

import '../models/contract.dart';
import '../models/player.dart';
import '../models/team.dart';
import '../rng.dart';
import '../rules.dart';

int _toStep(num salary) => (salary / salaryStep).round() * salaryStep;

/// The going rate for a player of this overall and age.
int marketSalary(int overall, int age) {
  final talent = math.max(0, overall - 50) / 35;
  final prime = age <= 22
      ? .8
      : age <= 24
          ? .9
          : age <= 31
              ? 1.0
              : age <= 34
                  ? .88
                  : .72;
  return _toStep(minSalary + 9500 * talent * talent * prime);
}

/// The contract length a player of this age is looking for.
int preferredYears(int age) => age <= 23
    ? 3
    : age <= 29
        ? 4
        : age <= 33
            ? 2
            : 1;

/// What [player] asks for when their contract is up in [season]. It stays the
/// same all season.
ContractTerms askingTerms(
    String secret, int season, Player player, int salaryCap) {
  final rng = Rng.keyed(secret, 'asking:$season:${player.id}');
  var salary = marketSalary(player.overall, player.age) *
      (1 + rng.gaussian(0, .08).clamp(-.18, .18));
  if (player.traits.contains(Trait.superstar)) salary *= 1.15;
  if (player.traits.contains(Trait.teamPlayer)) salary *= .93;
  return ContractTerms(
      _toStep(salary).clamp(minSalary, maxSalary(salaryCap)),
      preferredYears(player.age));
}

/// How far each season more or less than wanted lowers an offer's appeal.
const _perWrongYear = .05;

/// The least appeal [player] will sign for: a little under the asking price,
/// and different from player to player.
double lowestAppeal(String secret, int season, Player player) {
  final rng = Rng.keyed(secret, 'floor:$season:${player.id}');
  // At the minimum salary there is nothing left to bargain over.
  return math.max(minSalary.toDouble(),
      player.asking!.salary * (.89 + rng.nextDouble() * .09));
}

/// How good [offer] looks to [player]: the money, less for the wrong length.
double offerAppeal(Player player, ContractTerms offer) {
  final wrongYears = (offer.years - player.asking!.years).abs();
  return offer.salary * (1 - _perWrongYear * wrongYears);
}

/// What a computer club bids for a free agent when it can spend [room], or
/// null if it cannot get close to the asking price.
ContractTerms? computerBid(String secret, int season, String teamId,
    Player player, int room, int salaryCap) {
  final asking = player.asking!;
  final rng = Rng.keyed(secret, 'bid:$season:$teamId:${player.id}');
  final wanted = _toStep(asking.salary * (.95 + rng.nextDouble() * .12))
      .clamp(minSalary, maxSalary(salaryCap));
  final most = room ~/ salaryStep * salaryStep;
  if (wanted <= most) return ContractTerms(wanted, asking.years);
  if (most < minSalary || most < asking.salary * .95) return null;
  return ContractTerms(most, asking.years);
}

/// [player]'s answer. [player.asking] must be set.
ContractReply answerOffer(
    String secret, int season, Player player, ContractTerms offer) {
  final floor = lowestAppeal(secret, season, player);
  final appeal = offerAppeal(player, offer);
  final left = maxRejections - player.contract.rejections;

  if (appeal >= floor) {
    return ContractReply(
        true, '${player.name} accepts the offer.', left);
  }
  final after = left - 1;
  final lengthHurt = offer.salary >= floor;
  final reply = lengthHurt
      ? 'The money is fine, but ${player.name} wants a different length.'
      : appeal >= floor * .9
          ? '${player.name} says it is close, but not enough.'
          : '${player.name} calls that far too low.';
  return ContractReply(
      false,
      after == 0 ? '$reply Talks are over for this season.' : reply,
      after);
}

/// The contract a player starts a new world with.
Contract startingContract(String secret, Player player) {
  final rng = Rng.keyed(secret, 'contract:${player.id}');
  final salary = _toStep(marketSalary(player.overall, player.age) *
          (1 + rng.gaussian(0, .13).clamp(-.28, .28)))
      .clamp(minSalary, 12000);
  final roll = rng.nextDouble();
  final years = roll < .35
      ? 1
      : roll < .65
          ? 2
          : roll < .85
              ? 3
              : 4;
  return Contract(salary, years);
}

/// Gives every player on [team] a starting contract that fits under the cap,
/// with some room to spare.
void assignStartingContracts(String secret, Team team, int salaryCap) {
  for (final p in team.roster) {
    p.contract = startingContract(secret, p);
  }
  final limit = salaryCap * .97;
  final total = payroll(team);
  if (total <= limit) return;
  // Shrink what is paid above the minimum, in proportion.
  final floor = team.roster.length * minSalary;
  final scale = (limit - floor) / (total - floor);
  for (final p in team.roster) {
    final c = p.contract;
    final shrunk = minSalary + (c.salary - minSalary) * scale;
    p.contract =
        Contract((shrunk / salaryStep).floor() * salaryStep, c.years);
  }
}
