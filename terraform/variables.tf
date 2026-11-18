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
  description = "Creates CloudFront + bucket policy. Was false for the first apply (before the ACM validation CNAME existed); now true. Only set false on a fresh account/bootstrap, never on the live stack (it would destroy CloudFront)."
  type        = bool
  default     = true
}
