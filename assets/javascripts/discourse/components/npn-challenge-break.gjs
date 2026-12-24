import { i18n } from "discourse-i18n";
import { longDayOf } from "../lib/challenge-day";

// A week with no challenge (a holiday break).
const NpnChallengeBreak = <template>
  <div class="npn-weekly-challenges__break">
    <h2 class="npn-weekly-challenges__break-title">
      {{i18n "npn_weekly_challenge.break.title"}}
    </h2>
    <p class="npn-weekly-challenges__break-text">
      {{#if @nextStartsAt}}
        {{i18n
          "npn_weekly_challenge.break.next"
          date=(longDayOf @nextStartsAt)
        }}
      {{else}}
        {{i18n "npn_weekly_challenge.break.text"}}
      {{/if}}
    </p>
  </div>
</template>;

export default NpnChallengeBreak;
