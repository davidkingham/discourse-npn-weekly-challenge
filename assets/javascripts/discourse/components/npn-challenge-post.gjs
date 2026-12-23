import Component from "@glimmer/component";
import { service } from "@ember/service";
import DButton from "discourse/ui-kit/d-button";
import { i18n } from "discourse-i18n";
import { longDay } from "../lib/challenge-day";

// How long the current challenge is open, and the way into its form.
//
// can_npn_submit comes from discourse-npn-submissions, which owns the form.
// Guests and free accounts can't post, so they get the date without a button.
export default class NpnChallengePost extends Component {
  @service currentUser;

  <template>
    <div class="npn-challenge-post">
      <span class="npn-challenge-post__last-day">
        {{#if @challenge.last_day}}
          {{i18n
            "npn_weekly_challenge.open_through"
            date=(longDay @challenge.last_day)
          }}
        {{else}}
          &nbsp;
        {{/if}}
      </span>
      {{#if this.currentUser.can_npn_submit}}
        <DButton
          @href="/submit?type=weekly_challenge"
          @label="npn_weekly_challenge.post"
          class="btn-primary npn-challenge-post__button"
        />
      {{/if}}
    </div>
  </template>
}
