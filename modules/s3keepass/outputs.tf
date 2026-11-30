output "console_url" {
  description = "The web UI (and the vault API under /api/); sign in with http_auth's user and password, or through Cloudflare Access."
  value       = module.server.url
}

output "bucket" {
  description = "The bucket holding the vaults: s3://<bucket>/keepass/[<folder>/]<vault>.kdbx."
  value       = module.bucket.name
}

output "backup_bucket" {
  description = "s3_backup: the bucket holding the snapshots; null when s3_backup is off."
  value       = one(module.backup[*].bucket)
}
