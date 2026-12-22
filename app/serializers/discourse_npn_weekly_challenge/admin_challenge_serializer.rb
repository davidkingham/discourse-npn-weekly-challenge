# frozen_string_literal: true

module DiscourseNpnWeeklyChallenge
  # The public challenge fields plus what the admin editor needs: the start as
  # a plain date in the challenge's own timezone (what a person types), and
  # whether the challenge has started (which decides what can still change).
  class AdminChallengeSerializer < ChallengeSerializer
    attributes :starts_on, :last_day, :started

    def starts_on
      object.starts_at.in_time_zone(ChallengeTime.zone).to_date.iso8601
    end

    # The last day it is open (the day before its exclusive end).
    def last_day
      ChallengeEditor.last_day_of(object)&.iso8601
    end

    def started
      object.starts_at <= Time.zone.now
    end
  end
end
