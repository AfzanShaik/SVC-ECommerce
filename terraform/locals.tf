locals {
  project       = var.project
  environment   = var.environment
  region        = var.region
  global_region = "us-east-1"
  account_id    = data.aws_caller_identity.current.account_id

  storefront  = "${local.project}-${local.environment}-storefront"
  name_suffix = substr(sha256("${local.storefront}-${local.account_id}"), 0, 12)
  bucket_name = "${local.storefront}-${local.name_suffix}"

  tags = merge(var.tags, {
    Project     = local.project
    Environment = local.environment
    ManagedBy   = "Terraform"
  })

  policy_statements = {
    storefront_read = {
      Sid       = "AllowStorefrontReads"
      Effect    = "Allow"
      Principal = { Service = "cloudfront.amazonaws.com" }
      Action    = "s3:GetObject"
      Resource  = "${module.s3.arn}/*"
      Condition = {
        StringEquals = { "AWS:SourceArn" = module.pricing_plan_manager.covered_distribution_arn }
      }
    }
  }

  iam_policies = {
    storefront_bucket = jsonencode({
      Version   = "2012-10-17"
      Statement = [local.policy_statements.storefront_read]
    })
  }
}

# GitHub Actions role permissions for the storefront and its Terraform state.
locals {
  state_bucket_arn    = "arn:aws:s3:::svc-ecommerce-tfstate-dd8c6173b9c1"
  state_object_arn    = "${local.state_bucket_arn}/dev/terraform.tfstate"
  origin_bucket_arn   = "arn:aws:s3:::${local.bucket_name}"
  distributions_arn   = "arn:aws:cloudfront::${local.account_id}:distribution/*"
  acl_arn             = "arn:aws:wafv2:${local.global_region}:${local.account_id}:global/webacl/${local.storefront}/*"
  github_role_prefix  = "${local.project}-${local.environment}-terraform"
  github_provider_arn = "arn:aws:iam::${local.account_id}:oidc-provider/token.actions.githubusercontent.com"
  github_role_arns    = [for mode in ["plan", "apply"] : "arn:aws:iam::${local.account_id}:role/${local.github_role_prefix}-${mode}"]

  storefront_tags = {
    StringEquals = {
      "aws:ResourceTag/Project"     = local.project
      "aws:ResourceTag/Environment" = local.environment
    }
  }

  # Both roles refresh the same infrastructure. Only the lock may be written during plan.
  plan_statements = [
    {
      Sid      = "LocateState"
      Effect   = "Allow"
      Action   = ["s3:ListBucket", "s3:GetBucketLocation"]
      Resource = local.state_bucket_arn
    },
    {
      Sid      = "ReadState"
      Effect   = "Allow"
      Action   = ["s3:GetObject"]
      Resource = local.state_object_arn
    },
    {
      Sid      = "LockState"
      Effect   = "Allow"
      Action   = ["s3:GetObject", "s3:PutObject", "s3:DeleteObject"]
      Resource = "${local.state_object_arn}.tflock"
    },
    {
      Sid    = "ReadStorefrontBucketSettings"
      Effect = "Allow"
      Action = [
        "s3:ListBucket", "s3:GetBucketLocation", "s3:GetBucketAcl", "s3:GetBucketPolicy",
        "s3:GetBucketCORS", "s3:GetBucketWebsite", "s3:GetBucketVersioning", "s3:GetBucketLogging",
        "s3:GetBucketRequestPayment", "s3:GetLifecycleConfiguration", "s3:GetReplicationConfiguration",
        "s3:GetBucketTagging", "s3:GetBucketObjectLockConfiguration", "s3:GetBucketPublicAccessBlock",
        "s3:GetAccelerateConfiguration", "s3:GetEncryptionConfiguration", "s3:ListTagsForResource",
      ]
      Resource = local.origin_bucket_arn
    },
    {
      Sid       = "ReadDistribution"
      Effect    = "Allow"
      Action    = ["cloudfront:GetDistribution", "cloudfront:GetDistributionConfig", "cloudfront:ListTagsForResource"]
      Resource  = local.distributions_arn
      Condition = local.storefront_tags
    },
    {
      Sid      = "ReadOriginAccessControl"
      Effect   = "Allow"
      Action   = ["cloudfront:GetOriginAccessControl"]
      Resource = module.cloudfront.oac_arn
    },
    {
      Sid      = "ReadWebACL"
      Effect   = "Allow"
      Action   = ["wafv2:GetWebACL", "wafv2:ListTagsForResource"]
      Resource = local.acl_arn
    },
    {
      Sid       = "ReadSubscription"
      Effect    = "Allow"
      Action    = ["pricingplanmanager:GetSubscription"]
      Resource  = "*"
      Condition = { StringEquals = { "aws:RequestedRegion" = local.global_region } }
    },
    {
      Sid      = "ReadGitHubProvider"
      Effect   = "Allow"
      Action   = ["iam:GetOpenIDConnectProvider"]
      Resource = local.github_provider_arn
    },
    {
      Sid      = "ReadDeploymentRoles"
      Effect   = "Allow"
      Action   = ["iam:GetRole", "iam:GetRolePolicy", "iam:ListRolePolicies", "iam:ListAttachedRolePolicies"]
      Resource = local.github_role_arns
    },
  ]

  apply_statements = [
    {
      Sid      = "WriteState"
      Effect   = "Allow"
      Action   = ["s3:PutObject"]
      Resource = local.state_object_arn
    },
    {
      Sid    = "ConfigureStorefrontBucket"
      Effect = "Allow"
      Action = [
        "s3:PutBucketPolicy", "s3:PutBucketPublicAccessBlock", "s3:PutBucketTagging",
        "s3:TagResource", "s3:UntagResource",
      ]
      Resource = local.origin_bucket_arn
    },
    {
      Sid      = "CreateTaggedDistribution"
      Effect   = "Allow"
      Action   = ["cloudfront:CreateDistribution"]
      Resource = "*"
      Condition = {
        StringEquals = {
          "aws:RequestTag/Project"     = local.project
          "aws:RequestTag/Environment" = local.environment
        }
      }
    },
    {
      Sid      = "TagStorefrontDistribution"
      Effect   = "Allow"
      Action   = ["cloudfront:TagResource"]
      Resource = local.distributions_arn
      Condition = {
        StringEquals = {
          "aws:RequestTag/Project"     = local.project
          "aws:RequestTag/Environment" = local.environment
        }
      }
    },
    {
      Sid       = "UpdateDistribution"
      Effect    = "Allow"
      Action    = ["cloudfront:UpdateDistribution"]
      Resource  = local.distributions_arn
      Condition = local.storefront_tags
    },
    {
      Sid      = "ConfigureOriginAccessControl"
      Effect   = "Allow"
      Action   = ["cloudfront:UpdateOriginAccessControl"]
      Resource = module.cloudfront.oac_arn
    },
    {
      Sid      = "ManageStorefrontWebACL"
      Effect   = "Allow"
      Action   = ["wafv2:CreateWebACL", "wafv2:UpdateWebACL", "wafv2:TagResource", "wafv2:UntagResource"]
      Resource = local.acl_arn
    },
    {
      # This API has no per-resource IAM scope. Paid approvals and tier changes are excluded.
      Sid       = "CreateSubscription"
      Effect    = "Allow"
      Action    = ["pricingplanmanager:CreateSubscription"]
      Resource  = "*"
      Condition = { StringEquals = { "aws:RequestedRegion" = local.global_region } }
    },
  ]

  # GitHub's immutable subject format binds these branches to the original repo IDs.
  github_owner_id = "118449978"
  github_repo_id  = "1511686023"
  github_subject  = "repo:AfzanShaik@${local.github_owner_id}/SVC-ECommerce@${local.github_repo_id}:ref:refs/heads"
  github_roles = {
    plan = {
      name     = "${local.github_role_prefix}-plan"
      subjects = ["${local.github_subject}/main", "${local.github_subject}/feature/*", "${local.github_subject}/feature-*"]
      policy   = jsonencode({ Version = "2012-10-17", Statement = local.plan_statements })
    }
    apply = {
      name     = "${local.github_role_prefix}-apply"
      subjects = ["${local.github_subject}/main"]
      policy   = jsonencode({ Version = "2012-10-17", Statement = concat(local.plan_statements, local.apply_statements) })
    }
  }
}
