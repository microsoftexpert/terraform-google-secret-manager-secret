# main.tf — terraform-google-secret-manager-secret
#
# Keystone: google_secret_manager_secret.this. Conditionally-created child:
# google_secret_manager_secret_version.this, for_each-gated (never `count`,
# per this module suite's main.tf convention) on a single-element set — this behaves as an
# optional 0-or-1 child rather than a keyed collection, since there is at
# most one version this module ever manages.
#
# HOUSE NON-NEGOTIABLE CONSTRAINT: no expression anywhere in this file (or
# outputs.tf) may route the secret payload anywhere except into
# google_secret_manager_secret_version.this[*].secret_data itself. See
# variables.tf (var.secret_data) and outputs.tf for the restated rule.

locals {
 # Gate on var.create_secret_version alone (never on var.secret_data, even
 # via a `!= null` comparison) — var.secret_data is sensitive, and Terraform
 # forbids any expression derived from a sensitive value in a `for_each`
 # key, since the key could otherwise leak information about the sensitive
 # value. var.secret_data's own validation block already enforces that
 # create_secret_version and secret_data are set together, so gating on
 # create_secret_version alone is equivalent and sensitivity-safe.
 create_secret_version = var.create_secret_version
}

resource "google_secret_manager_secret" "this" {
 secret_id = var.secret_id

 labels = var.labels
 annotations = var.annotations

 expire_time = var.expire_time
 ttl = var.ttl

 deletion_protection = var.deletion_protection

 # `replication` is a required block on this resource (not optional), so it
 # is rendered unconditionally; only its inner `auto` / `user_managed`
 # choice — and their optional CMEK sub-blocks — are dynamic.
 replication {
 dynamic "auto" {
 for_each = var.replication.auto != null ? [var.replication.auto]: []
 content {
 dynamic "customer_managed_encryption" {
 for_each = auto.value.customer_managed_encryption != null ? [auto.value.customer_managed_encryption]: []
 content {
 kms_key_name = customer_managed_encryption.value.kms_key_name
 }
 }
 }
 }

 dynamic "user_managed" {
 for_each = var.replication.user_managed != null ? [var.replication.user_managed]: []
 content {
 dynamic "replicas" {
 for_each = user_managed.value.replicas
 content {
 location = replicas.value.location

 dynamic "customer_managed_encryption" {
 for_each = replicas.value.customer_managed_encryption != null ? [replicas.value.customer_managed_encryption]: []
 content {
 kms_key_name = customer_managed_encryption.value.kms_key_name
 }
 }
 }
 }
 }
 }
 }

 dynamic "rotation" {
 for_each = var.rotation != null ? [var.rotation]: []
 content {
 rotation_period = try(rotation.value.rotation_period, null)
 next_rotation_time = try(rotation.value.next_rotation_time, null)
 }
 }

 dynamic "topics" {
 for_each = var.topics
 content {
 name = topics.value.name
 }
 }

 dynamic "timeouts" {
 for_each = var.timeouts != null ? [var.timeouts]: []
 content {
 create = try(timeouts.value.create, null)
 update = try(timeouts.value.update, null)
 delete = try(timeouts.value.delete, null)
 }
 }
}

resource "google_secret_manager_secret_version" "this" {
 for_each = local.create_secret_version ? toset(["this"]): toset([])

 secret = google_secret_manager_secret.this.id
 secret_data = var.secret_data

 dynamic "timeouts" {
 for_each = var.secret_version_timeouts != null ? [var.secret_version_timeouts]: []
 content {
 create = try(timeouts.value.create, null)
 update = try(timeouts.value.update, null)
 delete = try(timeouts.value.delete, null)
 }
 }
}
