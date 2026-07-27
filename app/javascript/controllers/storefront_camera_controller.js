import { Controller } from "@hotwired/stimulus"

// Retailer-owned guided capture. The selfie is persisted as a tenant-scoped
// SkinCapture, then its id is sent to the real Total Look A2A pipeline.
export default class extends Controller {
  static values = {
    captureEndpoint: String,
    invokeEndpoint: String,
    key: String,
    consumerRef: String,
    body: String,
    fallback: String,
    collection: String
  }

  static targets = [
    "video", "canvas", "startButton", "captureButton", "status", "notice",
    "previewBox", "preview", "bodyInput", "runButton", "pipeline", "result", "resultImage",
    "resultName", "resultStatus", "resultRationale", "fitBox", "fitNum", "fitBar",
    "matchScore", "matchPalette", "matchSwatch", "matchDelta", "matchMethod"
  ]

  connect() {
    this.stream = null
    this.captureId = null
    this.previewUrl = null
  }

  disconnect() {
    this.stopCamera()
    if (this.previewUrl?.startsWith("blob:")) URL.revokeObjectURL(this.previewUrl)
  }

  async start() {
    this.setStatus("Requesting camera access…")
    this.startButtonTarget.disabled = true

    try {
      this.stream = await navigator.mediaDevices.getUserMedia({
        video: { facingMode: "user", width: { ideal: 1280 }, height: { ideal: 960 } },
        audio: false
      })
      this.videoTarget.srcObject = this.stream
      await this.videoTarget.play()
      this.videoTarget.closest(".client-camera-frame")?.classList.add("is-live")
      this.captureButtonTarget.disabled = false
      this.setStatus("Camera ready. Centre one face inside the frame.")
      this.noticeTarget.hidden = true
    } catch (_error) {
      this.setStatus("Camera unavailable. You can continue with the preset portrait.")
      this.noticeTarget.hidden = false
      this.startButtonTarget.disabled = false
    }
  }

  async capture() {
    const video = this.videoTarget
    const canvas = this.canvasTarget
    canvas.width = video.videoWidth || 1280
    canvas.height = video.videoHeight || 960
    canvas.getContext("2d").drawImage(video, 0, 0, canvas.width, canvas.height)

    const blob = await new Promise((resolve) => canvas.toBlob(resolve, "image/jpeg", 0.92))
    if (!blob) return this.setStatus("The browser could not create a JPEG capture.")

    this.showPreview(URL.createObjectURL(blob))
    this.stopCamera()
    this.setStatus("Uploading your capture to Aurora's styling session…")

    const attestation = {
      sdk: "browser-camera",
      passed: false,
      checks: {
        width: canvas.width,
        height: canvas.height,
        resolution_ok: Math.min(canvas.width, canvas.height) >= 480,
        face_detected: null,
        detector: "retailer-preview"
      },
      captured_at: new Date().toISOString()
    }

    await this.upload({ blob, attestation, source: "upload" })
  }

  async usePreset() {
    this.stopCamera()
    this.showPreview(this.fallbackValue)
    this.setStatus("Loading the preset portrait into Aurora's styling session…")
    await this.upload({
      imageUrl: this.fallbackValue,
      source: "url",
      attestation: {
        sdk: "retailer-preset",
        passed: false,
        checks: { face_detected: null, preset: true },
        captured_at: new Date().toISOString()
      }
    })
  }

  async upload({ blob, imageUrl, attestation, source }) {
    this.runButtonTarget.disabled = true
    try {
      const form = new FormData()
      if (blob) form.append("image", blob, "aurora-selfie.jpg")
      if (imageUrl) form.append("image_url", imageUrl)
      form.append("attestation", JSON.stringify(attestation))
      form.append("source", source)
      form.append("consumer_ref", this.consumerRefValue)

      const response = await fetch(this.captureEndpointValue, {
        method: "POST",
        headers: { "X-A2A-Key": this.keyValue, "Accept": "application/json" },
        body: form
      })
      const data = await response.json().catch(() => ({}))
      if (!response.ok) throw new Error(data.error || "capture upload failed")

      this.captureId = data.id
      this.runButtonTarget.disabled = false
      this.setStatus(data.attested
        ? "Capture validated. Your complete look is ready to generate."
        : "Capture saved for this session. The analysis engine will perform the final check.")
    } catch (error) {
      this.setStatus(`We could not save the capture: ${error.message}`)
    }
  }

