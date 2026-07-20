# SCOPE.md — terraform-google-secret-manager-secret

## Design intent

This module creates and manages exactly one `google_secret_manager_secret`, plus at most one
`google_secret_manager_secret_version` when the caller explicitly opts in. It is standalone by
design — a secret version is a real, independently-versioned Secret Manager object, but this
module treats it as a single conditional child rather than a `for_each`-managed collection, since a
caller creating multiple versions of the same secret over time does so through repeated `apply`s
(each replacing the one version this module tracks) or by managing additional versions outside this
module, not by listing several versions up front in one `apply`.

The house non-negotiable constraint governing every design decision below: **this module never
outputs the secret payload, under any circumstance, not even `sensitive = true`.** Every output is
metadata only — the secret's own `id`/`name`, and, conditionally, the created version's
`id`/`name`/`version` number.

## In scope

- `google_secret_manager_secret.this` (single keystone resource; standalone module — see Design
  intent for why the version below is a conditional, not a `for_each` collection).
- `google_secret_manager_secret_version.this` (conditionally created, `for_each`-gated on a
  single-element set, never `count`, when `var.create_secret_version = true` and `var.secret_data`
  is supplied).

## Out of scope / consumed by id

- IAM grants scoping who may read or manage this secret (`google_secret_manager_secret_iam_member` /
  `_iam_binding`) — owned by a dedicated Secret Manager IAM aggregation module (not yet in the Casey's
  catalog) or a resource-scoped IAM binding, which would consume this module's `id` output as the
  binding's `secret_id` target.
- The Cloud KMS IAM binding (`roles/cloudkms.cryptoKeyEncrypterDecrypter` for the Secret Manager
  Service Agent) required whenever a caller opts into `replication.auto.customer_managed_encryption`
  or a `user_managed` replica's `customer_managed_encryption` — this module accepts the
  `kms_key_name` value but does not, and cannot, grant that binding itself. See GCP Prerequisites.
- The Pub/Sub topic IAM binding (`roles/pubsub.publisher` for the Secret Manager Service Agent)
  required whenever a caller sets `var.topics` — same reasoning as the KMS binding above.
- Any crypto key creation — `terraform-google-kms-keyring` owns `google_kms_crypto_key`; this module only
  consumes a `kms_key_name` string.
- Any consumer resolving the secret's value at runtime (Cloud Run env vars/volume mounts, GKE
  Secret Store CSI driver, etc.) — those consumers reference this module's `id` and resolve the
  payload themselves via IAM at runtime; Terraform never reads the payload back out through this
  module.

## Consumes

| Input | Type | Source module |
|---|---|---|
| `replication.auto.customer_managed_encryption.kms_key_name` / `replication.user_managed.replicas[*].customer_managed_encryption.kms_key_name` (optional) | `string` | `terraform-google-kms-keyring` — `crypto_key_ids["<name>"]` output |

## 🔑 Required IAM Roles

- `roles/secretmanager.admin` on the target project — create, update, and delete secrets and secret
  versions (`secretmanager.secrets.create`, `secretmanager.versions.add`, and related permissions
  bundled in this role). No broader project-level role is required by this module alone.

## ☁️ GCP Prerequisites

- `secretmanager.googleapis.com` enabled on the target project (via `terraform-google-project-services`,
  applied before this module per the house recommended authoring order).
- A caller opting into `user_managed` (or `auto`) replication with `customer_managed_encryption`
  must independently grant `roles/cloudkms.cryptoKeyEncrypterDecrypter` on the referenced crypto key
  to the Secret Manager Service Agent
  (`service-<PROJECT_NUMBER>@gcp-sa-secretmanager.iam.gserviceaccount.com`) **before** this module's
  `apply` — this module does not, and cannot, grant that binding itself (IAM is additive-by-resource
  per this module suite's convention, and cross-resource IAM grants belong to the composing root module or a dedicated
  IAM aggregation module).
- A caller setting `var.topics` (required whenever `var.rotation` is set) must independently grant
  `roles/pubsub.publisher` on each referenced topic to the same Secret Manager Service Agent, for
  the same reason.
- IAM propagation lag applies here as it does everywhere in this catalog: a KMS or Pub/Sub IAM grant
  made in the same `apply` as this module's secret creation can take up to ~60 seconds to propagate,
  and a `customer_managed_encryption`/`topics` reference to a not-yet-propagated grant can transiently
  fail even though the Terraform graph ordering is correct.

