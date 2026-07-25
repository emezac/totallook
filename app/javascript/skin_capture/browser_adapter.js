// Default capture adapter: the platform camera, no licensed SDK.
//
// It is deliberately honest about what it can prove. `FaceDetector` is a real
// browser API but is not available everywhere; where it is missing this adapter
// checks only what it can actually measure (resolution and exposure) and says
// so by reporting `passed: false`, which downstream means "unverified" rather
// than "validated". Nothing pretends to a guarantee it did not make.
export const SDK_NAME = "browser-camera"

// Documented thresholds, not guesses:
//   "The width of the face needs to be greater than 60% of the width of the
//    image" (recommended range 60–80%).
//   Minimum SHORT side: 480px for SD, 1080px for HD. The API resizes anything
//   over 2560px on the long side, so that is a hint rather than a limit.
const MIN_FACE_WIDTH_RATIO = 0.60
// Facial Color Tones (the tone/undertone engine the styling pipeline needs)
// accepts jpg/jpeg only and takes images from 320px up. Skin Analysis is the
// stricter one at 480/1080 — capture at the higher bar so one photo serves both.
const MIN_SHORT_SIDE = { tone: 320, sd: 480, hd: 1080 }
// PNG would be rejected outright by the tone engine.
const MIME = "image/jpeg"
const JPEG_QUALITY = 0.92

export async function capture({ mount, tier = "sd", timeoutMs = 120000 }) {
  const stream = await navigator.mediaDevices.getUserMedia({
    video: { facingMode: "user", width: { ideal: 1920 }, height: { ideal: 1080 } }
  })

  const video = document.createElement("video")
  video.autoplay = true
  video.playsInline = true
  video.srcObject = stream
  mount.appendChild(video)

  try {
    await once(video, "loadedmetadata", timeoutMs)
    await video.play()

    const canvas = document.createElement("canvas")
    canvas.width = video.videoWidth
    canvas.height = video.videoHeight
    canvas.getContext("2d").drawImage(video, 0, 0)

    const checks = await runChecks(canvas, tier)
    const blob = await new Promise((resolve) => canvas.toBlob(resolve, MIME, JPEG_QUALITY))

    return {
      blob,
      attestation: {
        sdk: SDK_NAME,
        // Only a real face check earns `passed`. Without FaceDetector this is
        // false, and the server records the capture as unverified.
        passed: checks.face_detected === true && checks.resolution_ok &&
                checks.face_width_ok && checks.exposure_ok,
        checks,
        captured_at: new Date().toISOString()
      }
    }
  } finally {
    stream.getTracks().forEach((track) => track.stop())
    video.remove()
  }
}

async function runChecks(canvas, tier) {
  // The engine measures the SHORT side, not the long one — a wide landscape
  // frame can be large overall and still be rejected.
  const shortSide = Math.min(canvas.width, canvas.height)
  const checks = {
    width: canvas.width,
    height: canvas.height,
    tier,
    resolution_ok: shortSide >= (MIN_SHORT_SIDE[tier] || MIN_SHORT_SIDE.sd),
    format: MIME,
    portrait: canvas.height >= canvas.width,   // the vendor recommends portrait
    brightness: averageBrightness(canvas)
  }
  // error_lighting_dark is a real engine rejection, so check it here where it
  // costs nothing instead of spending a unit to be told.
  checks.exposure_ok = checks.brightness > 40 && checks.brightness < 225

  if (!("FaceDetector" in window)) {
    checks.face_detected = null      // not measured — not the same as "no face"
    checks.detector = "unavailable"
    return checks
  }

  try {
    const faces = await new window.FaceDetector({ fastMode: false }).detect(canvas)
    checks.detector = "FaceDetector"
    checks.faces = faces.length
    checks.face_detected = faces.length === 1
    if (faces.length === 1) {
      const box = faces[0].boundingBox
      // Width against width: that is the documented comparison.
      checks.face_width_ratio = +(box.width / canvas.width).toFixed(3)
      checks.face_width_ok = checks.face_width_ratio > MIN_FACE_WIDTH_RATIO
    }
  } catch (error) {
    checks.detector = `error: ${error.message}`
    checks.face_detected = null
  }
  return checks
}

function averageBrightness(canvas) {
  const { data } = canvas.getContext("2d").getImageData(0, 0, canvas.width, canvas.height)
  let sum = 0
  const stride = 4 * 97          // sparse sample: brightness does not need every pixel
  let samples = 0
  for (let i = 0; i < data.length; i += stride) {
    sum += (data[i] * 0.299) + (data[i + 1] * 0.587) + (data[i + 2] * 0.114)
    samples += 1
  }
  return samples ? Math.round(sum / samples) : 0
}

function once(target, event, timeoutMs) {
  return new Promise((resolve, reject) => {
    const timer = setTimeout(() => reject(new Error(`timed out waiting for ${event}`)), timeoutMs)
    target.addEventListener(event, () => { clearTimeout(timer); resolve() }, { once: true })
  })
}
