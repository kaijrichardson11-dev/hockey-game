/// How wide the spread of overalls is. Ratings were first built close
/// together around 62, and are now stretched around [_newMiddle] so that stars
/// stand out. Salaries and scoring are worked out on the old, narrow scale.
library;

const _oldMiddle = 62.0;
const _newMiddle = 67.0;
const _stretch = 1.5;

/// Above this, each step up is harder to come by.
const _knee = 90.0;
const _pastKnee = .55;

/// How much higher a typical player now is.
const ratingLift = _newMiddle - _oldMiddle;

double widenOverall(double old) {
  var wide = _newMiddle + (old - _oldMiddle) * _stretch;
  if (wide > _knee) wide = _knee + (wide - _knee) * _pastKnee;
  return wide.clamp(25.0, 99.0);
}

/// The opposite of [widenOverall].
double narrowOverall(double wide) {
  var v = wide;
  if (v > _knee) v = _knee + (v - _knee) / _pastKnee;
  return _oldMiddle + (v - _newMiddle) / _stretch;
}
