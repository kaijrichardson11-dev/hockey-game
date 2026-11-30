/// Money is counted in thousands of dollars, so 2500 is $2.5M.
library;

/// The league's lowest allowed salary.
const minSalary = 750;

const maxContractYears = 5;

/// Salaries move in steps of this size.
const salaryStep = 25;

class ContractTerms {
  const ContractTerms(this.salary, this.years);

  /// Per season, in thousands of dollars.
  final int salary;
  final int years;

  @override
  bool operator ==(Object other) =>
      other is ContractTerms && other.salary == salary && other.years == years;

  @override
  int get hashCode => Object.hash(salary, years);
}

class Contract {
  Contract(this.salary, this.years);

  final int salary;

  /// Seasons left, counting the current one. 1 means it expires after this one.
  int years;

  /// A new deal already signed, which starts next season.
  ContractTerms? extension;

  // How talks have gone this season. All private to the club.

  /// Patience used up. How much a player has is never told.
  int rejections = 0;

  /// Insulting offers, each of which raised the price.
  int insults = 0;

  /// The player will not listen to any more offers.
  bool talksOver = false;

  /// Offers already turned down, oldest first.
  final List<ContractTerms> turnedDown = [];

  /// The manager has decided not to keep this player. Private to the club.
  bool letGo = false;

  /// The player has decided to leave when this contract ends, and will not
  /// re-sign. Private to the club.
  bool movingOn = false;

  bool get expiring => years == 1;

  /// Whether there is nothing yet to keep this player next season.
  bool get unsigned => expiring && extension == null;
}

/// How a player answered an offer.
class ContractReply {
  const ContractReply(this.accepted, this.message, {this.talksOver = false});
  final bool accepted;
  final String message;
  final bool talksOver;
}

/// Salary still counted against the cap for a player who was cut: one amount a
/// season, starting with the current one.
class DeadCap {
  DeadCap(this.name, this.amounts);
  final String name;
  final List<int> amounts;
}

/// What cutting someone on this salary leaves on the cap, each season.
int deadShare(int salary) => (salary / 2 / salaryStep).round() * salaryStep;

String formatMoney(int thousands) {
  final sign = thousands < 0 ? '-' : '';
  final value = thousands.abs();
  if (value < 1000) return '$sign\$${value}K';
  var millions = (value / 1000).toStringAsFixed(3);
  // Keep at least one decimal place: $4.0M, $2.525M.
  while (millions.endsWith('0') && !millions.endsWith('.0')) {
    millions = millions.substring(0, millions.length - 1);
  }
  return '$sign\$${millions}M';
}
