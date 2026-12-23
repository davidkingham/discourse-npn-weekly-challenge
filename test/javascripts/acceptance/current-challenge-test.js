import { visit } from "@ember/test-helpers";
import { test } from "qunit";
import { acceptance } from "discourse/tests/helpers/qunit-helpers";
import { i18n } from "discourse-i18n";

const FORM = "/submit?type=weekly_challenge";

const SHOWCASE = {
  title: "Year-End Showcase",
  slug: "2026-12-13-year-end-showcase",
  starts_at: "2026-12-13T08:00:00.000Z",
  ends_at: "2027-01-03T08:00:00.000Z",
  starts_on: "2026-12-13",
  last_day: "2027-01-02",
};

const WINTER_LIGHT = {
  title: "Winter Light",
  slug: "2026-12-06-winter-light",
  starts_at: "2026-12-06T08:00:00.000Z",
  ends_at: "2026-12-13T08:00:00.000Z",
  starts_on: "2026-12-06",
  last_day: "2026-12-12",
};

let list;
let dropped;
let requests;

function topicList(tag) {
  return {
    users: [],
    primary_groups: [],
    topic_list: {
      can_create_topic: true,
      per_page: 30,
      tags: [tag],
      topics: [],
    },
  };
}

function setup(needs) {
  needs.settings({
    npn_weekly_challenges_enabled: true,
    npn_weekly_challenge_tag_name: "weekly-challenge",
  });

  needs.hooks.beforeEach(() => {
    requests = 0;
    dropped = false;
    list = {
      challenges: [SHOWCASE, WINTER_LIGHT],
      current_slug: SHOWCASE.slug,
      between_challenges: false,
      next_starts_at: "2027-01-03T08:00:00.000Z",
    };
  });

  needs.pretender((server, helper) => {
    [
      { id: 7, name: "weekly-challenge", slug: "weekly-challenge" },
      { id: 8, name: "landscape", slug: "landscape" },
    ].forEach((tag) => {
      server.get(`/tag/${tag.id}/l/latest.json`, () =>
        helper.response(topicList(tag))
      );
      server.get(`/tag/${tag.id}/notifications.json`, () =>
        helper.response({
          tag_notification: {
            id: tag.id,
            name: tag.name,
            notification_level: 1,
          },
        })
      );
    });

    server.get("/weekly-challenges.json", (request) => {
      requests++;
      if (dropped) {
        request.abort();
        return new Promise(() => {});
      }
      return list ? helper.response(list) : helper.response(500, {});
    });

    [SHOWCASE, WINTER_LIGHT].forEach((challenge) => {
      server.get(`/weekly-challenges/${challenge.slug}.json`, () =>
        helper.response({
          ...topicList(),
          challenge,
          open: challenge === SHOWCASE,
          entry_count: 0,
        })
      );
    });
  });
}

acceptance("Current challenge | member who can post", function (needs) {
  needs.user({ can_npn_submit: true });
  setup(needs);

  test("the tag page names it and links to its form", async function (assert) {
    await visit("/tag/weekly-challenge/7");

    assert
      .dom(".npn-current-challenge__title")
      .hasText("Year-End Showcase")
      .hasAttribute("href", `/weekly-challenges/${SHOWCASE.slug}`);
    assert
      .dom(".npn-current-challenge .npn-challenge-post__last-day")
      .hasText("Open through Saturday, January 2");
    assert
      .dom(".npn-current-challenge .npn-challenge-post__button")
      .exists({ count: 1 })
      .hasText(i18n("npn_weekly_challenge.post"))
      .hasAttribute("href", FORM);
    assert.strictEqual(requests, 1, "the menu and the card share one request");
  });

  test("its own page links to its form", async function (assert) {
    await visit(`/weekly-challenges/${SHOWCASE.slug}`);

    assert
      .dom(".npn-challenge-post__last-day")
      .hasText("Open through Saturday, January 2");
    assert.dom(".npn-challenge-post__button").hasAttribute("href", FORM);
    assert
      .dom(".npn-weekly-challenge__dates")
      .hasText("Dec 13, 2026 – Jan 2, 2027", "the range ends on the last day");
  });

  test("the page of a challenge that has ended has no button", async function (assert) {
    await visit(`/weekly-challenges/${WINTER_LIGHT.slug}`);

    assert.dom(".npn-weekly-challenge__title").hasText("Winter Light");
    assert.dom(".npn-challenge-post").doesNotExist();
  });

  test("a week with no challenge says when the next one starts", async function (assert) {
    list.current_slug = null;
    list.between_challenges = true;

    await visit("/tag/weekly-challenge/7");

    assert
      .dom(".npn-weekly-challenges__break")
      .includesText("No challenge this week")
      .includesText("Sunday, January 3");
    assert.dom(".npn-current-challenge").doesNotExist();
    assert.dom(".npn-challenge-post__button").doesNotExist();
  });

  test("the tag page works without the list", async function (assert) {
    list = null;

    await visit("/tag/weekly-challenge/7");

    assert.dom(".navigation-container").exists();
    assert.dom(".npn-current-challenge").doesNotExist();
  });

  test("the card and the menu are back after a dropped connection", async function (assert) {
    dropped = true;

    await visit("/tag/weekly-challenge/7");

    assert.dom(".npn-current-challenge").doesNotExist("no empty space is left");
    assert.dom(".npn-challenge-selector").doesNotExist();

    dropped = false;
    await visit("/tag/landscape/8");
    await visit("/tag/weekly-challenge/7");

    assert.dom(".npn-current-challenge__title").hasText("Year-End Showcase");
    assert.dom(".npn-challenge-selector").exists();
    assert.strictEqual(requests, 2);
  });

  test("other tags have no card", async function (assert) {
    await visit("/tag/landscape/8");

    assert.dom(".navigation-container").exists();
    assert.dom(".npn-current-challenge").doesNotExist();
    assert.strictEqual(requests, 0);
  });
});

acceptance("Current challenge | account that can't post", function (needs) {
  needs.user({ can_npn_submit: false });
  setup(needs);

  test("both pages name it and its last day, without a button", async function (assert) {
    await visit("/tag/weekly-challenge/7");

    assert.dom(".npn-current-challenge__title").hasText("Year-End Showcase");
    assert
      .dom(".npn-challenge-post__last-day")
      .hasText("Open through Saturday, January 2");
    assert.dom(".npn-challenge-post__button").doesNotExist();

    await visit(`/weekly-challenges/${SHOWCASE.slug}`);

    assert.dom(".npn-challenge-post__last-day").exists();
    assert.dom(".npn-challenge-post__button").doesNotExist();
  });
});

acceptance("Current challenge | guest", function (needs) {
  setup(needs);

  test("the tag page names it without a button", async function (assert) {
    await visit("/tag/weekly-challenge/7");

    assert.dom(".npn-current-challenge__title").hasText("Year-End Showcase");
    assert.dom(".npn-challenge-post__button").doesNotExist();
  });
});
