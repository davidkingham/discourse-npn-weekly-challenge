import I18n from "discourse-i18n";

const LONG_DAY = { weekday: "long", month: "long", day: "numeric" };

// "Saturday, January 2" from a plain date ("2027-01-02").
export function longDay(date) {
  return new Date(date).toLocaleDateString(I18n.currentBcp47Locale, {
    ...LONG_DAY,
    timeZone: "UTC",
  });
}

// "Sunday, January 3" from a moment, in the challenge's own timezone.
export function longDayOf(time) {
  return new Date(time).toLocaleDateString(I18n.currentBcp47Locale, {
    ...LONG_DAY,
    timeZone: "America/Los_Angeles",
  });
}
