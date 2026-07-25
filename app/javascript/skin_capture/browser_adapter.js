// Default capture adapter: the platform camera, no licensed SDK.
//
// It is deliberately honest about what it can prove. `FaceDetector` is a real
// browser API but is not available everywhere; where it is missing this adapter
// checks only what it can actually measure (resolution and exposure) and says
// so by reporting `passed: false`, which downstream means "unverified" rather
// than "validated". Nothing pretends to a guarantee it did not make.
export const SDK_NAME = "browser-camera"

const MIN_LONG_SIDE = 1080     // HD floor for skin analysis
const MIN_FACE_RATIO = 0.15    // face should fill a reasonable part of the frame

export async function capture({ mount, timeoutMs = 120000 }) {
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

    const checks = await runChecks(canvas)
    const blob = await new Promise((resolve) => canvas.toBlob(resolve, "image/png"))

    return {
      blob,
      attestation: {
        sdk: SDK_NAME,
        // Only a real face check earns `passed`. Without FaceDetector this is
        // false, and the server records the capture as unverified.
        passed: checks.face_detected === true && checks.resolution_ok && checks.face_ratio_ok,
        checks,
        captured_at: new Date().toISOString()
      }
    }
  } finally {
    stream.getTracks().forEach((track) => track.stop())
    video.remove()
  }
}

async function runChecks(canvas) {
  const longSide = Math.max(canvas.width, canvas.height)
  const checks = {
    width: canvas.width,
    height: canvas.height,
    resolution_ok: longSide >= MIN_LONG_SIDE,
    brightness: averageBrightness(canvas)
  }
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
      checks.face_ratio = +(Math.max(box.width, box.height) / longSide).toFixed(3)
      checks.face_ratio_ok = checks.face_ratio >= MIN_FACE_RATIO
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
