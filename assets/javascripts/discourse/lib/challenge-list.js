import { ajax } from "discourse/lib/ajax";

let pending = null;

// The challenge list. The tag page has two parts that need it, and they share
// one request. It is asked for again on every visit, so a new week shows.
export default function challengeList() {
  pending ??= ajax("/weekly-challenges.json").finally(() => (pending = null));
  return pending;
}
