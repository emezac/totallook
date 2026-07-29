import { Controller } from "@hotwired/stimulus"

// Live try-on playground on the storefront. Calls the same-origin A2A endpoint
// with the demo store's key and renders the resulting virtual try-on.
export default class extends Controller {
  static values = { endpoint: String, key: String, body: String, consumerRef: String }
  static targets = [
    "garment", "button", "hint", "placeholder", "image", "spinner",
    "meta", "metaName", "fitNum", "fitBar", "fitBox", "error", "bodyInput",
    "personPreview", "garmentPreview", "engine"
  ]

  connect() {
    this.selectedSku = this.firstSku()
    this.bodyFile = null
  }

  firstSku() {
    const chosen = this.garmentTargets.find((g) => g.classList.contains("is-selected"))
    return (chosen || this.garmentTargets[0])?.dataset.sku || null
  }

  select(event) {
    const btn = event.currentTarget
    this.garmentTargets.forEach((g) => g.classList.toggle("is-selected", g === btn))
    this.selectedSku = btn.dataset.sku
    if (this.hasGarmentPreviewTarget) this.garmentPreviewTarget.src = btn.dataset.image
  }

  chooseBody(event) {
    const file = event.target.files?.[0]
    if (!file) return
    this.bodyFile = file
    if (this.personObjectUrl) URL.revokeObjectURL(this.personObjectUrl)
    this.personObjectUrl = URL.createObjectURL(file)
    this.personPreviewTarget.src = this.personObjectUrl
  }

  async run() {
    if (!this.selectedSku) return
    this.setLoading(true)
    this.hide(this.errorTarget)
    this.hide(this.metaTarget)

    try {
      const form = new FormData()
      form.append("garment_sku", this.selectedSku)
      form.append("consumer_ref", this.consumerRefValue || "storefront_playground")
      if (this.bodyFile) {
        form.append("body_photo", this.bodyFile, this.bodyFile.name)
      } else {
        form.append("body_photo_url", this.bodyValue)
      }

      const res = await fetch(this.endpointValue, {
        method: "POST",
        headers: { "Accept": "application/json", "X-A2A-Key": this.keyValue },
        body: form
      })

      const data = await res.json().catch(() => ({}))

      if (!res.ok) {
        const msg = data.error || (res.status === 429
          ? `Quota reached — ${data.scope} limit ${data.limit}. Try again shortly.`
          : `Request failed (${res.status}).`)
        this.showError(msg)
        return
      }

      this.render(data)
    } catch (e) {
      this.showError("Could not reach the try-on service. Is the app running?")
    } finally {
      this.setLoading(false)
    }
  }

  render(data) {
    const url = data.vto_image_url
    if (url && !url.startsWith("https://fake.")) {
      this.imageTarget.src = url
      this.show(this.imageTarget)
      this.hide(this.placeholderTarget)
    } else {
      // Fake mode returns a non-renderable URL — keep the placeholder but confirm success.
      this.placeholderTarget.querySelector("span").textContent = "Rendered ✓ (fake mode — no image)"
      this.hide(this.imageTarget)
      this.show(this.placeholderTarget)
    }

    const g = data.garment || {}
    this.metaNameTarget.textContent = [g.name, g.sku].filter(Boolean).join(" · ")
    if (this.hasEngineTarget) {
      const mode = data.integration?.mode || "unknown"
      this.engineTarget.textContent = `${data.provider || "Perfect Corp YouCam API"} · ${data.feature || "cloth-v3"} · ${mode}`
    }
    const fit = typeof data.fit_confidence === "number" ? data.fit_confidence : null
    if (fit !== null) {
      const pct = Math.round(fit * 100)
      this.fitNumTarget.textContent = fit.toFixed(2)
      this.fitBarTarget.style.width = `${pct}%`
      this.fitBoxTarget.classList.toggle("is-low", fit < 0.7)
    }
    this.show(this.metaTarget)
  }

  showError(msg) {
    this.errorTarget.textContent = msg
    this.show(this.errorTarget)
  }

  setLoading(on) {
    this.buttonTarget.disabled = on
    this.buttonTarget.textContent = on ? "Rendering…" : "Try it on"
    on ? this.show(this.spinnerTarget) : this.hide(this.spinnerTarget)
    if (on) this.hide(this.placeholderTarget)
  }

  show(el) { if (el) el.hidden = false }
  hide(el) { if (el) el.hidden = true }

  disconnect() {
    if (this.personObjectUrl) URL.revokeObjectURL(this.personObjectUrl)
  }
}
