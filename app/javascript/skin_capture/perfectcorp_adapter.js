// PerfectCorp JS Camera Kit adapter (SDK v2.5).
//
// This is the one file that touches the vendor SDK. Everything else in the app
// speaks the small contract at the bottom, so swapping or removing the Camera
// Kit is a one-file change.
//
// The SDK is event-driven, not promise-returning, and has three hard
// requirements that are easy to miss:
//
//   1. `window.YMKAsyncInit` must exist BEFORE the script loads. It is the
//      SDK's own entry point; a script `onload` handler runs too late to
//      register listeners reliably.
//   2. A `<div id="YMK-module">` must be in the document. The id is fixed —
//      the SDK looks it up by name, so an arbitrary container is ignored.
//   3. `YMK.openCameraKit()` takes NO arguments and returns nothing useful.
//      Configuration goes to `YMK.init()`; images arrive on the
//      `faceDetectionCaptured` event.
//
// HTTPS is required for webcam access everywhere except localhost.

export const SDK_NAME = "perfectcorp-camera-kit"
export const SDK_URL = "https://plugins-media.makeupar.com/v2.5-camera-kit/sdk.js"

// The mount point id is dictated by the SDK, not chosen by us.
const MOUNT_ID = "YMK-module"

// `shadefinder` is the skin-tone front-face flow, matching the AI Facial Colour
// Tones Analyzer the server calls for undertone and seasonal palette.
export const DETECTION_MODE = "shadefinder"

// Why not the SDK's default preset:
//
//   face_ratio_lower_threshold — RELAXED 0.55 · MODERATE 0.65 · STRICT 0.75
//
// The tone engine requires the face to occupy MORE THAN 60% of the image
// width. RELAXED — which is the SDK default — sits at 0.55, BELOW that line,
// so the default configuration hands us photos the engine then rejects with
// error_face_position_too_small. `moderate` is the loosest preset that clears
// the engine's own threshold, and it is the reason this is set explicitly.
export const QUALITY_LEVEL = "moderate"
export const ENGINE_MIN_FACE_RATIO = 0.6

// Blobs, not base64: the capture is uploaded, and a data: URL would inflate it
// by a third for no benefit.
const IMAGE_FORMAT = "blob"

let sdkPromise = null

// Loads the SDK once, registering YMKAsyncInit first so the SDK calls us.
function loadSdk({ sdkUrl = SDK_URL } = {}) {
  if (sdkPromise) return sdkPromise
  if (window.YMK) return (sdkPromise = Promise.resolve(window.YMK))

  sdkPromise = new Promise((resolve, reject) => {
    // Must be defined before the script tag is appended.
    window.YMKAsyncInit = () => resolve(window.YMK)

    const script = document.createElement("script")
    script.src = sdkUrl
    script.async = true
    script.onerror = () => reject(new Error(`YMK: failed to load ${sdkUrl}`))
    document.head.appendChild(script)
  })

  return sdkPromise
}

// The SDK renders into a div it finds by id. If the page did not provide one,
// create it inside the caller's mount so the UI still appears where expected.
function ensureMount(mount) {
  const existing = document.getElementById(MOUNT_ID)
  if (existing) return existing

  const node = document.createElement("div")
  node.id = MOUNT_ID
  ;(mount || document.body).appendChild(node)
  return node
}

