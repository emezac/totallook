---
marp: true
theme: default
paginate: true
backgroundColor: #f4f1ea
color: #101011
style: |
  @import url('https://fonts.googleapis.com/css2?family=Bodoni+Moda:ital,opsz,wght@0,6..96,400..900;1,6..96,400..900&family=Inter:wght@300;400;500;600;700&family=JetBrains+Mono:wght@400;500&display=swap');

  section {
    display: flex !important;
    flex-direction: column !important;
    justify-content: flex-start !important;
    align-items: stretch !important;
    font-family: 'Inter', -apple-system, sans-serif;
    padding: 38px 50px !important;
    background-color: #f4f1ea;
    color: #101011;
    line-height: 1.4;
  }

  section.on-dark {
    background-color: #101011;
    color: #f4f1ea;
  }

  h1 {
    font-family: 'Bodoni Moda', Didot, Georgia, serif;
    font-weight: 500;
    font-size: 3.1rem;
    line-height: 0.96;
    letter-spacing: -0.02em;
    color: #101011;
    margin-top: 0;
    margin-bottom: 10px;
  }

  section.on-dark h1 {
    color: #f4f1ea;
  }

  h1 em, h2 em {
    font-style: italic;
    font-weight: 400;
    opacity: 0.85;
  }

  h2 {
    font-family: 'Bodoni Moda', Didot, Georgia, serif;
    font-weight: 500;
    font-size: 1.75rem;
    line-height: 1.05;
    color: #101011;
    margin-top: 0;
    margin-bottom: 0;
    letter-spacing: -0.01em;
  }

  section.on-dark h2 {
    color: #f4f1ea;
  }

  h3 {
    font-family: 'Inter', sans-serif;
    font-weight: 600;
    font-size: 0.92rem;
    color: #101011;
    margin-top: 0;
    margin-bottom: 4px;
  }

  section.on-dark h3 {
    color: #f4f1ea;
  }

  p {
    font-size: 0.82rem;
    line-height: 1.42;
    color: #34343a;
    margin-top: 0;
    margin-bottom: 8px;
  }

  section.on-dark p {
    color: rgba(244, 241, 234, 0.75);
  }

  strong {
    color: #101011;
    font-weight: 600;
  }

  section.on-dark strong {
    color: #f4f1ea;
  }

  code {
    font-family: 'JetBrains Mono', monospace;
    font-size: 0.74rem;
    background: rgba(16, 16, 17, 0.06);
    color: #b6432c;
    padding: 2px 5px;
    border-radius: 2px;
    border: 1px solid rgba(16, 16, 17, 0.12);
  }

  section.on-dark code {
    background: rgba(244, 241, 234, 0.1);
    color: #e6c896;
    border-color: rgba(244, 241, 234, 0.2);
  }

  .kicker {
    font-family: 'JetBrains Mono', monospace;
    font-size: 0.65rem;
    letter-spacing: 0.2em;
    text-transform: uppercase;
    color: #b6432c;
    margin-bottom: 8px;
  }

  .section-head {
    display: flex;
    align-items: baseline;
    gap: 12px;
    border-bottom: 1px solid rgba(16, 16, 17, 0.14);
    padding-bottom: 8px;
    margin-bottom: 18px;
  }

  section.on-dark .section-head {
    border-bottom-color: rgba(244, 241, 234, 0.14);
  }

  .section-head .idx {
    font-family: 'JetBrains Mono', monospace;
    font-size: 0.68rem;
    letter-spacing: 0.18em;
    color: #b6432c;
  }

  .section-head h2 {
    border: none;
    margin: 0;
    flex: 1;
  }

  .section-head .aside {
    font-family: 'JetBrains Mono', monospace;
    font-size: 0.62rem;
    letter-spacing: 0.14em;
    text-transform: uppercase;
    color: #8e8b84;
  }

  /* Grid Layouts */
  .grid-2 {
    display: grid;
    grid-template-columns: 1.1fr 0.9fr;
    gap: 24px;
    align-items: center;
  }

  .grid-2-top {
    display: grid;
    grid-template-columns: 1fr 1fr;
    gap: 18px;
    align-items: start;
  }

  .grid-3 {
    display: grid;
    grid-template-columns: 1fr 1fr 1fr;
    gap: 14px;
  }

  /* Editorial Cards */
  .ed-card {
    background: #ffffff;
    border: 1px solid rgba(16, 16, 17, 0.14);
    border-radius: 2px;
    padding: 14px 16px;
    box-shadow: 0 2px 8px rgba(16, 16, 17, 0.03);
  }

  section.on-dark .ed-card {
    background: rgba(244, 241, 234, 0.05);
    border-color: rgba(244, 241, 234, 0.14);
    box-shadow: none;
  }

  .ed-card-highlight {
    background: #101011;
    color: #f4f1ea;
    border: 1px solid #101011;
    border-radius: 2px;
    padding: 14px 16px;
  }

  section.on-dark .ed-card-highlight {
    background: #f4f1ea;
    color: #101011;
    border-color: #f4f1ea;
  }

  .metric-value {
    font-family: 'Bodoni Moda', Didot, serif;
    font-weight: 500;
    font-size: 2.2rem;
    line-height: 1;
    color: #101011;
    margin-bottom: 4px;
  }

  section.on-dark .metric-value {
    color: #f4f1ea;
  }

  .metric-value.is-vermilion {
    color: #b6432c;
  }

  .metric-label {
    font-family: 'JetBrains Mono', monospace;
    font-size: 0.62rem;
    letter-spacing: 0.12em;
    text-transform: uppercase;
    color: #8e8b84;
    margin-bottom: 4px;
  }

  .editorial-img {
    width: 100%;
    height: 340px;
    object-fit: cover;
    border-radius: 2px;
    border: 1px solid rgba(16, 16, 17, 0.14);
  }

  section.on-dark .editorial-img {
    border-color: rgba(244, 241, 234, 0.14);
  }

  .editorial-img-sm {
    width: 100%;
    height: 140px;
    object-fit: cover;
    border-radius: 2px;
  }

  footer {
    font-family: 'JetBrains Mono', monospace;
    font-size: 0.6rem;
    color: #8e8b84;
    letter-spacing: 0.12em;
    text-transform: uppercase;
  }
