# frozen_string_literal: true

require "rails_helper"

describe DiscourseNpnWeeklyChallenge::Admin::ChallengesController do
  fab!(:admin)
  fab!(:user)

  let(:registry) { DiscourseNpnWeeklyChallenge::Registry }
  let(:store) { DiscourseNpnWeeklyChallenge::ChallengeStore }

  before do
    SiteSetting.npn_weekly_challenges_enabled = true
    freeze_time Time.utc(2027, 7, 20, 12)
    allow(registry).to receive(:seed_challenges).and_return([])
    store.clear
    store.write(
      nil,
      {
        "wordpress_challenge_id" => "21815",
        "title" => "The Mood of Water",
        "slug" => "2027-07-18-the-mood-of-water",
        "starts_at" => "2027-07-18T07:00:00Z",
        "ends_at" => "2027-07-25T07:00:00Z",
      },
    )
    store.write(
      nil,
      {
        "wordpress_challenge_id" => "21816",
        "title" => "A Personal Response",
        "slug" => "2027-07-25-a-personal-response",
        "starts_at" => "2027-07-25T07:00:00Z",
        "ends_at" => "2027-08-01T07:00:00Z",
      },
    )
    registry.clear_cache
  end

  after do
    store.clear
    registry.clear_cache
  end

  context "when signed in as an admin" do
    before { sign_in(admin) }

    it "lists this week's challenge and the schedule" do
      get "/admin/npn-weekly-challenge.json"

      expect(response.status).to eq(200)
      body = response.parsed_body
      expect(body["current"]["slug"]).to eq("2027-07-18-the-mood-of-water")
      expect(body["current"]["started"]).to eq(true)
      expect(body["upcoming"].map { |c| c["slug"] }).to eq(["2027-07-25-a-personal-response"])
      expect(body["upcoming"].first["starts_on"]).to eq("2027-07-25")
      expect(body["upcoming"].first["started"]).to eq(false)
    end

    it "adds a challenge" do
      post "/admin/npn-weekly-challenge/challenges.json",
           params: {
             title: "Quiet Water",
             starts_on: "2027-08-01",
             description: "Still water only.",
           }

      expect(response.status).to eq(200)
      challenge = response.parsed_body["challenge"]
      expect(challenge["wordpress_challenge_id"]).to eq("21817")
      expect(challenge["slug"]).to eq("2027-08-01-quiet-water")
      expect(challenge["starts_on"]).to eq("2027-08-01")
      expect(registry.find_by_slug("2027-08-01-quiet-water")).to be_present
    end

    it "shows the new challenge on the public schedule" do
      post "/admin/npn-weekly-challenge/challenges.json",
           params: {
             title: "Quiet Water",
             starts_on: "2027-08-01",
           }
      get "/weekly-challenges/upcoming.json"

      expect(response.parsed_body["challenges"].map { |c| c["slug"] }).to eq(
        %w[2027-07-25-a-personal-response 2027-08-01-quiet-water],
      )
    end

    it "answers 422 with the reason when the date is not a Sunday" do
      post "/admin/npn-weekly-challenge/challenges.json",
           params: {
             title: "Quiet Water",
             starts_on: "2027-08-03",
           }

      expect(response.status).to eq(422)
      expect(response.parsed_body["errors"]).to eq(
        [I18n.t("npn_weekly_challenge.editor.errors.date_not_sunday")],
      )
    end

    it "edits a scheduled challenge" do
      put "/admin/npn-weekly-challenge/challenges/2027-07-25-a-personal-response.json",
          params: {
            description: "New words.",
          }

      expect(response.status).to eq(200)
      expect(response.parsed_body["challenge"]["description"]).to eq("New words.")
      expect(response.parsed_body["challenge"]["title"]).to eq("A Personal Response")
    end

    it "removes a scheduled challenge" do
      delete "/admin/npn-weekly-challenge/challenges/2027-07-25-a-personal-response.json"

      expect(response.status).to eq(200)
      expect(registry.upcoming).to be_empty
    end

    it "refuses to remove a started challenge" do
      delete "/admin/npn-weekly-challenge/challenges/2027-07-18-the-mood-of-water.json"

      expect(response.status).to eq(422)
      expect(registry.current.slug).to eq("2027-07-18-the-mood-of-water")
    end
  end

  it "adds a challenge with an admin API key" do
    api_key = Fabricate(:api_key, user: admin)

    post "/admin/npn-weekly-challenge/challenges.json",
         params: {
           title: "Quiet Water",
           starts_on: "2027-08-01",
         },
         headers: {
           "Api-Key" => api_key.key,
           "Api-Username" => admin.username,
         }

    expect(response.status).to eq(200)
    expect(response.parsed_body["challenge"]["wordpress_challenge_id"]).to eq("21817")
  end

  it "is not there for a regular member" do
    sign_in(user)

    post "/admin/npn-weekly-challenge/challenges.json",
         params: {
           title: "Quiet Water",
           starts_on: "2027-08-01",
         }

    expect(response.status).to eq(404)
    expect(store.all.size).to eq(2)
  end

  it "is not there for an anonymous visitor" do
    get "/admin/npn-weekly-challenge.json"

    expect(response.status).to eq(404)
  end
end
