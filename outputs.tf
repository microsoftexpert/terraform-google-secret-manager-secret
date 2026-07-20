# outputs.tf — terraform-google-secret-manager-secret
#
# HOUSE NON-NEGOTIABLE CONSTRAINT (do not remove this comment, or the checks
# it documents, when editing this file): this module NEVER outputs the
# secret payload, under any circumstance — not even sensitive = true. No
# output block below references var.secret_data or
# google_secret_manager_secret_version.this[*].secret_data. Every output
# below is metadata only: the secret's own id/name, and — conditionally —
# the created version's id/name/version number. Before merging any change to
# this file, re-confirm by inspecting the diff that no new output block
# derives a value from secret_data.

output "id" {
 description = <<-EOT
 The secret's Terraform-internal resource identifier, format
 projects/{{project}}/secrets/{{secret_id}}. Primary output — reference
 this from any consumer needing the Terraform reference to the secret
 (e.g. an IAM binding module scoping a grant to this specific secret, or
 terraform-google-cloud-run-service resolving a secret env var / volume mount by
 id).
 EOT
 value = google_secret_manager_secret.this.id
}

output "name" {
 description = <<-EOT
 The secret's fully-qualified resource name, format
 projects/{{project}}/secrets/{{secret_id}}. This resource does not export
 a distinct self_link attribute — Secret Manager's API surface has no
 self_link form, unlike many compute-family GCP resources (see README
 Architecture Notes).
 EOT
 value = google_secret_manager_secret.this.name
}

output "secret_version_id" {
 description = <<-EOT
 The created secret version's Terraform-internal resource identifier
 (metadata only — never the version's payload), or null when
 create_secret_version = false / no version was created.
 EOT
 value = local.create_secret_version ? google_secret_manager_secret_version.this["this"].id: null
}

output "secret_version_name" {
 description = <<-EOT
 The created secret version's fully-qualified resource name, format
 projects/{{project}}/secrets/{{secret_id}}/versions/{{version}}, or null
 when create_secret_version = false / no version was created.
 EOT
 value = local.create_secret_version ? google_secret_manager_secret_version.this["this"].name: null
}

output "secret_version_number" {
 description = <<-EOT
 The created secret version's version number (a string, e.g. "1"), or
 null when create_secret_version = false / no version was created.
 Reference this — never the payload — from a consumer that needs to pin
 to a specific version rather than "latest".
 EOT
 value = local.create_secret_version ? google_secret_manager_secret_version.this["this"].version: null
}
