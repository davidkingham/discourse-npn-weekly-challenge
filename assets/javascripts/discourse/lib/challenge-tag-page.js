// The plain tag page of a Weekly Challenge tag (tag.show and its /l/ filter
// variants). Not tag intersections or category-scoped tag lists, which share
// its plugin outlets.
export default function isChallengeTagPage(tag, siteSettings, owner) {
  if (!siteSettings.npn_weekly_challenges_enabled || !tag) {
    return false;
  }

  const challengeTags = siteSettings.npn_weekly_challenge_tag_name
    .split("|")
    .map((name) => name.trim())
    .filter(Boolean);

  return (
    challengeTags.includes(tag.name) &&
    owner.lookup("service:router").currentRouteName?.startsWith("tag.show")
  );
}
