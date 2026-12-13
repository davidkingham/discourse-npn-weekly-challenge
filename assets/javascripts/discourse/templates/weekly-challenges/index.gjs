import { LinkTo } from "@ember/routing";
import { eq } from "discourse/truth-helpers";
import dIcon from "discourse/ui-kit/helpers/d-icon";
import { i18n } from "discourse-i18n";
import challengeDateRange from "../../lib/challenge-date-range";

// "Sunday, January 3" in the challenge's own timezone.
function breakNextDate(startsAt) {
  return new Date(startsAt).toLocaleDateString(undefined, {
    weekday: "long",
    month: "long",
    day: "numeric",
    timeZone: "America/Los_Angeles",
  });
}

export default <template>
  <section class="npn-weekly-challenges">
    <header class="npn-weekly-challenges__header">
      <h1 class="npn-weekly-challenges__title">
        {{i18n "npn_weekly_challenge.title"}}
      </h1>
      <p class="npn-weekly-challenges__description">
        {{i18n "npn_weekly_challenge.list_description"}}
      </p>
      <LinkTo
        @route="weekly-challenges.upcoming"
        class="npn-weekly-challenges__header-link"
      >
        {{i18n "npn_weekly_challenge.upcoming.link"}}
        {{dIcon "chevron-right"}}
      </LinkTo>
    </header>

    {{#if @controller.model.between_challenges}}
      <div class="npn-weekly-challenges__break">
        <h2 class="npn-weekly-challenges__break-title">
          {{i18n "npn_weekly_challenge.break.title"}}
        </h2>
        <p class="npn-weekly-challenges__break-text">
          {{#if @controller.model.next_starts_at}}
            {{i18n
              "npn_weekly_challenge.break.next"
              date=(breakNextDate @controller.model.next_starts_at)
            }}
          {{else}}
            {{i18n "npn_weekly_challenge.break.text"}}
          {{/if}}
        </p>
      </div>
    {{/if}}

    {{#if @controller.model.challenges.length}}
      <ul class="npn-weekly-challenges__list">
        {{#each @controller.model.challenges as |challenge|}}
          <li class="npn-weekly-challenges__item">
            <LinkTo
              @route="weekly-challenges.show"
              @model={{challenge.slug}}
              class="npn-weekly-challenges__link npn-weekly-challenges__item-main"
            >
              <span class="npn-weekly-challenges__item-title">
                {{challenge.title}}
                {{#if (eq challenge.slug @controller.model.current_slug)}}
                  <span class="npn-weekly-challenges__current-badge">
                    {{i18n "npn_weekly_challenge.current_badge"}}
                  </span>
                {{/if}}
              </span>
              <span class="npn-weekly-challenges__item-dates">
                {{challengeDateRange challenge}}
              </span>
            </LinkTo>
          </li>
        {{/each}}
      </ul>
    {{else}}
      <p class="npn-weekly-challenges__empty">
        {{i18n "npn_weekly_challenge.no_challenges"}}
      </p>
    {{/if}}
  </section>
</template>
