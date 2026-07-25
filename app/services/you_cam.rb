# frozen_string_literal: true

# Explicit namespace for the YouCam adapters.
#
# The module-level API lived in you_cam/client.rb, which Zeitwerk expects to
# define YouCam::Client and nothing else. It never did, so `zeitwerk:check`
# failed and the app could not eager load — meaning it could not boot in
# production at all, only in development where loading is lazy.
module YouCam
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
end