---

<!-- _class: on-dark -->
<!-- _paginate: false -->

<div class="grid-2" style="margin-top: auto; margin-bottom: auto;">
  <div>
    <div class="kicker">TotalLook — Fashion Intelligence</div>
    <h1>The mirror<br><em>that thinks.</em></h1>
    <p style="font-size: 0.9rem; margin-top: 10px; margin-bottom: 20px; color: rgba(244, 241, 234, 0.8);">
      An agent-native fashion recommendation engine. Facial colour analysis, inclusive fit, and hyper-realistic virtual try-on — composed by AI, delivered to any store over a single protocol.
    </p>
    <div style="font-family: 'JetBrains Mono', monospace; font-size: 0.68rem; letter-spacing: 0.14em; text-transform: uppercase; color: rgba(244, 241, 234, 0.55);">
      Founder: <strong style="color: #f4f1ea;">Enrique Meza C.</strong> &nbsp;✦&nbsp; Pre-Seed Raise: <strong style="color: #f4f1ea;">$1,000,000 MXN</strong>
    </div>
  </div>
  <div>
    <img src="https://images.unsplash.com/photo-1483985988355-763728e1935b?w=1000&q=80" class="editorial-img" alt="TotalLook Hero Editorial">
  </div>
</div>

---

<div class="section-head">
  <span class="idx">§ 01</span>
  <h2>The Problem</h2>
  <span class="aside">Retail Friction & Reverse Logistics</span>
</div>

