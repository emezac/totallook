# TotalLook · migración a agentkit-rails v2

Rama: `agentkit-v2-migration`. **35 de 36 specs en verde** (el que falla ya fallaba
en `main`, ver §5).

---

## 1. Lo que se recuperó: la memoria

Este es el motivo por el que TotalLook era el piloto correcto. El initializer de
v0.1 decía:

```ruby
# Memory / RAG is OPT-IN on this platform. Vector recall adds little value for
# a stateless styling API, and every memorize! otherwise schedules a DashScope
# embedding job.
memory_enabled = ENV.fetch("AGENTKIT_MEMORY", "off").to_s.downcase == "on"
```

El diagnóstico era correcto, la palanca no: apagar `:rag` no apagaba sólo los
embeddings, apagaba **el registro entero**. `ApplicationAgent#memorize!` era un
no-op, así que cada diagnóstico de piel y cada prueba virtual desaparecían sin
dejar rastro.

En v2 guardar y vectorizar son decisiones distintas:

```ruby
config.memory.level            = :hybrid        # se guarda todo
config.memory.embedding.policy = :on_promotion  # sólo lo promovido paga vector
```

Y por agente, de forma declarativa, en lugar de sobreescribir `memorize!`:

```ruby
class SkinDiagnosticAgent < ApplicationAgent
  memory_policy embedding: :never       # auditoría, no búsqueda semántica
end

class StylingVTOAgent < ApplicationAgent
  memory_policy embedding: :on_promotion # se vuelve buscable si dreaming lo promueve
end
```

Verificado contra la base real:

```
row persisted: id=38 embedding_status=none   (en v0.1 no se guardaba nada)
keyword recall works: 1 hit(s), 0 API calls
estimator: would_embed=0/1  vs immediate=1
```

Más: dedupe por `content_hash` (las observaciones de try-on se repiten mucho),
caché de query, y un techo por tenant que **degrada a keyword en vez de lanzar
excepción**:

```ruby
config.memory.budget.embeddings_per_day = { tenant: 2_000, global: 20_000 }
config.memory.budget.on_exceeded        = :degrade
config.memory.per_tenant = ->(account) { account.plan == "starter" ? { level: :keyword } : {} }
```

## 2. Lo que se borró

| Se fue | Reemplazo |
|---|---|
| 28 líneas registrando modelos Qwen en `RubyLLM.models.all` | `config.llm.adapter = :openai_compatible` |
| `AGENTKIT_MEMORY` + override de `memorize!` | escalera de niveles + `memory_policy` por agente |
| `HITLStylistReviewService` pasando bloques a `HITLEngine.approve` | `Agentkit::HITL.on("stylist_review") { }` en el initializer |
| Cadena de 6 `rescue StandardError` en el coordinador | `TotalLookFlow` con `on_error: :continue` por nodo |
| `raw_response.to_s.strip` para leer el SKU | `Agentkit::LLM::Schema` con re-ask automático |
| `StyleDreamingJob` con concatenación manual de 100 memorias | `Agentkit::Cognition.run(:dreaming)` |
| Lista de agent cards escrita a mano en el controlador A2A | card generada desde `Agentkit::Capability` |

## 3. El pipeline como grafo

`TotalLookCoordinatorAgent` conserva su firma pública — el controlador A2A y los
specs de request no cambiaron — pero por dentro delega en `TotalLookFlow`.

La degradación graciosa era correcta en v0.1 pero **invisible**: nada registraba
qué paso se degradó ni con qué frecuencia. Ahora la tolerancia es una propiedad
del nodo, y el fallo queda registrado en el paso y en telemetría:

```ruby
step :diagnose_skin, on_error: :continue do |ctx|   # sin selfie → sigue
step :filter_candidates do |ctx|                    # esencial → corta
step :recall_precedents, on_error: :continue
step :select_garment, agent: GarmentSelectionAgent
step :try_on
step :rationale, agent: RationaleAgent
step :persist
step :escalate, if: ->(ctx) { escalate?(ctx) }
```

Lo que se gana sin escribir código extra: run persistido, timeline por paso,
coste y duración por etapa, reanudabilidad, e idempotencia por `(run_id, step_key)`.

Se extrajeron `GarmentSelectionAgent` y `RationaleAgent`: la selección con LLM
ahora es testeable, versionable (`prompt_id`) y medible por separado.

## 4. Migración de esquema

`db/migrate/*_upgrade_agentkit_to_v2.rb` actualiza **en sitio** el esquema de 0.1
en lugar de recrearlo, así que no se pierde ninguna fila:

