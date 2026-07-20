# variables.tf — terraform-google-secret-manager-secret
#
# Target resources: google_secret_manager_secret (keystone, "this") and a
# conditionally-created google_secret_manager_secret_version ("this",
# for_each-gated on var.create_secret_version). Schema verified against the
# live hashicorp/google provider (v7.39.0; providerDocID 12684133 /
# 12684135).
#
# HOUSE NON-NEGOTIABLE CONSTRAINT: this module NEVER outputs the secret
# payload (var.secret_data, or the version's secret_data attribute), under
# any circumstance — not even sensitive = true. var.secret_data below is the
# only variable in this module carrying the literal secret value, and it is
# declared sensitive = true for that reason. See outputs.tf for the
# corresponding restated constraint and self-check comment before editing
# that file.
#
# `topics` is exposed (var.topics) despite not appearing in the original
# scaffold's explicit variable list, because the live provider schema enforces
# `rotation`/`topics` as a matched pair at plan time (RequiredWith in the
# resource schema, confirmed via `terraform validate`, not just a docs
# note) — exposing `rotation` without `topics` produces a module that can
# never actually plan once a caller sets rotation. See README Architecture
# Notes for the full explanation.
#
# Deliberately out of scope for v1.0.0 (documented, not an oversight —
# the original scaffold's explicit variable list for this module did not
# include these, and this module preserved that scope; see SCOPE.md "Design
# decisions" and README.md Architecture Notes for the full rationale):
# - `version_aliases`, `version_destroy_ttl`, and `tags` (resource-manager
# tags — distinct from `labels`) on google_secret_manager_secret.
# - `deletion_policy` (DELETE/ABANDON/PREVENT semantics) on either
# resource — `deletion_protection` (secret-level, bool) is exposed
# instead, per the house secure-by-default table.
# - `enabled`, `is_secret_data_base64`, `secret_data_wo`, and
# `secret_data_wo_version` on google_secret_manager_secret_version.

variable "secret_id" {
 description = <<-EOT
 The secret's resource id. Must be unique within the project. Force-new:
 changing this value destroys and recreates the secret (and, if a version
 was created, that version along with it).

 Per the Secret Manager REST API (not fully restated in the Terraform
 argument reference; cross-verified against Google's public API
 documentation): 1-255 characters; letters (upper/lower case), numbers,
 hyphens, and underscores only.
 EOT
 type = string

 validation {
 condition = can(regex("^[a-zA-Z0-9_-]{1,255}$", var.secret_id))
 error_message = "secret_id must be 1-255 characters and contain only letters, numbers, hyphens, and underscores."
 }
}

variable "replication" {
 description = <<-EOT
 The secret's replication policy. Required by the provider, and force-new
 for the entire block — GCP does not support changing a secret's
 replication policy in place once the secret is created (see README
 "Schema notes that bite" / Architecture Notes).

 Exactly one of `auto` or `user_managed` must be set (enforced below):

 # Automatic replication (house default — see Design Principles):
 { auto = {} }

 # Automatic replication with CMEK:
 {
 auto = {
 customer_managed_encryption = { kms_key_name = "<crypto key resource name>" }
 }
 }

 # User-managed replication (explicit data-residency opt-in), optionally
 # with per-replica CMEK — pair a replica's kms_key_name with a
 # terraform-google-kms-keyring crypto_key_ids["<name>"] output:
 {
 user_managed = {
 replicas = [
 { location = "us-east1" },
 {
 location = "us-central1"
 customer_managed_encryption = { kms_key_name = "<crypto key resource name>" }
 },
 ]
 }
 }

 House default (a documented extension of this module suite's conventions —
 the suite ships no pre-existing Secret Manager row): `auto` replication is the safe,
 zero-configuration default for callers with no explicit data-residency
 requirement. A caller with a data-residency requirement opts in
 explicitly to `user_managed` with named replica locations.

 Any `customer_managed_encryption.kms_key_name` supplied here requires an
 out-of-band IAM grant of `roles/cloudkms.cryptoKeyEncrypterDecrypter` to
 the Secret Manager service agent
 (service-<PROJECT_NUMBER>@gcp-sa-secretmanager.iam.gserviceaccount.com) on
 the referenced key — this module does not, and cannot, grant that binding
 itself (see SCOPE.md GCP Prerequisites).
 EOT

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

 default = {
 auto = {}
 }

 validation {
 condition = (var.replication.auto != null) != (var.replication.user_managed != null)
 error_message = "replication: exactly one of auto or user_managed must be set (not both, not neither) — this mirrors the underlying google_secret_manager_secret replication block, which requires exactly one replication strategy."
 }

 validation {
 condition = var.replication.user_managed == null ? true: length(var.replication.user_managed.replicas) > 0
 error_message = "replication.user_managed.replicas must contain at least one entry when user_managed replication is selected — the provider rejects an empty replicas list."
 }
}