<div class="grid-2-top">
  <div>
    <h3 style="font-family: 'Bodoni Moda', serif; font-size: 1.5rem; font-weight: 500; line-height: 1.1; margin-bottom: 10px;">
      Buying Clothes Online Is Still a Gamble
    </h3>
    <p style="margin-bottom: 14px;">
      E-commerce suffers from a massive structural flaw: consumers buy without knowing if a garment physically flatters their skin undertone or fits their anatomy.
    </p>
    
    <div class="ed-card-highlight">
      <div class="kicker" style="color: #b6432c; margin-bottom: 4px;">The Invisible Profit Killer</div>
      <p style="font-size: 0.8rem; color: #f4f1ea; margin: 0;">
        Returns destroy <strong>20% to 40%</strong> of a garment's gross list price. In Mexico & LatAm, the #1 reason is: <em>"The size or fit did not match my body."</em>
      </p>
    </div>
  </div>

  <div class="grid-2-top" style="gap: 10px;">
    <div class="ed-card">
      <div class="metric-value is-vermilion">25%-46%</div>
      <div class="metric-label">Fashion Return Rate</div>
      <p style="font-size: 0.72rem; color: #6b6b73; margin: 0;">Spikes up to 60% during peak promotional periods.</p>
    </div>
    <div class="ed-card">
      <div class="metric-value">$300 MXN</div>
      <div class="metric-label">Cost per Returned Package</div>
      <p style="font-size: 0.72rem; color: #6b6b73; margin: 0;">Direct reverse logistics cost (€15 / shipment).</p>
    </div>
    <div class="ed-card">
      <div class="metric-value">63%</div>
      <div class="metric-label">Bracketing Incidence</div>
      <p style="font-size: 0.72rem; color: #6b6b73; margin: 0;">Shoppers buying multiple sizes with intent to return.</p>
    </div>
    <div class="ed-card">
      <div class="metric-value">70%</div>
      <div class="metric-label">Customer Churn</div>
      <p style="font-size: 0.72rem; color: #6b6b73; margin: 0;">Shoppers who abandon a brand after a bad return.</p>
    </div>
  </div>
</div>

---

<!-- _class: on-dark -->

<div class="section-head">
  <span class="idx">§ 02</span>
  <h2>The Solution & Thesis</h2>
  <span class="aside">Biological Reason vs Visual Guesswork</span>
</div>

<div class="grid-2">
  <div>
    <img src="https://images.unsplash.com/photo-1490481651871-ab68de25d43d?w=1000&q=80" class="editorial-img" alt="Fashion Solution">
  </div>
  <div>
    <h3 style="font-family: 'Bodoni Moda', serif; font-size: 1.6rem; font-weight: 500; line-height: 1.1; margin-bottom: 10px;">
      Colour, Measured.<br>Fit, Proven.
    </h3>
    <p style="margin-bottom: 12px;">
      Traditional Virtual Try-On (VTO) merely superimposes graphics over pixels. <strong>TotalLook replaces the guess with a reason</strong>: we explain biologically <em>why</em> a specific colour and cut flatter the user's natural undertone.
    </p>

    <div class="ed-card">
      <ul style="padding-left: 14px; margin: 0; font-size: 0.78rem; color: rgba(244, 241, 234, 0.85);">
        <li style="margin-bottom: 5px;"><strong>Eliminates Friction:</strong> Converts online doubt into immediate purchase certainty.</li>
        <li style="margin-bottom: 5px;"><strong>Cuts Return Costs:</strong> Solves sizing and colour mismatch at the algorithmic source.</li>
        <li><strong>Protects Retail EBITDA:</strong> Multi-tenant SaaS infrastructure integrated in minutes.</li>
      </ul>
    </div>
  </div>
</div>

---

<div class="section-head">
  <span class="idx">§ 03</span>
  <h2>How It Works</h2>
  <span class="aside">The 4-Agent Pipeline</span>
</div>

<div class="grid-2-top" style="gap: 10px; margin-top: 4px;">
  <div class="ed-card">
    <div class="metric-label" style="color: #b6432c;">AGENT N°01</div>
    <h3>SkinDiagnosticAgent</h3>
    <p style="font-size: 0.76rem; color: #6b6b73; margin: 0;">
      Extracts facial colour via <code>CIE L*a*b*</code> science. Calculates skin depth (<code>ITA°</code>), undertone (<em>warm/cool/neutral</em>), and seasonal palette.
    </p>
  </div>
  <div class="ed-card">
    <div class="metric-label" style="color: #b6432c;">AGENT N°02</div>
    <h3>InclusivityGuardAgent</h3>
    <p style="font-size: 0.76rem; color: #6b6b73; margin: 0;">
      <strong>100% deterministic filter</strong>. Filters candidate garments by actual physical body measurements and adaptive needs — never by nominal size.
    </p>
  </div>
  <div class="ed-card">
    <div class="metric-label" style="color: #b6432c;">AGENT N°03</div>
    <h3>LLM & Vector Memory</h3>
    <p style="font-size: 0.76rem; color: #6b6b73; margin: 0;">
      Selects optimal SKU from retailer catalog by cross-referencing palette, silhouette, and vector brand memory (<code>pgvector</code>).
    </p>
  </div>
  <div class="ed-card">
    <div class="metric-label" style="color: #b6432c;">AGENT N°04</div>
    <h3>StylingVTO & Rationale</h3>
    <p style="font-size: 0.76rem; color: #6b6b73; margin: 0;">
      Renders hyper-realistic apparel try-on via YouCam S2S API with a <code>fit_confidence</code> score and natural-language biological justification.
    </p>
  </div>
