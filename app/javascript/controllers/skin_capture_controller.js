import { Controller } from "@hotwired/stimulus"

// Guided selfie capture.
//
// Which adapter runs is a configuration decision, not a code change: point
// `sdkUrlValue` at your licensed PerfectCorp bundle and it uses the Camera Kit,
// leave it blank and it falls back to the platform camera. Either way the
// server receives the same payload — a photo plus an attestation describing
// what was actually checked before it was released.
export default class extends Controller {
  static targets = ["mount", "status", "guidance", "submit"]
  static values = {
    endpoint: { type: String, default: "/skin_captures" },
    sdkUrl: String,
    licenseKey: String,
    consumerRef: String,
    a2aKey: String,
    analyse: { type: Boolean, default: false }
  }

  async capture() {
    this.disable(true)
    this.announce("Abriendo la cámara…")

    try {
      const adapter = await this.adapter()
      const { blob, attestation } = await adapter.capture({
        mount: this.mountTarget,
        sdkUrl: this.sdkUrlValue,
        licenseKey: this.licenseKeyValue
      })

      // An unattested capture is still worth sending — the server records it as
      // unverified and the analysis engine remains the final judge. What we do
      // not do is claim it passed.
      if (!attestation.passed) {
        this.announce("La foto no cumple los estándares; podés reintentar.", this.explain(attestation.checks))
      } else {
        this.announce("Foto validada, enviando…")
      }

      const capture = await this.upload(blob, attestation)
      if (this.analyseValue) await this.analyse(capture.id)
    } catch (error) {
      this.announce(`No pudimos capturar la foto: ${error.message}`)
    } finally {
      this.disable(false)
    }
  }

  async adapter() {
    return this.sdkUrlValue
      ? await import("skin_capture/perfectcorp_adapter")
      : await import("skin_capture/browser_adapter")
  }

  async upload(blob, attestation) {
    const body = new FormData()
    body.append("image", blob, "selfie.jpg")   // the tone engine takes JPEG only
    body.append("attestation", JSON.stringify(attestation))
    body.append("source", attestation.sdk === "perfectcorp-camera-kit" ? "camera_kit" : "upload")
    if (this.consumerRefValue) body.append("consumer_ref", this.consumerRefValue)

    const response = await fetch(this.endpointValue, { method: "POST", headers: this.headers(), body })
    const data = await response.json()
    if (!response.ok) throw new Error(data.error || "upload failed")

    this.announce(data.attested ? "Captura validada y guardada." : "Captura guardada (sin validar).")
    return data
  }

  async analyse(captureId) {
    this.announce("Analizando el tono de piel…")
    const response = await fetch(`${this.endpointValue}/${captureId}/analyse`,
                                 { method: "POST", headers: this.headers() })
    const data = await response.json()

    if (response.ok) {
      this.announce(`Subtono ${data.undertone}, paleta ${data.seasonal_palette}.`)
    } else {
      // The server turns the engine's rejection code into something the shopper
      // can act on, rather than a generic failure.
      this.announce("No pudimos leer el tono de piel.", data.guidance)
    }
  }

  headers() {
    const headers = {}
    if (this.a2aKeyValue) headers["X-A2A-Key"] = this.a2aKeyValue
    return headers
  }

  // Turns the adapter's raw checks into one actionable sentence.
  explain(checks = {}) {
    if (checks.face_detected === false) return "No detectamos un rostro. Mirá de frente a la cámara."
    if (checks.faces > 1) return "Detectamos más de un rostro; que salga una sola persona."
    if (checks.face_width_ok === false) return "Acercate: el rostro debe ocupar más del 60% del ancho de la foto."
    if (checks.resolution_ok === false) return "La cámara está en baja resolución."
    if (checks.exposure_ok === false) return "Buscá un ambiente bien iluminado, con luz pareja y sin contraluz."
    if (checks.face_detected === null) return "Tu navegador no puede verificar el rostro; revisá la foto antes de enviarla."
    return null
  }

  announce(status, guidance = null) {
    if (this.hasStatusTarget) this.statusTarget.textContent = status
    if (this.hasGuidanceTarget) this.guidanceTarget.textContent = guidance || ""
  }

  disable(state) {
    if (this.hasSubmitTarget) this.submitTarget.disabled = state
  }
}