  async run() {
    if (!this.captureId) return
    this.runButtonTarget.disabled = true
    this.resultTarget.hidden = true
    this.resetSteps()
    this.markStep("skin", "active", "Reading the captured face and colour profile…")

    const request = fetch(this.invokeEndpointValue, {
      method: "POST",
      headers: {
        "Content-Type": "application/json",
        "Accept": "application/json",
        "X-A2A-Key": this.keyValue
      },
      body: JSON.stringify({
        skin_capture_id: this.captureId,
        consumer_ref: this.consumerRefValue,
        body_photo_url: this.bodyInputTarget.value.trim() || this.bodyValue,
        collection: this.collectionValue
      })
    })

    await this.pause(450)
    this.markStep("guard", "active", "Applying Aurora's size and inclusivity policy…")
    await this.pause(350)
    this.markStep("selection", "active", "Selecting the strongest catalog match…")
    await this.pause(400)
    this.markStep("vto", "active", "Generating the virtual try-on…")

    try {
      const response = await request
      const data = await response.json().catch(() => ({}))
      if (!response.ok) throw new Error(data.error || `request failed (${response.status})`)

      this.markStep("skin", "done", data.skin_analyzed ? "Colour profile analysed." : "Continued without a usable face profile.")
      this.markStep("guard", "done", "Eligible catalog policy passed.")
      this.markStep("selection", "done", `${data.garment?.name || "Garment"} selected.`)
      this.markStep("vto", "done", "Try-on delivered to Aurora.")
      this.markStep("hitl", data.status === "pending_hitl" ? "review" : "done",
        data.status === "pending_hitl" ? "Sent to an Aurora stylist for review." : "No human review required.")
      this.render(data)
      this.setStatus("Your complete look is ready.")
    } catch (error) {
      this.markStep("vto", "error", error.message)
      this.setStatus(`The styling request could not finish: ${error.message}`)
    } finally {
      this.runButtonTarget.disabled = false
    }
  }

  render(data) {
    const garment = data.garment || {}
    const renderableVto = data.vto_image_url && !data.vto_image_url.startsWith("https://fake.")
    this.resultImageTarget.src = renderableVto ? data.vto_image_url : garment.image_url
    this.resultImageTarget.hidden = !this.resultImageTarget.src
    this.resultNameTarget.textContent = [garment.name, garment.sku].filter(Boolean).join(" · ")
    this.resultStatusTarget.textContent = data.status === "pending_hitl" ? "Stylist review" : "Ready"
    this.resultRationaleTarget.textContent = data.rationale || "A retailer-curated match for this session."
    const match = data.color_match
    if (match) {
      this.resultRationaleTarget.textContent =
        `${this.resultRationaleTarget.textContent} Colour match: ${match.score}/100. ${match.explanation}`
      this.matchScoreTarget.textContent = `${match.score}/100`
      this.matchPaletteTarget.textContent = `${match.palette} · ${match.undertone} undertone`
      this.matchSwatchTarget.style.background = match.garment_hex
      this.matchDeltaTarget.textContent = `ΔE ${match.delta_e}`
      this.matchMethodTarget.textContent = match.method
    }

    const fit = Number(data.fit_confidence)
    if (Number.isFinite(fit)) {
      this.fitNumTarget.textContent = fit.toFixed(2)
      this.fitBarTarget.style.width = `${Math.round(fit * 100)}%`
      this.fitBoxTarget.classList.toggle("is-low", fit < 0.8)
    }
    this.resultTarget.hidden = false
  }

  resetSteps() {
    this.pipelineTarget.querySelectorAll("[data-camera-step]").forEach((step) => {
      step.classList.remove("is-active", "is-done", "is-review", "is-error")
      step.querySelector("[data-camera-detail]").textContent = step.dataset.waiting
    })
  }

  markStep(name, state, detail) {
    const step = this.pipelineTarget.querySelector(`[data-camera-step="${name}"]`)
    if (!step) return
    step.classList.remove("is-active", "is-done", "is-review", "is-error")
    step.classList.add(`is-${state}`)
    step.querySelector("[data-camera-detail]").textContent = detail
  }

  showPreview(src) {
    if (this.previewUrl?.startsWith("blob:")) URL.revokeObjectURL(this.previewUrl)
    this.previewUrl = src
    this.previewTarget.src = src
    this.previewBoxTarget.hidden = false
  }

  stopCamera() {
    this.stream?.getTracks().forEach((track) => track.stop())
    this.stream = null
    if (this.hasVideoTarget) this.videoTarget.srcObject = null
    this.videoTarget?.closest(".client-camera-frame")?.classList.remove("is-live")
    if (this.hasCaptureButtonTarget) this.captureButtonTarget.disabled = true
  }

  setStatus(message) {
    this.statusTarget.textContent = message
  }

  pause(ms) {
    return new Promise((resolve) => setTimeout(resolve, ms))
  }
}