</div>

<div class="ed-card-highlight" style="margin-top: 10px; padding: 8px 14px;">
  <div style="font-family: 'JetBrains Mono', monospace; font-size: 0.68rem; letter-spacing: 0.06em; color: #f4f1ea;">
    [Selfie + Body Photo] ➔ Color Analysis ➔ Inclusivity Filter ➔ LLM Selection ➔ Try-On Render ➔ A2A JSON Response
  </div>
</div>

---

<!-- _class: on-dark -->

<div class="section-head">
  <span class="idx">§ 04</span>
  <h2>Technical Differentiator</h2>
  <span class="aside">Real Science, Deterministic Resilience & Memory</span>
</div>

<div class="grid-2-top">
  <div>
    <h3 style="font-family: 'Bodoni Moda', serif; font-size: 1.5rem; font-weight: 500; line-height: 1.1; margin-bottom: 10px;">
      Scientific Precision & Operational Immunity
    </h3>
    <p style="font-size: 0.8rem; margin-bottom: 12px;">
      TotalLook is not an LLM wrapper. It bridges mathematical color science, deterministic safety logic, and long-term vector memory.
    </p>
    
    <div class="ed-card">
      <div class="metric-label" style="color: #e6c896;">RESILIENCE BY DESIGN</div>
      <h3>100% Deterministic Fallbacks</h3>
      <p style="font-size: 0.76rem; color: rgba(244, 241, 234, 0.75); margin: 0;">
        If the LLM experiences latency or API failure, the pipeline activates an automatic deterministic fallback loop. <strong>The flow never breaks</strong> and the retailer always receives a valid look.
      </p>
    </div>
  </div>

  <div>
    <img src="https://images.unsplash.com/photo-1512496015851-a90fb38ba796?w=800&q=80" class="editorial-img-sm" style="margin-bottom: 10px;" alt="Color Theory">
    <div class="ed-card">
      <div class="metric-label" style="color: #e6c896;">SEMANTIC MEMORY</div>
      <h3>Vector Brand Intelligence (pgvector)</h3>
      <p style="font-size: 0.76rem; color: rgba(244, 241, 234, 0.75); margin: 0;">
        Through <code>StyleDreamingJob</code>, the system analyzes multi-consumer interaction patterns, persisting 1536-dim embeddings so the brand learns from every recommendation.
      </p>
    </div>
  </div>
</div>

---

<div class="section-head">
  <span class="idx">§ 05</span>
  <h2>Inclusivity by Design</h2>
  <span class="aside">Real Body Measurements vs Nominal Sizing</span>
</div>

<div class="grid-2">
  <div>
    <h3 style="font-family: 'Bodoni Moda', serif; font-size: 1.6rem; font-weight: 500; line-height: 1.1; margin-bottom: 10px;">
      Fit by Body, Not by Label
    </h3>
    <p style="margin-bottom: 12px;">
      Nominal sizes (S, M, L, XL) carry massive discrepancies between manufacturers, causing over 63% of consumer returns. TotalLook discards nominal labels entirely.
    </p>

    <div class="ed-card-highlight">
      <div class="metric-label" style="color: #b6432c; margin-bottom: 4px;">DETERMINISTIC INCLUSIVITY GUARD</div>
      <ul style="padding-left: 14px; margin: 0; font-size: 0.78rem; color: #f4f1ea;">
        <li style="margin-bottom: 4px;">Evaluates exact bust, waist, and hip dimensions against garment technical specs.</li>
        <li style="margin-bottom: 4px;">Guarantees <code>adaptive_friendly</code> garments for consumers with specific accessibility needs.</li>
        <li>Zero LLM hallucination: 100% rule-based physical verification.</li>
      </ul>
    </div>
  </div>

  <div>
    <img src="https://images.unsplash.com/photo-1487412720507-e7ab37603c6f?w=1000&q=80" class="editorial-img" alt="Inclusive Fashion">
  </div>
