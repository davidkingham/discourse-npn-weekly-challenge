import Component from "@glimmer/component";
import { tracked } from "@glimmer/tracking";
import { fn } from "@ember/helper";
import { on } from "@ember/modifier";
import { action } from "@ember/object";
import { service } from "@ember/service";
import { ajax } from "discourse/lib/ajax";
import { popupAjaxError } from "discourse/lib/ajax-error";
import DButton from "discourse/ui-kit/d-button";
import { i18n } from "discourse-i18n";
import challengeDateRange from "../lib/challenge-date-range";

const BASE = "/admin/npn-weekly-challenge";

// The forum's own editor for the challenge list: the scheduled challenges with
// Add / Edit / Remove, plus this week's and the last few for corrections. All
// the rules (Sunday starts, ids, what a started challenge may change) are the
// server's; this only collects a title, a start date, a last day and a
// description.
export default class NpnChallengeAdmin extends Component {
  @service dialog;

  // The list as last reloaded after a save. Until then, the route's model.
  @tracked reloaded = null;
  // null when the form is closed, "new" for a new challenge, else the slug
  // of the challenge being edited.
  @tracked editing = null;
  @tracked editingStarted = false;
  @tracked editingTitle = "";
  @tracked title = "";
  @tracked startsOn = "";
  @tracked lastDay = "";
  @tracked description = "";
  @tracked saving = false;

  get data() {
    return this.reloaded ?? this.args.model;
  }

  get upcoming() {
    return this.data?.upcoming || [];
  }

  get recent() {
    return this.data?.recent || [];
  }

  get current() {
    return this.data?.current;
  }

  get isNew() {
    return this.editing === "new";
  }

  get formHeading() {
    return this.isNew
      ? i18n("npn_weekly_challenge.admin.new_heading")
      : i18n("npn_weekly_challenge.admin.edit_heading", {
          title: this.editingTitle,
        });
  }

  get saveDisabled() {
    return this.saving || !this.title.trim() || !this.startsOn;
  }

  @action
  add() {
    this.editing = "new";
    this.editingStarted = false;
    this.editingTitle = "";
    this.title = "";
    this.startsOn = "";
    this.lastDay = "";
    this.description = "";
  }

  @action
  edit(challenge) {
    this.editing = challenge.slug;
    this.editingStarted = challenge.started;
    this.editingTitle = challenge.title;
    this.title = challenge.title;
    this.startsOn = challenge.starts_on;
    this.lastDay = challenge.last_day || "";
    this.description = challenge.description || "";
  }

  @action
  cancel() {
    this.editing = null;
  }

  @action
  setTitle(event) {
    this.title = event.target.value;
  }

  @action
  setStartsOn(event) {
    this.startsOn = event.target.value;
  }

  @action
  setLastDay(event) {
    this.lastDay = event.target.value;
  }

  @action
  setDescription(event) {
    this.description = event.target.value;
  }

  @action
  async save(event) {
    event?.preventDefault();
    if (this.saveDisabled) {
      return;
    }

    this.saving = true;
    try {
      const data = {
        title: this.title,
        description: this.description,
        last_day: this.lastDay,
      };
      // A started challenge's date is fixed, so don't send it at all.
      if (!this.editingStarted) {
        data.starts_on = this.startsOn;
      }

      if (this.isNew) {
        await ajax(`${BASE}/challenges.json`, { type: "POST", data });
      } else {
        await ajax(`${BASE}/challenges/${this.editing}.json`, {
          type: "PUT",
          data,
        });
      }
      await this.reload();
      this.editing = null;
    } catch (error) {
      popupAjaxError(error);
    } finally {
      this.saving = false;
    }
  }

  @action
  remove(challenge) {
    this.dialog.yesNoConfirm({
      message: i18n("npn_weekly_challenge.admin.remove_confirm", {
        title: challenge.title,
      }),
      didConfirm: async () => {
        try {
          await ajax(`${BASE}/challenges/${challenge.slug}.json`, {
            type: "DELETE",
          });
          await this.reload();
        } catch (error) {
          popupAjaxError(error);
        }
      },
    });
  }

  async reload() {
    this.reloaded = await ajax(`${BASE}.json`);
  }

  <template>
    <section class="npn-challenge-admin">
      <h2>{{i18n "npn_weekly_challenge.admin.heading"}}</h2>
      <p class="npn-challenge-admin__intro">
        {{i18n "npn_weekly_challenge.admin.intro"}}
      </p>

