/// What players are paid and what they will accept. Server only: how low a
/// player will really go is secret.
library;

import 'dart:math' as math;

import '../models/contract.dart';
import '../models/player.dart';
import '../models/team.dart';
import '../rng.dart';
import '../rules.dart';
import '../scale.dart';

int _toStep(num salary) => (salary / salaryStep).round() * salaryStep;

/// The cap was [_oldCap] and is now [_newCap]. Salaries grow with it, and the
/// biggest grow most, so that clubs still spend the same share of the cap. The
/// smallest salaries stay where they were.
const _oldCap = 60000;
const _newCap = 104000;
const _oldTopSalary = 12000.0;

/// Salaries grow more the higher they are, up to this share of the way from the
/// smallest to the biggest. Above it, all grow by the full cap increase.
const _knee = .35;

/// A salary written for the old cap, moved to the new one.
int rescaleSalary(double old) {
  final x = ((old - minSalary) / (_oldTopSalary - minSalary)).clamp(0.0, 1.0);
  final factor = math.pow(_newCap / _oldCap, math.min(1.0, x / _knee));
  return _toStep(minSalary + (old - minSalary) * factor);
}

/// The going rate for a player of this overall and age.
int marketSalary(int overall, int age) {
  final talent = math.max(0.0, narrowOverall(overall.toDouble()) - 50) / 35;
  final prime = age <= 22
      ? .8
      : age <= 24
          ? .9
          : age <= 31
              ? 1.0
              : age <= 34
                  ? .88
                  : .72;
  return rescaleSalary(minSalary + 11500 * talent * talent * prime);
}

/// The contract length a player of this age is looking for.
int preferredYears(int age) => age <= 23
    ? 3
    : age <= 29
        ? 4
        : age <= 33
            ? 2
            : 1;

/// What [player] asks for when their contract is up in [season]. It follows
/// their ability and morale: an unhappy player wants more to stay.
ContractTerms askingTerms(
    String secret, int season, Player player, int salaryCap) {
  final rng = Rng.keyed(secret, 'asking:$season:${player.id}');
  var salary = marketSalary(player.overall, player.age) *
      1.08 *
      (1 + rng.gaussian(0, .08).clamp(-.18, .18));
  if (player.traits.contains(Trait.superstar)) salary *= 1.15;
  if (player.traits.contains(Trait.teamPlayer)) salary *= .93;
  salary *= 1 + (startingMorale - player.morale) * .003;
  // Nobody who has held their level expects to stand still, unless they are
  // pleased with the club, in which case they will take less.
  final now = player.contract.salary;
  if (player.age <= 31 &&
      player.change >= 0 &&
      now > minSalary &&
      player.morale < pleasedFrom) {
    salary = math.max(salary, now * 1.1);
  }
  return ContractTerms(
      _toStep(salary).clamp(minSalary, maxSalary(salaryCap)),
      preferredYears(player.age));
}

/// How far each season more or less than wanted lowers an offer's appeal.
const _perWrongYear = .05;

/// The least appeal [player] will sign for. It is close to what they hope for,
/// differs from player to player, and rises each time they are insulted.
/// Nobody is told it: it has to be found.
double lowestAppeal(String secret, int season, Player player) {
  final rng = Rng.keyed(secret, 'floor:$season:${player.id}');
  final floor = player.asking!.salary *
      (.945 + rng.nextDouble() * .055) *
      (1 + .04 * player.contract.insults);
  // Nobody can be paid less than the minimum.
  return math.max(minSalary.toDouble(), floor);
}

/// How good [offer] looks to [player]: the money, less for the wrong length.
double offerAppeal(Player player, ContractTerms offer) {
  final wrongYears = (offer.years - player.asking!.years).abs();
  return offer.salary * (1 - _perWrongYear * wrongYears);
}

