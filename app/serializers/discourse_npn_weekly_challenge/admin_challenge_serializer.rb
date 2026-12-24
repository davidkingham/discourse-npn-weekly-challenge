# frozen_string_literal: true

module DiscourseNpnWeeklyChallenge
  # The public challenge fields plus whether the challenge has started, which
  # decides what the admin editor can still change.
  class AdminChallengeSerializer < ChallengeSerializer
    attributes :started

    def started
      object.starts_at <= Time.zone.now
    end
  end
end
