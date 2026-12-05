# frozen_string_literal: true

DiscourseNpnWeeklyChallenge::Engine.routes.draw do
  get "/weekly-challenges" => "challenges#index"
  # Declared before the :slug route, which would otherwise match "current" and
  # "upcoming" as slugs. Real slugs are date-prefixed, so there is no collision.
  get "/weekly-challenges/current" => "challenges#current"
  get "/weekly-challenges/upcoming" => "challenges#upcoming"
  get "/weekly-challenges/announcements.rss" => "challenges#announcements", :format => :rss
  get "/weekly-challenges/:slug" => "challenges#show", :constraints => { slug: /[a-z0-9\-]+/ }

  # The forum's own editor for the list. JSON only; the admin page at
  # /admin/plugins/npn-weekly-challenge and admin API keys both use these.
  namespace :admin, constraints: AdminConstraint.new do
    get "/npn-weekly-challenge" => "challenges#index"
    post "/npn-weekly-challenge/challenges" => "challenges#create"
    put "/npn-weekly-challenge/challenges/:slug" => "challenges#update",
        :constraints => {
          slug: /[a-z0-9\-]+/,
        }
    delete "/npn-weekly-challenge/challenges/:slug" => "challenges#destroy",
           :constraints => {
             slug: /[a-z0-9\-]+/,
           }
  end
end
