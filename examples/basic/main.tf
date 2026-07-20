# examples/basic — matches the README Quick Start.
#
# Source uses a local relative path (../..) rather than the git::...?ref=v1.0.0
# address shown in the README Quick Start, so this example can be validated
# fully offline (terraform init -backend=false && terraform validate) in the
# same plan-only posture as the module itself — attempting to resolve a
# git-hosted module source with no network reachability during authoring
# hangs `terraform init` indefinitely rather than failing fast. A real caller
# consuming this module uses the git::...?ref=v1.0.0 form from the Quick
# Start, never a local relative path.
#
# The caller's root module is responsible for configuring the google provider
# (project, region/zone, and authentication) — this example intentionally
# omits a provider {} block for the same reason the module itself does.

module "app_config_secret" {
 source = "../.."

 secret_id = "app-config"
}

output "secret_id" {
 value = module.app_config_secret.id
}

output "secret_name" {
 value = module.app_config_secret.name
}
