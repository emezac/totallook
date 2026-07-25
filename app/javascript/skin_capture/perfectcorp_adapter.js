// PerfectCorp JS Camera Kit adapter.
//
// This is the one file that touches the vendor SDK. Everything else in the app
// speaks the small contract at the bottom, so swapping or removing the Camera
// Kit is a one-file change.
//
// ─────────────────────────────────────────────────────────────────────────────
// WHAT YOU MUST FILL IN
//
// The Camera Kit is a licensed bundle: the loader URL, the initialisation
// signature and the callback names come with your PerfectCorp account, and the
// public documentation does not publish them. Paste your account's snippet into
// `loadSdk()` and `startSession()` below, then map its face-check result onto
// the `attestation` shape at the end of this file.
//
// Everything downstream — the endpoint, the SkinCapture record, the strictness
// policy, the mismatch alert — is already wired and does not change.
// ─────────────────────────────────────────────────────────────────────────────

export const SDK_NAME = "perfectcorp-camera-kit"

let sdkPromise = null

// Loads the licensed bundle once. Replace the URL and the global it exposes
// with the ones from your account.
function loadSdk({ sdkUrl, licenseKey }) {
  if (sdkPromise) return sdkPromise

  sdkPromise = new Promise((resolve, reject) => {
    if (!sdkUrl) {
      reject(new Error("perfectcorp: sdkUrl is not configured"))
      return
    }
    const script = document.createElement("script")
    script.src = sdkUrl
    script.async = true
    script.onload = async () => {
      try {
        // TODO(perfectcorp): replace with your account's initialiser, e.g.
        //   await window.YMK.init({ licenseKey })
        const sdk = window.PerfectCorpCameraKit
        if (!sdk) throw new Error("perfectcorp: SDK global not found after load")
        if (typeof sdk.init === "function") await sdk.init({ licenseKey })
        resolve(sdk)
      } catch (error) {
        reject(error)
      }
    }
    script.onerror = () => reject(new Error(`perfectcorp: failed to load ${sdkUrl}`))
    document.head.appendChild(script)
  })

  return sdkPromise
}

// Opens the guided camera and resolves only once the SDK is satisfied with the
// face. That guarantee is the entire reason this adapter exists: the photo is
// checked at capture time instead of being rejected minutes later by the
// analysis engine.
export async function capture({ mount, sdkUrl, licenseKey, timeoutMs = 120000 }) {
  const sdk = await loadSdk({ sdkUrl, licenseKey })

  // TODO(perfectcorp): replace with your account's capture call. It should
  // resolve with the image blob and the face-quality result.
  const result = await withTimeout(sdk.startSkinAnalysisCapture({ container: mount }), timeoutMs)

  return normalise(result)
}

function withTimeout(promise, ms) {
  return Promise.race([
    promise,
    new Promise((_, reject) =>
      setTimeout(() => reject(new Error("perfectcorp: capture timed out")), ms))
  ])
}

// ─── The contract the rest of the app depends on ────────────────────────────
//
//   {
//     blob: Blob,                    // the photo itself
//     attestation: {
//       sdk: "perfectcorp-camera-kit",
//       passed: true,                // the SDK released the photo
//       checks: {                    // whatever the SDK actually measured;
//         face_detected: true,       // stored verbatim so a disagreement with
//         frontal: true,             // the analysis engine is diagnosable
//         face_ratio: 0.42
//       }
//     }
//   }
//
// Map your SDK's result onto this shape and nothing else has to change.
function normalise(result) {
  const blob = result.blob || result.image || result.photo
  if (!blob) throw new Error("perfectcorp: capture returned no image")

  return {
    blob,
    attestation: {
      sdk: SDK_NAME,
      passed: result.passed !== false,
      checks: result.checks || result.quality || {},
      captured_at: new Date().toISOString()
    }
  }
}