</div>

---

<!-- _class: on-dark -->

<div class="section-head">
  <span class="idx">§ 06</span>
  <h2>For Stores</h2>
  <span class="aside">A2A Protocol & GTM Strategy</span>
</div>

<div class="grid-2-top">
  <div>
    <h3 style="font-family: 'Bodoni Moda', serif; font-size: 1.5rem; font-weight: 500; line-height: 1.1; margin-bottom: 8px;">
      Onboard in <em>two requests.</em>
    </h3>
    <p style="font-size: 0.8rem; margin-bottom: 10px;">
      TotalLook is agent-native. Any store self-registers, pushes its catalogue, and calls face-less try-on — metered per plan, served over the A2A protocol. No SDK, no face required.
    </p>

    <div class="ed-card">
      <div class="metric-label" style="color: #e6c896;">GO-TO-MARKET MOTION</div>
      <p style="font-size: 0.75rem; color: rgba(244, 241, 234, 0.85); margin-bottom: 4px;">
        • <strong>Phase 1 (Free ROI Pilot):</strong> 30-60 day trial with regional department stores (50-100 SKUs) proving A/B return reduction.
      </p>
      <p style="font-size: 0.75rem; color: rgba(244, 241, 234, 0.85); margin: 0;">
        • <strong>Phase 2 (SaaS Subscription):</strong> Monthly base tier + volume-based metered API usage.
      </p>
    </div>
  </div>

  <div>
    <div style="background: #000000; border: 1px solid rgba(244, 241, 234, 0.2); border-radius: 2px; padding: 12px; font-family: 'JetBrains Mono', monospace; font-size: 0.62rem; color: #f4f1ea;">
      <div style="color: #8e8b84; margin-bottom: 4px;">// 1. Self-Service Brand Onboarding</div>
      <div style="color: #e6c896;">curl -X POST $HOST/api/v1/a2a/register \</div>
      <div style="color: rgba(244,241,234,0.6); padding-left: 8px;">-H "Content-Type: application/json" \</div>
      <div style="color: rgba(244,241,234,0.6); padding-left: 8px;">-d '{"name":"Zara Chic"}'</div>
      <div style="color: #7bd88f; margin: 6px 0;"># ➔ { "a2a_key": "key_zara_demo_123" }</div>
      
      <div style="color: #8e8b84; margin-bottom: 4px;">// 2. Invoke Try-On Pipeline</div>
      <div style="color: #e6c896;">curl -X POST $HOST/api/v1/a2a/invoke \</div>
      <div style="color: rgba(244,241,234,0.6); padding-left: 8px;">-H "X-A2A-Key: key_zara_demo_123" \</div>
      <div style="color: rgba(244,241,234,0.6); padding-left: 8px;">-d '{"selfie_url":"...", "body_photo_url":"..."}'</div>
      <div style="color: #7bd88f; margin-top: 6px;"># ➔ { "vto_image_url": "...", "fit_confidence": 0.83 }</div>
    </div>
  </div>
</div>

---

<div class="section-head">
  <span class="idx">§ 07</span>
  <h2>Technical Traction</h2>
  <span class="aside">Pipeline Immunity & Proof of Concept</span>
</div>