/// What a computer club bids for a free agent when it can spend [room], or
/// null if it has too little. It does not know what the player is asking: it
/// bids around the going rate for someone as good as its scouts take them to
/// be, [seen]. A club with a lot of room to fill pays more.
ContractTerms? computerBid(String secret, int season, String teamId,
    Player player, int room, int salaryCap,
    {required int seen, bool flush = false}) {
  final rng = Rng.keyed(secret, 'bid:$season:$teamId:${player.id}');
  final worth = marketSalary(seen, player.age) * 1.08;
  final wanted = _toStep(worth *
          (.97 + rng.nextDouble() * .13) *
          (flush ? 1.08 : 1))
      .clamp(minSalary, maxSalary(salaryCap));
  final years = preferredYears(player.age);
  final most = room ~/ salaryStep * salaryStep;
  if (wanted <= most) return ContractTerms(wanted, years);
  if (most < minSalary || most < worth * .97) return null;
  return ContractTerms(most, years);
}

/// How many wasted offers [player] will sit through this season: 3 to 5, and
/// never told.
int patience(String secret, int season, Player player) =>
    3 + Rng.keyed(secret, 'patience:$season:${player.id}').nextInt(3);

/// An offer below this share of what a player would take insults them.
const _insulting = .75;

/// What an offer does to talks: the reply, how much patience it uses and
/// whether it was an insult.
class OfferResult {
  const OfferResult(this.reply, this.cost, this.insult);
  final ContractReply reply;
  final int cost;
  final bool insult;
}

/// [player]'s answer. [player.asking] must be set.
OfferResult answerOffer(
    String secret, int season, Player player, ContractTerms offer) {
  final floor = lowestAppeal(secret, season, player);
  final appeal = offerAppeal(player, offer);
  if (appeal >= floor) {
    return OfferResult(
        ContractReply(true, '${player.name} accepts the offer.'), 0, false);
  }
  final ratio = appeal / floor;
  final insult = ratio < _insulting;
  final cost = insult ? 2 : 1;
  final left = patience(secret, season, player) -
      player.contract.rejections -
      cost;
  final name = player.name;
  final String said;
  if (offer.salary >= floor) {
    said = offer.years < player.asking!.years
        ? 'The money works, but $name wants a longer deal.'
        : 'The money works, but $name wants a shorter deal.';
  } else if (insult) {
    said = '$name is insulted, and now wants more.';
  } else if (ratio >= .96) {
    said = '$name says you are very close.';
  } else if (ratio >= .9) {
    said = '$name says you are not far off.';
  } else {
    said = '$name says you are well short.';
  }
  final end = left <= 0
      ? ' Talks are over for this season.'
      : left == 1
          ? ' Their patience is nearly gone.'
          : '';
  return OfferResult(
      ContractReply(false, '$said$end', talksOver: left <= 0), cost, insult);
}

/// What automatic re-signing pays a manager's player: well over their price.
int autoSalary(int asking, int salaryCap) =>
    _toStep(asking * 1.15).clamp(minSalary, maxSalary(salaryCap));

/// The contract a player starts a new world with.
Contract startingContract(String secret, Player player) {
  final rng = Rng.keyed(secret, 'contract:${player.id}');
  final salary = _toStep(marketSalary(player.overall, player.age) *
          (1 + rng.gaussian(0, .13).clamp(-.28, .28)))
      .clamp(minSalary, rescaleSalary(_oldTopSalary));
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
  // A club starts close to the cap, so that money matters from the first day.
  final least = salaryCap * .9;
  if (payroll(team) < least) {
    final floor = team.roster.length * minSalary;
    final scale = (least - floor) / (payroll(team) - floor);
    for (final p in team.roster) {
      final c = p.contract;
      final grown = minSalary + (c.salary - minSalary) * scale;
      p.contract = Contract(
          ((grown / salaryStep).floor() * salaryStep)
              .clamp(minSalary, maxSalary(salaryCap)),
          c.years);
    }
  }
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
