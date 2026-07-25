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

  def self.client
    ENV.fetch("YOUCAM_MODE", "fake") == "real" ? RealClient.new : FakeClient.new
  end

  # ── Face-less fashion try-on categories ────────────────────────────────────
  # Each maps a canonical VTO category to a Perfect Corp S2S feature endpoint
  # (POST /s2s/v2.0/task/<feature>) and its extra payload needs. `cloth-v3` is
  # verified end-to-end; the accessory endpoints follow the same documented S2S
  # contract (src_file_url + ref_file_url, plus `gender` for shoes/bags).
  VTO_CATEGORIES = {
    "cloth"    => { feature: "cloth-v3", garment_category: "full_body",  gender: false },
    "top"      => { feature: "cloth-v3", garment_category: "upper_body", gender: false },
    "bottom"   => { feature: "cloth-v3", garment_category: "lower_body", gender: false },
    "dress"    => { feature: "cloth-v3", garment_category: "full_body",  gender: false },
    "shoes"    => { feature: "shoes",    gender: true },
    "bag"      => { feature: "bag",      gender: true },
    "hat"      => { feature: "hat",      gender: false },
    "scarf"    => { feature: "scarf",    gender: false },
    "necklace" => { feature: "necklace", gender: false },
    "watch"    => { feature: "watch",    gender: false },
    "bracelet" => { feature: "bracelet", gender: false }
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
