# frozen_string_literal: true

require "rails_helper"

describe "Weekly challenges" do
  fab!(:tag) { Fabricate(:tag, name: "weekly-challenge") }

  fab!(:entry_topic) do
    Fabricate(
      :topic,
      title: "My geometric macro shot",
      tags: [tag],
      created_at: Time.zone.parse("2026-06-03T00:00:00Z"),
    )
  end

  fab!(:entry_post) { Fabricate(:post, topic: entry_topic) }

  # Created before either challenge's window starts, so it matches neither.
  fab!(:other_topic) do
    Fabricate(
      :topic,
      title: "Posted outside the window",
      tags: [tag],
      created_at: Time.zone.parse("2026-03-01T00:00:00Z"),
    )
  end

  fab!(:other_post) { Fabricate(:post, topic: other_topic) }

  let(:weekly_challenges_page) { PageObjects::Pages::WeeklyChallenges.new }

  before do
    SiteSetting.npn_weekly_challenges_enabled = true
    SiteSetting.tagging_enabled = true
    SiteSetting.npn_weekly_challenge_tag_name = "weekly-challenge"
    SiteSetting.npn_weekly_challenge_registry_json = [
      {
        wordpress_challenge_id: "123",
        title: "Quiet Geometry",
        slug: "2026-06-01-quiet-geometry",
        starts_at: "2026-06-01T00:00:00Z",
        ends_at: "2026-06-08T00:00:00Z",
      },
      {
        wordpress_challenge_id: "122",
        title: "Empty Week",
        slug: "2026-04-01-empty-week",
        starts_at: "2026-04-01T00:00:00Z",
        ends_at: "2026-04-08T00:00:00Z",
      },
    ].to_json
    DiscourseNpnWeeklyChallenge::Registry.clear_cache
    # Drive the archive purely from the fixture registry: neutralize the shipped
    # seed and the WordPress store so adjacency and listing assertions are stable.
    allow(DiscourseNpnWeeklyChallenge::Registry).to receive(:seed_challenges).and_return([])
    allow(DiscourseNpnWeeklyChallenge::ChallengeStore).to receive(:all).and_return([])
  end

  it "browses from the challenge list to a challenge's entries" do
    weekly_challenges_page.visit_index

    expect(weekly_challenges_page).to have_challenge_listed("Quiet Geometry")

    weekly_challenges_page.open_challenge("Quiet Geometry")

    expect(weekly_challenges_page).to have_challenge_title("Quiet Geometry")
    expect(weekly_challenges_page).to have_entry_topic("My geometric macro shot")
    expect(weekly_challenges_page).to have_no_entry_topic("Posted outside the window")

    # Adjacent-challenge navigation must not carry the previous challenge's
    # entries over (the component is reused across the transition).
    weekly_challenges_page.go_to_previous_challenge

    expect(weekly_challenges_page).to have_challenge_title("Empty Week")
    expect(weekly_challenges_page).to have_no_entry_topic("My geometric macro shot")
    expect(weekly_challenges_page).to have_empty_state
  end

  it "shows an empty state for a challenge with no entries" do
    weekly_challenges_page.visit_challenge("2026-04-01-empty-week")

    expect(weekly_challenges_page).to have_challenge_title("Empty Week")
    expect(weekly_challenges_page).to have_empty_state
  end

  it "marks only the most recent challenge as current in the list" do
    # Inside Quiet Geometry's week. After it ends the week has no challenge.
    freeze_time Time.utc(2026, 6, 3)
    weekly_challenges_page.visit_index

    expect(weekly_challenges_page).to have_current_badge_on("Quiet Geometry")
    expect(weekly_challenges_page.current_badge_count).to eq(1)
  end

  it "says there is no challenge in a week after the latest one has ended" do
    weekly_challenges_page.visit_index

    expect(page).to have_css(".npn-weekly-challenges__break", text: "No challenge this week")
    expect(page).to have_no_css(".npn-weekly-challenges__current-badge")
  end

  describe "upcoming challenges page" do
    before do
      SiteSetting.npn_weekly_challenge_registry_json = [
        {
          title: "Quiet Geometry",
          slug: "2026-06-01-quiet-geometry",
          starts_at: "2026-06-01T00:00:00Z",
        },
        {
          title: "The Sound of Silence",
          slug: "2999-01-06-the-sound-of-silence",
          starts_at: "2999-01-06T00:00:00Z",
          ends_at: "2999-01-13T00:00:00Z",
          description: "Make a photograph that feels quiet.",
        },
      ].to_json
      DiscourseNpnWeeklyChallenge::Registry.clear_cache
    end

    it "lists unstarted challenges with their description and no links" do
      weekly_challenges_page.visit_index

      expect(weekly_challenges_page).to have_challenge_listed("Quiet Geometry")

      weekly_challenges_page.go_to_upcoming

      expect(page).to have_current_path("/weekly-challenges/upcoming")
      expect(weekly_challenges_page).to have_upcoming_heading
      expect(weekly_challenges_page).to have_challenge_listed("The Sound of Silence")
      expect(weekly_challenges_page).to have_challenge_description(
        "Make a photograph that feels quiet.",
      )
      # Started challenges belong to the archive, not the schedule.
      expect(page).to have_no_css(".npn-weekly-challenges__item-title", text: "Quiet Geometry")
      expect(weekly_challenges_page).to have_no_challenge_links
    end

    it "serves the page on a full browser navigation, not as a challenge slug" do
      weekly_challenges_page.visit_upcoming

      expect(weekly_challenges_page).to have_upcoming_heading
      expect(weekly_challenges_page).to have_challenge_listed("The Sound of Silence")
    end
  end

  describe "the current challenge" do
    # Inside Quiet Geometry's week.
    before { freeze_time Time.utc(2026, 6, 3) }

    it "is named above the entries on the tag page, with its last day" do
      weekly_challenges_page.visit_tag("weekly-challenge")

      expect(weekly_challenges_page).to have_current_challenge("Quiet Geometry")
      expect(weekly_challenges_page).to have_last_day("Saturday, June 6")
      # A guest can't post.
      expect(weekly_challenges_page).to have_no_post_button

      weekly_challenges_page.open_current_challenge

      expect(weekly_challenges_page).to have_challenge_title("Quiet Geometry")
      expect(weekly_challenges_page).to have_last_day("Saturday, June 6")
      expect(weekly_challenges_page).to have_no_post_button
    end

    it "keeps the page within the screen when its title is longer than it", mobile: true do
      title = "Supercalifragilisticexpialidociousandlongerthananyphonescreenmadetoday"
      SiteSetting.npn_weekly_challenge_registry_json = [
        {
          title: title,
          slug: "2026-06-01-long-title",
          starts_at: "2026-06-01T07:00:00Z",
          ends_at: "2026-06-08T07:00:00Z",
        },
      ].to_json

      weekly_challenges_page.visit_tag("weekly-challenge")

      expect(weekly_challenges_page).to have_current_challenge(title)
      expect(weekly_challenges_page).to have_last_day("Sunday, June 7")
      expect(weekly_challenges_page).to have_no_sideways_scroll
    end
  end

  describe "challenge selector on the tag page" do
    fab!(:other_tag) { Fabricate(:tag, name: "landscape") }

    it "lists challenges newest first and navigates to the chosen challenge" do
      weekly_challenges_page.visit_tag("weekly-challenge")

      expect(weekly_challenges_page).to have_challenge_selector
      # The challenge's own days, in Pacific time.
      expect(weekly_challenges_page.challenge_selector_options).to eq(
        ["Quiet Geometry – May 31, 2026 – Jun 6, 2026", "Empty Week – Mar 31, 2026 – Apr 6, 2026"],
      )

      weekly_challenges_page.select_challenge("Quiet Geometry")

      expect(weekly_challenges_page).to have_challenge_title("Quiet Geometry")
      expect(page).to have_current_path("/weekly-challenges/2026-06-01-quiet-geometry")
    end

    it "keeps the page within the screen when a title is longer than it", mobile: true do
      title = "A Very Long Challenge Title That Is Wider Than Any Phone Screen"
      SiteSetting.npn_weekly_challenge_registry_json = [
        {
          title: title,
          slug: "2026-06-01-long-title",
          starts_at: "2026-06-01T00:00:00Z",
          ends_at: "2026-06-08T00:00:00Z",
        },
      ].to_json

      weekly_challenges_page.visit_tag("weekly-challenge")

      expect(weekly_challenges_page).to have_challenge_selector
      expect(weekly_challenges_page).to have_no_sideways_scroll

      weekly_challenges_page.select_challenge(title)

      expect(weekly_challenges_page).to have_challenge_title(title)
    end

    it "does not show the selector on unrelated tag pages" do
      weekly_challenges_page.visit_tag("landscape")

      expect(weekly_challenges_page).to have_tag_page
      expect(weekly_challenges_page).to have_no_challenge_selector
    end

    it "does not show the selector on tag intersection pages" do
      weekly_challenges_page.visit_tag_intersection("weekly-challenge", "landscape")

      expect(weekly_challenges_page).to have_tag_page
      expect(weekly_challenges_page).to have_no_challenge_selector
    end

    it "does not show the selector when the plugin is disabled" do
      SiteSetting.npn_weekly_challenges_enabled = false

      weekly_challenges_page.visit_tag("weekly-challenge")

      expect(weekly_challenges_page).to have_tag_page
      expect(weekly_challenges_page).to have_no_challenge_selector
    end

    it "does not show the selector when no challenges are published" do
      SiteSetting.npn_weekly_challenge_registry_json = "[]"

      weekly_challenges_page.visit_tag("weekly-challenge")

      expect(weekly_challenges_page).to have_tag_page
      expect(weekly_challenges_page).to have_no_challenge_selector
    end
  end
end
