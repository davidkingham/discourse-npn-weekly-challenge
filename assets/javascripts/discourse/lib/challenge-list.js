import { next } from "@ember/runloop";
import { ajax } from "discourse/lib/ajax";

let shared = null;

// The challenge list. The tag page has two parts that need it. They render
// together, so they share one request. Opening the page again asks again, so a
// new week shows and a request that got lost or stuck doesn't last.
export default function challengeList() {
  if (!shared) {
    // By default `ajax` never settles when the connection drops.
    shared = ajax("/weekly-challenges.json", { ignoreUnsent: false });
    next(() => (shared = null));
  }
  return shared;
}
