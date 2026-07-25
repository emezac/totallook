// PerfectCorp JS Camera Kit adapter.
//
// This is the one file that touches the vendor SDK. Everything else in the app
// speaks the small contract at the bottom, so swapping or removing the Camera
// Kit is a one-file change.
//
// What is verified, and how — read from the shipped bundle itself:
//   * The CDN bundle at SDK_URL installs a global `YMK` (it is a webpack
//     loader: `var YMK=function(e){…}` plus `window.webpackJsonpYMK`).
//   * `YMK.getExposedAPIs()` returns the public surface. The loader only ships
//     the shell; feature modules arrive as lazy chunks, so the method set is
//     discovered at runtime instead of being hardcoded here.
//   * `faceQualityCheckerModes` includes shadefinder, skincare, hdskincare,
//     makeup, hairtype, ring, wrist… We want `shadefinder`: that is the
//     shade/tone path, matching the AI Facial Color Tones Analyzer the server
//     calls for undertone and seasonal palette.
//   * The quality checker produces
//       { hasFace, area, frontal, lighting, nakedeye, faceangle }
//     with values "good" | "notgood" | "ok" | "toosmall" | "outofboundary",
//     where faceangle is derived from pitch/roll/yaw. Those are passed through
//     verbatim so the server can compare capture-time and analysis-time
//     verdicts in a single taxonomy.

export const SDK_NAME = "perfectcorp-camera-kit"
export const SDK_URL = "https://plugins-media.makeupar.com/v2.5-camera-kit/sdk.js"

// The quality checker mode for skin tone / shade work.
export const QUALITY_MODE = "shadefinder"

let sdkPromise = null

function loadSdk({ sdkUrl = SDK_URL, licenseKey } = {}) {
  if (sdkPromise) return sdkPromise
  if (window.YMK) return (sdkPromise = Promise.resolve(window.YMK))

  sdkPromise = new Promise((resolve, reject) => {
    const script = document.createElement("script")
    script.src = sdkUrl
    script.async = true
    script.onload = async () => {
      const sdk = window.YMK
      if (!sdk) return reject(new Error("YMK: global not installed after load"))

      try {
        if (typeof sdk.init === "function") await sdk.init({ licenseKey })
        resolve(sdk)
      } catch (error) {
        reject(error)
      }
    }
    script.onerror = () => reject(new Error(`YMK: failed to load ${sdkUrl}`))
    document.head.appendChild(script)
  })

  return sdkPromise
}

// Ask the SDK what it exposes rather than guessing, and name what was actually
// found when the entry point is missing — a silent no-op would be worse than a
// loud error, and the chunk set differs by licence.
function resolveOpener(sdk) {
  const exposed = typeof sdk.getExposedAPIs === "function" ? sdk.getExposedAPIs() : sdk
  const host = exposed && typeof exposed.openCameraKit === "function" ? exposed : sdk
  const opener = host.openCameraKit

  if (typeof opener !== "function") {
    const available = Object.keys(exposed || {}).sort().join(", ")
    throw new Error(
      `YMK: openCameraKit not found. Exposed APIs: ${available || "(none yet — chunks may still be loading)"}`
    )
  }
  return opener.bind(host)
}

export async function capture({ mount, sdkUrl, licenseKey, mode = QUALITY_MODE, timeoutMs = 120000 }) {
  const sdk = await loadSdk({ sdkUrl, licenseKey })
  const openCameraKit = resolveOpener(sdk)

  const result = await withTimeout(
    openCameraKit({ container: mount, mode, faceQualityCheckerMode: mode }),
    timeoutMs
  )
  return normalise(result, mode)
}

function withTimeout(value, ms) {
  return Promise.race([
    Promise.resolve(value),
    new Promise((_, reject) => setTimeout(() => reject(new Error("YMK: capture timed out")), ms))
  ])
}

// ─── The contract the rest of the app depends on ────────────────────────────
//
//   { blob: Blob, attestation: { sdk, mode, passed, checks, captured_at } }
//
// `checks` is the SDK's quality object, untouched. The server maps its verdicts
// onto the same reason codes the analysis engine uses, so a capture the Kit
// approved and the engine then refused is diagnosable rather than mysterious.
function normalise(result, mode) {
  const blob = result.blob || result.image || result.photo
  if (!blob) throw new Error("YMK: capture returned no image")

  const checks = result.faceQuality || result.quality || result.checks || {}

  return {
    blob,
    attestation: {
      sdk: SDK_NAME,
      mode,
      passed: isAcceptable(checks),
      checks,
      captured_at: new Date().toISOString()
    }
  }
}

// Read the SDK's verdicts conservatively: anything not explicitly good is not
// good enough to claim the photo was validated. `lighting` also allows "ok",
// which is the middle of its three-value scale.
function isAcceptable(checks) {
  if (checks.hasFace === false) return false

  const good = (value) => value === "good"
  return good(checks.area) && good(checks.frontal) && good(checks.faceangle) &&
         (good(checks.lighting) || checks.lighting === "ok")
}
