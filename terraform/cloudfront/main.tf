resource "aws_cloudfront_origin_access_control" "storefront" {
  name                              = var.name
  origin_access_control_origin_type = "s3"
  signing_behavior                  = "always"
  signing_protocol                  = "sigv4"
}

resource "aws_cloudfront_distribution" "storefront" {
  enabled             = true
  is_ipv6_enabled     = true
  comment             = var.name
  default_root_object = "index.html"
  web_acl_id          = var.web_acl_arn

  origin {
    origin_id                = "storefront-s3"
    domain_name              = var.origin_domain_name
    origin_access_control_id = aws_cloudfront_origin_access_control.storefront.id
  }

  default_cache_behavior {
    target_origin_id       = "storefront-s3"
    viewer_protocol_policy = "redirect-to-https"
    allowed_methods        = ["GET", "HEAD"]
    cached_methods         = ["GET", "HEAD"]
    compress               = true
    # AWS managed CachingOptimized policy.
    cache_policy_id = "658327ea-f89d-4fab-a63d-7e88639e58f6"
  }

  restrictions {
    geo_restriction {
      restriction_type = "none"
    }
  }

  viewer_certificate {
    cloudfront_default_certificate = true
  }
}

variable "name" {
  type = string
}

variable "origin_domain_name" {
  type = string
}

variable "web_acl_arn" {
  type = string
}

output "oac_arn" {
  value = aws_cloudfront_origin_access_control.storefront.arn
}

output "id" {
  value = aws_cloudfront_distribution.storefront.id
}

output "arn" {
  value = aws_cloudfront_distribution.storefront.arn
}

output "domain_name" {
  value = aws_cloudfront_distribution.storefront.domain_name
}
