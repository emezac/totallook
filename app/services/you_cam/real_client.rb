# frozen_string_literal: true

require "net/http"
require "json"
require "uri"
require "ipaddr"
require_relative "client"
require_relative "color_theory"

module YouCam
  # Client for the Perfect Corp YouCam S2S API (v2.0).
  #
  # Contract, per https://docs.perfectcorp.com:
  #
  #   1. Auth is a plain bearer token: `Authorization: Bearer <API_KEY>`.
  #      There is no handshake and no use for the secret key here.
  #   2. Most features need the file uploaded through the File API first:
  #        POST /s2s/v2.0/file/<feature>   -> { file_id, requests[0].url }
  #        PUT  <requests[0].url>          -> the raw image bytes
  #      Skipping the PUT is what makes the AI endpoints answer 404.
  #   3. Start the task:  POST /s2s/v2.0/task/<feature>     -> task_id
  #   4. Poll it:         GET  /s2s/v2.0/task/<feature>/<id> -> task_status
  #
  # AI Clothes (cloth-v3) additionally accepts public image URLs via
  # src_file_url / ref_file_url, so garment try-on skips steps 2 entirely.
  class RealClient < Client
    BASE        = ENV.fetch("YOUCAM_BASE_URL", "https://yce-api-01.makeupar.com")
    API_VERSION = "v2.0"

    FEATURE_COLOR_TONES = "skin-tone-analysis"
    FEATURE_SKIN        = "skin-analysis"
    FEATURE_CLOTH       = "cloth-v3"

    # Skin concerns we ask the engine to score.
    SKIN_ACTIONS = %w[wrinkle pore texture acne].freeze

    # The engine returns two numbers per concern, and the docs are unusually
    # frank about the difference:
    #
    #   "ui_score … We adjust the raw scores to produce more favorable results,
    #    acknowledging that consumers generally prefer positive evaluations
    #    regarding their skin health."
    #
    # So ui_score is calibrated upward on purpose. It is the right number to
    # SHOW someone. It is the wrong number to make a decision with: thresholding
    # on it under-reports. Their own example has hd_moisture at raw 48.7 and ui
    # 70 — genuinely low hydration that a threshold of 60 on ui_score would miss
    # entirely, and low hydration is exactly what a routine should address.
    #
    # Both are kept. The decision uses raw, the display uses ui.
    SKIN_CONCERN_THRESHOLD = Integer(ENV.fetch("SKIN_CONCERN_THRESHOLD", 60))

    # Polling schedule.
    #
    # A fixed 2s interval with a 30-attempt cap gave up after 60 seconds. The
    # vendor is explicit that "execution time is not guaranteed" and that
    # results are retained for 24 hours, so a hard 60s ceiling abandons tasks
    # that would have succeeded — and units are consumed on success whether or
    # not we ever read the result.
    #
    # Stay responsive early (most tasks finish in seconds), then back off, and
    # bound the whole thing by a deadline rather than an attempt count.
    POLL_INTERVAL_SECONDS = 2         # kept: the first interval, and the unit specs' knob
    POLL_BACKOFF_AFTER    = 10        # attempts at the short interval before easing off
    POLL_MAX_INTERVAL     = 10
    POLL_DEADLINE_SECONDS = Integer(ENV.fetch("YOUCAM_POLL_DEADLINE", 300))

    RATE_LIMIT_MAX_RETRIES = 3
    RATE_LIMIT_BASE_DELAY  = 2
    SUCCESS_STATUSES      = %w[success succeeded completed done].freeze
    FAILED_STATUSES       = %w[error failed].freeze

    MAX_IMAGE_BYTES  = 10 * 1024 * 1024
    MAX_REDIRECTS    = 3

    def initialize
      @api_key = ENV["YOUCAM_API"] || ENV["YOUCAM_API_KEY"]
      raise YouCam::ApiError, "YOUCAM_API is not set" if @api_key.blank?
    end

    # ---------------------------------------------------------------- public

    # AI Facial Color Tones Analyzer. Returns measured hex colours, which we
    # interpret into an undertone and a seasonal palette via ColorTheory.
    # `strictness` maps to the documented `face_angle_strictness_level` input
    # (strict > high > medium > low > flexible, default high). We upload once
    # and re-run the task down the ladder, so a mildly tilted head costs an
    # extra task instead of the whole colour analysis.
    def facial_color_tones(image_url:, strictness: nil)
      file_id = upload_from_url(FEATURE_COLOR_TONES, image_url)
      levels  = strictness ? FaceQuality.ladder(from: strictness) : FaceQuality.configured_ladder
      data    = run_color_tones(file_id, levels)
      colors  = data.dig("results", "color") || {}

      ColorTheory.profile(colors["skin_color"]).merge(
        "skin_color"      => colors["skin_color"],
        "eye_color"       => colors["eye_color"],
        "eye_color_name"  => colors["eye_color_name"],
        "hair_color"      => colors["hair_color"],
        "hair_color_name" => colors["hair_color_name"],
        "lip_color"       => colors["lip_color"],
        "eyebrow_color"   => colors["eyebrow_color"]
      )
    end

    # AI Skin Analysis.
    #
    # Note on the v2.0 contract: this endpoint does not return scores inline.
    # A successful task yields `results.url`, a signed archive holding the
    # per-concern masks and scores. We surface that URL and the requested
    # actions rather than inventing numbers; unpacking the archive is only
    # worth doing once the UI actually renders the masks.
    def skin_analysis(image_url:)
      file_id = upload_from_url(FEATURE_SKIN, image_url)
      data    = run_task(FEATURE_SKIN, src_file_id: file_id, dst_actions: SKIN_ACTIONS)
      output  = Array(data.dig("results", "output"))

      # v2.1 returns the scores inline; handle both shapes.
      ui_scores  = output.to_h { |item| [item["type"], item["ui_score"]] }
      raw_scores = output.to_h { |item| [item["type"], item["raw_score"]] }

      {
        # Decided on raw_score, which is the uncalibrated number. Falls back to
        # ui_score for any concern the engine reported without one.
        "concerns"     => concerns_from(raw_scores, ui_scores),
        # What the shopper sees stays the friendlier scale.
        "scores"       => ui_scores,
        "raw_scores"   => raw_scores,
        "analysed"     => SKIN_ACTIONS,
        "archive_url"  => data.dig("results", "url")
      }
    end

    # Face-less virtual try-on for any supported category (clothes, shoes, bag,
    # hat, scarf, necklace, watch, bracelet). Public URLs go directly to the
    # task API. Local/private URLs and attachments are first copied through
    # Perfect Corp's File API and represented by file IDs, so a development
    # catalog does not require a public tunnel.
    def try_on(category:, person_image_url:, garment_image_url:, gender: nil)
      cfg = YouCam.vto_config(category)

      payload = vto_payload(cfg, person_image_url, garment_image_url, gender)

      data = begin
        run_task(cfg[:feature], **payload)
      rescue YouCam::AccountError, YouCam::RateLimited
        raise
      rescue YouCam::ApiError => e
        reason = TryOnFailure.classify(e.message)
        raise e if reason.nil?

        raise TryOnError.new(e.message, reason: reason, category: cfg[:category])
      end

      {
        "try_on_image_url" => data.dig("results", "url"),
        "fit_confidence"   => fit_confidence(data),
        "category"         => cfg[:category],
        "raw"              => data
      }
    end

    # Back-compat: clothing-only entry point.
    def apparel_vto(person_image_url:, garment_image_url:)
      try_on(category: "cloth", person_image_url: person_image_url, garment_image_url: garment_image_url)
    end

    def concerns_from(raw_scores, ui_scores)
      ui_scores.keys.select do |type|
        score = raw_scores[type] || ui_scores[type]
        score.to_f < SKIN_CONCERN_THRESHOLD
      end
    end

    private

    # Three request shapes behind one method. Which one an endpoint wants was
    # read from the API itself: posting an empty body makes it list its own
    # required properties, without creating a task.
    def vto_payload(cfg, person_image_url, garment_image_url, gender)
      return nested_vto_payload(cfg, person_image_url, garment_image_url) if cfg[:shape] == :nested

      payload = {}
      payload.merge!(flat_vto_reference(cfg[:feature], :src, person_image_url))
      payload.merge!(flat_vto_reference(cfg[:feature], :ref, garment_image_url))
      payload[:garment_category] = cfg[:garment_category] if cfg[:garment_category]
      payload[:gender] = (gender.presence || ENV.fetch("YOUCAM_VTO_GENDER", "female")) if cfg[:gender]
      payload
    end

    def flat_vto_reference(feature, prefix, source)
      if remotely_fetchable_url?(source)
        { :"#{prefix}_file_url" => source }
      else
        { :"#{prefix}_file_id" => upload_from_url(feature, source) }
      end
    end

    # Perfect Corp performs URL downloads from its own network. Addresses that
    # only exist on the retailer's machine/LAN therefore must use the File API.
    def remotely_fetchable_url?(source)
      return false unless source.is_a?(String)

      uri = URI.parse(source)
      return false unless %w[http https].include?(uri.scheme) && uri.host.present?

      host = uri.host.downcase
      return false if host == "localhost" || host.end_with?(".localhost", ".local")

      begin
        ip = IPAddr.new(host)
        !(ip.loopback? || ip.private? || ip.link_local?)
      rescue IPAddr::InvalidAddressError
        # A normal DNS name is public from the API's point of view. Whether that
        # origin is healthy remains Perfect Corp's responsibility to report.
        true
      end
    rescue URI::InvalidURIError
      false
    end

    # The jewellery payload. Both halves are required — the envelope does not
    # replace the flat file keys, it REFERENCES them.
    #
    # `name` is not a label. The OpenAPI spec calls it "The source url or File
    # ID": the flat keys declare which files exist, and each half of the
    # envelope points at one by url/id and hangs its own settings off it. That
    # is how a bracelet gets its own wearing location and anchor points while
    # several pieces are placed in one call.
    #
    # Confirmed against the live validator without creating a task: drop one
    # flat key and it complains about exactly that key, nothing else.
    def nested_vto_payload(_cfg, person_image_url, garment_image_url)
      {
        src_file_url:  person_image_url,
        ref_file_urls: [garment_image_url],
        source_info:   { name: person_image_url },
        object_infos:  [{ name: garment_image_url }]
      }
    end

    # ------------------------------------------------------------ file upload

    # Reads either a caller-supplied URL or an Active Storage attachment and
    # pushes it through the two-step File API. Browser captures should not need
    # a temporary public URL merely so our own backend can download its bytes.
    def upload_from_url(feature, image_source)
      raise YouCam::ApiError, "No image provided for #{feature}" if image_source.blank?

      bytes, content_type, file_name = source_bytes(image_source)

      # Checked here rather than by the engine: skin-tone-analysis takes jpg
      # only, and finding that out from the API costs a download, a File API
      # registration and an upload before returning something unclassifiable.
      unless FaceQuality.format_supported?(content_type, feature: feature)
        raise FaceQualityError.new(
          "#{feature} does not accept #{content_type}", reason: :unsupported_format
        )
      end

      file_name = "#{file_name}.jpg" unless file_name.include?(".")

      registration = post_json(
        "/s2s/#{API_VERSION}/file/#{feature}",
        files: [{ content_type: content_type, file_name: file_name, file_size: bytes.bytesize }]
      )

      file = Array(registration["files"]).first
      raise YouCam::ApiError, "File API returned no file entry for #{feature}" if file.nil?

      upload_request = Array(file["requests"]).first
      raise YouCam::ApiError, "File API returned no upload URL for #{feature}" if upload_request.nil?

      put_binary(upload_request["url"], bytes, upload_request["headers"] || {})

      file["file_id"]
    end

    def source_bytes(source)
      if source.respond_to?(:blob) && source.blob
        blob = source.blob
        bytes = blob.download
        if bytes.bytesize > MAX_IMAGE_BYTES
          raise FaceQualityError.new("Source image exceeds #{MAX_IMAGE_BYTES} bytes",
                                     reason: :image_too_large)
        end
        return [bytes, normalise_content_type(blob.content_type), blob.filename.to_s]
      end

      # Multipart uploads from the dedicated browser VTO demo. They remain
      # request-scoped: bytes go straight from Rack's tempfile to Perfect
      # Corp's File API without requiring an intermediate public URL.
      if source.respond_to?(:tempfile)
        tempfile = source.tempfile
        tempfile.rewind
        bytes = tempfile.read
        tempfile.rewind
        if bytes.bytesize > MAX_IMAGE_BYTES
          raise FaceQualityError.new("Source image exceeds #{MAX_IMAGE_BYTES} bytes",
                                     reason: :image_too_large)
        end
        return [
          bytes,
          normalise_content_type(source.content_type),
          source.original_filename.presence || "body-photo"
        ]
      end

      bytes, content_type = download(source)
      file_name = File.basename(URI.parse(source).path.presence || "image")
      [bytes, content_type, file_name]
    end

    def download(image_url, redirects_left = MAX_REDIRECTS)
      uri = URI.parse(image_url)
      res = Net::HTTP.start(uri.host, uri.port, use_ssl: uri.scheme == "https",
                            open_timeout: 10, read_timeout: 30) do |http|
        http.request(Net::HTTP::Get.new(uri))
      end

      if res.is_a?(Net::HTTPRedirection) && redirects_left.positive?
        return download(res["location"], redirects_left - 1)
      end

      unless res.is_a?(Net::HTTPSuccess)
        raise YouCam::ApiError, "Could not download source image (#{res.code}): #{image_url}"
      end

      body = res.body.to_s
      # A face-quality reason rather than a bare ApiError, so the shopper is
      # told what to change instead of seeing a generic failure.
      if body.bytesize > MAX_IMAGE_BYTES
        raise FaceQualityError.new("Source image exceeds #{MAX_IMAGE_BYTES} bytes: #{image_url}",
                                   reason: :image_too_large)
      end

      [body, normalise_content_type(res["content-type"])]
    end

    def normalise_content_type(header)
      type = header.to_s.split(";").first.to_s.strip.downcase
      return type if %w[image/jpeg image/jpg image/png].include?(type)

      "image/jpeg"
    end

    # --------------------------------------------------------------- AI tasks

    # Walks the strictness ladder, stopping at the first level the engine
    # accepts. Anything that is not a face-angle problem fails immediately —
    # relaxing the angle check cannot rescue a photo with no face in it.
    def run_color_tones(file_id, levels)
      last_error = nil

      levels.each_with_index do |level, index|
        started = Process.clock_gettime(Process::CLOCK_MONOTONIC)
        data = run_task(FEATURE_COLOR_TONES, src_file_id: file_id,
                                             face_angle_strictness_level: level)
        emit_quality(level: level, attempt: index + 1, outcome: "accepted",
                     duration: started)
        return data
      rescue YouCam::ApiError => e
        reason = FaceQuality.classify(e.message)
        emit_quality(level: level, attempt: index + 1, outcome: "rejected",
                     reason: reason, duration: started)

        # Only a recognised face problem becomes a FaceQualityError. A timeout,
        # an auth failure or the engine's unknown_internal_error must keep its
        # own identity — labelling them as face quality would have the UI tell
        # a shopper to look at the camera when the real fault is ours.
        raise e if reason.nil?
        raise FaceQualityError.new(e.message, reason: reason, strictness: level) unless FaceQuality.retryable?(reason)

        last_error = FaceQualityError.new(e.message, reason: reason, strictness: level)
      end

      raise last_error
    end

    def emit_quality(level:, attempt:, outcome:, duration:, reason: nil)
      Agentkit::Telemetry.emit(
        "totallook.skin_tone.attempt",
        dims: { strictness: level, outcome: outcome, reason: reason },
        measures: { attempt: attempt,
                    duration_ms: ((Process.clock_gettime(Process::CLOCK_MONOTONIC) - duration) * 1000).round }
      )
    end

    def run_task(feature, **payload)
      submission = post_json("/s2s/#{API_VERSION}/task/#{feature}", **payload)
      task_id    = submission["task_id"]
      raise YouCam::ApiError, "YouCam returned no task_id for #{feature}: #{submission.inspect}" if task_id.blank?

      Rails.logger.info("[YouCam] #{feature} task #{task_id} submitted, polling...")
      poll(feature, task_id)
    end

    def poll(feature, task_id)
      deadline = Process.clock_gettime(Process::CLOCK_MONOTONIC) + POLL_DEADLINE_SECONDS
      attempt  = 0

      while Process.clock_gettime(Process::CLOCK_MONOTONIC) < deadline
        sleep(poll_interval(attempt))
        attempt += 1

        data   = get_json("/s2s/#{API_VERSION}/task/#{feature}/#{task_id}")
        status = data["task_status"].to_s.downcase

        Rails.logger.debug { "[YouCam] #{feature} #{task_id} attempt #{attempt}: #{status}" }

        return data if SUCCESS_STATUSES.include?(status)

        raise YouCam::ApiError, "YouCam #{feature} task #{task_id} failed: #{error_reason(data)}" if FAILED_STATUSES.include?(status)
      end

      # Worth saying loudly: the task may still succeed and still bill us. The
      # id is in the message so it can be polled again by hand.
      raise YouCam::ApiError,
            "YouCam #{feature} task #{task_id} still running after #{POLL_DEADLINE_SECONDS}s " \
            "(the engine may yet finish and consume units; results are retained for 24h)"
    end

    def poll_interval(attempt)
      return POLL_INTERVAL_SECONDS if attempt < POLL_BACKOFF_AFTER

      [POLL_INTERVAL_SECONDS * (2**(attempt - POLL_BACKOFF_AFTER + 1)), POLL_MAX_INTERVAL].min
    end

    # The engine reports failures either as a bare code ("error_face_position_too_small")
    # or as an object, so normalise both into a readable reason.
    # Not every non-2xx is the same kind of problem, and treating them alike is
    # how "we ran out of units" ends up looking like a flaky engine: the
    # strictness ladder retries, burns time, and the shopper silently lands in
    # the fashion-only fallback while nobody is told the account is empty.
    def raise_for_status(res, method, uri)
      body    = res.body.to_s
      code    = parsed_error_code(body)
      context = "on #{method.upcase} #{uri.path}"

      if res.code == "429"
        raise YouCam::RateLimited.new("YouCam rate limited #{context}",
                                      retry_after: res["Retry-After"]&.to_i)
      end

      if res.code == "401" || code == "InvalidAccessToken" || code == "Unauthorized"
        raise YouCam::AccountError.new("YouCam rejected the API key #{context}",
                                       code: code.presence || "Unauthorized", status: 401)
      end

      if YouCam::AccountError::CODES.key?(code)
        raise YouCam::AccountError.new("YouCam #{code} #{context}: #{body}",
                                       code: code, status: res.code.to_i)
      end

      raise YouCam::ApiError, "YouCam API error (#{res.code}) #{context}: #{body}"
    end

    def parsed_error_code(body)
      JSON.parse(body)["error_code"]
    rescue JSON::ParserError
      nil
    end

    # The task envelope carries BOTH `error` (nullable) and `error_message`.
    # Reading only the first meant that whenever the engine put the code in the
    # second, we reported "unknown error" — and the classifier, handed that
    # string, could offer the shopper no guidance at all. Every engine-side
    # face rejection would have degraded to a blank failure.
    def error_reason(data)
      candidates = [data["error"], data["error_message"], data["error_code"]]

      candidates.each do |error|
        next if error.blank?
        return error if error.is_a?(String)

        detail = error["message"] || error["error_code"] || error["error"]
        return detail.presence || error.inspect
      end

      "unknown error"
    end

    # The engine does not return a fit score, so we derive a usable signal:
    # a clean success is high confidence, and any preprocessing warning drags
    # it down so borderline try-ons reach a human stylist.
    def fit_confidence(data)
      return 0.55 if data["error"].present?


      warnings = Array(data["warnings"]).size
      [0.95 - (warnings * 0.15), 0.4].max.round(2)
    end

    # ------------------------------------------------------------------ HTTP

    def post_json(path, **body)
      envelope = request(:post, URI("#{BASE}#{path}")) { |req| req.body = body.to_json }
      envelope["data"] || envelope
    end

    def get_json(path)
      envelope = request(:get, URI("#{BASE}#{path}"))
      envelope["data"] || envelope
    end

    def put_binary(url, bytes, headers)
      uri = URI(url)
      req = Net::HTTP::Put.new(uri)
      headers.each { |key, value| req[key] = value.to_s }
      req["Content-Type"] ||= "application/octet-stream"
      req.body = bytes

      res = Net::HTTP.start(uri.host, uri.port, use_ssl: uri.scheme == "https",
                            open_timeout: 10, read_timeout: 60) do |http|
        http.request(req)
      end

      return true if res.is_a?(Net::HTTPSuccess)

      raise YouCam::ApiError, "Upload to pre-signed URL failed (#{res.code}): #{res.body}"
    end

    # 429 is the only status worth retrying untouched — the request is fine,
    # there were simply too many of them. Everything else either succeeds or is
    # a decision for the caller.
    def request(method, uri, &block)
      attempts = 0
      begin
        send_request(method, uri, &block)
      rescue YouCam::RateLimited => e
        attempts += 1
        raise if attempts > RATE_LIMIT_MAX_RETRIES

        wait = e.retry_after || (RATE_LIMIT_BASE_DELAY * (2**(attempts - 1)))
        Rails.logger.warn("[YouCam] rate limited, retrying in #{wait}s (#{attempts}/#{RATE_LIMIT_MAX_RETRIES})")
        Agentkit::Telemetry.emit("totallook.youcam.rate_limited",
                                 dims: { path: uri.path }, measures: { attempt: attempts, wait_s: wait })
        sleep(wait)
        retry
      end
    end

    def send_request(method, uri)
      req = method == :post ? Net::HTTP::Post.new(uri) : Net::HTTP::Get.new(uri)
      req["Authorization"] = "Bearer #{@api_key}"
      req["Content-Type"]  = "application/json"
      req["Accept"]        = "application/json"
      yield req if block_given?

      res = Net::HTTP.start(uri.host, uri.port, use_ssl: uri.scheme == "https",
                            open_timeout: 10, read_timeout: 30) do |http|
        http.request(req)
      end

      raise_for_status(res, method, uri) unless res.is_a?(Net::HTTPSuccess)

      JSON.parse(res.body)
    rescue JSON::ParserError => e
      raise YouCam::ApiError, "Invalid JSON from YouCam on #{uri.path}: #{e.message}"
    rescue Net::OpenTimeout, Net::ReadTimeout => e
      raise YouCam::ApiError, "YouCam request timeout on #{uri.path}: #{e.message}"
    end
  end
end
