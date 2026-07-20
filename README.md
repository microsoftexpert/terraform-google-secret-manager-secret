# ☁️ Google Cloud **Secret Manager Secret** Terraform Module

> Creates a single Secret Manager secret (`google_secret_manager_secret`) and, optionally, one
> managed secret version (`google_secret_manager_secret_version`). Targets `hashicorp/google ~> 7.0`,
> Terraform `>= 1.12.0`. **This module never outputs the secret payload, under any circumstance.**

![Terraform](https://img.shields.io/badge/Terraform-%3E%3D1.12.0-7B42BC?logo=terraform&logoColor=white)
![Google Provider](https://img.shields.io/badge/google-~%3E7.0-4285F4?logo=googlecloud&logoColor=white)
![Module Version](https://img.shields.io/badge/module-v1.0.0-1F6FEB)
![Module Type](https://img.shields.io/badge/type-standalone-8957E5)
![Resources](https://img.shields.io/badge/resources-2-2E7D32)
![Posture](https://img.shields.io/badge/posture-plan--only-174EA6)

---

## 🧩 Overview

- 🔑 Creates one `google_secret_manager_secret` — the logical Secret Manager secret container
 (replication policy, labels, annotations, expiry, rotation schedule).
- 🧬 Optionally creates exactly one `google_secret_manager_secret_version` when the caller sets
 `create_secret_version = true` and supplies `secret_data` — never an empty/placeholder version.
- 🚫 **Never emits the secret payload as an output, under any circumstance — not even
 `sensitive = true`.** Every output is metadata only: the secret's `id`/`name`, and, conditionally,
 the created version's `id`/`name`/`version` number.
- 🌎 Supports both `auto` (house default) and `user_managed` replication, each with optional
 per-replica CMEK via a `terraform-google-kms-keyring` crypto key id.
- 🔁 Supports an optional rotation schedule (`rotation_period` + `next_rotation_time`) paired with
 the `topics` Pub/Sub notification list the provider requires alongside it.
- 🛡️ `deletion_protection = true` by default, matching this module suite's secure-by-default table.

> 💡 **Why it matters:** a secret's *metadata* (who can read it, how it's replicated, when it
> rotates) is exactly the kind of configuration Terraform should own — the payload itself never
> should be. This module draws that line deliberately and enforces it in code, not just in
> documentation.

---

## ❤️ Support this project

If these Terraform modules have been helpful to you or your organization, I'd appreciate your support in any of the following ways:

- ⭐ **Star this repository** to help others discover this Terraform module.
- 🤝 **Connect with me on LinkedIn:** [linkedin.com/in/microsoftexpert](https://www.linkedin.com/in/microsoftexpert)
- ☕ **Buy me a coffee:** [buymeacoffee.com/microsoftexpert](https://buymeacoffee.com/microsoftexpert)

Whether it's a star, a professional connection, or a coffee, every gesture helps keep these modules actively maintained and continually improving. Thank you for being part of the community!

---

## 🗺️ Where this fits

```mermaid
flowchart LR
 classDef thisModule fill:#4285F4,stroke:#174EA6,color:#ffffff,stroke-width:2px;
 classDef keystoneSibling fill:#174EA6,stroke:#174EA6,color:#ffffff,stroke-width:2px;
 classDef neutral fill:#F1F3F4,stroke:#9AA0A6,color:#202124,stroke-width:1px;

 PS["terraform-google-project-services"]:::neutral
 KMS["terraform-google-kms-keyring"]:::neutral
 SEC["terraform-google-secret-manager-secret"]:::thisModule
 RUN["terraform-google-cloud-run-service"]:::keystoneSibling

 PS -- "enables secretmanager.googleapis.com" --> SEC
 KMS -. "crypto_key_ids (optional CMEK opt-in)".-> SEC
 SEC -- "id (secret reference, resolved by IAM at runtime)" --> RUN
```

`terraform-google-project-services` (neutral) must have already enabled `secretmanager.googleapis.com`
before this module applies. `terraform-google-kms-keyring` is an **optional** inbound edge — only relevant
when a caller opts into `customer_managed_encryption` on either replication strategy, feeding a
`crypto_key_ids["<name>"]` value into this module's `replication` input. `terraform-google-cloud-run-service`
(the target sibling this module's `id` output ultimately feeds) references the secret **by id
only** — Cloud Run resolves the actual payload at runtime via IAM against the live Secret Manager
API, never through a value Terraform passes through this module.

---

## 🧬 What this builds

```mermaid
flowchart TD
 classDef thisModule fill:#4285F4,stroke:#174EA6,color:#ffffff,stroke-width:2px;
 classDef neutral fill:#F1F3F4,stroke:#9AA0A6,color:#202124,stroke-width:1px;
 classDef conditional fill:#4285F4,stroke:#174EA6,color:#ffffff,stroke-width:2px,stroke-dasharray: 5 5;

 IN["Inputs: secret_id, replication, labels,<br/>annotations, expire_time / ttl, rotation,<br/>topics, deletion_protection, timeouts,<br/>create_secret_version, secret_data (sensitive)"]:::neutral
 SEC["google_secret_manager_secret.this"]:::thisModule
 VER["google_secret_manager_secret_version.this<br/>(conditional — only if create_secret_version = true)"]:::conditional
 OUT["Outputs: id, name,<br/>secret_version_id / name / number<br/>(never secret_data)"]:::neutral

 IN -- "var.*" --> SEC
 SEC -- "secret = google_secret_manager_secret.this.id" --> VER
 SEC -- "id, name" --> OUT
 VER -- "id, name, version" --> OUT
```

**Resource inventory**: `google_secret_manager_secret.this` (always created) and
`google_secret_manager_secret_version.this` (created 0 or 1 times, `for_each`-gated on a
single-element set — never `count`, per this module suite's main.tf convention). No other resources.

---

## ✅ Provider / Versions

| Requirement | Value |
|---|---|
| Terraform | `>= 1.12.0` |
| `hashicorp/google` provider | `~> 7.0` |
| Provider block | None — the caller configures `google` (project, region/zone, auth) |

**Schema notes that bite** (verified against `hashicorp/google` v7.39.0's live provider schema,
providerDocID `12684133` / `12684135`):

- `replication` is **required** and **force-new for the entire block** — GCP does not support
 changing a secret's replication policy in place. Moving `auto` → `user_managed`, or changing
 `user_managed` replica locations, destroys and recreates the secret (and any version it holds).
- `rotation` and `topics` are a **matched pair enforced by the provider schema itself**, not just
 documentation — `terraform validate`/`plan` rejects a `rotation` block with no `topics` configured
 (`"rotation": all of `rotation,topics` must be specified`), confirmed directly against this
 module during authoring. This module's own `variable "rotation"` validation surfaces the same
 requirement earlier, with a clearer message.
- `expire_time` and `ttl` are **mutually exclusive** — supplying both is rejected.
- `secret_data` on `google_secret_manager_secret_version` is **force-new** — changing it destroys
 and recreates the version. The provider docs recommend a `lifecycle { create_before_destroy = true }`
 block in the calling composition if a gapless rotation matters.
- `google_secret_manager_secret` has **no distinct `self_link`** — `id` and `name` share the same
 format (`projects/{{project}}/secrets/{{secret_id}}`); see Architecture Notes.
- Both `google_secret_manager_secret` and `google_secret_manager_secret_version` support all three
 `create`/`update`/`delete` timeouts (20 minutes default each) — verified independently for both
 resources rather than assumed identical (see `timeouts` vs. `secret_version_timeouts`).

---

## 🔑 Required IAM Roles

- `roles/secretmanager.admin` on the target project — create, update, and delete secrets and secret
 versions. No broader project-level role is required by this module alone.

---

## ☁️ GCP Prerequisites

- `secretmanager.googleapis.com` enabled on the target project (via `terraform-google-project-services`,
 applied before this module).
- A caller opting into `customer_managed_encryption` (on either replication strategy) must
 independently grant `roles/cloudkms.cryptoKeyEncrypterDecrypter` on the referenced crypto key to
 the Secret Manager Service Agent
 (`service-<PROJECT_NUMBER>@gcp-sa-secretmanager.iam.gserviceaccount.com`) **before** this module's
 `apply` — this module does not, and cannot, grant that binding itself.
- A caller setting `topics` (required whenever `rotation` is set) must independently grant
 `roles/pubsub.publisher` on each referenced topic to the same Secret Manager Service Agent.
- IAM propagation lag: a KMS or Pub/Sub grant made in the same `apply` can take up to ~60 seconds to
 propagate — see Troubleshooting.

---

## 📁 Module Structure

```
terraform-google-secret-manager-secret/
├── providers.tf # required_providers (hashicorp/google ~> 7.0) + required_version — no provider {} block
├── variables.tf # secret_id, replication, labels, annotations, expire_time/ttl, rotation, topics,
│ # deletion_protection, timeouts, create_secret_version, secret_data (sensitive),
│ # secret_version_timeouts
├── main.tf # google_secret_manager_secret.this + conditional google_secret_manager_secret_version.this
├── outputs.tf # id, name, secret_version_id/name/number — never secret_data
├── README.md # this file
├── SCOPE.md # lightweight cross-module contract
└── examples/ # runnable example matching the Quick Start below
```

---

## ⚙️ Quick Start

```hcl
module "app_config_secret" {
  source = "git::https://github.com/microsoftexpert/terraform-google-secret-manager-secret.git?ref=v1.0.0"

  secret_id = "app-config"
}
```

The caller's root module configures the `google` provider (project, region/zone, and authentication
via ADC, Workload Identity Federation, or a service account key supplied out-of-band) — this module
accepts none of those as variables.

---

## 🔌 Cross-Module Contract

**Consumes**

| Input | Type | Source module |
|---|---|---|
| `replication.auto.customer_managed_encryption.kms_key_name` / `replication.user_managed.replicas[*].customer_managed_encryption.kms_key_name` (optional) | `string` | `terraform-google-kms-keyring` — `crypto_key_ids["<name>"]` output |

**Emits**

| Output | Description | Consumed by |
|---|---|---|
| `id` | `projects/{{project}}/secrets/{{secret_id}}` | IAM binding modules/resources; `terraform-google-cloud-run-service` secret env var/volume mount reference |
| `name` | Fully-qualified secret resource name | Diagnostic/reference use |
| `secret_version_id` | Created version's id, or `null` | Consumers pinning to a specific version |
| `secret_version_name` | Created version's fully-qualified name, or `null` | Diagnostic/reference use |
| `secret_version_number` | Created version's version number, or `null` | Consumers pinning to a specific version |

**No row above — now or ever — exposes `secret_data` or any value derived from it.** This is
enforced in `outputs.tf` itself, not merely documented here.

---

## 📚 Example Library

<details><summary><strong>1 · Minimal call — bare secret, no version</strong></summary>

```hcl
module "app_config_secret" {
  source = "git::https://github.com/microsoftexpert/terraform-google-secret-manager-secret.git?ref=v1.0.0"

  secret_id = "app-config"
}
```

> 💡 The empty-beyond-`secret_id` call is the safe, complete path: `auto` replication, no version
> created, `deletion_protection = true`. A caller writes the actual secret value in a later, separate
> `apply` (or via `gcloud secrets versions add` / a CI pipeline step) rather than through this call.
</details>

<details><summary><strong>2 · Secret with an immediately-supplied version</strong></summary>

```hcl
module "orders_db_password" {
  source = "git::https://github.com/microsoftexpert/terraform-google-secret-manager-secret.git?ref=v1.0.0"

  secret_id = "orders-db-password"

  create_secret_version = true
  secret_data           = var.orders_db_password
}
```

> ⚠️ `secret_data` must come from a secrets pipeline or CI secret store (e.g. a `TF_VAR_orders_db_password`
> injected by CI, or a `-var-file` kept out of version control) — never a literal value committed to
> source. This module declares it `sensitive = true` and never outputs it, but the caller's own
> supply chain for the value is still the caller's responsibility.
</details>

<details><summary><strong>3 · Explicit automatic replication</strong></summary>

```hcl
module "explicit_auto_secret" {
  source = "git::https://github.com/microsoftexpert/terraform-google-secret-manager-secret.git?ref=v1.0.0"

  secret_id = "explicit-auto-replication"

  replication = {
    auto = {}
  }
}
```

> ℹ️ Identical to the default (Example 1) — shown explicitly for a composition that prefers to state
> its replication intent rather than rely on the module default.
</details>

<details><summary><strong>4 · User-managed replication (data-residency opt-in)</strong></summary>

```hcl
module "eu_residency_secret" {
  source = "git::https://github.com/microsoftexpert/terraform-google-secret-manager-secret.git?ref=v1.0.0"

  secret_id = "eu-customer-data-key"

  replication = {
    user_managed = {
      replicas = [
        { location = "europe-west1" },
        { location = "europe-west4" },
      ]
    }
  }
}
```

> 💡 `user_managed` is the explicit, caller-driven opt-in for a data-residency requirement — the
> house default remains `auto` (Example 1) for callers with no such requirement.
</details>

<details><summary><strong>5 · User-managed replica with per-replica CMEK</strong></summary>

```hcl
module "cmek_residency_secret" {
  source = "git::https://github.com/microsoftexpert/terraform-google-secret-manager-secret.git?ref=v1.0.0"

  secret_id = "eu-cmek-secret"

  replication = {
    user_managed = {
      replicas = [
        {
          location = "europe-west1"
          customer_managed_encryption = {
            kms_key_name = module.kms_keyring.crypto_key_ids["secret-encryption-key"]
          }
        },
      ]
    }
  }
}
```

> 🔒 Requires an out-of-band `google_kms_crypto_key_iam_member` grant of
> `roles/cloudkms.cryptoKeyEncrypterDecrypter` to the Secret Manager Service Agent on the referenced
> crypto key **before** this `apply` — this module cannot grant that binding itself. See the
> mandatory end-to-end composition (Example 15) for the full wiring.
</details>

<details><summary><strong>6 · Automatic replication with CMEK</strong></summary>

```hcl
module "cmek_auto_secret" {
  source = "git::https://github.com/microsoftexpert/terraform-google-secret-manager-secret.git?ref=v1.0.0"

  secret_id = "prod-cmek-secret"

  replication = {
    auto = {
      customer_managed_encryption = {
        kms_key_name = module.kms_keyring.crypto_key_ids["secret-encryption-key"]
      }
    }
  }
}
```

> 🔒 Same out-of-band Cloud KMS IAM grant requirement as Example 5, but for the single `auto`
> replication pool rather than per user-managed replica.
</details>

<details><summary><strong>7 · Rotation schedule with the required Pub/Sub topic</strong></summary>

```hcl
module "rotating_api_key_secret" {
  source = "git::https://github.com/microsoftexpert/terraform-google-secret-manager-secret.git?ref=v1.0.0"

  secret_id = "api-key-rotating"

  rotation = {
    rotation_period    = "2592000s" # 30 days; must be 3600s-3153600000s
    next_rotation_time = "2026-08-11T00:00:00Z"
  }

  topics = [
    { name = "projects/casey-prod-workloads/topics/secret-rotation-notifications" },
  ]
}
```

> ℹ️ `topics` is required whenever `rotation` is set — the live provider schema enforces this pair,
> and this module's own `validation {}` block on `rotation` surfaces the same requirement earlier.
> The Secret Manager Service Agent needs `roles/pubsub.publisher` on the topic (out-of-band grant,
> same pattern as the CMEK examples above) for the notification to actually be delivered.
</details>

<details><summary><strong>8 · Fixed expiry via expire_time</strong></summary>

```hcl
module "temporary_migration_secret" {
  source = "git::https://github.com/microsoftexpert/terraform-google-secret-manager-secret.git?ref=v1.0.0"

  secret_id   = "short-lived-migration-token"
  expire_time = "2026-08-01T00:00:00Z"
}
```

> ℹ️ `expire_time` and `ttl` are mutually exclusive — set at most one. GCP deletes the secret at the
> given RFC3339 timestamp.
</details>

<details><summary><strong>9 · Relative expiry via ttl</strong></summary>

```hcl
module "ephemeral_build_token_secret" {
  source = "git::https://github.com/microsoftexpert/terraform-google-secret-manager-secret.git?ref=v1.0.0"

  secret_id = "ephemeral-build-token"
  ttl       = "86400s" # 24 hours from creation time
}
```
</details>

<details><summary><strong>10 · Custom labels and annotations</strong></summary>

```hcl
module "billing_export_credentials" {
  source = "git::https://github.com/microsoftexpert/terraform-google-secret-manager-secret.git?ref=v1.0.0"

  secret_id = "billing-export-credentials"

  labels = {
    environment = "prod"
    owner       = "finops-team"
  }

  annotations = {
    "managed-by"   = "terraform.casey.internal"
    "contact.team" = "finops"
  }
}
```

> ℹ️ `labels` and `annotations` are distinct: labels use the standard GCP lowercase-only
> classification format; annotations allow uppercase letters and dots and exist for tooling state.
</details>

<details><summary><strong>11 · Opting out of deletion_protection</strong></summary>

```hcl
module "scratch_integration_test_secret" {
  source = "git::https://github.com/microsoftexpert/terraform-google-secret-manager-secret.git?ref=v1.0.0"

  secret_id           = "scratch-integration-test-secret"
  deletion_protection = false
}
```

> ⚠️ `deletion_protection = true` is the secure default (this module suite's secure-by-default table). Reserve
> `false` for genuinely disposable secrets — integration test fixtures, scratch environments — never
> for a production credential.
</details>

<details><summary><strong>12 · Custom timeouts on both resources</strong></summary>

```hcl
module "slow_org_policy_secret" {
  source = "git::https://github.com/microsoftexpert/terraform-google-secret-manager-secret.git?ref=v1.0.0"

  secret_id = "slow-project-secret"

  timeouts = {
    create = "10m"
  }

  create_secret_version = true
  secret_data           = var.slow_project_secret_value
  secret_version_timeouts = {
    create = "10m"
  }
}
```

> ⚠️ `secret_data` still requires a secrets-pipeline source — never a literal value. `timeouts` and
> `secret_version_timeouts` are verified-independent schemas; both happen to support
> `create`/`update`/`delete`, but this module does not assume that symmetry without checking.
</details>

<details><summary><strong>13 · Multiple secrets via root-module for_each</strong></summary>

```hcl
locals {
  service_secrets = {
    "orders-api-key"    = "Orders API integration key"
    "inventory-api-key" = "Inventory API integration key"
  }
}

module "service_secrets" {
  source   = "git::https://github.com/microsoftexpert/terraform-google-secret-manager-secret.git?ref=v1.0.0"
  for_each = local.service_secrets

  secret_id = each.key
  labels = {
    purpose = "integration-key"
  }
}
```

> ℹ️ This module itself has no internal composite `for_each` (it is standalone — see Design intent
> for why the conditional version is a single resource, not a collection). A caller needing several
> secrets wraps the module call in a `for_each` at the composition level, as shown here.
</details>

<details><summary><strong>14 · Consuming id directly in a resource-scoped IAM binding</strong></summary>

```hcl
module "reporting_db_password" {
  source = "git::https://github.com/microsoftexpert/terraform-google-secret-manager-secret.git?ref=v1.0.0"

  secret_id = "reporting-db-password"
}

resource "google_secret_manager_secret_iam_member" "reporting_accessor" {
  secret_id = module.reporting_db_password.id
  role      = "roles/secretmanager.secretAccessor"
  member    = "serviceAccount:reporting-svc@casey-prod-workloads.iam.gserviceaccount.com"
}
```

> 💡 No dedicated Secret Manager IAM aggregation module exists yet in this catalog — consuming `id`
> directly in an inline, additive `_iam_member` resource (never an authoritative `_iam_policy`) is a
> fully valid pattern consistent with this module suite's IAM conventions.
</details>

<details><summary><strong>15 · 🏗️ End-to-end composition</strong></summary>

```hcl
module "project_services" {
  source = "git::https://github.com/microsoftexpert/terraform-google-project-services.git?ref=v1.0.0"

  # Enables secretmanager.googleapis.com and cloudkms.googleapis.com for this composition.
}

module "kms_keyring" {
  source = "git::https://github.com/microsoftexpert/terraform-google-kms-keyring.git?ref=v1.0.0"

  key_ring_name = "casey-prod-secrets-keyring"
  location      = "us-east1"

  crypto_keys = {
    "secret-encryption-key" = {
      purpose = "ENCRYPT_DECRYPT"
    }
  }

  depends_on = [module.project_services]
}

data "google_project" "current" {}

resource "google_kms_crypto_key_iam_member" "secretmanager_encrypter" {
  crypto_key_id = module.kms_keyring.crypto_key_ids["secret-encryption-key"]
  role          = "roles/cloudkms.cryptoKeyEncrypterDecrypter"
  member        = "serviceAccount:service-${data.google_project.current.number}@gcp-sa-secretmanager.iam.gserviceaccount.com"
}

module "orders_db_password" {
  source = "git::https://github.com/microsoftexpert/terraform-google-secret-manager-secret.git?ref=v1.0.0"

  secret_id = "orders-db-password"

  replication = {
    auto = {
      customer_managed_encryption = {
        kms_key_name = module.kms_keyring.crypto_key_ids["secret-encryption-key"]
      }
    }
  }

  create_secret_version = true
  secret_data           = var.orders_db_password # from a secrets pipeline / CI secret store — never a literal

  depends_on = [google_kms_crypto_key_iam_member.secretmanager_encrypter]
}
```

> 💡 This wires `terraform-google-project-services` → `terraform-google-kms-keyring` →
> (an inline, additive `google_kms_crypto_key_iam_member` grant) → `terraform-google-secret-manager-secret`
> in dependency order: APIs enabled, then the CMEK key ring/key created, then the Secret Manager
> Service Agent granted `roles/cloudkms.cryptoKeyEncrypterDecrypter` on that key, then the secret
> created with `customer_managed_encryption` referencing it. This mirrors the provider's own
> documented example for `google_secret_manager_secret` (`Secret With Automatic Cmek`).
>
> ⚠️ `secret_data` still requires a secrets-pipeline source. 🔒 The explicit `depends_on` on the IAM
> grant is deliberate and necessary — no attribute of `google_kms_crypto_key_iam_member` otherwise
> flows into `orders_db_password`, so an implicit reference cannot express this ordering; without it,
> a fresh `apply` can race the IAM grant against the secret's CMEK-encrypted creation and fail with a
> transient permission-denied error (IAM propagation can take up to ~60 seconds). See
> Troubleshooting.
</details>

---

## 📥 Inputs

| Variable | Type | Required | Default | Notes |
|---|---|---|---|---|
| `secret_id` | `string` | Yes | — | Force-new; 1-255 chars, `[a-zA-Z0-9_-]` |
| `replication` | `object({ auto, user_managed })` | No | `{ auto = {} }` | Force-new for the whole block; exactly one of `auto`/`user_managed` |
| `labels` | `map(string)` | No | `{}` | GCP label format enforced; ≤ 64 entries |
| `annotations` | `map(string)` | No | `{}` | Broader character set than labels; ≤ 16KiB aggregate (provider-enforced) |
| `expire_time` | `string` | No | `null` | Mutually exclusive with `ttl` |
| `ttl` | `string` | No | `null` | Mutually exclusive with `expire_time` |
| `rotation` | `object({ rotation_period, next_rotation_time })` | No | `null` | Requires `topics` to be non-empty |
| `topics` | `list(object({ name }))` | No | `[]` | ≤ 10 entries; required whenever `rotation` is set |
| `deletion_protection` | `bool` | No | `true` | Secure default; apply-time API guard |
| `timeouts` | `object({ create, update, delete })` | No | `null` | Secret resource only |
| `create_secret_version` | `bool` | No | `false` | Must agree with whether `secret_data` is set |
| `secret_data` | `string` | No | `null` | **Sensitive.** Never output. Force-new on the version |
| `secret_version_timeouts` | `object({ create, update, delete })` | No | `null` | Version resource only; ignored if no version created |

<details><summary><strong>Full variable schemas</strong></summary>

```hcl
variable "secret_id" {
  type = string
  # 1-255 chars, ^[a-zA-Z0-9_-]{1,255}$ enforced via validation {}
}

variable "replication" {
  type = object({
    auto = optional(object({
      customer_managed_encryption = optional(object({
        kms_key_name = string
      }))
    }))
    user_managed = optional(object({
      replicas = list(object({
        location = string
        customer_managed_encryption = optional(object({
          kms_key_name = string
        }))
      }))
    }))
  })
  default = { auto = {} }
  # Exactly one of auto/user_managed enforced via validation {}
}

variable "labels" {
  type    = map(string)
  default = {}
  # GCP label key/value format + <= 64 entries enforced via validation {}
}

variable "annotations" {
  type    = map(string)
  default = {}
  # Annotation key format enforced via validation {}
}

variable "expire_time" {
  type    = string
  default = null
  # Mutually exclusive with ttl, enforced via validation {}
}

variable "ttl" {
  type    = string
  default = null
  # Duration-string format + mutual exclusivity with expire_time enforced via validation {}
}

variable "rotation" {
  type = object({
    rotation_period    = optional(string)
    next_rotation_time = optional(string)
  })
  default = null
  # rotation_period <-> next_rotation_time pairing, duration range, and
  # non-empty var.topics requirement all enforced via validation {}
}

variable "topics" {
  type = list(object({
    name = string
  }))
  default = []
  # <= 10 entries enforced via validation {}
}

variable "deletion_protection" {
  type    = bool
  default = true
}

variable "timeouts" {
  type = object({
    create = optional(string)
    update = optional(string)
    delete = optional(string)
  })
  default = null
}

variable "create_secret_version" {
  type    = bool
  default = false
}

variable "secret_data" {
  type      = string
  default   = null
  sensitive = true
  # Must be set together with create_secret_version = true, enforced via validation {}
}

variable "secret_version_timeouts" {
  type = object({
    create = optional(string)
    update = optional(string)
    delete = optional(string)
  })
  default = null
}
```

`secret_data` is the only sensitive-bearing variable in this module. It is declared
`sensitive = true` and never referenced by any output — see outputs.tf's header comment.
</details>

---

## 🧾 Outputs

| Output | Description |
|---|---|
| `id` | `projects/{{project}}/secrets/{{secret_id}}` |
| `name` | Fully-qualified secret resource name (same format as `id` — no distinct `self_link`) |
| `secret_version_id` | Created version's id, or `null` if no version was created |
| `secret_version_name` | Created version's fully-qualified name, or `null` if no version was created |
| `secret_version_number` | Created version's version number (string), or `null` if no version was created |

> 🔒 **No row above exposes `secret_data` or the version's payload, in any form, sensitive-marked or
> otherwise.** This is a standing, enforced rule (see `outputs.tf`'s header comment) — not an
> incidental omission a future PR should "fix" by adding a payload output.

---

## 🧠 Architecture Notes

- **`replication` is force-new for the entire block.** Changing `auto` ↔ `user_managed`, or a
 `user_managed` replica's `location`, destroys and recreates the secret — and any version(s) it
 holds along with it. Treat replication as a one-time, carefully-considered decision per secret.
- **The conditional version is a single resource, not a `for_each` collection, by design.** A
 caller creating successive versions of the same secret does so through repeated `apply`s (each
 replacing the one version this module tracks) or manages additional versions outside this module
 — this module was never intended to enumerate a secret's full version history in one call.
- **The `for_each` gate reads only `var.create_secret_version`.** `var.secret_data` is
 `sensitive = true`, and Terraform forbids any sensitive-derived expression (even a `!= null`
 comparison) in a `for_each` key — the gate cannot read `var.secret_data` directly. Its own
 `validation {}` block already enforces that the two variables are set together, so gating on the
 boolean alone is equivalent and sensitivity-safe. See `main.tf`'s `locals` block comment.
- **No distinct `self_link`.** `google_secret_manager_secret` exports `id` and `name` in the same
 format (`projects/{{project}}/secrets/{{secret_id}}`) — unlike compute-family GCP resources, there
 is no separate API-URL form to emit.
- **`topics` exists in this module's variable list only because the provider requires it alongside
 `rotation`.** It was not in the original authoring prompt's explicit list; it was added after
 `terraform validate` failed with `"rotation": all of `rotation,topics` must be specified` during
 authoring — a schema-enforced requirement, not a documentation suggestion. See SCOPE.md Design
 decisions.
- **This is the one non-negotiable rule governing every change to this module: no output, anywhere,
 ever, exposes the secret payload.** `outputs.tf` carries this as an explicit header comment
 precisely so a future maintainer sees it before adding a new output block.

---

## 🧱 Design Principles

| Concern | Secure default | Opt-out (explicit) |
|---|---|---|
| Replication strategy | `auto` — a house-documented extension of this module suite's conventions; safe, zero-configuration default | Caller sets `replication.user_managed` explicitly for a data-residency requirement |
| Deletion protection | `deletion_protection = true` | Caller sets `false` explicitly (e.g. disposable test secrets) |
| Secret version creation | Never created unless the caller explicitly sets `create_secret_version = true` **and** supplies `secret_data` | Both must be set together — enforced by `validation {}` |
| `secret_data` handling | Declared `sensitive = true`; never referenced by any output | N/A — this module always treats it as secret |
| Secret payload as an output | **Never emitted, in any form, under any circumstance** | N/A — intentionally excluded from this library, matching the house pattern used for authoritative IAM policy exclusion |
| CMEK | Accepted as an optional `kms_key_name` variable; never defaulted to a specific key | Caller supplies `customer_managed_encryption.kms_key_name` from `terraform-google-kms-keyring` |
| IAM grants on the secret | Not managed by this module at all — grant access via a resource-scoped `google_secret_manager_secret_iam_member`, never an authoritative `_iam_policy` | N/A — authoritative IAM policy is intentionally excluded from this library |

---

## 🚀 Runbook

```powershell
cd terraform-google-secret-manager-secret
terraform init -backend=false
terraform validate
terraform fmt -check
```

Pin the module source to `?ref=v1.0.0` — never a branch. This library is plan-only from an
authoring session; a human applies from CI with valid Workload Identity Federation or ADC
credentials.

---

## 🧪 Testing

`terraform validate` confirms internal type/reference consistency — including the schema-enforced
`rotation`/`topics` pairing this module surfaces early via its own `validation {}` block, and the
`for_each` sensitivity constraint on the conditional version resource. `terraform fmt -check`
confirms canonical formatting. Neither can catch GCP API-level rejections (quota, org policy, CMEK
IAM propagation) — only a real `terraform plan`/`apply` against a live project, with valid
credentials, exercises those paths, and that step belongs to the consuming CI pipeline, not this
authoring session.

`validate` also cannot catch a **future regression that accidentally outputs a secret value** — a
new output block referencing `var.secret_data` or a version's `secret_data` attribute would pass
`validate` and `fmt -check` cleanly (Terraform's `sensitive = true` marking would at most add a
"(sensitive value)" redaction to CLI output, not block the plan). Any future PR touching
`outputs.tf` should include a manual, explicit review confirming no new output block derives a value
from `secret_data` — this is a house process control, not something the offline proof gate can
enforce on its own.

---

## 💬 Example Output

```
$ terraform output

id = "projects/casey-prod-workloads/secrets/orders-db-password"
name = "projects/casey-prod-workloads/secrets/orders-db-password"
secret_version_id = "projects/casey-prod-workloads/secrets/orders-db-password/versions/1"
secret_version_name = "projects/casey-prod-workloads/secrets/orders-db-password/versions/1"
secret_version_number = "1"
```

No payload value ever appears here — not a real value, and not a redacted-looking placeholder that
could be mistaken for one.

---

## 🔍 Troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| `plan` fails with `"rotation": all of `rotation,topics` must be specified` | `rotation` is set without `topics` | Supply at least one entry in `topics` alongside any `rotation` value — this module's own `validation {}` should catch this first with a clearer message |
| `plan` fails a `variable "secret_data"` validation error | `create_secret_version` and `secret_data` were not set together | Set both `create_secret_version = true` and `secret_data = <value>`, or neither |
| `plan` fails a `variable "replication"` validation error | Both `auto` and `user_managed` were set, or neither, or `user_managed.replicas` is empty | Set exactly one of `auto`/`user_managed`; if `user_managed`, include at least one replica |
| `apply` fails with a CMEK encrypt/decrypt permission-denied error | The Secret Manager Service Agent has not been granted `roles/cloudkms.cryptoKeyEncrypterDecrypter` on the referenced crypto key, or the grant has not yet propagated | Grant the role via an out-of-band `google_kms_crypto_key_iam_member` before this module's `apply`; allow up to ~60 seconds for propagation if granted in the same `apply` |
| `apply` fails to deliver rotation Pub/Sub notifications despite `rotation` and `topics` both being set | The Secret Manager Service Agent lacks `roles/pubsub.publisher` on the topic, or the grant has not yet propagated | Grant the role out-of-band on the topic; allow for IAM propagation lag |
| `destroy` fails or is refused | `deletion_protection = true` (the default) | Set `deletion_protection = false` explicitly and re-`apply` before the subsequent `destroy` — this is a GCP API-enforced guard, not a Terraform-only `lifecycle` block |
| A change to `replication` unexpectedly recreates the secret and destroys its version | `replication` is force-new for the entire block — this is expected provider behavior, not a bug | Treat replication as a one-time decision per secret; plan a migration (create a new secret, cut over consumers) rather than editing replication in place |

---

## 🔗 Related Docs

- [`google_secret_manager_secret` provider resource reference](https://registry.terraform.io/providers/hashicorp/google/latest/docs/resources/secret_manager_secret)
- [`google_secret_manager_secret_version` provider resource reference](https://registry.terraform.io/providers/hashicorp/google/latest/docs/resources/secret_manager_secret_version)
- `terraform-google-kms-keyring` (optional CMEK source, `crypto_key_ids` output)
- `terraform-google-cloud-run-service` (documented future consumer of this module's `id` output)
- `terraform-google-project-services` (must enable `secretmanager.googleapis.com` before this module applies)
- This module's [`SCOPE.md`](./SCOPE.md)