<div class="grid-2-top">
  <div>
    <h3 style="font-family: 'Bodoni Moda', serif; font-size: 1.5rem; font-weight: 500; line-height: 1.1; margin-bottom: 10px;">
      End-to-End Pipeline Immunity
    </h3>
    <p style="margin-bottom: 12px;">
      At Pre-Seed, we present our current status as a validated <strong>architectural proof-of-concept</strong> and zero-failure execution milestone.
    </p>

    <div class="ed-card-highlight">
      <div class="metric-label" style="color: #b6432c; margin-bottom: 4px;">COMMERCIAL EXPLORATION</div>
      <p style="font-size: 0.78rem; color: #f4f1ea; margin: 0;">
        Active qualitative pipeline conversations with regional fashion retailers in Mexico for zero-cost pilot deployments.
      </p>
    </div>
  </div>

  <div class="grid-3" style="grid-template-columns: 1fr; gap: 8px;">
    <div class="ed-card" style="display: flex; align-items: center; justify-content: space-between;">
      <div>
        <div class="metric-value">2 Brands</div>
        <div class="metric-label">Demo Accounts Integrated (Zara Chic, Velvet & Co).</div>
      </div>
    </div>
    <div class="ed-card" style="display: flex; align-items: center; justify-content: space-between;">
      <div>
        <div class="metric-value is-vermilion">83% Avg Fit</div>
        <div class="metric-label">Proven Pipeline Match Confidence.</div>
      </div>
    </div>
    <div class="ed-card" style="display: flex; align-items: center; justify-content: space-between;">
      <div>
        <div class="metric-value">9 Garments</div>
        <div class="metric-label">End-to-End Catalog Validation.</div>
      </div>
    </div>
  </div>
</div>

---

<!-- _class: on-dark -->

<div class="section-head">
  <span class="idx">§ 08</span>
  <h2>Market Opportunity</h2>
  <span class="aside">Mexico & LatAm — Hi Ventures Fit</span>
</div>

<div class="grid-2-top">
  <div>
    <h3 style="font-family: 'Bodoni Moda', serif; font-size: 1.5rem; font-weight: 500; line-height: 1.1; margin-bottom: 8px;">
      Solving Reverse Logistics in LatAm
    </h3>
    <p style="font-size: 0.78rem; margin-bottom: 6px;">
      <strong>Mexico E-Commerce (2025):</strong> $941,000M MXN (~$55.3B USD) growing at <strong>19.2% YoY</strong> (8th fastest globally).
    </p>
    <p style="font-size: 0.78rem; margin-bottom: 6px;">
      <strong>Fashion Is #1 Category:</strong> 30.1% total share (~$16.37B USD) with 62% active online buyers. 79% mobile shoppers.
    </p>
    <p style="font-size: 0.78rem; margin: 0;">
      <strong>LatAm Fashion Market:</strong> $69.6B USD regional market opportunity.
    </p>
  </div>

  <div>
    <div class="ed-card" style="background: rgba(244,241,234,0.08); border-color: rgba(244,241,234,0.2);">
      <div class="metric-label" style="color: #e6c896; margin-bottom: 4px;">RETAILER ROI CASE ($100M MXN BRAND)</div>
      <p style="font-size: 0.75rem; color: rgba(244,241,234,0.85); margin-bottom: 4px;">
        • <strong>Current Returns (25%):</strong> $25M MXN returned goods. Reverse logistics destroys <strong>$5M - $10M MXN</strong> in gross margin.
      </p>
      <p style="font-size: 0.75rem; color: rgba(244,241,234,0.85); margin: 0;">
        • <strong>TotalLook Impact (30% return drop):</strong> Generates <strong>$1.5M to $3.0M MXN net savings</strong> per year, boosting EBITDA immediately.
      </p>
    </div>
    <img src="https://images.unsplash.com/photo-1441986300917-64674bd600d8?w=800&q=80" class="editorial-img-sm" style="margin-top: 8px;" alt="Retail Store">
  </div>
</div>

---

<div class="section-head">
  <span class="idx">§ 09</span>
  <h2>The Team</h2>
  <span class="aside">Engineered by Retail & AI Specialists</span>
</div>

