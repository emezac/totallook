# frozen_string_literal: true

module YouCam
  class ApiError < StandardError; end

  # A face that the engine could not read. Carries a stable reason code and the
  # strictness level in force, so the caller can decide between retrying,
  # asking the shopper for a better photo, or degrading to fashion-only.
  class FaceQualityError < ApiError
    attr_reader :reason, :strictness

    def initialize(message = nil, reason: nil, strictness: nil)
      @reason     = reason
      @strictness = strictness
      super(message)
    end

    def retryable? = FaceQuality.retryable?(reason)
    def guidance   = FaceQuality.guidance_for(reason)
  end

  # A failure that is ours, not the shopper's.
  #
  # An empty credit balance or a bad API key cannot be fixed by taking a better
  # photo, so these must never be dressed up as face quality, never be retried,
  # and never be answered with "look straight at the camera". They should
  # degrade to the fashion-only path immediately and tell the operator.
  class AccountError < ApiError
    # The documented error_code values that mean "the account cannot run this".
    CODES = {
      "CreditInsufficiency" => :credit_exhausted,
      # The 401 body carries error: "Unauthorized" with error_code:
      # "InvalidAccessToken". Both spellings map here so neither slips past.
      "InvalidAccessToken"  => :invalid_api_key,
      "Unauthorized"        => :invalid_api_key
    }.freeze

    attr_reader :code, :status

    def initialize(message = nil, code: nil, status: nil)
      @code   = code
      @status = status
      super(message)
    end

    def reason            = CODES.fetch(code, :account_problem)
    def credit_exhausted? = reason == :credit_exhausted

    # What an operator needs to read at 3am, not what a shopper needs.
    def operator_guidance
      case reason
      when :credit_exhausted then "YouCam units exhausted. Top up at yce.makeupar.com to restore analysis."
      when :invalid_api_key  then "YOUCAM_API was rejected. Check the key at yce.makeupar.com/api-console."
      else "YouCam refused the request (#{code}). Check the API console."
      end
    end
  end

  # HTTP 429. The one failure here that is genuinely worth retrying on its own,
  # because nothing about the request needs to change.
  class RateLimited < ApiError
    attr_reader :retry_after

    def initialize(message = nil, retry_after: nil)
      @retry_after = retry_after
      super(message)
    end
  end

  def self.client
    ENV.fetch("YOUCAM_MODE", "fake") == "real" ? RealClient.new : FakeClient.new
  end

  # ── Face-less fashion try-on categories ────────────────────────────────────
  # Each maps a canonical VTO category to a Perfect Corp S2S feature endpoint
  # (POST /s2s/v2.0/task/<feature>) and the payload shape that endpoint wants.
  # Three different request shapes hide behind "virtual try-on", and the paths
  # are not what the category names suggest. Verified against the live API by
  # posting an empty body to each endpoint, which reports its required
  # properties without creating a task or consuming units:
  #
  #   cloth-v3        src_file_url + ref_file_url  + garment_category (required)
  #   shoes/bag/      src_file_url + ref_file_url  + gender (required — the API
  #   hat/scarf       asks for it on all four, not just shoes and bag)
  #   2d-vto/*        src_file_url + ref_file_urls PLUS a source_info /
  #                   object_infos envelope referencing them, no gender
  #
  # necklace, watch and bracelet answered 404 at the bare path: the jewellery
  # engines live under 2d-vto/.
  VTO_CATEGORIES = {
    "cloth"    => { feature: "cloth-v3", garment_category: "full_body",  gender: false },
    "top"      => { feature: "cloth-v3", garment_category: "upper_body", gender: false },
    "bottom"   => { feature: "cloth-v3", garment_category: "lower_body", gender: false },
    "dress"    => { feature: "cloth-v3", garment_category: "full_body",  gender: false },
    # Let the engine classify rather than guessing full_body for a garment we
    # could not map. "auto" is a documented garment_category value.
    "auto"     => { feature: "cloth-v3", garment_category: "auto",       gender: false },
    "shoes"    => { feature: "shoes",    gender: true },
    "bag"      => { feature: "bag",      gender: true },
    "hat"      => { feature: "hat",      gender: true },
    "scarf"    => { feature: "scarf",    gender: true },
    # The jewellery engines take a nested envelope: source_info + object_infos,
    # which is what lets the bracelet endpoint carry per-object settings
    # (wearing location, anchor points, shadow intensity).
    #
    # Flat file keys AND a source_info/object_infos envelope that references
    # them by url. Taken from the published OpenAPI schema and confirmed
    # against the live validator. See nested_vto_payload.
    "necklace" => { feature: "2d-vto/necklace", gender: false, shape: :nested },
    "watch"    => { feature: "2d-vto/watch",    gender: false, shape: :nested },
    "bracelet" => { feature: "2d-vto/bracelet", gender: false, shape: :nested },
    "earring"  => { feature: "2d-vto/earring",  gender: false, shape: :nested }
  }.freeze

  DEFAULT_VTO_CATEGORY = "cloth"

  # Keyword aliases so free-text garment categories (e.g. "outerwear_luxury",
  # "leather jacket", "sneakers") resolve to the right VTO category.
  CATEGORY_ALIASES = {
    /shoe|sneaker|boot|heel|footwear/      => "shoes",
    /bag|purse|tote|clutch|backpack/       => "bag",
    /hat|cap|beanie/                       => "hat",
    /scarf|shawl/                          => "scarf",
    /necklace|pendant|chain/               => "necklace",
    /watch/                                => "watch",
    /bracelet|bangle/                      => "bracelet",
    /dress|gown/                           => "dress",
    /skirt|pant|trouser|jean|short|bottom/ => "bottom",
    /top|shirt|blouse|tee|sweater|knit/    => "top"
  }.freeze

  # Resolve any garment category string to a VTO config hash (includes the
  # canonical :category it resolved to).
  def self.vto_config(category)
    key = canonical_category(category)
    VTO_CATEGORIES.fetch(key, VTO_CATEGORIES[DEFAULT_VTO_CATEGORY]).merge(category: key)
  end

  def self.canonical_category(category)
    c = category.to_s.strip.downcase
    return c if VTO_CATEGORIES.key?(c)

    CATEGORY_ALIASES.each { |pattern, canonical| return canonical if c.match?(pattern) }
    DEFAULT_VTO_CATEGORY
  end

  # Categories a store can register/try on, for discovery responses.
  def self.supported_categories
    VTO_CATEGORIES.keys
  end

  class Base
    # `strictness` is the documented face_angle_strictness_level; nil lets the
    # client apply the operator's configured ladder.
    def facial_color_tones(image_url:, strictness: nil)
      raise NotImplementedError
    end

    # Face-less virtual try-on for any supported category.
    def try_on(category:, person_image_url:, garment_image_url:, gender: nil)
      raise NotImplementedError
    end

    # Back-compat alias for the original clothing-only entry point.
    def apparel_vto(person_image_url:, garment_image_url:)
      try_on(category: "cloth", person_image_url: person_image_url, garment_image_url: garment_image_url)
    end

    def skin_analysis(image_url:)
      raise NotImplementedError
    end
  end
end
