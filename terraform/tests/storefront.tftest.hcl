mock_provider "aws" {
  mock_data "aws_caller_identity" {
    defaults = { account_id = "123456789012" }
  }
}

mock_provider "aws" {
  alias = "global"

  mock_resource "aws_pricingplanmanager_subscription" {
    defaults = { status = "ACTIVE" }
  }
}

run "storefront" {
  command = apply

  assert {
    condition = (
      local.region == "ap-south-1" && local.global_region == "us-east-1" &&
      output.storefront_bucket == "svc-ecommerce-dev-storefront-65a985d0c292" &&
      output.storefront_url == "https://${module.cloudfront.domain_name}" &&
      output.distribution_id == module.cloudfront.id &&
      output.cloudfront_plan.tier == "FREE" && output.cloudfront_plan.status == "ACTIVE"
    )
    error_message = "Keep the existing bucket naming scheme, regions and public outputs."
  }

  assert {
    condition = jsondecode(local.iam_policies.storefront_bucket) == {
      Version = "2012-10-17"
      Statement = [{
        Sid       = "AllowStorefrontReads"
        Effect    = "Allow"
        Principal = { Service = "cloudfront.amazonaws.com" }
        Action    = "s3:GetObject"
        Resource  = "${module.s3.arn}/*"
        Condition = {
          StringEquals = { "AWS:SourceArn" = module.cloudfront.arn }
        }
      }]
    }
    error_message = "Only the storefront distribution may read objects under this bucket policy."
  }
}

run "environment_inputs" {
  command   = plan
  state_key = "alternate"

  variables {
    environment = "qa"
  }

  assert {
    condition = (
      startswith(local.bucket_name, "svc-ecommerce-qa-storefront-") &&
      local.tags.Environment == "qa" && local.tags.Component == "storefront" &&
      local.tags.Project == "svc-ecommerce" && local.tags.ManagedBy == "Terraform"
    )
    error_message = "Use the environment and tags supplied by the root."
  }
}

run "private_origin" {
  command = apply

  module {
    source = "./s3"
  }

  variables {
    bucket_name   = "test-storefront"
    bucket_policy = jsonencode({ Version = "2012-10-17", Statement = [] })
  }

  assert {
    condition = (
      aws_s3_bucket_public_access_block.storefront.block_public_acls &&
      aws_s3_bucket_public_access_block.storefront.block_public_policy &&
      aws_s3_bucket_public_access_block.storefront.ignore_public_acls &&
      aws_s3_bucket_public_access_block.storefront.restrict_public_buckets &&
      aws_s3_bucket_policy.storefront.bucket == aws_s3_bucket.storefront.id &&
      jsondecode(aws_s3_bucket_policy.storefront.policy) == jsondecode(var.bucket_policy)
    )
    error_message = "Keep the bucket private and attach the supplied policy."
  }
}

run "signed_delivery" {
  command = apply

  module {
    source = "./cloudfront"
  }

  variables {
    name               = "test-storefront"
    origin_domain_name = "test-storefront.s3.ap-south-1.amazonaws.com"
    web_acl_arn        = "arn:aws:wafv2:us-east-1:123456789012:global/webacl/test/12345678-1234-1234-1234-123456789012"
  }

  assert {
    condition = (
      aws_cloudfront_distribution.storefront.viewer_certificate[0].cloudfront_default_certificate &&
      aws_cloudfront_distribution.storefront.default_cache_behavior[0].viewer_protocol_policy == "redirect-to-https" &&
      aws_cloudfront_distribution.storefront.default_root_object == "index.html" &&
      aws_cloudfront_distribution.storefront.web_acl_id == var.web_acl_arn &&
      one(aws_cloudfront_distribution.storefront.origin).domain_name == var.origin_domain_name &&
      one(aws_cloudfront_distribution.storefront.origin).origin_access_control_id == aws_cloudfront_origin_access_control.storefront.id &&
      aws_cloudfront_origin_access_control.storefront.signing_behavior == "always"
    )
    error_message = "Use HTTPS, the supplied web ACL and signed requests to the regional origin."
  }
}

run "global_acl" {
  command = plan

  module {
    source = "./wafv2"
  }

  variables {
    name = "test-storefront"
  }

  assert {
    condition     = aws_wafv2_web_acl.storefront.scope == "CLOUDFRONT"
    error_message = "The web ACL must be global."
  }
}

run "free_subscription" {
  command   = apply
  providers = { aws = aws.global }

  module {
    source = "./pricing_plan_manager"
  }

  variables {
    distribution_arn = "arn:aws:cloudfront::123456789012:distribution/E123456789ABCD"
    web_acl_arn      = "arn:aws:wafv2:us-east-1:123456789012:global/webacl/test/12345678-1234-1234-1234-123456789012"
  }

  assert {
    condition = (
      aws_pricingplanmanager_subscription.storefront.plan_family == "CloudFront" &&
      aws_pricingplanmanager_subscription.storefront.plan_tier == "FREE" &&
      aws_pricingplanmanager_subscription.storefront.resource_arns == toset([var.distribution_arn, var.web_acl_arn])
    )
    error_message = "The Free subscription must cover the distribution and its dedicated web ACL."
  }
}

run "reject_inactive_plan" {
  command   = apply
  state_key = "inactive"

  module {
    source = "./pricing_plan_manager"
  }

  variables {
    distribution_arn = "arn:aws:cloudfront::123456789012:distribution/E123456789ABCD"
    web_acl_arn      = "arn:aws:wafv2:us-east-1:123456789012:global/webacl/test/12345678-1234-1234-1234-123456789012"
  }

  override_resource {
    target = aws_pricingplanmanager_subscription.storefront
    values = { status = "FAILED" }
  }

  expect_failures = [aws_pricingplanmanager_subscription.storefront]
}

run "github_role_boundaries" {
  command = plan

  assert {
    condition = (
      local.github_roles.apply.subjects == ["repo:AfzanShaik@118449978/SVC-ECommerce@1511686023:ref:refs/heads/main"] &&
      length(local.github_roles.plan.subjects) == 3 &&
      contains(local.github_roles.plan.subjects, "${local.github_subject}/feature/*") &&
      contains(local.github_roles.plan.subjects, "${local.github_subject}/feature-*")
    )
    error_message = "Restrict deployment to main and allow planning on the configured feature branches."
  }

  assert {
    condition = (
      alltrue([for rule in jsondecode(local.github_roles.plan.policy).Statement :
        alltrue([for action in rule.Action :
          can(regex("^[a-z0-9-]+:(Get|List|Describe)", action)) ||
          (contains(["s3:PutObject", "s3:DeleteObject"], action) && rule.Resource == "${local.state_object_arn}.tflock")
        ])
      ]) &&
      anytrue([for rule in jsondecode(local.github_roles.apply.policy).Statement :
        rule.Resource == local.state_object_arn && contains(rule.Action, "s3:PutObject")
      ])
    )
    error_message = "Only the apply role can write the state. Plan writes are restricted to the lock."
  }
}
