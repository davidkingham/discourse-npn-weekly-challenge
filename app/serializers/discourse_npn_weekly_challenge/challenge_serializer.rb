# frozen_string_literal: true

module DiscourseNpnWeeklyChallenge
  # starts_on and last_day are plain dates in the challenge's own timezone, so a
  # page shows the same days to everyone. ends_at is the moment the challenge
  # closes, which is already the next day.
  class ChallengeSerializer < ApplicationSerializer
    attributes :wordpress_challenge_id,
               :title,
               :slug,
               :starts_at,
               :ends_at,
               :starts_on,
               :last_day,
               :url,
               :description

    def starts_on
      ChallengeEditor.start_date_of(object).iso8601
    end

    # The last day it is open (the day before its exclusive end).
    def last_day
      ChallengeEditor.last_day_of(object)&.iso8601
    end
  end
end