<div class="grid-2">
  <div>
    <div class="metric-label" style="color: #b6432c;">FOUNDER & LEAD ARCHITECT</div>
    <h3 style="font-family: 'Bodoni Moda', serif; font-size: 1.8rem; font-weight: 500; margin-bottom: 4px;">Enrique Meza C.</h3>
    <p style="font-family: 'JetBrains Mono', monospace; font-size: 0.7rem; color: #b6432c; text-transform: uppercase; margin-bottom: 10px;">
      Founder & Lead Systems Architect
    </p>
    <p style="font-size: 0.8rem; line-height: 1.45;">
      Full-stack systems engineer and AI specialist. Designed and built the entire <strong>TotalLook Engine</strong>, vendored <code>agentkit-rails</code> agentic pipeline, <code>ruby-a2a</code> protocol layer, and Perfect Corp YouCam integration.
    </p>
  </div>

  <div>
    <div class="ed-card-highlight">
      <div class="metric-label" style="color: #b6432c; margin-bottom: 6px;">WHY US?</div>
      <ul style="padding-left: 14px; margin: 0; font-size: 0.78rem; color: #f4f1ea;">
        <li style="margin-bottom: 6px;"><strong>Proven Execution:</strong> Built a complete multi-agent production engine from scratch.</li>
        <li style="margin-bottom: 6px;"><strong>Retail-First Vision:</strong> We don't build D2C fashion brands; we build B2B infrastructure software.</li>
        <li><strong>Capital Efficiency:</strong> Lean engineering mindset focused on rapid pilot conversion.</li>
      </ul>
    </div>
  </div>
</div>

---

<!-- _class: on-dark -->

<div class="section-head">
  <span class="idx">§ 10</span>
  <h2>The Pre-Seed Round</h2>
  <span class="aside">Levantamiento de Capital</span>
</div>

<div class="grid-2-top">
  <div>
    <div class="metric-label" style="color: #e6c896;">PRE-SEED CAPITAL RAISE</div>
    <h3 style="font-family: 'Bodoni Moda', serif; font-size: 1.9rem; font-weight: 500; margin-bottom: 6px;">$1,000,000 MXN</h3>
    <p style="font-size: 0.78rem; margin-bottom: 10px;">
      Funding allocation designed to cover pilot infrastructure compute and convert regional retailers to recurring SaaS subscribers.
    </p>

    <div class="ed-card" style="background: rgba(244,241,234,0.08); border-color: rgba(244,241,234,0.2);">
      <div class="metric-label" style="color: #e6c896; margin-bottom: 4px;">12-MONTH MILESTONES</div>
      <ul style="padding-left: 14px; margin: 0; font-size: 0.75rem; color: rgba(244,241,234,0.85);">
        <li style="margin-bottom: 4px;">Activate <strong>5 regional brand pilots</strong> in Mexico.</li>
        <li style="margin-bottom: 4px;">Audit <strong>25%-30% reduction</strong> in return rates.</li>
        <li>Convert <strong>60%+ to recurring SaaS</strong> subscriptions.</li>
      </ul>
    </div>
  </div>

  <div class="ed-card">
    <div class="metric-label" style="color: #e6c896; margin-bottom: 8px;">USE OF FUNDS BREAKDOWN</div>
    <div style="margin-bottom: 8px;">
      <div style="display: flex; justify-content: space-between; font-size: 0.78rem; font-weight: 600;">
        <span>40% Platform & API Compute</span>
        <span style="color: #e6c896;">$400,000 MXN</span>
      </div>
      <div style="font-size: 0.68rem; color: rgba(244,241,234,0.6);">YouCam & LLM API tokens for free pilots</div>
    </div>
    <div style="margin-bottom: 8px;">
      <div style="display: flex; justify-content: space-between; font-size: 0.78rem; font-weight: 600;">
        <span>30% B2B Sales & GTM</span>
        <span style="color: #e6c896;">$300,000 MXN</span>
      </div>
      <div style="font-size: 0.68rem; color: rgba(244,241,234,0.6);">Brand acquisition & pilot conversion</div>
    </div>
    <div style="margin-bottom: 8px;">
      <div style="display: flex; justify-content: space-between; font-size: 0.78rem; font-weight: 600;">
        <span>20% Core Engineering</span>
        <span style="color: #e6c896;">$200,000 MXN</span>
      </div>
      <div style="font-size: 0.68rem; color: rgba(244,241,234,0.6);">Core platform engineering</div>
    </div>
    <div>
      <div style="display: flex; justify-content: space-between; font-size: 0.78rem; font-weight: 600;">
        <span>10% A2A Connectors</span>
        <span style="color: #e6c896;">$100,000 MXN</span>
      </div>
      <div style="font-size: 0.68rem; color: rgba(244,241,234,0.6);">Shopify, VTEX & Magento plugins</div>
    </div>
  </div>
</div>
