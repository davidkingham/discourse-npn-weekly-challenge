# frozen_string_literal: true

module DiscourseNpnWeeklyChallenge
  # The challenge data source. Merges three layers, lowest precedence first:
  #
  #   1. the shipped seed (config/weekly_challenge_seed.json) — the historical
  #      baseline backfilled from the "Past and future challenges" topic;
  #   2. the store (ChallengeStore) — every challenge since the seed was
  #      generated: the ones the WordPress sync copied in while it ran, and the
  #      ones added or edited on the forum (ChallengeEditor). A stored challenge
  #      with no url of its own gets npn_weekly_challenge_default_url;
  #   3. the manual npn_weekly_challenge_registry_json setting — an override/
  #      escape hatch for corrections and one-offs.
  #
  # Entries are keyed by slug; a later layer replaces an earlier one with the
  # same slug. This module is the only code that knows where challenges come
  # from — controller, TopicFinder and the frontend are unaffected by the layers.
  #
  # Everything here is defensive and never raises: an unreadable seed, a corrupt
  # store, or malformed manual JSON each degrade to "that layer contributes
  # nothing" with a logged warning, so a bad input can't take down the archive.
  module Registry
    SEED_PATH = File.expand_path("../../config/weekly_challenge_seed.json", __dir__)

    module_function

    # All challenges, newest first by starts_at. The merged result is memoized
    # keyed on the cheap-to-read mutable layers (the store contents and the
    # manual setting), so repeated calls within and across requests don't rebuild
    # ~400 Challenge objects unless something actually changed. The seed is
    # parsed once and reused.
    def all
      manual_raw = SiteSetting.npn_weekly_challenge_registry_json.to_s
      store_records = ChallengeStore.all
      default_url = SiteSetting.npn_weekly_challenge_default_url.to_s.strip
      key = [manual_raw, store_records, default_url]

      cached = @cache
      return cached[1] if cached && cached[0] == key

      result =
        merge(
          seed_challenges,
          build(with_default_url(store_records, default_url)),
          manual_challenges(manual_raw),
        )
      @cache = [key, result]
      result
    end

    def clear_cache
      @cache = nil
      @seed = nil
    end

    def find_by_slug(slug)
      slug = slug.to_s.strip.downcase
      return nil if slug.blank?
      all.find { |challenge| challenge.slug == slug }
    end

    # The active challenge: the most recently started one. `all` is newest
    # first and a started challenge is one whose window has opened, so the
    # first entry that has started is the current week's challenge. Returns nil
    # before any challenge has started (e.g. an empty or all-future registry).
    def current
      now = Time.zone.now
      all.find { |challenge| challenge.starts_at <= now }
    end

    # The challenge running right now: #current while its week lasts, nil in a
    # week with no challenge (a holiday break), when the latest one has ended
    # and the next has not started. A gap is just a week left empty in the
    # list. A challenge with no end date runs until the next one starts.
    def active
      challenge = current
      return nil if challenge.nil?
      return nil if challenge.ends_at && challenge.ends_at <= Time.zone.now
      challenge
    end

    # True in a week with no challenge. False before any challenge has started.
    def between_challenges?
      current.present? && active.nil?
    end

    # The challenges whose window has not opened yet, soonest first. `all` is
    # newest first, so the future slice reverses into chronological order —
    # a schedule reads forwards, unlike the archive.
    def upcoming
      now = Time.zone.now
      all.select { |challenge| challenge.starts_at > now }.reverse
    end

    # Chronologically adjacent challenges (`all` is sorted newest first).
    def next_challenge(challenge)
      index = all.index(challenge)
      return nil if index.nil? || index.zero?
      all[index - 1]
    end

    def previous_challenge(challenge)
      index = all.index(challenge)
      return nil if index.nil?
      all[index + 1]
    end

    # The [start, end) window used for legacy tag+date matching.
    def window_for(challenge)
      [challenge.starts_at, challenge.window_end(next_challenge(challenge)&.starts_at)]
    end

    # Stored challenges without a url of their own point at the default (the
    # site's Weekly Challenge page). The sync only ever recorded a url once a
    # challenge was live in WordPress, so with the sync off every scheduled and
    # forum-made challenge would otherwise have none. Applied on read, never
    # written back, so changing the setting changes them all.
    def with_default_url(records, default_url)
      return records if default_url.blank? || !records.is_a?(Array)

      records.map do |record|
        next record unless record.is_a?(Hash) && record["url"].blank?
        record.merge("url" => default_url)
      end
    end

    # The shipped historical baseline, parsed once per process.
    def seed_challenges
      @seed ||= load_seed
    end

    def load_seed
      build(JSON.parse(File.read(SEED_PATH)))
    rescue SystemCallError, JSON::ParserError => e
      log_warning("seed file unreadable (#{e.class}: #{e.message}); archive will be empty")
      []
    end

    def manual_challenges(raw)
      return [] if raw.strip.blank? || raw.strip == "[]"

      parsed = JSON.parse(raw)
      unless parsed.is_a?(Array)
        log_warning("manual registry JSON must be an array, got #{parsed.class}")
        return []
      end
      build(parsed)
    rescue JSON::ParserError => e
      log_warning("manual registry JSON is malformed: #{e.message}")
      []
    end

    # Turn an array of raw hashes into Challenge objects, skipping invalid and
    # intra-layer duplicate slugs (first wins within a layer).
    def build(array)
      return [] unless array.is_a?(Array)

      challenges = []
      seen = Set.new
      array.each do |entry|
        challenge = Challenge.from_hash(entry)
        next if challenge.nil?
        challenges << challenge if seen.add?(challenge.slug)
      end
      challenges
    end

    # Combine layers low-to-high precedence: a later layer's challenge replaces
    # an earlier one with the same slug. Newest first, frozen.
    def merge(*layers)
      by_slug = {}
      layers.each { |layer| layer.each { |challenge| by_slug[challenge.slug] = challenge } }
      by_slug.values.sort_by(&:starts_at).reverse.freeze
    end

    def log_warning(message)
      Rails.logger.warn("[#{PLUGIN_NAME}] #{message}")
    end
  end
end
