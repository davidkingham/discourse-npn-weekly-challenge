# frozen_string_literal: true

require "rails_helper"

describe DiscourseNpnWeeklyChallenge::Registry do
  before do
    described_class.clear_cache
    # Isolate the manual-override layer: most specs here exercise the JSON
    # setting, so neutralize the shipped seed and the WordPress store.
    allow(described_class).to receive(:seed_challenges).and_return([])
    allow(DiscourseNpnWeeklyChallenge::ChallengeStore).to receive(:all).and_return([])
  end
  after { described_class.clear_cache }

  def set_registry(entries)
    SiteSetting.npn_weekly_challenge_registry_json =
      entries.is_a?(String) ? entries : entries.to_json
  end

  def entry(slug:, starts_at:, **overrides)
    {
      "wordpress_challenge_id" => "123",
      "title" => "A Challenge",
      "slug" => slug,
      "starts_at" => starts_at,
    }.merge(overrides.transform_keys(&:to_s))
  end

  describe ".all" do
    it "returns challenges sorted newest first" do
      set_registry(
        [
          entry(slug: "older", starts_at: "2026-05-01T00:00:00Z"),
          entry(slug: "newest", starts_at: "2026-06-01T00:00:00Z"),
          entry(slug: "oldest", starts_at: "2026-04-01T00:00:00Z"),
        ],
      )

      expect(described_class.all.map(&:slug)).to eq(%w[newest older oldest])
    end

    it "returns an empty array for malformed JSON without raising" do
      set_registry("[{not json")
      expect(described_class.all).to eq([])
    end

    it "returns an empty array when the JSON is not an array" do
      set_registry({ "slug" => "not-a-list" }.to_json)
      expect(described_class.all).to eq([])
    end

    it "skips invalid entries but keeps valid ones" do
      set_registry(
        [
          entry(slug: "valid", starts_at: "2026-06-01T00:00:00Z"),
          entry(slug: "no-start", starts_at: nil),
          entry(slug: "bad date", starts_at: "2026-06-01T00:00:00Z"),
          entry(slug: "no-title", starts_at: "2026-05-01T00:00:00Z", title: ""),
          "not even a hash",
        ],
      )

      expect(described_class.all.map(&:slug)).to eq(["valid"])
    end

    it "skips entries with duplicate slugs, keeping the first" do
      set_registry(
        [
          entry(slug: "dupe", starts_at: "2026-06-01T00:00:00Z", title: "First"),
          entry(slug: "dupe", starts_at: "2026-05-01T00:00:00Z", title: "Second"),
        ],
      )

      challenges = described_class.all
      expect(challenges.size).to eq(1)
      expect(challenges.first.title).to eq("First")
    end

    it "re-parses when the setting changes" do
      set_registry([entry(slug: "one", starts_at: "2026-06-01T00:00:00Z")])
      expect(described_class.all.map(&:slug)).to eq(["one"])

      set_registry([entry(slug: "two", starts_at: "2026-06-08T00:00:00Z")])
      expect(described_class.all.map(&:slug)).to eq(["two"])
    end

    it "normalizes optional fields" do
      set_registry(
        [
          entry(
            slug: "full",
            starts_at: "2026-06-01T00:00:00Z",
            wordpress_challenge_id: "0123",
            ends_at: "2026-06-08T00:00:00Z",
            url: "https://example.com/challenge",
          ),
          entry(
            slug: "bare",
            starts_at: "2026-05-01T00:00:00Z",
            wordpress_challenge_id: nil,
            url: "not a url",
          ),
        ],
      )

      full, bare = described_class.all
      expect(full.wordpress_challenge_id).to eq("123")
      expect(full.ends_at).to eq_time(Time.zone.parse("2026-06-08T00:00:00Z"))
      expect(full.url).to eq("https://example.com/challenge")
      expect(bare.wordpress_challenge_id).to be_nil
      expect(bare.ends_at).to be_nil
      expect(bare.url).to be_nil
    end
  end

  describe "merging seed, store, and manual layers" do
    def challenge(slug:, starts_at:, title: "A Challenge")
      DiscourseNpnWeeklyChallenge::Challenge.from_hash(
        "title" => title,
        "slug" => slug,
        "starts_at" => starts_at,
      )
    end

    it "gives a stored challenge with no url the default url, and leaves the others alone" do
      SiteSetting.npn_weekly_challenge_default_url = "https://example.com/weekly-challenge/"
      allow(described_class).to receive(:seed_challenges).and_return(
        [challenge(slug: "seed-week", starts_at: "2026-01-01T00:00:00Z")],
      )
      allow(DiscourseNpnWeeklyChallenge::ChallengeStore).to receive(:all).and_return(
        [
          { "title" => "Bare", "slug" => "bare-week", "starts_at" => "2026-03-01T00:00:00Z" },
          {
            "title" => "Own",
            "slug" => "own-week",
            "starts_at" => "2026-02-01T00:00:00Z",
            "url" => "https://example.com/own/",
          },
        ],
      )

      urls = described_class.all.to_h { |c| [c.slug, c.url] }
      expect(urls).to eq(
        "bare-week" => "https://example.com/weekly-challenge/",
        "own-week" => "https://example.com/own/",
        "seed-week" => nil,
      )
    end

    it "serves no url for a stored challenge when the default is blank" do
      SiteSetting.npn_weekly_challenge_default_url = ""
      allow(DiscourseNpnWeeklyChallenge::ChallengeStore).to receive(:all).and_return(
        [{ "title" => "Bare", "slug" => "bare-week", "starts_at" => "2026-03-01T00:00:00Z" }],
      )

      expect(described_class.all.first.url).to be_nil
    end

    it "combines all three sources, newest first" do
      allow(described_class).to receive(:seed_challenges).and_return(
        [challenge(slug: "seed-week", starts_at: "2026-01-01T00:00:00Z")],
      )
      allow(DiscourseNpnWeeklyChallenge::ChallengeStore).to receive(:all).and_return(
        [{ "title" => "Stored", "slug" => "store-week", "starts_at" => "2026-03-01T00:00:00Z" }],
      )
      set_registry([entry(slug: "manual-week", starts_at: "2026-02-01T00:00:00Z")])

      expect(described_class.all.map(&:slug)).to eq(%w[store-week manual-week seed-week])
    end

    it "lets the store override the seed on the same slug, and manual override both" do
      allow(described_class).to receive(:seed_challenges).and_return(
        [challenge(slug: "shared", starts_at: "2026-01-01T00:00:00Z", title: "From seed")],
      )
      allow(DiscourseNpnWeeklyChallenge::ChallengeStore).to receive(:all).and_return(
        [{ "title" => "From store", "slug" => "shared", "starts_at" => "2026-01-01T00:00:00Z" }],
      )

      expect(described_class.all.map(&:title)).to eq(["From store"])

      set_registry([entry(slug: "shared", starts_at: "2026-01-01T00:00:00Z", title: "From manual")])

      expect(described_class.all.map(&:title)).to eq(["From manual"])
    end

    it "still serves the seed when the manual JSON is malformed" do
      allow(described_class).to receive(:seed_challenges).and_return(
        [challenge(slug: "seed-week", starts_at: "2026-01-01T00:00:00Z")],
      )
      set_registry("[{not json")

      expect(described_class.all.map(&:slug)).to eq(["seed-week"])
    end

    it "picks up new store contents without a setting change" do
      allow(DiscourseNpnWeeklyChallenge::ChallengeStore).to receive(:all).and_return([])
      expect(described_class.all).to eq([])

      allow(DiscourseNpnWeeklyChallenge::ChallengeStore).to receive(:all).and_return(
        [{ "title" => "New", "slug" => "fresh", "starts_at" => "2026-04-01T00:00:00Z" }],
      )
      expect(described_class.all.map(&:slug)).to eq(["fresh"])
    end
  end

  describe ".find_by_slug" do
    before { set_registry([entry(slug: "findable", starts_at: "2026-06-01T00:00:00Z")]) }

    it "finds a challenge case-insensitively" do
      expect(described_class.find_by_slug("FindAble").slug).to eq("findable")
    end

    it "returns nil for unknown or blank slugs" do
      expect(described_class.find_by_slug("missing")).to be_nil
      expect(described_class.find_by_slug("")).to be_nil
      expect(described_class.find_by_slug(nil)).to be_nil
    end
  end

  describe ".current and .upcoming" do
    before do
      freeze_time Time.zone.parse("2026-06-10T00:00:00Z")
      set_registry(
        [
          entry(slug: "past", starts_at: "2026-06-01T00:00:00Z"),
          entry(slug: "started", starts_at: "2026-06-08T00:00:00Z"),
          entry(slug: "next-week", starts_at: "2026-06-15T00:00:00Z"),
          entry(slug: "week-after", starts_at: "2026-06-22T00:00:00Z"),
        ],
      )
    end

    it "treats the most recently started challenge as current" do
      expect(described_class.current.slug).to eq("started")
    end

    it "returns the unstarted challenges soonest first" do
      expect(described_class.upcoming.map(&:slug)).to eq(%w[next-week week-after])
    end

    it "excludes a challenge from .upcoming the moment it starts" do
      freeze_time Time.zone.parse("2026-06-15T00:00:00Z")

      expect(described_class.upcoming.map(&:slug)).to eq(["week-after"])
      expect(described_class.current.slug).to eq("next-week")
    end

    it "treats the running challenge as active" do
      expect(described_class.active.slug).to eq("started")
      expect(described_class.between_challenges?).to eq(false)
    end

    it "has no active challenge in an empty week between two" do
      set_registry(
        [
          entry(slug: "before", starts_at: "2026-06-01T00:00:00Z", ends_at: "2026-06-08T00:00:00Z"),
          entry(slug: "after", starts_at: "2026-06-15T00:00:00Z"),
        ],
      )

      expect(described_class.current.slug).to eq("before")
      expect(described_class.active).to be_nil
      expect(described_class.between_challenges?).to eq(true)
    end

    it "keeps a challenge with no end date active" do
      set_registry([entry(slug: "open", starts_at: "2026-06-01T00:00:00Z")])

      expect(described_class.active.slug).to eq("open")
    end

    it "returns an empty array when every challenge has started" do
      set_registry([entry(slug: "past", starts_at: "2026-06-01T00:00:00Z")])

      expect(described_class.upcoming).to eq([])
    end
  end

  describe "adjacent challenges and windows" do
    before do
      set_registry(
        [
          entry(slug: "week-1", starts_at: "2026-05-18T00:00:00Z"),
          entry(slug: "week-2", starts_at: "2026-05-25T00:00:00Z", ends_at: "2026-05-30T00:00:00Z"),
          entry(slug: "week-3", starts_at: "2026-06-03T00:00:00Z", ends_at: "2026-06-10T00:00:00Z"),
        ],
      )
    end

    def challenge(slug)
      described_class.find_by_slug(slug)
    end

    it "navigates chronologically" do
      expect(described_class.next_challenge(challenge("week-1")).slug).to eq("week-2")
      expect(described_class.previous_challenge(challenge("week-2")).slug).to eq("week-1")
      expect(described_class.next_challenge(challenge("week-3"))).to be_nil
      expect(described_class.previous_challenge(challenge("week-1"))).to be_nil
    end

    it "ends the window at the next challenge's start, even when ends_at differs" do
      # week-2 has ends_at 2026-05-30 but week-3 starts 2026-06-03; the next
      # start wins so no topic can fall into two windows.
      expect(described_class.window_for(challenge("week-2"))).to eq(
        [Time.zone.parse("2026-05-25T00:00:00Z"), Time.zone.parse("2026-06-03T00:00:00Z")],
      )
    end

    it "falls back to ends_at for the latest challenge" do
      expect(described_class.window_for(challenge("week-3"))).to eq(
        [Time.zone.parse("2026-06-03T00:00:00Z"), Time.zone.parse("2026-06-10T00:00:00Z")],
      )
    end

    it "falls back to starts_at + 7 days when there is no next challenge or ends_at" do
      set_registry([entry(slug: "solo", starts_at: "2026-06-01T00:00:00Z")])

      expect(described_class.window_for(challenge("solo"))).to eq(
        [Time.zone.parse("2026-06-01T00:00:00Z"), Time.zone.parse("2026-06-08T00:00:00Z")],
      )
    end
  end
end
