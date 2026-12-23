import Component from "@glimmer/component";
import { tracked } from "@glimmer/tracking";
import { LinkTo } from "@ember/routing";
import dConcatClass from "discourse/ui-kit/helpers/d-concat-class";
import { i18n } from "discourse-i18n";
import NpnChallengeBreak from "../../components/npn-challenge-break";
import NpnChallengePost from "../../components/npn-challenge-post";
import challengeList from "../../lib/challenge-list";
import isChallengeTagPage from "../../lib/challenge-tag-page";

// The current challenge above the entries on the Weekly Challenge tag page.
export default class NpnCurrentChallenge extends Component {
  static shouldRender({ tag }, { siteSettings }, owner) {
    return isChallengeTagPage(tag, siteSettings, owner);
  }

  @tracked list = null;
  @tracked loading = true;

  constructor() {
    super(...arguments);
    this.load();
  }

  async load() {
    let list = null;
    try {
      list = await challengeList();
    } catch {
      // Without the list there is no card; the tag page works without it.
    }

    if (!this.isDestroying && !this.isDestroyed) {
      this.list = list;
      this.loading = false;
    }
  }

  get challenge() {
    return this.list?.challenges?.find(
      (challenge) => challenge.slug === this.list.current_slug
    );
  }

  // Until the list arrives the card is there but not visible, so it keeps its
  // room and the entries below don't move.
  get showCard() {
    return this.loading || !!this.challenge;
  }

  <template>
    {{#if this.showCard}}
      <section
        class={{dConcatClass
          "npn-current-challenge"
          (if this.loading "--loading")
        }}
      >
        <div class="npn-current-challenge__theme">
          <span class="npn-current-challenge__label">
            {{i18n "npn_weekly_challenge.current_badge"}}
          </span>
          {{#if this.challenge}}
            <LinkTo
              @route="weekly-challenges.show"
              @model={{this.challenge.slug}}
              class="npn-current-challenge__title"
            >
              {{this.challenge.title}}
            </LinkTo>
          {{else}}
            <span class="npn-current-challenge__title">&nbsp;</span>
          {{/if}}
        </div>
        <NpnChallengePost @challenge={{this.challenge}} />
      </section>
    {{else if this.list.between_challenges}}
      <NpnChallengeBreak @nextStartsAt={{this.list.next_starts_at}} />
    {{/if}}
  </template>
}
