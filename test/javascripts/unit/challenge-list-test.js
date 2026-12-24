import { next } from "@ember/runloop";
import { setupTest } from "ember-qunit";
import { module, test } from "qunit";
import pretender from "discourse/tests/helpers/create-pretender";
import challengeList from "discourse/plugins/discourse-npn-weekly-challenge/discourse/lib/challenge-list";

module("Unit | Lib | challenge-list", function (hooks) {
  setupTest(hooks);

  test("a request that gets no answer is shared by one visit only", async function (assert) {
    const unanswered = [];
    pretender.get("/weekly-challenges.json", (request) => {
      unanswered.push(request);
      return new Promise(() => {});
    });

    const visits = [challengeList()];
    assert.strictEqual(challengeList(), visits[0], "one visit, one request");

    await new Promise((resolve) => next(resolve));
    visits.push(challengeList());
    assert.strictEqual(unanswered.length, 2, "the next visit asks again");

    unanswered.forEach((request) => request.abort());
    await Promise.all(visits.map((visit) => assert.rejects(visit)));
  });
});