      {{#if this.editing}}
        <form class="npn-challenge-admin__form" {{on "submit" this.save}}>
          <h3>{{this.formHeading}}</h3>

          {{#if this.editingStarted}}
            <p class="npn-challenge-admin__note">
              {{i18n "npn_weekly_challenge.admin.started_note"}}
            </p>
          {{/if}}

          <label class="npn-challenge-admin__field">
            <span>{{i18n "npn_weekly_challenge.admin.field_title"}}</span>
            <input
              type="text"
              class="npn-challenge-admin__title-input"
              maxlength="200"
              value={{this.title}}
              {{on "input" this.setTitle}}
            />
          </label>

          <label class="npn-challenge-admin__field">
            <span>{{i18n "npn_weekly_challenge.admin.field_starts_on"}}</span>
            <input
              type="date"
              class="npn-challenge-admin__date-input"
              value={{this.startsOn}}
              disabled={{this.editingStarted}}
              {{on "input" this.setStartsOn}}
            />
          </label>

          <label class="npn-challenge-admin__field">
            <span>{{i18n "npn_weekly_challenge.admin.field_last_day"}}</span>
            <input
              type="date"
              class="npn-challenge-admin__last-day-input"
              value={{this.lastDay}}
              {{on "input" this.setLastDay}}
            />
            <small class="npn-challenge-admin__hint">
              {{i18n "npn_weekly_challenge.admin.last_day_hint"}}
            </small>
          </label>

          <label class="npn-challenge-admin__field">
            <span>{{i18n "npn_weekly_challenge.admin.field_description"}}</span>
            <textarea
              class="npn-challenge-admin__description-input"
              rows="4"
              maxlength="2000"
              value={{this.description}}
              {{on "input" this.setDescription}}
            ></textarea>
          </label>

          <div class="npn-challenge-admin__form-actions">
            <DButton
              @action={{this.save}}
              @label="npn_weekly_challenge.admin.save"
              @disabled={{this.saveDisabled}}
              class="btn-primary npn-challenge-admin__save"
            />
            <DButton
              @action={{this.cancel}}
              @label="npn_weekly_challenge.admin.cancel"
              class="btn-flat npn-challenge-admin__cancel"
            />
          </div>
        </form>
      {{else}}
        <DButton
          @action={{this.add}}
          @label="npn_weekly_challenge.admin.add"
          @icon="plus"
          class="btn-primary npn-challenge-admin__add"
        />
      {{/if}}

      {{#if this.current}}
        <h3>{{i18n "npn_weekly_challenge.admin.current_heading"}}</h3>
        <ul class="npn-challenge-admin__list">
          <li
            class="npn-challenge-admin__row"
            data-challenge-slug={{this.current.slug}}
          >
            <div class="npn-challenge-admin__row-main">
              <span class="npn-challenge-admin__row-title">
                {{this.current.title}}
              </span>
              <span class="npn-challenge-admin__row-dates">
                {{challengeDateRange this.current}}
              </span>
              <DButton
                @action={{fn this.edit this.current}}
                @label="npn_weekly_challenge.admin.edit"
                class="btn-small npn-challenge-admin__edit"
              />
            </div>
            {{#if this.current.description}}
              <p class="npn-challenge-admin__row-description">
                {{this.current.description}}
              </p>
            {{/if}}
          </li>
        </ul>
      {{/if}}

      <h3>{{i18n "npn_weekly_challenge.admin.upcoming_heading"}}</h3>
      {{#if this.upcoming.length}}
        <ul class="npn-challenge-admin__list npn-challenge-admin__upcoming">
          {{#each this.upcoming as |challenge|}}
            <li
              class="npn-challenge-admin__row"
              data-challenge-slug={{challenge.slug}}
            >
              <div class="npn-challenge-admin__row-main">
                <span class="npn-challenge-admin__row-title">
                  {{challenge.title}}
                </span>
                <span class="npn-challenge-admin__row-dates">
                  {{challengeDateRange challenge}}
                  ·
                  {{i18n
                    "npn_weekly_challenge.admin.id_label"
                    id=challenge.wordpress_challenge_id
                  }}
                </span>
                <DButton
                  @action={{fn this.edit challenge}}
                  @label="npn_weekly_challenge.admin.edit"
                  class="btn-small npn-challenge-admin__edit"
                />
                <DButton
                  @action={{fn this.remove challenge}}
                  @label="npn_weekly_challenge.admin.remove"
                  class="btn-small btn-danger npn-challenge-admin__remove"
                />
              </div>
              {{#if challenge.description}}
                <p class="npn-challenge-admin__row-description">
                  {{challenge.description}}
                </p>
              {{/if}}
            </li>
          {{/each}}
        </ul>
      {{else}}
        <p class="npn-challenge-admin__empty">
          {{i18n "npn_weekly_challenge.admin.none_upcoming"}}
        </p>
      {{/if}}

      {{#if this.recent.length}}
        <h3>{{i18n "npn_weekly_challenge.admin.recent_heading"}}</h3>
        <ul class="npn-challenge-admin__list">
          {{#each this.recent as |challenge|}}
            <li
              class="npn-challenge-admin__row"
              data-challenge-slug={{challenge.slug}}
            >
              <div class="npn-challenge-admin__row-main">
                <span class="npn-challenge-admin__row-title">
                  {{challenge.title}}
                </span>
                <span class="npn-challenge-admin__row-dates">
                  {{challengeDateRange challenge}}
                </span>
                <DButton
                  @action={{fn this.edit challenge}}
                  @label="npn_weekly_challenge.admin.edit"
                  class="btn-small npn-challenge-admin__edit"
                />
              </div>
            </li>
          {{/each}}
        </ul>
      {{/if}}
    </section>
  </template>
}
