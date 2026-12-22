# frozen_string_literal: true

require "rails_helper"

describe DiscourseNpnWeeklyChallenge::ChallengeEditor do
  let(:registry) { DiscourseNpnWeeklyChallenge::Registry }
  let(:store) { DiscourseNpnWeeklyChallenge::ChallengeStore }

  let(:started_record) do
    {
      "wordpress_challenge_id" => "21815",
      "title" => "The Mood of Water",
      "slug" => "2027-07-18-the-mood-of-water",
      "starts_at" => "2027-07-18T07:00:00Z",
      "ends_at" => "2027-07-25T07:00:00Z",
      "url" => "https://example.com/weekly-challenge/1299-the-mood-of-water/",
      "description" => "Photograph water.",
    }
  end

  let(:upcoming_record) do
    {
      "wordpress_challenge_id" => "21816",
      "title" => "A Personal Response",
      "slug" => "2027-07-25-a-personal-response",
      "starts_at" => "2027-07-25T07:00:00Z",
      "ends_at" => "2027-08-01T07:00:00Z",
      "url" => nil,
      "description" => "How a place felt to you.",
    }
  end

  before do
    SiteSetting.npn_weekly_challenges_enabled = true
    SiteSetting.npn_weekly_challenge_default_url = "https://example.com/weekly-challenge/"
    # A Tuesday: "The Mood of Water" has started, "A Personal Response" has not.
    freeze_time Time.utc(2027, 7, 20, 12)
    allow(registry).to receive(:seed_challenges).and_return([])
    store.clear
    store.write(nil, started_record)
    store.write(nil, upcoming_record)
    registry.clear_cache
  end

  after do
    store.clear
    registry.clear_cache
  end

  describe ".create" do
    it "adds a challenge with the next id, a derived slug, dates and the default url" do
      result =
        described_class.create(
          title: "Quiet Water",
          starts_on: "2027-08-01",
          description: "Still water only.",
        )

      expect(result).to be_success
      challenge = result.challenge
      expect(challenge.wordpress_challenge_id).to eq("21817")
      expect(challenge.slug).to eq("2027-08-01-quiet-water")
      expect(challenge.title).to eq("Quiet Water")
      expect(challenge.description).to eq("Still water only.")
      # Midnight Pacific (PDT) on the Sunday, and one week later.
      expect(challenge.starts_at).to eq_time(Time.utc(2027, 8, 1, 7))
      expect(challenge.ends_at).to eq_time(Time.utc(2027, 8, 8, 7))
      expect(challenge.url).to eq("https://example.com/weekly-challenge/")
      expect(registry.upcoming.map(&:slug)).to eq(
        %w[2027-07-25-a-personal-response 2027-08-01-quiet-water],
      )
    end

    it "stores no url of its own, so the default can change later" do
      described_class.create(title: "Quiet Water", starts_on: "2027-08-01")

      expect(store.find("2027-08-01-quiet-water")["url"]).to be_nil
    end

    it "accepts string keys and M/D/YY dates" do
      result = described_class.create("title" => "Quiet Water", "starts_on" => "8/1/27")

      expect(result).to be_success
      expect(result.challenge.slug).to eq("2027-08-01-quiet-water")
    end

    it "numbers challenges on from the highest id" do
      first = described_class.create(title: "One", starts_on: "2027-08-01")
      second = described_class.create(title: "Two", starts_on: "2027-08-08")

      expect(first.challenge.wordpress_challenge_id).to eq("21817")
      expect(second.challenge.wordpress_challenge_id).to eq("21818")
    end

    it "never reuses the id of a removed challenge" do
      described_class.create(title: "One", starts_on: "2027-08-01")
      described_class.destroy("2027-08-01-one")
      again = described_class.create(title: "Two", starts_on: "2027-08-01")

      expect(again.challenge.wordpress_challenge_id).to eq("21818")
    end

    it "takes an optional last day" do
      result =
        described_class.create(title: "Holiday", starts_on: "2027-08-01", last_day: "2027-08-14")

      expect(result).to be_success
      expect(result.challenge.ends_at).to eq_time(Time.utc(2027, 8, 15, 7))
    end

    it "refuses a start date that is not a Sunday" do
      result = described_class.create(title: "Quiet Water", starts_on: "2027-08-03")

      expect(result).not_to be_success
      expect(result.errors).to eq([I18n.t("npn_weekly_challenge.editor.errors.date_not_sunday")])
      expect(store.all.size).to eq(2)
    end

    it "refuses a start date in the past" do
      result = described_class.create(title: "Quiet Water", starts_on: "2027-07-11")

      expect(result.errors).to eq([I18n.t("npn_weekly_challenge.editor.errors.date_in_past")])
    end

    it "refuses a date another challenge already starts on" do
      result = described_class.create(title: "Quiet Water", starts_on: "2027-07-25")

      expect(result.errors).to eq(
        [I18n.t("npn_weekly_challenge.editor.errors.date_taken", title: "A Personal Response")],
      )
    end

    it "refuses a blank title, an unreadable date and a bad link without raising" do
      result = described_class.create(title: "  ", starts_on: "soon", url: "not a link")

      expect(result).not_to be_success
      expect(result.errors).to contain_exactly(
        I18n.t("npn_weekly_challenge.editor.errors.title_blank"),
        I18n.t("npn_weekly_challenge.editor.errors.date_invalid"),
        I18n.t("npn_weekly_challenge.editor.errors.url_invalid"),
      )
    end

    it "refuses a title with nothing to make a slug from" do
      result = described_class.create(title: "!!!", starts_on: "2027-08-01")

      expect(result.errors).to eq([I18n.t("npn_weekly_challenge.editor.errors.title_no_letters")])
    end
  end

  describe ".update" do
    it "renames a scheduled challenge, keeping its id and leaving one row" do
      result = described_class.update("2027-07-25-a-personal-response", title: "A Personal View")

      expect(result).to be_success
      expect(result.challenge.slug).to eq("2027-07-25-a-personal-view")
      expect(result.challenge.wordpress_challenge_id).to eq("21816")
      expect(result.challenge.description).to eq("How a place felt to you.")
      expect(store.all.map { |r| r["slug"] }).to eq(
        %w[2027-07-18-the-mood-of-water 2027-07-25-a-personal-view],
      )
    end

    it "moves a scheduled challenge to another Sunday" do
      result = described_class.update("2027-07-25-a-personal-response", starts_on: "2027-08-01")

      expect(result).to be_success
      expect(result.challenge.slug).to eq("2027-08-01-a-personal-response")
      expect(result.challenge.starts_at).to eq_time(Time.utc(2027, 8, 1, 7))
      expect(result.challenge.ends_at).to eq_time(Time.utc(2027, 8, 8, 7))
      expect(result.challenge.wordpress_challenge_id).to eq("21816")
    end

    it "clears the description when it is sent blank, and leaves absent fields alone" do
      result = described_class.update("2027-07-25-a-personal-response", description: "")

      expect(result.challenge.description).to be_nil
      expect(result.challenge.title).to eq("A Personal Response")
      expect(result.challenge.slug).to eq("2027-07-25-a-personal-response")
    end

    it "corrects a started challenge's text without touching its id, slug or dates" do
      result =
        described_class.update(
          "2027-07-18-the-mood-of-water",
          title: "The Mood of Water, Corrected",
          description: "New words.",
          starts_on: "2027-07-18",
        )

      expect(result).to be_success
      challenge = result.challenge
      expect(challenge.title).to eq("The Mood of Water, Corrected")
      expect(challenge.description).to eq("New words.")
      expect(challenge.slug).to eq("2027-07-18-the-mood-of-water")
      expect(challenge.wordpress_challenge_id).to eq("21815")
      expect(challenge.starts_at).to eq_time(Time.utc(2027, 7, 18, 7))
      expect(challenge.url).to eq("https://example.com/weekly-challenge/1299-the-mood-of-water/")
    end

    it "keeps a started challenge open over a break with a later last day" do
      described_class.destroy("2027-07-25-a-personal-response")

      result = described_class.update("2027-07-18-the-mood-of-water", last_day: "2027-07-31")

      expect(result).to be_success
      expect(result.challenge.slug).to eq("2027-07-18-the-mood-of-water")
      expect(result.challenge.starts_at).to eq_time(Time.utc(2027, 7, 18, 7))
      expect(result.challenge.ends_at).to eq_time(Time.utc(2027, 8, 1, 7))

      freeze_time Time.utc(2027, 7, 28, 12)
      registry.clear_cache
      expect(registry.active&.slug).to eq("2027-07-18-the-mood-of-water")
    end

    it "reopens a challenge that ended, for a break week, up to the next one" do
      described_class.destroy("2027-07-25-a-personal-response")
      described_class.create(title: "After the Break", starts_on: "2027-08-08")
      freeze_time Time.utc(2027, 7, 27, 12)
      registry.clear_cache
      expect(registry.active).to be_nil

      result = described_class.update("2027-07-18-the-mood-of-water", last_day: "2027-08-07")

      expect(result).to be_success
      expect(result.challenge.ends_at).to eq_time(Time.utc(2027, 8, 8, 7))
      expect(registry.active&.slug).to eq("2027-07-18-the-mood-of-water")
    end

    it "refuses a last day that runs into the next challenge" do
      result = described_class.update("2027-07-18-the-mood-of-water", last_day: "2027-07-28")

      expect(result).not_to be_success
      expect(result.errors.first).to include("A Personal Response")
      expect(store.find("2027-07-18-the-mood-of-water")["ends_at"]).to eq("2027-07-25T07:00:00Z")
    end

    it "refuses a last day that has passed or comes before the start" do
      past = described_class.update("2027-07-18-the-mood-of-water", last_day: "2027-07-19")
      early = described_class.update("2027-07-25-a-personal-response", last_day: "2027-07-20")

      expect(past.errors).to contain_exactly(
        I18n.t("npn_weekly_challenge.editor.errors.last_day_in_past"),
      )
      expect(early.errors).to contain_exactly(
        I18n.t("npn_weekly_challenge.editor.errors.last_day_before_start"),
      )
    end

    it "leaves the end alone when the last day is sent unchanged" do
      result = described_class.update("2027-07-18-the-mood-of-water", last_day: "2027-07-24")

      expect(result).to be_success
      expect(result.challenge.ends_at).to eq_time(Time.utc(2027, 7, 25, 7))
    end

    it "refuses to move a challenge that has started" do
      result = described_class.update("2027-07-18-the-mood-of-water", starts_on: "2027-08-01")

      expect(result.errors).to eq(
        [I18n.t("npn_weekly_challenge.editor.errors.started_date_locked")],
      )
      expect(store.find("2027-07-18-the-mood-of-water")).to eq(started_record)
    end

    it "edits a challenge that only the seed has, keeping its original timestamps" do
      seed =
        DiscourseNpnWeeklyChallenge::Challenge.from_hash(
          "title" => "Old One",
          "slug" => "2026-06-07-old-one",
          "starts_at" => "2026-06-07T14:00:00Z",
          "ends_at" => "2026-06-14T14:00:00Z",
        )
      allow(registry).to receive(:seed_challenges).and_return([seed])
      registry.clear_cache

      result = described_class.update("2026-06-07-old-one", description: "Added later.")

      expect(result).to be_success
      expect(result.challenge.description).to eq("Added later.")
      expect(result.challenge.starts_at).to eq_time(Time.utc(2026, 6, 7, 14))
      expect(registry.all.count { |c| c.slug == "2026-06-07-old-one" }).to eq(1)
    end

    it "refuses a challenge the manual setting overrides" do
      SiteSetting.npn_weekly_challenge_registry_json = [upcoming_record].to_json
      registry.clear_cache

      result = described_class.update("2027-07-25-a-personal-response", title: "Other")

      expect(result.errors).to eq([I18n.t("npn_weekly_challenge.editor.errors.set_in_setting")])
    end

    it "reports an unknown slug" do
      result = described_class.update("2027-09-05-nope", title: "Other")

      expect(result.errors).to eq([I18n.t("npn_weekly_challenge.editor.errors.not_found")])
    end
  end

  describe ".destroy" do
    it "removes a scheduled challenge" do
      result = described_class.destroy("2027-07-25-a-personal-response")

      expect(result).to be_success
      expect(registry.upcoming).to be_empty
      expect(registry.current.slug).to eq("2027-07-18-the-mood-of-water")
    end

    it "refuses to remove a challenge that has started" do
      result = described_class.destroy("2027-07-18-the-mood-of-water")

      expect(result.errors).to eq(
        [I18n.t("npn_weekly_challenge.editor.errors.started_cannot_remove")],
      )
      expect(store.all.size).to eq(2)
    end
  end

  describe "with the WordPress sync switched off" do
    it "keeps the stored list and still accepts new challenges" do
      SiteSetting.npn_weekly_challenge_wordpress_api_url = ""

      expect(DiscourseNpnWeeklyChallenge::WordpressSync.refresh).to eq(false)
      expect(registry.all.map(&:slug)).to eq(
        %w[2027-07-25-a-personal-response 2027-07-18-the-mood-of-water],
      )
      expect(described_class.create(title: "Quiet Water", starts_on: "2027-08-01")).to be_success
    end
  end
end