variable "labels" {
 description = <<-EOT
 Labels applied to the secret. GCP label constraint (enforced below):
 keys/values must be lowercase and contain only letters, numbers,
 underscores, or hyphens; 63 characters max per key/value; no more than 64
 labels total. (The live schema technically also accepts a few additional
 Unicode lowercase-letter categories beyond ASCII a-z; this module
 enforces the ASCII-safe subset used consistently across the GCP
 module library.)

 { environment = "prod", owner = "platform-team" }
 EOT
 type = map(string)
 default = {}

 validation {
 condition = alltrue([
 for k, v in var.labels: can(regex("^[a-z][a-z0-9_-]{0,62}$", k)) && can(regex("^[a-z0-9_-]{0,63}$", v))
 ])
 error_message = "labels: keys must start with a lowercase letter and contain only lowercase letters, numbers, underscores, or hyphens (max 63 chars); values must match the same character set (max 63 chars)."
 }

 validation {
 condition = length(var.labels) <= 64
 error_message = "labels: no more than 64 labels may be assigned to a single secret."
 }
}

variable "annotations" {
 description = <<-EOT
 Free-form client-tool metadata, distinct from `labels` — annotations
 support a broader character set (including uppercase letters and dots)
 and exist for tooling state, not queryable classification.

 Per the live provider docs: each key must be 1-63 characters, begin and
 end with an alphanumeric character, and may contain letters, numbers,
 dashes, underscores, and dots in between. The combined size of all
 annotation keys and values must stay below 16KiB — the provider (not this
 module) enforces that aggregate limit at apply time; it is not practical
 to check at plan time.

 { managed-by = "terraform.casey.internal", "contact.team" = "platform" }
 EOT
 type = map(string)
 default = {}

 validation {
 condition = alltrue([
 for k in keys(var.annotations): can(regex("^[a-zA-Z0-9]([a-zA-Z0-9_.-]{0,61}[a-zA-Z0-9])?$", k))
 ])
 error_message = "annotations: each key must be 1-63 characters, begin and end with an alphanumeric character, and contain only letters, numbers, dashes, underscores, and dots in between."
 }
}

variable "expire_time" {
 description = <<-EOT
 RFC3339 UTC "Zulu" timestamp (e.g. "2027-01-01T00:00:00Z") at which the
 secret is scheduled to expire and be deleted. Mutually exclusive with
 `ttl` — set at most one of the two (enforced below). Omit both to never
 expire the secret.
 EOT
 type = string
 default = null

 validation {
 condition = !(var.expire_time != null && var.ttl != null)
 error_message = "Only one of expire_time or ttl may be set — the provider rejects both being supplied simultaneously."
 }
}

variable "ttl" {
 description = <<-EOT
 Duration string in seconds (e.g. "86400s" for 24 hours) after which the
 secret is scheduled to expire, computed from creation time. Mutually
 exclusive with `expire_time` — set at most one of the two (enforced
 below). Omit both to never expire the secret.
 EOT
 type = string
 default = null

 validation {
 condition = var.ttl == null ? true: can(regex("^[0-9]+(\\.[0-9]+)?s$", var.ttl))
 error_message = "ttl must be a duration string in seconds terminated by 's', e.g. \"86400s\" (fractional seconds allowed, e.g. \"3.5s\")."
 }
}

variable "rotation" {
 description = <<-EOT
 Optional rotation schedule metadata. Setting `rotation_period` requires
 also setting `next_rotation_time` (enforced below, per the provider's own
 requirement).

 {
 rotation_period = "2592000s" # 30 days; 3600s-3153600000s
 next_rotation_time = "2026-08-11T00:00:00Z"
 }

 Requires `var.topics` to be non-empty whenever this is set (enforced
 below) — the live provider schema itself rejects a `rotation` block with
 no `topics` configured (confirmed via `terraform validate`, not just a
 docs note): Secret Manager delivers rotation notifications over the
 Pub/Sub topic(s) named in `topics`, so the two are a matched pair.
 EOT
 type = object({
 rotation_period = optional(string)
 next_rotation_time = optional(string)
 })
 default = null

 validation {
 condition = var.rotation == null ? true: (var.rotation.rotation_period == null ? true: var.rotation.next_rotation_time != null)
 error_message = "rotation.next_rotation_time must be set whenever rotation.rotation_period is set (the provider requires both together)."
 }

 validation {
 condition = var.rotation == null || var.rotation.rotation_period == null ? true: (can(regex("^[0-9]+s$", var.rotation.rotation_period)) &&
 tonumber(trimsuffix(var.rotation.rotation_period, "s")) >= 3600 &&
 tonumber(trimsuffix(var.rotation.rotation_period, "s")) <= 3153600000)
 error_message = "rotation.rotation_period must be a whole-second duration string between \"3600s\" (1 hour) and \"3153600000s\" (100 years)."
 }

 validation {
 condition = var.rotation == null ? true: length(var.topics) > 0
 error_message = "rotation requires at least one entry in var.topics — the provider rejects a rotation block with no configured Pub/Sub topics."
 }
}

