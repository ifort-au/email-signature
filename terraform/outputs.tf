output "cloudflare_step_1_acm_validation_cname" {
  description = "Add in Cloudflare as DNS-only (grey cloud). Keep permanently for cert renewal."
  value = {
    for o in aws_acm_certificate.assets.domain_validation_options : o.domain_name => {
      type  = o.resource_record_type
      name  = o.resource_record_name
      value = o.resource_record_value
    }
  }
}

output "cloudflare_step_2_assets_cname" {
  description = "Add in Cloudflare as DNS-only (grey cloud) once cert_validated = true has been applied."
  value = var.cert_validated ? {
    type  = "CNAME"
    name  = var.asset_domain
    value = aws_cloudfront_distribution.assets[0].domain_name
  } : null
}

output "bucket" {
  value = aws_s3_bucket.assets.id
}
