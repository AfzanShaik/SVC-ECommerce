terraform {
  required_providers {
    aws = { source = "hashicorp/aws" }
  }
}

# CloudFront flat-rate subscriptions require a dedicated global web ACL.
resource "aws_wafv2_web_acl" "storefront" {
  name  = var.name
  scope = "CLOUDFRONT"

  default_action {
    allow {}
  }

  rule {
    name     = "LimitRequestsPerIP"
    priority = 0
    action {
      block {}
    }
    statement {
      rate_based_statement {
        aggregate_key_type    = "IP"
        evaluation_window_sec = 300
        limit                 = 2000
      }
    }
    visibility_config {
      cloudwatch_metrics_enabled = false
      metric_name                = "StorefrontIPLimit"
      sampled_requests_enabled   = false
    }
  }

  visibility_config {
    cloudwatch_metrics_enabled = false
    metric_name                = "Storefront"
    sampled_requests_enabled   = false
  }
}

variable "name" {
  type = string
}

output "arn" {
  value = aws_wafv2_web_acl.storefront.arn
}
