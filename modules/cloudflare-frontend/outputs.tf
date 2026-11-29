output "url" {
  description = "The address people and programs use: https://<hostname>."
  value       = "https://${var.hostname}"
}

output "aud" {
  description = "The Access application's AUD tag: pass it to the service module as cloudflare_auth.aud, so the Lambda accepts only JWTs issued for this application."
  value       = cloudflare_zero_trust_access_application.this.aud
}

output "service_token_client_id" {
  description = "service_token = true: the value of the CF-Access-Client-Id request header; null when off."
  value       = one(cloudflare_zero_trust_access_service_token.this[*].client_id)
}

output "service_token_client_secret" {
  description = "service_token = true: the value of the CF-Access-Client-Secret request header; null when off. Read it with terraform output -raw and store it where the programs fetch it (SSM)."
  value       = one(cloudflare_zero_trust_access_service_token.this[*].client_secret)
  sensitive   = true
}
