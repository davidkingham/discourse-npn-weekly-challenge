# frozen_string_literal: true

require "rails_helper"

describe "Weekly challenge admin page" do
  fab!(:admin)

  let(:store) { DiscourseNpnWeeklyChallenge::ChallengeStore }
  let(:registry) { DiscourseNpnWeeklyChallenge::Registry }

  # A Sunday comfortably in the future, whatever day the suite runs.
  let(:sunday) do
    today = Time.now.in_time_zone("America/Los_Angeles").to_date
    today + ((7 - today.wday) % 7) + 56
  end

  before do
    SiteSetting.npn_weekly_challenges_enabled = true
    store.clear
    registry.clear_cache
    sign_in(admin)
  end

  after do
    store.clear
    registry.clear_cache
  end

  it "adds a challenge to the schedule" do
    visit "/admin/plugins/npn-weekly-challenge"

    find(".npn-challenge-admin__add").click
    find(".npn-challenge-admin__title-input").fill_in(with: "Quiet Water")
    find(".npn-challenge-admin__date-input").fill_in(with: sunday.iso8601)
    find(".npn-challenge-admin__description-input").fill_in(with: "Still water only.")
    find(".npn-challenge-admin__save").click

    expect(page).to have_css(
      ".npn-challenge-admin__upcoming .npn-challenge-admin__row-title",
      text: "Quiet Water",
    )
    expect(page).to have_no_css(".npn-challenge-admin__form")

    challenge = registry.find_by_slug("#{sunday.iso8601}-quiet-water")
    expect(challenge.title).to eq("Quiet Water")
    expect(challenge.description).to eq("Still water only.")
  end
end
