variable "aws_profile" {
  description = "AWS CLI profile (default = account 465542979665)"
  type        = string
  default     = "default"
}

variable "region" {
  type    = string
  default = "ap-southeast-2"
}

variable "bucket_name" {
  type    = string
  default = "ifort-email-signature-assets"
}

variable "asset_domain" {
  type    = string
  default = "assets.ifort.com.au"
}

variable "cert_validated" {
  description = "Set true on the second apply, after the ACM validation CNAME is in Cloudflare. Creates CloudFront + bucket policy."
  type        = bool
  default     = false
}