export async function capture({
  mount,
  sdkUrl,
  licenseKey,
  mode = DETECTION_MODE,
  qualityLevel = QUALITY_LEVEL,
  qualityOverrides,
  language = "esp",
  timeoutMs = 120000
} = {}) {
  const sdk = await loadSdk({ sdkUrl })
  ensureMount(mount)

  return new Promise((resolve, reject) => {
    const listeners = []
    let lastQuality = {}
    let settled = false

    const on = (event, handler) => {
      const id = sdk.addEventListener(event, handler)
      if (id !== undefined) listeners.push(id)
    }

    // Always tear down: leaving the webcam open after a failure is worse than
    // the failure itself.
    const finish = (fn) => (value) => {
      if (settled) return
      settled = true
      clearTimeout(timer)
      listeners.forEach((id) => sdk.removeEventListener?.(id))
      try { sdk.close?.() } catch { /* closing a closed module is not an error */ }
      fn(value)
    }

    const succeed = finish(resolve)
    const fail = finish(reject)
    const timer = setTimeout(() => fail(new Error("YMK: capture timed out")), timeoutMs)

    // Fires continuously while the user frames the shot. We keep the last
    // snapshot so the attestation records the state at capture time.
    on("faceQualityChanged", (quality) => { lastQuality = quality || {} })

    on("faceDetectionCaptured", (result) => {
      const image = (result?.images || [])[0]
      if (!image?.image) return fail(new Error("YMK: capture returned no image"))

      succeed(normalise(image, result, lastQuality, mode))
    })

    on("cameraFailed", (error) => fail(new Error(`YMK: camera failed (${describe(error)})`)))
    on("unsupportedResolution", () => fail(new Error("YMK: webcam resolution below the mode's minimum")))
    // A user who closes the module has declined; that is not an error to report
    // as a fault, but the promise must not hang.
    on("closed", () => fail(Object.assign(new Error("YMK: capture cancelled"), { cancelled: true })))

    try {
      sdk.init({
        faceDetectionMode: mode,
        imageFormat: IMAGE_FORMAT,
        language,
        qualityLevel,
        ...(qualityOverrides ? { qualityOverrides } : {}),
        ...(licenseKey ? { licenseKey } : {})
      })
      sdk.openCameraKit()
    } catch (error) {
      fail(error)
    }
  })
}

// cameraFailed carries error_permission_denied, error_access_failed or
// error_resolution_unsupported — worth passing through verbatim.
function describe(error) {
  if (typeof error === "string") return error
  return error?.error || error?.code || error?.message || "unknown"
}

// ─── The contract the rest of the app depends on ────────────────────────────
//
//   { blob: Blob, attestation: { sdk, mode, passed, checks, captured_at } }
//
// `checks` is the SDK's quality object, untouched. The server maps its verdicts
// onto the same reason codes the analysis engine uses, so a capture the Kit
// approved and the engine then refused is diagnosable rather than mysterious.
function normalise(image, result, checks, mode) {
  return {
    blob: toBlob(image.image),
    attestation: {
      sdk: SDK_NAME,
      mode: result?.mode || mode,
      passed: isAcceptable(checks),
      checks,
      width: image.width,
      height: image.height,
      captured_at: new Date().toISOString()
    }
  }
}

// imageFormat: "blob" is requested, but the SDK falls back to a base64 data URL
// when a mode does not support blobs. Handle both rather than failing late.
function toBlob(image) {
  if (image instanceof Blob) return image

  const [header, payload] = String(image).split(",")
  const type = header.match(/data:([^;]+)/)?.[1] || "image/jpeg"
  const binary = atob(payload)
  const bytes = new Uint8Array(binary.length)
  for (let i = 0; i < binary.length; i++) bytes[i] = binary.charCodeAt(i)

  return new Blob([bytes], { type })
}

// The documented minimum: { hasFace: true, position/area: "good",
// frontal: "good", lighting: "ok" }.
//
// The docs name the distance field `position` in the event payload and `area`
// in the minimum-quality snippet, and the shipped bundle emits `area`. Both are
// read, so neither spelling silently passes as undefined.
function isAcceptable(checks) {
  if (!checks || checks.hasFace === false) return false

  const good = (value) => value === "good"
  const distance = checks.position ?? checks.area

  return good(distance) && good(checks.frontal) &&
         (good(checks.lighting) || checks.lighting === "ok") &&
         // Present in the bundle, absent from the documented payload: only
         // enforced when the SDK actually reports it.
         (checks.faceangle === undefined || good(checks.faceangle)) &&
         (checks.nakedeye === undefined || good(checks.nakedeye))
}