## Emits

| Output | Description | Consumed by |
|---|---|---|
| `id` | Secret resource id, `projects/{{project}}/secrets/{{secret_id}}` | Any IAM binding module scoping a grant to this secret; `terraform-google-cloud-run-service` resolving a secret env var/volume mount by id |
| `name` | Secret fully-qualified resource name (identical format to `id` — this resource has no distinct `self_link`) | Diagnostic/reference use |
| `secret_version_id` | Created version's resource id, or `null` if no version was created | Any consumer needing the Terraform reference to a specific version rather than "latest" |
| `secret_version_name` | Created version's fully-qualified resource name, or `null` if no version was created | Diagnostic/reference use |
| `secret_version_number` | Created version's version number (string), or `null` if no version was created | Consumers pinning to a specific version |

**No Emits row, under any circumstance, exposes the secret payload (`secret_data`) or any value
derived from it.** This is a standing rule enforced in `outputs.tf` itself (see its header comment),
not an oversight to be caught in review.

## Provider gotchas

- **`replication` is force-new for the entire block.** GCP does not support changing a secret's
  replication policy in place once the secret is created — moving from `auto` to `user_managed` (or
  changing replica locations) destroys and recreates the secret, which also destroys any version(s)
  it holds. Treat the replication choice as a one-time, carefully-considered decision per secret.
- **`rotation` requires `topics` to be set — enforced by the provider schema itself, not just
  documentation.** A `terraform validate`/`plan` with `rotation` set and `topics` empty fails before
  any API call (`"rotation": all of `rotation,topics` must be specified`). This module's own
  `variable "rotation"` validation surfaces the same requirement earlier, with a clearer message.
- **`expire_time` and `ttl` are mutually exclusive** — the provider rejects both being set
  simultaneously; this module's `variable "expire_time"` validation enforces this at plan time.
- **`secret_data` is force-new on `google_secret_manager_secret_version`.** Changing it destroys and
  recreates the version (a real outage risk for a consumer reading "latest" at the moment of
  replacement) — a calling composition wanting a gapless rotation should add a
  `lifecycle { create_before_destroy = true }` block around its own usage where applicable.
- **No Emits row may ever expose the secret value** — restated here as a provider-gotcha-adjacent
  design constraint, not merely a house style preference: this is the one rule this module's authors
  and reviewers must never relax, even for a "just this once, redacted-looking" diagnostic output.

## Design decisions

- **`topics` is exposed as a variable despite not appearing in the original authoring prompt's
  explicit variable list**, because the live provider schema enforces `rotation`/`topics` as a
  matched pair — a module exposing `rotation` without `topics` could never actually `plan` once a
  caller set `rotation`. This was discovered during authoring (`terraform validate` failure) and
  corrected rather than left as a latent bug.
- **`version_aliases`, `version_destroy_ttl`, `tags` (resource-manager tags), and both resources'
  `deletion_policy` are deliberately out of scope for v1.0.0.** The authoring prompt's explicit
  variable list did not include them, and this module preserved that scope rather than adding
  unrequested fields — mirroring the same disciplined-scope precedent set in
  `terraform-google-service-account`'s SCOPE.md. A future revision can add any of these without breaking
  this version's contract.
- **The conditional version resource uses `for_each` over a single-element set, never `count`**,
  per this module suite's main.tf convention, even though either was acceptable for this specific
  0-or-1 case.
- **The `for_each` gate reads only `var.create_secret_version`, never a `var.secret_data != null`
  comparison**, because `var.secret_data` is `sensitive = true` and Terraform forbids any
  sensitive-derived expression in a `for_each` key. `var.secret_data`'s own `validation {}` block
  already enforces that the two variables are set together, so gating on the boolean alone is
  equivalent and sensitivity-safe.
- **House replication default (an extension of this module suite's conventions, since the suite
  ships no pre-existing Secret Manager row): `auto` replication is the default.** It is the safe, zero-configuration choice for
  callers with no explicit data-residency requirement. A caller with a data-residency requirement
  opts in explicitly to `user_managed` with named replica locations — consistent with the house
  "empty call produces the safe resource" principle.
