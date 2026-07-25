# frozen_string_literal: true

require "rails_helper"

# The API's own operational codes, which used to collapse into one generic
# ApiError. That collapse had a concrete cost: running out of units looked like
# a flaky engine, so the strictness ladder retried it, burned time, and dropped
# the shopper into the fashion-only fallback while nobody was told the account
# was empty.
RSpec.describe "YouCam operational failures" do
  around { |example| ClimateControl.modify(YOUCAM_API: "test-key") { example.run } }

  subject(:client) { YouCam::RealClient.new }

  def response(code, body, headers = {})
    instance_double(Net::HTTPResponse, code: code, body: body).tap do |res|
      allow(res).to receive(:[]) { |key| headers[key] }
    end
  end

  def raise_for(code, body, headers = {})
    client.send(:raise_for_status, response(code, body, headers), :post, URI("https://x/s2s/v2.0/task/cloth-v3"))
  end

  describe "classification" do
    it "reads an empty balance as an account problem, not a photo problem" do
      expect { raise_for("400", '{"status":400,"error":"no units","error_code":"CreditInsufficiency"}') }
        .to raise_error(YouCam::AccountError) { |e|
          expect(e.reason).to eq(:credit_exhausted)
          expect(e).to be_credit_exhausted
          expect(e.operator_guidance).to include("Top up")
        }
    end

    it "reads a rejected key as an account problem" do
      expect { raise_for("401", '{"status":401,"error":"Invalid API key"}') }
        .to raise_error(YouCam::AccountError) { |e| expect(e.reason).to eq(:invalid_api_key) }
    end

    it "reads 429 as rate limiting and keeps the server's own delay" do
      expect { raise_for("429", '{"status":429}', "Retry-After" => "7") }
        .to raise_error(YouCam::RateLimited) { |e| expect(e.retry_after).to eq(7) }
    end

    it "leaves anything else as a plain API error" do
      expect { raise_for("500", '{"error":"unknown_internal_error"}') }
        .to raise_error(YouCam::ApiError) { |e|
          expect(e).not_to be_a(YouCam::AccountError)
          expect(e).not_to be_a(YouCam::RateLimited)
        }
    end

    it "survives a body that is not JSON at all" do
      expect { raise_for("502", "<html>bad gateway</html>") }.to raise_error(YouCam::ApiError)
    end
  end

  # The whole point. An account error must not be mistaken for a face problem
  # and walked down the strictness ladder — no level of angle tolerance buys
  # more credit.
  describe "the strictness ladder" do
    it "does not classify an account error as face quality" do
      expect(YouCam::FaceQuality.classify("YouCam CreditInsufficiency on POST /task")).to be_nil
    end

    it "gives up immediately instead of retrying every level" do
      levels = %w[high medium low]
      allow(client).to receive(:run_task)
        .and_raise(YouCam::AccountError.new("no units", code: "CreditInsufficiency", status: 400))

      expect { client.send(:run_color_tones, "file-id", levels) }
        .to raise_error(YouCam::AccountError)
      # Once, not once per level.
      expect(client).to have_received(:run_task).once
    end
  end

  describe "rate-limit retries" do
    it "retries a 429 and succeeds without troubling the caller" do
      calls = 0
      allow(client).to receive(:sleep)
      allow(client).to receive(:send_request) do
        calls += 1
        raise YouCam::RateLimited.new("slow down", retry_after: 1) if calls < 3

        { "data" => { "ok" => true } }
      end

      expect(client.send(:request, :get, URI("https://x/s2s/v2.0/task/cloth-v3/1")))
        .to eq({ "data" => { "ok" => true } })
      expect(calls).to eq(3)
    end

    it "stops retrying rather than hammering forever" do
      allow(client).to receive(:sleep)
      allow(client).to receive(:send_request).and_raise(YouCam::RateLimited.new("slow down", retry_after: 1))

      expect { client.send(:request, :get, URI("https://x/s2s/v2.0/task/cloth-v3/1")) }
        .to raise_error(YouCam::RateLimited)
      expect(client).to have_received(:send_request)
        .exactly(YouCam::RealClient::RATE_LIMIT_MAX_RETRIES + 1).times
    end

    it "backs off when the server names no delay" do
      allow(client).to receive(:sleep)
      allow(client).to receive(:send_request).and_raise(YouCam::RateLimited.new("slow down"))

      expect { client.send(:request, :get, URI("https://x/s2s/v2.0/task/x/1")) }
        .to raise_error(YouCam::RateLimited)
      expect(client).to have_received(:sleep).with(2).ordered
      expect(client).to have_received(:sleep).with(4).ordered
      expect(client).to have_received(:sleep).with(8).ordered
    end
  end
end
