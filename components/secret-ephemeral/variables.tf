variable "value" {
  description = "A secret: the value itself, or ssm:/<parameter> to read it from that SSM parameter (String or SecureString, in the provider's region and account) on every run. The parameter is created by hand; this only reads it. Must be known at plan time (a literal from the caller's variables)."
  type        = string
  sensitive   = true
}