variable "topics" {
 description = <<-EOT
 Up to 10 Pub/Sub topics (fully-qualified resource names, format
 projects/*/topics/*) that receive a notification whenever a
 control-plane operation happens on this secret or its versions. Required
 (non-empty) whenever `rotation` is set (enforced on `rotation` above) —
 Secret Manager delivers rotation notifications through these topics.

 [{ name = "projects/my-project/topics/secret-rotations" }]

 The Secret Manager Service Agent
 (service-<PROJECT_NUMBER>@gcp-sa-secretmanager.iam.gserviceaccount.com)
 must independently hold `roles/pubsub.publisher` on each topic listed
 here — this module does not, and cannot, grant that binding itself (see
 SCOPE.md GCP Prerequisites).
 EOT
 type = list(object({
 name = string
 }))
 default = []

 validation {
 condition = length(var.topics) <= 10
 error_message = "topics: no more than 10 Pub/Sub topics may be configured on a single secret."
 }
}

variable "deletion_protection" {
 description = <<-EOT
 Whether Terraform is prevented from destroying the secret. Secure by
 default: true (per this module suite's deletion-protection convention — set true on every
 resource that exposes it). Set false explicitly to allow a destroy; this
 is an apply-time guard enforced by the GCP API itself —
 flipping it to false and re-applying is required before a subsequent
 destroy will succeed. It is not equivalent to a
 `lifecycle { prevent_destroy = true }` block, which is a Terraform-only
 guard bypassed by removing the block.
 EOT
 type = bool
 default = true
}

variable "timeouts" {
 description = <<-EOT
 Optional create/update/delete timeouts for the
 google_secret_manager_secret resource. Verified independently against the
 live schema: this resource supports all three (create/update/delete each
 default to 20 minutes in the provider). See `secret_version_timeouts` for
 the version resource's timeouts — verified separately, since a resource's
 supported timeout set can differ between resources (it happens to match
 here, but is not assumed).

 { create = "10m", update = "10m", delete = "10m" }
 EOT
 type = object({
 create = optional(string)
 update = optional(string)
 delete = optional(string)
 })
 default = null
}

variable "create_secret_version" {
 description = <<-EOT
 Gate controlling whether this module creates a
 google_secret_manager_secret_version. Defaults to false — this module
 never creates an empty/placeholder version. Set to true AND supply
 `secret_data` to create exactly one managed version; the two must be set
 together (enforced on `secret_data` below).
 EOT
 type = bool
 default = false
}

variable "secret_data" {
 description = <<-EOT
 The literal secret payload written to the single
 google_secret_manager_secret_version this module can create. Sensitive —
 declared `sensitive = true` below and never referenced by any output in
 outputs.tf, under any circumstance (house non-negotiable constraint; see
 outputs.tf's header comment for the restated rule before editing that
 file).

 Supply this from a secrets pipeline / CI secret store (an environment
 variable populated from your secret manager of choice, a -var-file kept
 out of version control, or a TF_VAR_secret_data injected by CI) — never
 as a literal value committed to source.

 Force-new on the underlying resource: changing this value destroys and
 recreates the secret version (the provider's own documented behavior);
 consider a `create_before_destroy` lifecycle block in the calling
 composition if an in-place rotation without a brief gap matters to the
 consuming workload.

 Must be set together with `create_secret_version = true` (enforced
 below) — this module refuses to create a version without an explicit
 payload, and refuses to accept a payload without the explicit gate.
 EOT
 type = string
 default = null
 sensitive = true

 validation {
 condition = var.create_secret_version == (var.secret_data != null)
 error_message = "secret_data and create_secret_version must be set together: supply secret_data if and only if create_secret_version = true."
 }
}

variable "secret_version_timeouts" {
 description = <<-EOT
 Optional create/update/delete timeouts for the conditionally-created
 google_secret_manager_secret_version resource. Verified independently
 against the live schema: this resource also supports all three
 (create/update/delete each default to 20 minutes) — confirmed to match
 the parent secret's timeout support rather than assumed identical.
 Ignored entirely when `create_secret_version = false`.

 { create = "10m", update = "10m", delete = "10m" }
 EOT
 type = object({
 create = optional(string)
 update = optional(string)
 delete = optional(string)
 })
 default = null
}
