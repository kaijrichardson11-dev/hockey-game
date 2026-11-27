/// Money is counted in thousands of dollars, so 2500 is $2.5M.
library;

/// The league's lowest allowed salary.
const minSalary = 750;

const maxContractYears = 5;

/// How many offers a player will turn down before ending talks for the season.
const maxRejections = 3;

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

  /// Offers turned down this season. Private to the club.
  int rejections = 0;

  /// The manager has decided not to keep this player. Private to the club.
  bool letGo = false;

  bool get expiring => years == 1;

  /// Whether there is nothing yet to keep this player next season.
  bool get unsigned => expiring && extension == null;
}

/// How a player answered an offer.
class ContractReply {
  const ContractReply(this.accepted, this.message, this.offersLeft);
  final bool accepted;
  final String message;
  final int offersLeft;
}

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
