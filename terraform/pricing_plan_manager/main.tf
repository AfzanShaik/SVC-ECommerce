terraform {
  required_providers {
    aws = { source = "hashicorp/aws" }
  }
}

resource "aws_pricingplanmanager_subscription" "storefront" {
  plan_family = "CloudFront"
  plan_tier   = "FREE"
  resource_arns = [
    var.distribution_arn,
    var.web_acl_arn,
  ]

  lifecycle {
    postcondition {
      condition     = self.status == "ACTIVE"
      error_message = "The CloudFront Free plan is not active. Check the subscription before publishing content."
    }
  }
}

variable "distribution_arn" {
  type = string
}

variable "web_acl_arn" {
  type = string
}

# The bucket policy must wait for the subscription's ACTIVE postcondition.
output "covered_distribution_arn" {
  value      = var.distribution_arn
  depends_on = [aws_pricingplanmanager_subscription.storefront]
}

output "plan" {
  value = {
    tier   = aws_pricingplanmanager_subscription.storefront.plan_tier
    status = aws_pricingplanmanager_subscription.storefront.status
  }
}
