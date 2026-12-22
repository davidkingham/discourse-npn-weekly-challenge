# frozen_string_literal: true

module DiscourseNpnWeeklyChallenge
  # Adds, edits and removes challenges on the forum itself. This is how the list
  # grows now that nothing is copied in from WordPress: the admin page and the
  # admin API both go through here, and everything is written to ChallengeStore
  # (the same PluginStore row the WordPress sync used to fill).
  #
  # The caller supplies only what a person knows: a title, the Sunday the
  # challenge starts, and a description. Everything else is derived here so it
  # can't drift from the rest of the plugin:
  #
  #   * id    — the next integer after the highest id ever used. Existing
  #             challenges carry their original WordPress post id, and entry
  #             topics store that id, so an id is never changed or reused.
  #   * slug  — "<start date>-<title>", the same rule the sync and the seed use.
  #   * start — midnight Pacific on the start date (ChallengeTime).
  #   * end   — one week later, unless a last day is given (a holiday break
  #             can keep a challenge open longer). The last day is inclusive:
  #             the challenge closes at midnight Pacific at the end of it.
  #   * url   — left blank; Registry fills in npn_weekly_challenge_default_url.
  #
  # Rules that protect what already exists:
  #
  #   * A challenge that has started keeps its id, slug and start date. Its
  #     slug is in links, in the announcement topic's custom field and in the
  #     feed, and its dates decide which legacy topics count as entries. Its
  #     title text, description and url can change, and so can its last day
  #     while that is still today or later (so a challenge can be kept open
  #     over a break, but a finished week's history can't be rewritten).
  #   * A last day can't run into the next challenge's first day.
  #   * A challenge that has not started can be changed freely or removed.
  #   * A challenge that the manual npn_weekly_challenge_registry_json setting
  #     overrides can't be edited here: the setting would win and the edit would
  #     silently do nothing.
  #
  # Every method returns a Result and never raises on bad input.
  module ChallengeEditor
    Result =
      Struct.new(:challenge, :errors) do
        def success?
          errors.empty?
        end
      end

    MAX_TITLE = 200
    MAX_DESCRIPTION = Challenge::MAX_DESCRIPTION
    MUTEX_NAME = "npn_weekly_challenge_edit"
    SUNDAY = 0

    module_function

    # params: { title:, starts_on:, description:, url:, last_day: } (url and
    # last_day optional).
    def create(params)
      params = normalize_params(params)

      synchronize do
        errors = []
        title = clean_title(params[:title], errors)
        date = clean_start_date(params[:starts_on], errors)
        description = clean_description(params[:description], errors)
        url = clean_url(params[:url], errors)
        check_date_is_free(date, nil, errors) if date
        ends_at = nil
        if date && params[:last_day].present?
          ends_at = clean_last_day(params[:last_day], date, nil, errors)
        end
        slug = build_slug(date, title, nil, errors) if date && title
        next failure(errors) if errors.any?

        record =
          build_record(
            id: ChallengeStore.next_id!(highest_id_in_use),
            title: title,
            slug: slug,
            date: date,
            ends_at: ends_at,
            description: description,
            url: url,
          )
        ChallengeStore.write(nil, record)
        saved(slug)
      end
    rescue => e
      unexpected(e)
    end

    # params: any of { title:, starts_on:, description:, url:, last_day: }. A
    # key that is absent leaves that field alone; a blank description or url
    # clears it, and a blank last_day goes back to the one-week default.
    def update(slug, params)
      params = normalize_params(params)

      synchronize do
        challenge = Registry.find_by_slug(slug)
        next failure([error(:not_found)]) if challenge.nil?
        next failure([error(:set_in_setting)]) if in_manual_setting?(challenge.slug)

        started = started?(challenge)
        errors = []

        title = challenge.title
        title = clean_title(params[:title], errors) if params.key?(:title)

        description = challenge.description
        description = clean_description(params[:description], errors) if params.key?(:description)

        url = stored_url(challenge.slug)
        url = clean_url(params[:url], errors) if params.key?(:url)

        current_date = start_date_of(challenge)
        date = current_date
        if params.key?(:starts_on)
          requested = ChallengeTime.to_date(params[:starts_on])
          if requested.nil?
            errors << error(:date_invalid)
          elsif requested != current_date
            if started
              errors << error(:started_date_locked)
            else
              date = clean_start_date(params[:starts_on], errors)
              check_date_is_free(date, challenge.slug, errors) if date
            end
          end
        end

        # The last day, when it is sent and differs from the stored one. nil
        # keeps the stored end (or, with a new start date, the default week).
        ends_at = nil
        if params.key?(:last_day) && date
          requested = params[:last_day].to_s.strip
          if requested.blank?
            ends_at = ChallengeTime.default_end(ChallengeTime.start_of_day(date)) if date ==
              current_date && !started
          elsif ChallengeTime.to_date(requested) != last_day_of(challenge) || date != current_date
            ends_at = clean_last_day(requested, date, challenge.slug, errors)
          end
        end

        new_slug = challenge.slug
        if !started && date && title && (date != current_date || title != challenge.title)
          new_slug = build_slug(date, title, challenge.slug, errors)
        end
        next failure(errors) if errors.any?

        record =
          if date == current_date
            # Keep the stored timestamps exactly: older challenges were anchored
            # at a different hour, and legacy entries are matched by that window.
            build_record(
              id: challenge.wordpress_challenge_id,
              title: title,
              slug: new_slug,
              starts_at: challenge.starts_at,
              ends_at: ends_at || challenge.ends_at,
              description: description,
              url: url,
            )
          else
            build_record(
              id: challenge.wordpress_challenge_id,
              title: title,
              slug: new_slug,
              date: date,
              ends_at: ends_at,
              description: description,
              url: url,
            )
          end
        ChallengeStore.write(challenge.slug, record)
        saved(new_slug)
      end
    rescue => e
      unexpected(e)
    end

    # Remove a challenge that has not started. Started challenges are history
    # and stay.
    def destroy(slug)
      synchronize do
        challenge = Registry.find_by_slug(slug)
        next failure([error(:not_found)]) if challenge.nil?
        next failure([error(:started_cannot_remove)]) if started?(challenge)
        next failure([error(:set_in_setting)]) if in_manual_setting?(challenge.slug)
        next failure([error(:not_removable)]) unless ChallengeStore.delete(challenge.slug)

        Registry.clear_cache
        Result.new(challenge, [])
      end
    rescue => e
      unexpected(e)
    end

    # ---- helpers ----------------------------------------------------------

    def synchronize(&block)
      DistributedMutex.synchronize(MUTEX_NAME, &block)
    end

    def normalize_params(params)
      hash = params.respond_to?(:to_unsafe_h) ? params.to_unsafe_h : params.to_h
      hash
        .transform_keys { |key| key.to_s.to_sym }
        .slice(:title, :starts_on, :description, :url, :last_day)
    end

    def saved(slug)
      Registry.clear_cache
      Result.new(Registry.find_by_slug(slug), [])
    end

    def failure(errors)
      Result.new(nil, errors)
    end

    def unexpected(exception)
      Rails.logger.warn(
        "[#{PLUGIN_NAME}] challenge edit failed: #{exception.class}: #{exception.message}",
      )
      failure([error(:unexpected)])
    end

    def error(key, **args)
      I18n.t("npn_weekly_challenge.editor.errors.#{key}", **args)
    end

    def started?(challenge)
      challenge.starts_at <= Time.zone.now
    end

    def start_date_of(challenge)
      challenge.starts_at.in_time_zone(ChallengeTime.zone).to_date
    end

    # The last day the challenge is open, in its own timezone: the day before
    # its exclusive end.
    def last_day_of(challenge)
      challenge.ends_at&.in_time_zone(ChallengeTime.zone)&.to_date&.-(1)
    end

    # The exclusive end for a last day: midnight Pacific after it. The day must
    # be on or after the start, still to come (or today), and before the next
    # challenge's first day.
    def clean_last_day(value, start_date, own_slug, errors)
      day = ChallengeTime.to_date(value)
      if day.nil?
        errors << error(:last_day_invalid)
        return nil
      end
      if day < start_date
        errors << error(:last_day_before_start)
        return nil
      end
      ends_at = ChallengeTime.start_of_day(day + 1)
      if ends_at <= Time.zone.now
        errors << error(:last_day_in_past)
        return nil
      end
      following =
        Registry
          .all
          .select { |other| other.slug != own_slug && start_date_of(other) > start_date }
          .min_by(&:starts_at)
      if following && following.starts_at < ends_at
        errors << error(:last_day_overlaps, title: following.title)
        return nil
      end
      ends_at
    end

    def clean_title(value, errors)
      title = value.to_s.gsub(/[\s\u00A0]+/, " ").strip
      if title.blank?
        errors << error(:title_blank)
        return nil
      end
      if title.length > MAX_TITLE
        errors << error(:title_too_long, max: MAX_TITLE)
        return nil
      end
      title
    end

    def clean_description(value, errors)
      text = value.to_s.strip
      return nil if text.blank?
      if text.length > MAX_DESCRIPTION
        errors << error(:description_too_long, max: MAX_DESCRIPTION)
        return nil
      end
      text
    end

    def clean_url(value, errors)
      url = value.to_s.strip
      return nil if url.blank?
      normalized = Challenge.normalize_url(url)
      errors << error(:url_invalid) if normalized.nil?
      normalized
    end

    # A usable start date: a real date, a Sunday, and still in the future.
    def clean_start_date(value, errors)
      date = ChallengeTime.to_date(value)
      if date.nil?
        errors << error(:date_invalid)
        return nil
      end
      if date.wday != SUNDAY
        errors << error(:date_not_sunday)
        return nil
      end
      if ChallengeTime.start_of_day(date) <= Time.zone.now
        errors << error(:date_in_past)
        return nil
      end
      date
    end

    def check_date_is_free(date, own_slug, errors)
      taken = Registry.all.find { |other| other.slug != own_slug && start_date_of(other) == date }
      errors << error(:date_taken, title: taken.title) if taken
    end

    def build_slug(date, title, own_slug, errors)
      slug = "#{date.strftime("%Y-%m-%d")}-#{WordpressSync.slugify(title)}"
      unless slug.match?(Challenge::SLUG_PATTERN) && !slug.end_with?("-")
        errors << error(:title_no_letters)
        return nil
      end
      if slug != own_slug && Registry.find_by_slug(slug)
        errors << error(:slug_taken)
        return nil
      end
      slug
    end

    def build_record(
      id:,
      title:,
      slug:,
      description:,
      url:,
      date: nil,
      starts_at: nil,
      ends_at: nil
    )
      if date
        starts_at = ChallengeTime.start_of_day(date)
        ends_at ||= ChallengeTime.default_end(starts_at)
      end

      {
        "wordpress_challenge_id" => id.presence&.to_s,
        "title" => title,
        "slug" => slug,
        "starts_at" => iso(starts_at),
        "ends_at" => iso(ends_at),
        "url" => url,
        "description" => description,
      }
    end

    def iso(time)
      time&.utc&.strftime("%Y-%m-%dT%H:%M:%SZ")
    end

    # The url as stored, not as served: Registry fills a blank one with the
    # default, and saving that back would freeze today's default into the record.
    def stored_url(slug)
      record = ChallengeStore.find(slug)
      return record["url"].presence if record
      Registry.seed_challenges.find { |challenge| challenge.slug == slug }&.url
    end

    def in_manual_setting?(slug)
      Registry
        .manual_challenges(SiteSetting.npn_weekly_challenge_registry_json.to_s)
        .any? { |challenge| challenge.slug == slug }
    end

    def highest_id_in_use
      Registry.all.filter_map { |challenge| numeric_id(challenge.wordpress_challenge_id) }.max || 0
    end

    def numeric_id(value)
      value.to_s.match?(/\A\d+\z/) ? value.to_i : nil
    end
  end
end
