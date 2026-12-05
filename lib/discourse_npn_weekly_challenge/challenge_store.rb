# frozen_string_literal: true

module DiscourseNpnWeeklyChallenge
  # Durable store for every challenge the shipped seed doesn't have. The seed
  # (config/weekly_challenge_seed.json) is the historical baseline; this holds
  # everything since: the challenges the WordPress sync copied in while it ran,
  # and the ones added or edited on the forum through ChallengeEditor. Nothing
  # here depends on the sync being on — with it switched off the rows simply
  # stay as they are.
  #
  # Backed by a single PluginStore row (a JSON array of seed-shaped hashes),
  # keyed by slug. Volume is tiny (one challenge a week), so read-modify-write of
  # the whole array is fine and keeps reads dependency-free.
  module ChallengeStore
    KEY = "synced_challenges"
    # High-water mark for ids handed out on the forum, so an id is never reused
    # even after the challenge that held it is removed.
    LAST_ID_KEY = "last_challenge_id"

    module_function

    # Array of stored challenge hashes (string keys, seed schema). Newest first
    # is not guaranteed here — Registry sorts the merged set.
    def all
      value = PluginStore.get(PLUGIN_NAME, KEY)
      value.is_a?(Array) ? value : []
    end

    # Insert or replace. Returns true when the stored set changed, false when the
    # record was identical to what was already there (so the sync can avoid
    # needless cache busting). Records without a slug are ignored.
    #
    # Matching prefers the stable WordPress challenge id over the slug: the slug
    # is derived from the (mutable) title and start date, so editing either in
    # WordPress would otherwise strand the old row and insert a duplicate. When
    # the id is present we replace the row that already carries it, even if its
    # slug changed; only records with no id fall back to slug matching.
    def upsert(record)
      slug = record && record["slug"]
      return false if slug.blank?

      wp_id = record["wordpress_challenge_id"].presence

      records = all
      existing = nil
      existing = records.index { |r| r["wordpress_challenge_id"].to_s == wp_id.to_s } if wp_id
      existing ||= records.index { |r| r["slug"] == slug }
      return false if existing && records[existing] == record

      if existing
        records[existing] = record
      else
        records << record
      end
      PluginStore.set(PLUGIN_NAME, KEY, records)
      true
    end

    # Upsert many; returns true if anything changed.
    def upsert_all(new_records)
      changed = false
      new_records.each { |record| changed = true if upsert(record) }
      changed
    end

    # The stored record with this slug, or nil.
    def find(slug)
      all.find { |record| record["slug"] == slug }
    end

    # Write one record from the forum's editor. `old_slug` is the slug the
    # challenge had before this edit (nil for a new one): the row carrying it is
    # replaced in place, so renaming a challenge never leaves the old row
    # behind. A challenge that so far lived only in the seed has no row yet and
    # is appended; Registry lets the store win over the seed on the same slug.
    def write(old_slug, record)
      return false if record.blank? || record["slug"].blank?

      records = all
      existing = records.index { |r| r["slug"] == old_slug } if old_slug.present?
      existing ||= records.index { |r| r["slug"] == record["slug"] }

      if existing
        records[existing] = record
      else
        records << record
      end
      PluginStore.set(PLUGIN_NAME, KEY, records)
      true
    end

    # Remove the record with this slug. Returns true when a row was removed.
    def delete(slug)
      records = all
      remaining = records.reject { |record| record["slug"] == slug }
      return false if remaining.length == records.length

      PluginStore.set(PLUGIN_NAME, KEY, remaining)
      true
    end

    # Reserve and return the next challenge id: one past the highest id the
    # caller can see in the list or that was ever handed out here.
    def next_id!(highest_in_use)
      last = PluginStore.get(PLUGIN_NAME, LAST_ID_KEY).to_i
      id = [highest_in_use.to_i, last].max + 1
      PluginStore.set(PLUGIN_NAME, LAST_ID_KEY, id)
      id
    end

    def clear
      PluginStore.remove(PLUGIN_NAME, KEY)
      PluginStore.remove(PLUGIN_NAME, LAST_ID_KEY)
    end
  end
end
