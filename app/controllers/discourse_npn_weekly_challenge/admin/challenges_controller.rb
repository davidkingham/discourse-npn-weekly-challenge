# frozen_string_literal: true

module DiscourseNpnWeeklyChallenge
  module Admin
    # The forum's own editor for the challenge list. Admins only (the routes sit
    # behind AdminConstraint and this inherits Admin::AdminController), which
    # also makes it usable with an admin API key:
    #
    #   POST   /admin/npn-weekly-challenge/challenges.json
    #          title, starts_on (YYYY-MM-DD, a Sunday), description,
    #          last_day (YYYY-MM-DD, optional; the default is a one-week run)
    #   PUT    /admin/npn-weekly-challenge/challenges/:slug.json
    #   DELETE /admin/npn-weekly-challenge/challenges/:slug.json
    #   GET    /admin/npn-weekly-challenge.json
    #
    # All the rules live in ChallengeEditor; this only maps HTTP to it.
    class ChallengesController < ::Admin::AdminController
      requires_plugin DiscourseNpnWeeklyChallenge::PLUGIN_NAME

      RECENT_COUNT = 4

      def index
        current = Registry.current
        started = Registry.all.select { |challenge| challenge.starts_at <= Time.zone.now }

        render_json_dump(
          upcoming: serialize_data(Registry.upcoming, AdminChallengeSerializer),
          current: current && serialize_data(current, AdminChallengeSerializer, root: false),
          recent: serialize_data(started.drop(1).first(RECENT_COUNT), AdminChallengeSerializer),
        )
      end

      def create
        respond_with_result(ChallengeEditor.create(challenge_params))
      end

      def update
        respond_with_result(ChallengeEditor.update(params[:slug], challenge_params))
      end

      def destroy
        result = ChallengeEditor.destroy(params[:slug])
        return render_json_error(result.errors, status: 422) unless result.success?

        render json: success_json
      end

      private

      # Only the keys actually sent, so an update can tell "leave it alone"
      # (absent) from "clear it" (present and blank).
      def challenge_params
        params.permit(:title, :starts_on, :description, :url, :last_day).to_h
      end

      def respond_with_result(result)
        return render_json_error(result.errors, status: 422) unless result.success?

        render_json_dump(
          challenge: serialize_data(result.challenge, AdminChallengeSerializer, root: false),
        )
      end
    end
  end
end