- `agentkit_memories`: 18 columnas nuevas, `user_id` pasa a nullable (esta app
  autentica tiendas por API key: una memoria creada desde A2A no tiene humano
  detrás), `search_vector` generada + índices GIN para el modo keyword, y el
  IVFFlat se sustituye por **HNSW parcial** (`WHERE embedding IS NOT NULL`),
  porque bajo `:on_promotion` la mayoría de filas no tienen vector.
- `agentkit_agent_suggestions` → `agentkit_suggestions` + columnas v2.
- 13 tablas nuevas (runs, run_steps, decisions, events, audit_logs, traces…).
- **`agentkit_agent_logs` se vuelca a `agentkit_audit_logs`**: el historial de
  0.1 no queda huérfano.

Corrió sobre la base real: `UpgradeAgentkitToV2: migrated (0.3472s)`.

## 5. Specs

```
36 examples, 1 failure
```

El único fallo es `spec/requests/dashboard_spec.rb:8`, que espera "Aurora Atelier" en
la landing. **Verificado con `git stash` que también falla en `main`** — es
anterior a esta migración, no una regresión.

Specs que sí hubo que tocar, y por qué:

| Spec | Cambio | Motivo |
|---|---|---|
| `total_look_coordinator_agent_spec` | stubs a `GarmentSelectionAgent`/`RationaleAgent` | la selección salió del coordinador |
| idem | `Agentkit::HITL.pending` en vez de `AgentSuggestion.where` | la API cambió |
| `hitl_stylist_review_service_spec` | `Agentkit::HITL.find(id)` en vez de `suggestion.reload` | una Suggestion es un objeto de valor, no un AR vivo |
| idem | `code: :already_done` obligatorio | taxonomía cerrada de rechazo |
| `style_dreaming_job_spec` | `Memory.store` + umbral 0.95 | el adaptador fake deriva embeddings de un hash, no son semánticos |
| `skin_diagnostic` / `styling_vto` | `Memory.all(source_agent:)` | API de lectura v2 |

Specs nuevos que documentan lo ganado: degradación fashion-only cuando falla el
selfie, el pipeline registrado como run con un paso por etapa, y el override del
estilista registrado como `edited` con `edit_distance > 0` en el ledger.

## 6. Cinco bugs del kernel que sólo aparecieron integrando

Ninguno de estos lo detectaron los 164 specs del gem. Todos están corregidos en
`agentkit-rails-0.2`:

1. **Ruta del rake task**: `File.expand_path("../tasks/agentkit.rake", __dir__)`
   apuntaba a `lib/tasks/`, no a `lib/agentkit/tasks/`. `bin/rails` no arrancaba.
2. **`usage: nil` contra `NOT NULL`**: `complete_step` escribía `nil` en
   `agentkit_run_steps.usage` cuando un paso no llamaba al LLM. Sólo revienta con
   Postgres; el store en memoria lo aceptaba.
3. **El store de ActiveRecord nunca registraba los pasos en el objeto `Run`**, así
   que `run.steps` quedaba vacío y `run.step(:persist)`, `children_of` y el replay
   del fan-out devolvían nada. **Esto rompía el camino async completo con AR** —
   el store en memoria sí lo hacía y por eso los specs pasaban.
4. **Las sugerencias vivían en un Hash de proceso**: reiniciar el servidor tiraba
   las aprobaciones pendientes, y dos workers web no coincidían en qué estaba
   pendiente. Ahora hay `HITL::Stores::ActiveRecordStore` y `ActiveRecordLedger`,
   que el engine enchufa automáticamente.
5. **Trampa de Zeitwerk en `app/capabilities/`**: un archivo que sólo ejecuta
   `Capability.register` en el top level nunca se carga (y falla el eager-load en
   producción). La registración va en un método llamado desde `to_prepare` — y la
   plantilla del generador tenía el mismo defecto, ya corregido.

## 7. Pendiente

- El controlador A2A propio (`/api/v1/a2a/*`) sigue funcionando tal cual para no
  romper a las tiendas ya integradas. La card del kernel se sirve **además**, en
  `/.well-known/agent.json`. Unificar la lógica de cuota (`QuotaGuard`) con el
  presupuesto del kernel es el siguiente paso.
- El flow corre en modo síncrono (`Flow.call`) para preservar la respuesta HTTP
  inmediata del endpoint `invoke`. Pasarlo a `perform_later` + polling por
  `taskId` es una decisión de producto, no técnica.
- `config.factory.mode = :observe`: sólo acumula estadística. Subirlo a
  `:suggest` cuando haya ~60 decisiones humanas por agente.
